package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;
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
import com.clinics.identity.ClinicContext;
import com.clinics.identity.Permission;
import com.clinics.identity.PermissionTemplate;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * Expenses on real MySQL (D107): exact totals per currency beside the income the ledger already has, corrections that
 * leave the wrong entry in sight and out of the sums, retries that never count twice, the clinic's own categories, and
 * who may see what.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class ExpenseIntegrationTest {
    private static final LocalDate TODAY = LocalDate.now(ZoneId.of("Asia/Damascus"));
    private static final String RANGE = "?from=" + TODAY.minusDays(40) + "&to=" + TODAY;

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
    void theSummaryPutsExpensesBesideWhatThePatientsPaidPerCurrency() throws Exception {
        Clinic clinic = clinic();
        String patient = read(send(clinic.doctor, "/api/patients", null, Map.of("name", "مريضة تجريبية",
                "phone", "0944000321", "sex", "FEMALE", "birthDate", "1990-01-15")), 201).path("id").asString();
        pay(clinic, patient, "payments", Map.of("amount", "500000", "currency", "SYP"));
        pay(clinic, patient, "payments", Map.of("amount", "20.50", "currency", "USD"));
        pay(clinic, patient, "refunds", Map.of("amount", "100000", "currency", "SYP", "reason", "زيادة"));
        // Owed is not income.
        pay(clinic, patient, "charges", Map.of("amount", "900000", "currency", "SYP"));

        spend(clinic.doctor, input("150000", "SYP", "إيجار"));
        spend(clinic.doctor, input("50000.25", "SYP", "مواد طبية"));
        spend(clinic.doctor, input("30", "USD", "مواد طبية"));

        JsonNode summary = read(get("/api/expenses/summary" + RANGE).session(clinic.doctor), 200);
        assertThat(totals(summary.path("expenses"))).isEqualTo(Map.of("SYP", "200000.25", "USD", "30.00"));
        assertThat(totals(summary.path("income"))).isEqualTo(Map.of("SYP", "400000.00", "USD", "20.50"));
        assertThat(totals(summary.path("net"))).as("a loss is shown as one").isEqualTo(Map.of("SYP", "199999.75", "USD", "-9.50"));
        var byCategory = new HashMap<String, Map<String, String>>();
        for (JsonNode row : summary.path("categories")) byCategory.put(row.path("category").asString(), totals(row.path("totals")));
        assertThat(byCategory).isEqualTo(Map.of("إيجار", Map.of("SYP", "150000.00", "USD", "0.00"),
                "مواد طبية", Map.of("SYP", "50000.25", "USD", "30.00")));

        // The income list names the patient and holds what makes up that income, not what is owed.
        JsonNode payments = read(get("/api/finance/payments" + RANGE).session(clinic.doctor), 200);
        assertThat(payments).hasSize(3).allSatisfy(row -> {
            assertThat(row.path("patientId").asString()).isEqualTo(patient);
            assertThat(row.path("patientName").asString()).isEqualTo("مريضة تجريبية");
            assertThat(row.path("kind").asString()).isIn("PAYMENT", "REFUND");
        });
    }

    @Test
    void aMistakeIsCorrectedOrCancelledOnItsOwnDayAndARetryNeverCountsTwice() throws Exception {
        Clinic clinic = clinic();
        String key = UUID.randomUUID().toString();
        LocalDate lastMonth = TODAY.minusDays(35);
        Map<String, Object> wrong = input("650000", "SYP", "مواد طبية", lastMonth, "  حشوات ");
        JsonNode saved = read(send(clinic.doctor, "/api/expenses", key, wrong), 201);
        assertThat(saved.path("id").asString()).isEqualTo(key);
        assertThat(saved.path("note").asString()).isEqualTo("حشوات");
        assertThat(saved.path("cancelled").asBoolean()).isFalse();
        assertThat(read(send(clinic.doctor, "/api/expenses", key, wrong), 201).path("id").asString()).isEqualTo(key);
        assertThat(read(send(clinic.doctor, "/api/expenses", key, input("1", "SYP", "إيجار")), 409).path("code").asString())
                .isEqualTo("IDEMPOTENCY_CONFLICT");
        assertThat(count("expenses")).isEqualTo(1);

        String fixKey = UUID.randomUUID().toString();
        String correction = "/api/expenses/" + key + "/correction";
        Map<String, Object> right = input("65000", "SYP", "مواد طبية", lastMonth, "حشوات");
        // A correction that is refused cancels nothing.
        read(send(clinic.doctor, correction, UUID.randomUUID().toString(), input("5", "SYP", "لا وجود له")), 400);
        assertThat(count("expenses WHERE cancelled_at IS NOT NULL")).isZero();
        JsonNode fixed = read(send(clinic.doctor, correction, fixKey, right), 201);
        assertThat(fixed.path("correctsId").asString()).isEqualTo(key);
        assertThat(read(send(clinic.doctor, correction, fixKey, right), 201).path("id").asString()).isEqualTo(fixKey);
        assertThat(read(send(clinic.doctor, correction, UUID.randomUUID().toString(), right), 409).path("code").asString())
                .isEqualTo("ALREADY_CANCELLED");

        JsonNode list = read(get("/api/expenses" + RANGE).session(clinic.doctor), 200);
        assertThat(list).as("the wrong one stays in sight").hasSize(2);
        String thatDay = "?from=" + lastMonth + "&to=" + lastMonth;
        assertThat(totals(read(get("/api/expenses/summary" + thatDay).session(clinic.doctor), 200).path("expenses")))
                .as("the day of the mistake is right").containsEntry("SYP", "65000.00");
        assertThat(totals(read(get("/api/expenses/summary?from=" + TODAY + "&to=" + TODAY).session(clinic.doctor), 200)
                .path("expenses"))).as("and today is untouched").containsEntry("SYP", "0.00");

        for (int attempt = 0; attempt < 2; attempt++) {
            assertThat(read(send(clinic.doctor, "/api/expenses/" + fixKey + "/cancel", null, Map.of()), 200)
                    .path("cancelled").asBoolean()).isTrue();
        }
        assertThat(totals(read(get("/api/expenses/summary" + RANGE).session(clinic.doctor), 200).path("expenses")))
                .containsEntry("SYP", "0.00");
        assertThat(count("audit_events WHERE action = 'EXPENSE_RECORDED'")).isEqualTo(2);
        assertThat(count("audit_events WHERE action = 'EXPENSE_CANCELLED'")).isEqualTo(2);
    }

    @Test
    void anExpenseNeedsARealAmountDayAndCategory() throws Exception {
        Clinic clinic = clinic();
        for (Map<String, Object> bad : List.of(input("0", "SYP", "إيجار"), input("-5", "SYP", "إيجار"),
                input("1.234", "SYP", "إيجار"), input("5", "EUR", "إيجار"), input("5", "SYP", "  "),
                input("5", "SYP", "تصنيف مجهول"), input("5", "SYP", "إيجار", TODAY.plusDays(1), null),
                input("5", "SYP", "إيجار", TODAY, "x".repeat(201)))) {
            read(send(clinic.doctor, "/api/expenses", UUID.randomUUID().toString(), bad), 400);
        }
        read(send(clinic.doctor, "/api/expenses", null, input("5", "SYP", "إيجار")), 400);
        read(get("/api/expenses?from=" + TODAY + "&to=" + TODAY.minusDays(1)).session(clinic.doctor), 400);
        read(get("/api/expenses/summary?from=" + TODAY.minusDays(366) + "&to=" + TODAY).session(clinic.doctor), 400);
        assertThat(count("expenses")).isZero();
    }

    @Test
    void theDoctorAddsAndRemovesCategoriesAndPastExpensesKeepTheirs() throws Exception {
        Clinic clinic = clinic();
        assertThat(names(categories(clinic.doctor))).containsExactly("إيجار", "رواتب", "مواد طبية", "مخبر الأسنان",
                "كهرباء وماء وإنترنت", "صيانة وأجهزة", "أخرى");

        assertThat(names(add(clinic.doctor, "  ضيافة ", 200))).containsSequence("ضيافة", "أخرى");
        assertThat(names(add(clinic.doctor, "ضيافه", 200))).as("the same word").hasSize(8);
        spend(clinic.doctor, input("7000", "SYP", "ضيافة"));
        spend(clinic.doctor, input("9000", "SYP", "إيجار"));

        // A built-in one and the clinic's own are removed alike; a repeat changes nothing.
        for (String name : List.of("ضيافة", "إيجار", "إيجار")) remove(clinic.doctor, name, 200);
        assertThat(names(categories(clinic.doctor))).doesNotContain("ضيافة", "إيجار").hasSize(6);
        JsonNode summary = read(get("/api/expenses/summary" + RANGE).session(clinic.doctor), 200);
        assertThat(summary.path("categories")).as("what was spent still counts under its name").hasSize(2);
        assertThat(totals(summary.path("expenses"))).containsEntry("SYP", "16000.00");
        // A form that was open when the category went does not lose its expense.
        spend(clinic.doctor, input("1000", "SYP", "ضيافة"));

        assertThat(names(add(clinic.doctor, "ايجار", 200))).as("back, as it was spelled").startsWith("إيجار");
        remove(clinic.doctor, "أخرى", 400);
        assertThat(names(categories(clinic.doctor))).endsWith("أخرى");
        assertThat(names(categories(clinic().doctor))).as("another clinic's list is its own").hasSize(7);
    }

    @Test
    void onlyWhoTheDoctorGrantsSeesExpensesAndIncomeNeedsTheMoneyKeyToo() throws Exception {
        Clinic clinic = clinic();
        String spent = spend(clinic.doctor, input("5000", "SYP", "إيجار"));
        for (PermissionTemplate template : PermissionTemplate.values()) {
            read(get("/api/expenses" + RANGE).session(member(clinic, template, null)), 403);
        }

        MockHttpSession reader = member(clinic, PermissionTemplate.SECRETARY, Set.of(Permission.EXPENSES_READ));
        JsonNode summary = read(get("/api/expenses/summary" + RANGE).session(reader), 200);
        assertThat(totals(summary.path("expenses"))).containsEntry("SYP", "5000.00");
        assertThat(summary.has("income") || summary.has("net")).as("absent, not zero").isFalse();
        read(get("/api/finance/payments" + RANGE).session(reader), 403);
        read(send(reader, "/api/expenses", UUID.randomUUID().toString(), input("5", "SYP", "إيجار")), 403);
        add(reader, "ضيافة", 403);

        // Recording alone shows no stored amount: neither the list, nor by cancelling or correcting.
        MockHttpSession writer = member(clinic, PermissionTemplate.SECRETARY, Set.of(Permission.EXPENSES_WRITE));
        spend(writer, input("5", "SYP", "إيجار"));
        categories(writer);
        read(get("/api/expenses" + RANGE).session(writer), 403);
        read(get("/api/expenses/summary" + RANGE).session(writer), 403);
        read(send(writer, "/api/expenses/" + spent + "/cancel", null, Map.of()), 403);
        read(send(writer, "/api/expenses/" + spent + "/correction", UUID.randomUUID().toString(),
                input("5", "SYP", "إيجار")), 403);

        // Another clinic's doctor finds nothing there, and its key is not usable either.
        Clinic other = clinic();
        read(send(other.doctor, "/api/expenses/" + spent + "/cancel", null, Map.of()), 404);
        read(send(other.doctor, "/api/expenses/" + spent + "/correction", UUID.randomUUID().toString(),
                input("5", "SYP", "إيجار")), 404);
        read(send(other.doctor, "/api/expenses", spent, input("5000", "SYP", "إيجار")), 409);
        assertThat(read(get("/api/expenses" + RANGE).session(other.doctor), 200)).isEmpty();
    }

    // ---- Helpers ----

    private static Map<String, Object> input(String amount, String currency, String category) {
        return input(amount, currency, category, TODAY, null);
    }

    private static Map<String, Object> input(String amount, String currency, String category, LocalDate date, String note) {
        var body = new HashMap<String, Object>(Map.of("amount", amount, "currency", currency, "category", category,
                "date", date.toString()));
        if (note != null) body.put("note", note);
        return body;
    }

    private String spend(MockHttpSession who, Map<String, Object> input) throws Exception {
        return read(send(who, "/api/expenses", UUID.randomUUID().toString(), input), 201).path("id").asString();
    }

    private void pay(Clinic clinic, String patient, String kind, Map<String, Object> body) throws Exception {
        read(send(clinic.doctor, "/api/patients/" + patient + "/" + kind, UUID.randomUUID().toString(), body), 201);
    }

    private JsonNode categories(MockHttpSession who) throws Exception {
        return read(get("/api/expenses/categories").session(who), 200);
    }

    private JsonNode add(MockHttpSession who, String name, int expected) throws Exception {
        return read(send(who, "/api/expenses/categories", null, Map.of("name", name)), expected);
    }

    private void remove(MockHttpSession who, String name, int expected) throws Exception {
        read(delete("/api/expenses/categories").param("name", name).session(who).with(csrf()), expected);
    }

    private static List<String> names(JsonNode list) {
        var names = new ArrayList<String>();
        for (JsonNode each : list.path("categories")) names.add(each.path("name").asString());
        return names;
    }

    private static Map<String, String> totals(JsonNode balances) {
        var totals = new HashMap<String, String>();
        for (JsonNode each : balances) totals.put(each.path("currency").asString(), each.path("amount").asString());
        return totals;
    }

    private long count(String from) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + from, Long.class);
    }

    private RequestBuilder send(MockHttpSession who, String url, String key, Object body) {
        var request = post(url).session(who).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(body));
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
        String email = "expense" + (seed++) + "@example.test";
        registrations.register(new RegistrationService.Registration(email, TestAccounts.DOCTOR_PIN, "عيادة تجريبية",
                "Asia/Damascus", "طبيب تجريبي"));
        return new Clinic(email, login(email, TestAccounts.DOCTOR_PIN));
    }

    /** A member of a template, or with exactly these keys. */
    private MockHttpSession member(Clinic clinic, PermissionTemplate template, Set<Permission> keys) throws Exception {
        String phone = TestAccounts.phone("expense-member" + (seed++));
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
