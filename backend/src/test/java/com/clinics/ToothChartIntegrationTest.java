package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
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
import com.clinics.identity.PermissionTemplate;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * The tooth chart on real MySQL (D83, C1): a tooth never examined is not a sound tooth, versions and replays, the
 * validation of codes and surfaces, who may read and who may change it, clinic isolation, the history, and the sync feed.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class ToothChartIntegrationTest {
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired StaffService staff;
    @Autowired ClinicContext clinics;

    private record Clinic(String id, String email, MockHttpSession doctor) {}

    private int seed;

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("sync_log", "login_throttle", "tooth_state_history", "tooth_states", "ledger_entries",
                "appointments", "audit_events", "patient_attachments", "dental_visit_procedures", "dental_visits",
                "patient_medical_history_revisions", "patient_medical_histories", "patients", "membership_permissions",
                "clinic_memberships", "clinics", "accounts")) {
            jdbc.update("DELETE FROM " + table);
        }
    }

    @Test
    void aToothNeverExaminedIsAbsentAndIsNeverMadeSound() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        assertThat(read(get(chart(patient)).session(clinic.doctor), 200).path("teeth")).isEmpty();

        JsonNode saved = save(clinic.doctor, patient, "36", tooth("CARIES", List.of("OCCLUSAL", "DISTAL"), "عميق", 0), 200);
        assertThat(saved.path("state").asString()).isEqualTo("CARIES");
        assertThat(saved.path("version").asLong()).isEqualTo(1);
        assertThat(saved.path("needsTreatment").asBoolean()).isTrue();
        assertThat(texts(saved.path("surfaces"))).containsExactly("DISTAL", "OCCLUSAL");
        save(clinic.doctor, patient, "16", tooth("FILLED", List.of(), null, 0), 200);
        save(clinic.doctor, patient, "46", tooth("SOUND", List.of(), null, 0), 200);

        JsonNode teeth = read(get(chart(patient)).session(clinic.doctor), 200).path("teeth");
        assertThat(teeth).as("only the examined teeth, in tooth order").hasSize(3);
        var codes = new ArrayList<String>();
        for (JsonNode tooth : teeth) codes.add(tooth.path("tooth").asString());
        assertThat(codes).containsExactly("16", "36", "46");
        assertThat(teeth.get(0).path("needsTreatment").asBoolean()).isFalse();
        assertThat(teeth.get(2).path("state").asString()).isEqualTo("SOUND");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM tooth_states WHERE patient_id = ?", Integer.class, patient))
                .as("the other 29 teeth have no row").isEqualTo(3);
    }

    @Test
    void aStaleVersionIsRefusedAndTheSameRequestSentAgainIsAnsweredWithWhatIsStored() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        save(clinic.doctor, patient, "36", tooth("CARIES", List.of("OCCLUSAL"), null, 0), 200);

        // The device lost the answer and sends the first request again: the stored tooth comes back, no second row.
        JsonNode replay = save(clinic.doctor, patient, "36", tooth("CARIES", List.of("OCCLUSAL"), null, 0), 200);
        assertThat(replay.path("version").asLong()).isEqualTo(1);
        // Another request that carries the old version is a conflict, and nothing changes.
        save(clinic.doctor, patient, "36", tooth("FILLED", List.of("OCCLUSAL"), null, 0), 409);
        // A tooth with no entry cannot be saved with a version above zero.
        save(clinic.doctor, patient, "37", tooth("CARIES", List.of(), null, 3), 409);

        JsonNode next = save(clinic.doctor, patient, "36", tooth("FILLED", List.of("OCCLUSAL"), "حشوة ضوئية", 1), 200);
        assertThat(next.path("version").asLong()).isEqualTo(2);
        assertThat(next.path("needsTreatment").asBoolean()).isFalse();

        JsonNode history = read(get(chart(patient) + "/36/history").session(clinic.doctor), 200);
        assertThat(history).hasSize(2);
        assertThat(history.get(0).path("state").asString()).as("newest first").isEqualTo("FILLED");
        assertThat(history.get(1).path("state").asString()).isEqualTo("CARIES");
        assertThat(history.get(0).path("savedBy").asString()).isNotBlank();
        assertThat(read(get(chart(patient) + "/11/history").session(clinic.doctor), 200)).isEmpty();
        // The audit event holds the patient and the version, never the finding.
        List<Map<String, Object>> events = jdbc.queryForList(
                "SELECT target_id FROM audit_events WHERE action = 'TOOTH_CHART_SAVED'");
        assertThat(events).hasSize(2);
        assertThat(events.get(0).get("target_id")).isEqualTo(patient);
    }

    @Test
    void aCodeThatIsNotAToothAndSurfacesOnAToothThatIsGoneAreRefused() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        for (String bad : List.of("19", "49", "56", "86", "3", "360", "ab")) {
            assertThat(putStatus(clinic.doctor, patient, bad, tooth("CARIES", List.of(), null, 0)))
                    .as("tooth " + bad).isEqualTo(400);
        }
        save(clinic.doctor, patient, "55", tooth("CARIES", List.of(), null, 0), 200);
        save(clinic.doctor, patient, "85", tooth("FILLED", List.of(), null, 0), 200);
        save(clinic.doctor, patient, "36", tooth("MISSING", List.of("OCCLUSAL"), null, 0), 400);
        save(clinic.doctor, patient, "36", tooth("IMPLANT", List.of("MESIAL"), null, 0), 400);
        save(clinic.doctor, patient, "36", tooth("NOT_A_STATE", List.of(), null, 0), 400);
        save(clinic.doctor, patient, "36", tooth("CARIES", List.of("TOP"), null, 0), 400);
        save(clinic.doctor, patient, "36", tooth("CARIES", List.of(), "x".repeat(301), 0), 400);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM tooth_states WHERE patient_id = ?", Integer.class, patient))
                .as("only the two valid saves were stored").isEqualTo(2);
    }

    @Test
    void aSecretaryReadsTheChartAndCannotChangeItAndAnAccountantCannotSeeIt() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        save(clinic.doctor, patient, "36", tooth("CARIES", List.of("OCCLUSAL"), null, 0), 200);
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY);
        MockHttpSession nurse = member(clinic, PermissionTemplate.NURSE);
        MockHttpSession accountant = member(clinic, PermissionTemplate.ACCOUNTANT);

        assertThat(read(get(chart(patient)).session(secretary), 200).path("teeth")).hasSize(1);
        assertThat(read(get(chart(patient) + "/36/history").session(secretary), 200)).hasSize(1);
        save(secretary, patient, "36", tooth("FILLED", List.of(), null, 1), 403);
        save(nurse, patient, "37", tooth("CARIES", List.of(), null, 0), 200);
        assertThat(mvc.perform(get(chart(patient)).session(accountant)).andReturn().getResponse().getStatus()).isEqualTo(403);
        save(accountant, patient, "38", tooth("CARIES", List.of(), null, 0), 403);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM tooth_states WHERE patient_id = ?", Integer.class, patient))
                .isEqualTo(2);
    }

    @Test
    void oneClinicNeverReadsOrChangesAnotherClinicsChart() throws Exception {
        Clinic first = clinic();
        Clinic second = clinic();
        String patient = patient(first);
        save(first.doctor, patient, "36", tooth("CARIES", List.of(), null, 0), 200);

        assertThat(mvc.perform(get(chart(patient)).session(second.doctor)).andReturn().getResponse().getStatus()).isEqualTo(404);
        assertThat(mvc.perform(get(chart(patient) + "/36/history").session(second.doctor)).andReturn().getResponse()
                .getStatus()).isEqualTo(404);
        save(second.doctor, patient, "36", tooth("FILLED", List.of(), null, 1), 404);
        assertThat(read(get("/api/sync/changes").session(second.doctor), 200).path("toothCharts")).isEmpty();
        assertThat(read(get("/api/sync/snapshot").param("kind", "TOOTH_CHART").session(second.doctor), 200).path("items"))
                .isEmpty();
        assertThat(read(get(chart(patient)).session(first.doctor), 200).path("teeth").get(0).path("state").asString())
                .isEqualTo("CARIES");
    }

    @Test
    void theSyncFeedCarriesTheWholeChartAndOnlyToThoseWhoMayReadIt() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        save(clinic.doctor, patient, "36", tooth("CARIES", List.of("OCCLUSAL"), "عميق", 0), 200);
        save(clinic.doctor, patient, "16", tooth("FILLED", List.of("MESIAL", "OCCLUSAL"), null, 0), 200);
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY);
        MockHttpSession accountant = member(clinic, PermissionTemplate.ACCOUNTANT);

        JsonNode changes = read(get("/api/sync/changes").param("after", "0").session(clinic.doctor), 200);
        assertThat(texts(changes.path("kinds"))).contains("TOOTH_CHART");
        assertThat(changes.path("toothCharts")).as("one chart for the patient, not one per tooth").hasSize(1);
        JsonNode chart = changes.path("toothCharts").get(0);
        assertThat(chart.path("patientId").asString()).isEqualTo(patient);
        assertThat(chart.path("teeth")).hasSize(2);
        assertThat(chart.path("teeth").get(1).path("note").asString()).isEqualTo("عميق");

        JsonNode page = read(get("/api/sync/snapshot").param("kind", "TOOTH_CHART").session(secretary), 200);
        assertThat(page.path("items")).hasSize(1);
        assertThat(page.path("items").get(0).path("teeth")).hasSize(2);

        JsonNode theirs = read(get("/api/sync/changes").param("after", "0").session(accountant), 200);
        assertThat(texts(theirs.path("kinds"))).doesNotContain("TOOTH_CHART");
        assertThat(theirs.has("toothCharts")).as("a kind the caller may not read is left out").isFalse();
        assertThat(mvc.perform(get("/api/sync/snapshot").param("kind", "TOOTH_CHART").session(accountant)).andReturn()
                .getResponse().getStatus()).isEqualTo(403);
    }

    @Test
    void aVisitMarksTheTeethItsProceduresNameAndAnOlderVisitChangesNothing() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        save(clinic.doctor, patient, "16", tooth("CARIES", List.of("OCCLUSAL"), "عميق", 0), 200);

        visit(clinic, patient, null, List.of(Map.of("description", "حشوة", "toothCode", "16"),
                Map.of("description", "خلع", "toothCode", "46"), Map.of("description", "فحص", "toothCode", "11")));

        JsonNode teeth = read(get(chart(patient)).session(clinic.doctor), 200).path("teeth");
        assertThat(teeth).as("an examination says nothing about the tooth").hasSize(2);
        assertThat(teeth.get(0).path("state").asString()).isEqualTo("FILLED");
        assertThat(texts(teeth.get(0).path("surfaces"))).containsExactly("OCCLUSAL");
        assertThat(teeth.get(0).path("note").asString()).isEqualTo("عميق");
        assertThat(teeth.get(1).path("state").asString()).isEqualTo("MISSING");

        visit(clinic, patient, "2020-01-01T09:00:00+03:00", List.of(Map.of("description", "تاج", "toothCode", "46")));
        assertThat(read(get(chart(patient)).session(clinic.doctor), 200).path("teeth").get(1).path("state").asString())
                .as("a visit entered late never overrides a newer finding").isEqualTo("MISSING");
    }

    private void visit(Clinic clinic, String patient, String occurredAt, List<Map<String, String>> procedures)
            throws Exception {
        var request = new LinkedHashMap<String, Object>();
        request.put("occurredAt", occurredAt != null ? occurredAt : java.time.Instant.now().minusSeconds(120).toString());
        request.put("procedures", procedures);
        read(post("/api/patients/" + patient + "/visits").session(clinic.doctor).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(request)), 201);
    }

    // ---- helpers ----

    private static String chart(String patient) {
        return "/api/patients/" + patient + "/tooth-chart";
    }

    private static Map<String, Object> tooth(String state, List<String> surfaces, String note, long version) {
        var request = new LinkedHashMap<String, Object>();
        request.put("state", state);
        request.put("surfaces", surfaces);
        if (note != null) request.put("note", note);
        request.put("version", version);
        return request;
    }

    private List<String> texts(JsonNode array) {
        var found = new ArrayList<String>();
        for (JsonNode item : array) found.add(item.asString());
        return found;
    }

    private JsonNode read(RequestBuilder request, int expected) throws Exception {
        MvcResult result = mvc.perform(request).andReturn();
        String body = result.getResponse().getContentAsString(StandardCharsets.UTF_8);
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(expected);
        return body.isBlank() ? json.createObjectNode() : json.readTree(body);
    }

    private RequestBuilder saveRequest(MockHttpSession session, String patient, String tooth, Map<String, Object> request) {
        return put(chart(patient) + "/" + tooth).session(session).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(request));
    }

    private JsonNode save(MockHttpSession session, String patient, String tooth, Map<String, Object> request, int expected)
            throws Exception {
        return read(saveRequest(session, patient, tooth, request), expected);
    }

    private int putStatus(MockHttpSession session, String patient, String tooth, Map<String, Object> request)
            throws Exception {
        return mvc.perform(saveRequest(session, patient, tooth, request)).andReturn().getResponse().getStatus();
    }

    private Clinic clinic() throws Exception {
        String email = "teeth" + (seed++) + "@example.test";
        var registered = registrations.register(new RegistrationService.Registration(email, TestAccounts.DOCTOR_PIN,
                "عيادة تجريبية", "Asia/Baghdad", "الدكتورة تجريبية"));
        MvcResult login = mvc.perform(post("/api/auth/login").with(csrf()).param("email", email)
                .param("password", TestAccounts.DOCTOR_PIN)).andReturn();
        assertThat(login.getResponse().getStatus()).isEqualTo(204);
        return new Clinic(registered.clinic().id(), email, (MockHttpSession) login.getRequest().getSession(false));
    }

    private MockHttpSession member(Clinic clinic, PermissionTemplate template) throws Exception {
        String phone = TestAccounts.phone("member" + (seed++));
        staff.addMember(TestAccounts.find(clinics, jdbc, clinic.email()).orElseThrow(), new StaffService.NewMember(
                "موظف تجريبي", phone, TestAccounts.PIN, Role.SECRETARY, null, true, null, template));
        MvcResult login = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", phone)
                .param("password", TestAccounts.PIN)).andReturn();
        assertThat(login.getResponse().getStatus()).isEqualTo(204);
        return (MockHttpSession) login.getRequest().getSession(false);
    }

    private String patient(Clinic clinic) throws Exception {
        return read(post("/api/patients").session(clinic.doctor).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("name", "مريضة تجريبية", "phone", "0944000321", "sex", "FEMALE",
                        "birthDate", "1990-01-15"))), 201).path("id").asString();
    }
}
