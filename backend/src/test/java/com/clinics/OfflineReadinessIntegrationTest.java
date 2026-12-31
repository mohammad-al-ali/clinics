package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.RequestBuilder;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.Permission;
import com.clinics.identity.PermissionTemplate;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * What a phone that works offline needs from the server beyond the patients' records (D113): the clinic's expenses,
 * lists, prices, and letterhead reach it, each only where the caller may read it, and every change of a stored record
 * can be sent twice without being done twice.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class OfflineReadinessIntegrationTest {
    private static final LocalDate TODAY = LocalDate.now(ZoneId.of("Asia/Damascus"));

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired StaffService staff;
    @Autowired ClinicContext clinics;

    private int seed;

    private record Clinic(String email, MockHttpSession doctor) {}

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("sync_log", "login_throttle", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts")) {
            jdbc.update("DELETE FROM " + table);
        }
    }

    @Test
    void whatTheClinicSetsUpReachesAPhoneInItsFirstCopyAndInTheChangesAfterIt() throws Exception {
        Clinic clinic = clinic();
        assertThat(changes(clinic.doctor).has("priceList")).as("nothing changed yet").isFalse();

        String wrong = UUID.randomUUID().toString();
        String right = UUID.randomUUID().toString();
        read(write(post("/api/expenses/categories"), clinic.doctor, Map.of("name", "ضيافة")), 200);
        read(keyed(post("/api/expenses"), clinic.doctor, wrong, expense("650000")), 201);
        read(keyed(post("/api/expenses/" + wrong + "/correction"), clinic.doctor, right, expense("65000")), 201);
        read(write(post("/api/clinic-lists/medicines"), clinic.doctor, Map.of("name", "دواء تجريبي")), 200);
        read(delete("/api/clinic-lists/procedures").param("name", "تنظيف").session(clinic.doctor).with(csrf()), 200);
        read(write(put("/api/price-list"), clinic.doctor, Map.of("currency", "SYP", "version", 0,
                "items", List.of(Map.of("name", "حشوة", "price", "150000")))), 200);
        read(write(put("/api/letterhead"), clinic.doctor, Map.of("doctorName", "طبيبة تجريبية", "version", 0)), 200);

        JsonNode changes = changes(clinic.doctor);
        assertThat(changes.path("expenses")).as("the wrong one and the one that replaced it").hasSize(2)
                .allSatisfy(each -> assertThat(each.path("cancelled").asBoolean())
                        .isEqualTo(each.path("id").asString().equals(wrong)));
        assertThat(changes.path("expenseCategories").path("categories").toString()).contains("ضيافة");
        assertThat(changes.path("clinicLists").path("lists").path("MEDICINE").path("items").get(0).asString())
                .isEqualTo("دواء تجريبي");
        assertThat(changes.path("clinicLists").path("lists").path("PROCEDURE").path("hidden").get(0).asString())
                .isEqualTo("تنظيف");
        assertThat(changes.path("priceList").path("items").get(0).path("price").asString()).isEqualTo("150000.00");
        assertThat(changes.path("letterhead").path("doctorName").asString()).isEqualTo("طبيبة تجريبية");

        // The first copy is the same data: expenses in pages, the others as a page of one.
        JsonNode first = snapshot(clinic.doctor, "EXPENSE", "&limit=1", 200);
        assertThat(first.path("items")).hasSize(1);
        JsonNode second = snapshot(clinic.doctor, "EXPENSE", "&limit=1&after=" + first.path("next").asString(), 200);
        assertThat(List.of(first.path("items").get(0).path("id").asString(), second.path("items").get(0).path("id").asString()))
                .containsExactlyInAnyOrder(wrong, right);
        assertThat(second.has("next")).isFalse();
        for (var kind : Map.of("EXPENSE_CATEGORY", "expenseCategories", "CLINIC_LIST", "clinicLists", "PRICE_LIST",
                "priceList", "LETTERHEAD", "letterhead").entrySet()) {
            JsonNode page = snapshot(clinic.doctor, kind.getKey(), "&limit=1", 200);
            assertThat(page.path("items")).as(kind.getKey()).hasSize(1);
            assertThat(page.path("items").get(0)).as(kind.getKey()).isEqualTo(changes.path(kind.getValue()));
            assertThat(page.has("next")).isFalse();
        }

        // Removing the logo is a change too; what changed nothing is not.
        long rows = count("sync_log");
        read(delete("/api/letterhead/logo").session(clinic.doctor).with(csrf()), 204);
        read(write(post("/api/clinic-lists/medicines"), clinic.doctor, Map.of("name", "دواء تجريبي")), 200);
        read(keyed(post("/api/expenses/" + wrong + "/cancel"), clinic.doctor, null, Map.of()), 200);
        assertThat(count("sync_log")).isEqualTo(rows);

        assertThat(changes(clinic().doctor).toString()).as("another clinic hears nothing of it")
                .doesNotContain("150000", "65000", "ضيافة", "دواء تجريبي", "طبيبة تجريبية");
    }

    @Test
    void aMemberIsSentOnlyTheMoneyAndTheListsTheirKeysOpen() throws Exception {
        Clinic clinic = clinic();
        read(keyed(post("/api/expenses"), clinic.doctor, UUID.randomUUID().toString(), expense("739418")), 201);
        read(write(put("/api/price-list"), clinic.doctor, Map.of("currency", "SYP", "version", 0,
                "items", List.of(Map.of("name", "حشوة", "price", "739418")))), 200);
        read(write(post("/api/clinic-lists/areas"), clinic.doctor, Map.of("name", "حي تجريبي")), 200);
        read(write(post("/api/clinic-lists/medicines"), clinic.doctor, Map.of("name", "دواء تجريبي")), 200);
        read(write(put("/api/letterhead"), clinic.doctor, Map.of("phone", "0933000111", "version", 0)), 200);

        // The secretary (D33): the lists of the forms they fill, the letterhead, and no money at all.
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY, null);
        JsonNode theirs = changes(secretary);
        assertThat(theirs.toString()).doesNotContain("739418");
        assertThat(theirs.path("clinicLists").path("lists").propertyNames())
                .containsExactlyInAnyOrder("AREA", "OCCUPATION", "VISIT_REASON");
        assertThat(theirs.path("letterhead").path("phone").asString()).isEqualTo("0933000111");
        assertThat(theirs.path("kinds").toString()).doesNotContain("EXPENSE", "PRICE_LIST").contains("CLINIC_LIST", "LETTERHEAD");
        for (String kind : List.of("EXPENSE", "EXPENSE_CATEGORY", "PRICE_LIST")) snapshot(secretary, kind, "", 403);
        assertThat(snapshot(secretary, "CLINIC_LIST", "", 200).toString()).doesNotContain("دواء تجريبي");

        // Whoever records expenses is sent the categories to choose from, and none of the amounts.
        MockHttpSession writer = member(clinic, PermissionTemplate.SECRETARY, Set.of(Permission.EXPENSES_WRITE));
        assertThat(snapshot(writer, "EXPENSE_CATEGORY", "", 200).path("items")).hasSize(1);
        snapshot(writer, "EXPENSE", "", 403);
        assertThat(changes(writer).toString()).doesNotContain("739418");
        // A member with none of the lists' keys is not told of them.
        assertThat(changes(writer).path("kinds").toString()).doesNotContain("CLINIC_LIST");
        snapshot(writer, "CLINIC_LIST", "", 403);
    }

    @Test
    void aChangeSentAgainAfterItsAnswerWasLostIsDoneOnceAndADifferentOneIsStillRefused() throws Exception {
        Clinic clinic = clinic();
        String patient = read(write(post("/api/patients"), clinic.doctor, Map.of("name", "مريضة تجريبية", "phone", "000",
                "sex", "FEMALE", "birthDate", "1990-01-15")), 201).path("id").asString();
        String record = "/api/patients/" + patient;
        Map<String, Object> edit = Map.of("name", " اسم جديد ", "phone", "0944000321", "sex", "FEMALE", "birthDate",
                "1991-02-03", "address", "دمشق", "version", 0);
        twice(clinic, record, edit, "PATIENT_UPDATED");
        stale(clinic, record, Map.of("name", "اسم آخر", "phone", "0944000321", "sex", "FEMALE", "birthDate", "1991-02-03",
                "address", "دمشق", "version", 0));

        String history = record + "/medical-history";
        Map<String, Object> first = Map.of("conditions", List.of("SMOKING", "DIABETES"), "medications", " وارفارين ",
                "answers", Map.of(), "otherConditions", List.of("ربو تجريبي"), "version", 0);
        twice(clinic, history, first, "MEDICAL_HISTORY_SAVED");
        stale(clinic, history, Map.of("conditions", List.of("SMOKING"), "version", 0));
        // The unchanged save of a later visit is a review of its own, not a repeat.
        var reviewed = new HashMap<String, Object>(first);
        reviewed.put("version", 1);
        assertThat(read(write(put(history), clinic.doctor, reviewed), 200).path("version").asLong()).isEqualTo(2);
        // The first one arrives once more, after a newer save: it no longer describes what is stored.
        stale(clinic, history, first);

        String booking = UUID.randomUUID().toString();
        read(keyed(post("/api/appointments"), clinic.doctor, booking, Map.of("patientId", patient,
                "arrivalAt", TODAY.plusDays(2) + "T10:00:00+03:00")), 201);
        String schedule = "/api/appointments/" + booking + "/schedule";
        twice(clinic, schedule, Map.of("arrivalAt", TODAY.plusDays(3) + "T11:00:00+03:00", "version", 0),
                "APPOINTMENT_RESCHEDULED");
        stale(clinic, schedule, Map.of("arrivalAt", TODAY.plusDays(4) + "T11:00:00+03:00", "version", 0));

        String status = "/api/appointments/" + booking + "/status";
        Map<String, Object> cancelled = Map.of("status", "CANCELLED", "statusNote", "سافرت", "version", 1);
        for (int attempt = 0; attempt < 2; attempt++) {
            JsonNode answer = read(write(patch(status), clinic.doctor, cancelled), 200);
            assertThat(answer.path("version").asLong()).isEqualTo(2);
            assertThat(answer.path("statusNote").asString()).isEqualTo("سافرت");
        }
        assertThat(count("audit_events WHERE action = 'APPOINTMENT_STATUS_CHANGED'")).isEqualTo(1);
        assertThat(read(write(patch(status), clinic.doctor, Map.of("status", "CANCELLED", "statusNote", "سبب آخر",
                "version", 1)), 409).path("code").asString()).isEqualTo("STALE_VERSION");
    }

    // ---- Helpers ----

    /** The same change twice: the same answer, one audit event, and one row for the other phones. */
    private void twice(Clinic clinic, String url, Map<String, Object> change, String action) throws Exception {
        JsonNode done = read(write(put(url), clinic.doctor, change), 200);
        long rows = count("sync_log");
        assertThat(read(write(put(url), clinic.doctor, change), 200)).as(url).isEqualTo(done);
        assertThat(done.path("version").asLong()).isEqualTo(1);
        assertThat(count("sync_log")).isEqualTo(rows);
        assertThat(count("audit_events WHERE action = '" + action + "'")).isEqualTo(1);
    }

    private void stale(Clinic clinic, String url, Map<String, Object> change) throws Exception {
        assertThat(read(write(put(url), clinic.doctor, change), 409).path("code").asString()).isEqualTo("STALE_VERSION");
    }

    private static Map<String, Object> expense(String amount) {
        return Map.of("amount", amount, "currency", "SYP", "category", "إيجار", "date", TODAY.toString());
    }

    private JsonNode changes(MockHttpSession who) throws Exception {
        return read(get("/api/sync/changes").session(who), 200);
    }

    private JsonNode snapshot(MockHttpSession who, String kind, String more, int expected) throws Exception {
        return read(get("/api/sync/snapshot?kind=" + kind + more).session(who), expected);
    }

    private long count(String from) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + from, Long.class);
    }

    private RequestBuilder write(MockHttpServletRequestBuilder request, MockHttpSession who, Object body) {
        return keyed(request, who, null, body);
    }

    private RequestBuilder keyed(MockHttpServletRequestBuilder request, MockHttpSession who, String key, Object body) {
        request.session(who).with(csrf()).contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(body));
        if (key != null) request.header("Idempotency-Key", key);
        return request;
    }

    private JsonNode read(RequestBuilder request, int expected) throws Exception {
        MvcResult result = mvc.perform(request).andReturn();
        String body = result.getResponse().getContentAsString(StandardCharsets.UTF_8);
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(expected);
        return json.readTree(body.isBlank() ? "{}" : body);
    }

    private Clinic clinic() throws Exception {
        String email = "offline" + (seed++) + "@example.test";
        registrations.register(new RegistrationService.Registration(email, TestAccounts.DOCTOR_PIN, "عيادة تجريبية",
                "Asia/Damascus", "طبيب تجريبي"));
        return new Clinic(email, login(email, TestAccounts.DOCTOR_PIN));
    }

    /** A member of a template, or with exactly these keys. */
    private MockHttpSession member(Clinic clinic, PermissionTemplate template, Set<Permission> keys) throws Exception {
        String phone = TestAccounts.phone("offline-member" + (seed++));
        var doctor = TestAccounts.find(clinics, jdbc, clinic.email()).orElseThrow();
        var added = staff.addMember(doctor, new StaffService.NewMember("موظف تجريبي", phone, TestAccounts.PIN,
                Role.SECRETARY, null, false, null, template));
        if (keys != null) staff.setPermissions(doctor, added.id(), keys);
        return login(phone, TestAccounts.PIN);
    }

    private MockHttpSession login(String identifier, String pin) throws Exception {
        MvcResult result = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", identifier)
                .param("password", pin)).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(204);
        return (MockHttpSession) result.getRequest().getSession(false);
    }
}
