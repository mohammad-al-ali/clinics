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
import com.clinics.dental.ToothState;
import com.clinics.diagnosis.DiagnosisFieldType;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.PermissionTemplate;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * Diagnosis forms on real MySQL (D87, C2): the built-in template, a draft and then the completed form with the
 * required-field rule, what the server refuses, versions and replays, who may read and who may write, clinic isolation,
 * a visit that is not the patient's, the history, the audit event, and the sync feed.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class DiagnosisFormIntegrationTest {
    /** The built-in dental set, version 1 (V28). */
    private static final String DENTAL = "8b0f6c3e-5a1d-4e7b-9c24-d1a9e0000001";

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
        for (String table : List.of("sync_log", "login_throttle", "diagnosis_form_history", "diagnosis_forms",
                "tooth_state_history", "tooth_states", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts")) {
            jdbc.update("DELETE FROM " + table);
        }
        // A clinic's own copies went with their clinics; the built-in set is the only template left.
        jdbc.update("DELETE FROM diagnosis_templates WHERE clinic_id IS NOT NULL");
    }

    @Test
    void theBuiltInTemplateIsReadByEveryClinicAndItsSuggestionsAreRealToothStates() throws Exception {
        Clinic clinic = clinic();
        JsonNode templates = read(get("/api/diagnosis/templates").session(clinic.doctor), 200);
        assertThat(templates).hasSize(1);
        JsonNode dental = templates.get(0);
        assertThat(dental.path("id").asString()).isEqualTo(DENTAL);
        assertThat(dental.path("code").asString()).isEqualTo("DENTAL");
        assertThat(dental.path("version").asInt()).isEqualTo(1);
        assertThat(dental.path("builtIn").asBoolean()).isTrue();
        assertThat(dental.path("latest").asBoolean()).isTrue();
        JsonNode definition = dental.path("definition");
        assertThat(definition.path("reviewed").isBoolean()).isTrue();
        assertThat(definition.path("reviewed").asBoolean()).as("the wording is an unreviewed draft").isFalse();
        assertThat(definition.path("sections")).hasSize(5);

        var types = new ArrayList<String>();
        for (DiagnosisFieldType type : DiagnosisFieldType.values()) types.add(type.code());
        boolean findings = false;
        for (JsonNode section : definition.path("sections")) {
            for (JsonNode field : section.path("fields")) {
                assertThat(types).as(field.path("id").asString()).contains(field.path("type").asString());
                if (field.path("type").asString().equals("tooth_findings")) findings = true;
                for (JsonNode option : field.path("options")) {
                    if (option.has("suggestsState")) {
                        assertThat(ToothState.valueOf(option.path("suggestsState").asString())).isNotNull();
                    }
                }
            }
        }
        assertThat(findings).as("the per-tooth diagnosis is a tooth_findings field").isTrue();
    }

    @Test
    void aDraftIsSavedWithAnythingLeftOutAndTheCompletedFormNeedsItsRequiredFieldsAndKeepsEveryVersion() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String form = UUID.randomUUID().toString();

        JsonNode draft = save(clinic.doctor, patient, form, body(Map.of("pain", "MODERATE", "painKind", List.of("ON_COLD"),
                "teethFindings", List.of(finding("36", "CARIES_DEEP", "قرب اللب"))), 0, false, null), 200);
        assertThat(draft.path("version").asLong()).isEqualTo(1);
        assertThat(draft.path("completedAt").isNull()).isTrue();
        assertThat(draft.path("templateCode").asString()).isEqualTo("DENTAL");
        assertThat(draft.path("templateVersion").asInt()).isEqualTo(1);
        assertThat(draft.path("templateId").asString()).isEqualTo(DENTAL);
        assertThat(draft.path("visitId").isNull()).isTrue();

        // The chief complaint is required, so the form cannot be completed without it, and nothing changes.
        save(clinic.doctor, patient, form, body(Map.of("pain", "MODERATE", "chiefComplaint", "   "), 1, true, null), 400);
        assertThat(read(get(forms(patient) + "/" + form).session(clinic.doctor), 200).path("version").asLong()).isEqualTo(1);

        JsonNode completed = save(clinic.doctor, patient, form, body(Map.of("chiefComplaint", "  ألم عند البارد  ",
                "pain", "MODERATE", "painKind", List.of("AT_NIGHT", "ON_COLD"),
                "teethFindings", List.of(finding("36", "CARIES_DEEP", "قرب اللب"), finding("46", "CARIES_MODERATE", null))),
                1, true, null), 200);
        assertThat(completed.path("version").asLong()).isEqualTo(2);
        assertThat(completed.path("completedAt").isNull()).isFalse();
        assertThat(completed.path("answers").path("chiefComplaint").asString()).as("stripped").isEqualTo("ألم عند البارد");
        assertThat(texts(completed.path("answers").path("painKind"))).as("in the order of the options")
                .containsExactly("ON_COLD", "AT_NIGHT");
        assertThat(completed.path("answers").path("teethFindings")).hasSize(2);
        assertThat(completed.path("answers").has("bite")).as("a field not answered is absent").isFalse();

        // A completed form does not go back to a draft: not with the current version, and not with an old one.
        JsonNode reopened = save(clinic.doctor, patient, form, body(Map.of("chiefComplaint", "x"), 2, false, null), 409);
        assertThat(reopened.path("code").asString()).isEqualTo("FORM_COMPLETED");
        JsonNode lateDraft = save(clinic.doctor, patient, form, body(Map.of("chiefComplaint", "x"), 1, false, null), 409);
        assertThat(lateDraft.path("code").asString()).isEqualTo("STALE_VERSION");
        // It may still be corrected, as a completed form.
        JsonNode corrected = save(clinic.doctor, patient, form, body(Map.of("chiefComplaint", "ألم عند الساخن"), 2, true, null), 200);
        assertThat(corrected.path("version").asLong()).isEqualTo(3);
        assertThat(corrected.path("completedAt").asString()).isEqualTo(completed.path("completedAt").asString());

        JsonNode list = read(get(forms(patient)).session(clinic.doctor), 200);
        assertThat(list).hasSize(1);
        assertThat(list.get(0).path("id").asString()).isEqualTo(form);
        assertThat(list.get(0).path("version").asLong()).isEqualTo(3);
        assertThat(list.get(0).has("answers")).as("a summary carries no answers").isFalse();

        // Every save is kept, and the audit event names the patient and the version, never what was found.
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM diagnosis_form_history WHERE form_id = ?", Integer.class, form))
                .isEqualTo(3);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM diagnosis_form_history WHERE form_id = ? AND completed = 1",
                Integer.class, form)).isEqualTo(2);
        List<Map<String, Object>> events = jdbc.queryForList(
                "SELECT target_id, target_version FROM audit_events WHERE action = 'DIAGNOSIS_FORM_SAVED' ORDER BY target_version");
        assertThat(events).hasSize(3);
        assertThat(events).allSatisfy(event -> assertThat(event.get("target_id")).isEqualTo(patient));
        assertThat(events.get(2).get("target_version")).isEqualTo(3L);
    }

    @Test
    void answersThatDoNotMatchTheTemplateAreRefusedAndNothingIsStored() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        List<Map<String, Object>> refused = List.of(
                Map.of("pain", "UNHEARD_OF"),
                Map.of("pain", List.of("MILD")),
                Map.of("painKind", "ON_COLD"),
                Map.of("painKind", List.of("ON_COLD", "NEVER")),
                Map.of("chiefComplaint", 5),
                Map.of("chiefComplaint", "x".repeat(501)),
                Map.of("nowhere", "x"),
                Map.of("teethFindings", List.of(finding("19", "CARIES_DEEP", null))),
                Map.of("teethFindings", List.of(finding("56", "CARIES_DEEP", null))),
                Map.of("teethFindings", List.of(finding("36", "NOT_A_FINDING", null))),
                Map.of("teethFindings", List.of(finding("36", "CARIES_DEEP", null), finding("36", "CARIES_DEEP", "again"))),
                Map.of("teethFindings", List.of(finding("36", "CARIES_DEEP", "x".repeat(301)))),
                Map.of("teethFindings", List.of(Map.of("tooth", "36", "finding", "CARIES_DEEP", "extra", "x"))),
                Map.of("teethFindings", "36"),
                Map.of("teethFindings", List.of(Map.of("finding", "CARIES_DEEP"))));
        for (Map<String, Object> answers : refused) {
            save(clinic.doctor, patient, UUID.randomUUID().toString(), body(answers, 0, false, null), 400);
        }
        // A valid primary tooth, and the same finding on two different teeth, are fine.
        save(clinic.doctor, patient, UUID.randomUUID().toString(), body(Map.of("teethFindings",
                List.of(finding("55", "CARIES_DEEP", null), finding("85", "CARIES_DEEP", null))), 0, false, null), 200);
        // The answers are not a list, and are not missing.
        MockHttpSession session = clinic.doctor;
        assertThat(putStatus(session, patient, UUID.randomUUID().toString(),
                Map.of("templateId", DENTAL, "answers", List.of(), "version", 0))).isEqualTo(400);
        assertThat(putStatus(session, patient, UUID.randomUUID().toString(),
                Map.of("templateId", DENTAL, "version", 0))).isEqualTo(400);
        assertThat(putStatus(session, patient, UUID.randomUUID().toString(),
                Map.of("templateId", "not-a-uuid", "answers", Map.of(), "version", 0))).isEqualTo(400);
        assertThat(putStatus(session, patient, "not-a-uuid", body(Map.of(), 0, false, null))).isEqualTo(400);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM diagnosis_forms WHERE patient_id = ?", Integer.class, patient))
                .as("only the one valid save was stored").isEqualTo(1);
    }

    @Test
    void theTotalSizeOfTheAnswersIsCapped() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        var rows = new ArrayList<Map<String, Object>>();
        List<String> findings = List.of("CARIES_SUPERFICIAL", "CARIES_MODERATE", "CARIES_DEEP", "PULPITIS_REVERSIBLE",
                "PULPITIS_IRREVERSIBLE", "PULP_NECROSIS", "APICAL_PERIODONTITIS", "FRACTURE");
        for (int tooth = 11; tooth <= 18; tooth++) {
            for (String finding : findings) rows.add(finding(String.valueOf(tooth), finding, "ن".repeat(300)));
        }
        assertThat(rows).as("the most rows a field allows").hasSize(64);
        save(clinic.doctor, patient, UUID.randomUUID().toString(), body(Map.of("teethFindings", rows), 0, false, null), 400);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM diagnosis_forms", Integer.class)).isZero();
    }

    @Test
    void aStaleVersionIsRefusedTheSameRequestSentAgainIsAnsweredWithWhatIsStoredAndAFormKeepsItsTemplate() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String form = UUID.randomUUID().toString();
        Map<String, Object> first = body(Map.of("chiefComplaint", "ألم", "pain", "MILD"), 0, false, null);
        save(clinic.doctor, patient, form, first, 200);

        // The device lost the answer and sends the first request again: the stored form comes back, no second version.
        JsonNode replay = save(clinic.doctor, patient, form, first, 200);
        assertThat(replay.path("version").asLong()).isEqualTo(1);
        // Another request that carries the old version is a conflict, and nothing changes.
        save(clinic.doctor, patient, form, body(Map.of("chiefComplaint", "ألم", "pain", "SEVERE"), 0, false, null), 409);
        // A form that is not stored cannot be created with a version above zero.
        save(clinic.doctor, patient, UUID.randomUUID().toString(), body(Map.of("pain", "MILD"), 4, false, null), 409);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM diagnosis_form_history WHERE form_id = ?", Integer.class, form))
                .isEqualTo(1);

        JsonNode next = save(clinic.doctor, patient, form, body(Map.of("chiefComplaint", "ألم", "pain", "SEVERE"), 1, false, null), 200);
        assertThat(next.path("version").asLong()).isEqualTo(2);
        // A repeat of that update, and of the first request, are answered with the stored form and change nothing.
        assertThat(save(clinic.doctor, patient, form, body(Map.of("chiefComplaint", "ألم", "pain", "SEVERE"), 1, false, null), 200)
                .path("version").asLong()).isEqualTo(2);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM diagnosis_form_history WHERE form_id = ?", Integer.class, form))
                .isEqualTo(2);

        // A clinic's own copy of the template is another template: a form cannot move to it.
        String copy = UUID.randomUUID().toString();
        jdbc.update("INSERT INTO diagnosis_templates (id, clinic_id, owner_key, code, version, name, definition, created_at) "
                + "VALUES (?, ?, ?, 'DENTAL', 2, 'نسخة العيادة', ?, NOW(6))", copy, clinic.id(), clinic.id(),
                "{\"reviewed\": true, \"sections\": [{\"id\": \"s\", \"title\": \"t\", \"fields\": "
                        + "[{\"id\": \"note\", \"type\": \"text\", \"label\": \"x\"}]}]}");
        Map<String, Object> onCopy = new LinkedHashMap<>(body(Map.of("note", "x"), 2, false, null));
        onCopy.put("templateId", copy);
        save(clinic.doctor, patient, form, onCopy, 400);
        // A new form on the copy keeps the copy's code and version, and the old form keeps the built-in set's.
        onCopy.put("version", 0);
        JsonNode copied = save(clinic.doctor, patient, UUID.randomUUID().toString(), onCopy, 200);
        assertThat(copied.path("templateVersion").asInt()).isEqualTo(2);
        assertThat(read(get(forms(patient) + "/" + form).session(clinic.doctor), 200).path("templateVersion").asInt()).isEqualTo(1);
        // The clinic reads both versions, the newest first and marked as the latest.
        JsonNode templates = read(get("/api/diagnosis/templates").session(clinic.doctor), 200);
        assertThat(templates).hasSize(2);
        assertThat(templates.get(0).path("version").asInt()).isEqualTo(2);
        assertThat(templates.get(0).path("builtIn").asBoolean()).isFalse();
        assertThat(templates.get(0).path("latest").asBoolean()).isTrue();
        assertThat(templates.get(1).path("latest").asBoolean()).isFalse();
    }

    @Test
    void aVisitOfAnotherPatientOrAnotherClinicIsRefusedAndAVisitOfThePatientIsKept() throws Exception {
        Clinic clinic = clinic();
        Clinic other = clinic();
        String patient = patient(clinic);
        String neighbour = patient(clinic);
        String visit = visit(clinic.doctor, patient);
        String neighbourVisit = visit(clinic.doctor, neighbour);
        String foreignVisit = visit(other.doctor, patient(other));

        JsonNode saved = save(clinic.doctor, patient, UUID.randomUUID().toString(), body(Map.of("pain", "MILD"), 0, false, visit), 200);
        assertThat(saved.path("visitId").asString()).isEqualTo(visit);
        save(clinic.doctor, patient, UUID.randomUUID().toString(), body(Map.of("pain", "MILD"), 0, false, neighbourVisit), 404);
        save(clinic.doctor, patient, UUID.randomUUID().toString(), body(Map.of("pain", "MILD"), 0, false, foreignVisit), 404);
        save(clinic.doctor, patient, UUID.randomUUID().toString(), body(Map.of("pain", "MILD"), 0, false, UUID.randomUUID().toString()), 404);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM diagnosis_forms", Integer.class)).isEqualTo(1);
    }

    @Test
    void aSecretaryReadsFormsAndTemplatesAndCannotChangeThemANurseWritesAndAnAccountantSeesNothing() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String form = UUID.randomUUID().toString();
        save(clinic.doctor, patient, form, body(Map.of("pain", "MILD"), 0, false, null), 200);
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY);
        MockHttpSession nurse = member(clinic, PermissionTemplate.NURSE);
        MockHttpSession accountant = member(clinic, PermissionTemplate.ACCOUNTANT);

        assertThat(read(get("/api/diagnosis/templates").session(secretary), 200)).hasSize(1);
        assertThat(read(get(forms(patient)).session(secretary), 200)).hasSize(1);
        assertThat(read(get(forms(patient) + "/" + form).session(secretary), 200).path("answers").path("pain").asString())
                .isEqualTo("MILD");
        save(secretary, patient, form, body(Map.of("pain", "SEVERE"), 1, false, null), 403);
        save(secretary, patient, UUID.randomUUID().toString(), body(Map.of("pain", "SEVERE"), 0, false, null), 403);
        save(nurse, patient, UUID.randomUUID().toString(), body(Map.of("pain", "SEVERE"), 0, false, null), 200);
        assertThat(mvc.perform(get("/api/diagnosis/templates").session(accountant)).andReturn().getResponse().getStatus())
                .isEqualTo(403);
        assertThat(mvc.perform(get(forms(patient)).session(accountant)).andReturn().getResponse().getStatus()).isEqualTo(403);
        assertThat(mvc.perform(get(forms(patient) + "/" + form).session(accountant)).andReturn().getResponse().getStatus())
                .isEqualTo(403);
        save(accountant, patient, UUID.randomUUID().toString(), body(Map.of("pain", "SEVERE"), 0, false, null), 403);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM diagnosis_forms WHERE patient_id = ?", Integer.class, patient))
                .as("the doctor's form and the nurse's").isEqualTo(2);
        assertThat(read(get(forms(patient) + "/" + form).session(clinic.doctor), 200).path("answers").path("pain").asString())
                .as("the secretary changed nothing").isEqualTo("MILD");
    }

    @Test
    void oneClinicNeverReadsOrChangesAnotherClinicsFormsOrUsesItsTemplates() throws Exception {
        Clinic first = clinic();
        Clinic second = clinic();
        String patient = patient(first);
        String form = UUID.randomUUID().toString();
        save(first.doctor, patient, form, body(Map.of("chiefComplaint", "ألم", "pain", "MILD"), 0, false, null), 200);
        String copy = UUID.randomUUID().toString();
        jdbc.update("INSERT INTO diagnosis_templates (id, clinic_id, owner_key, code, version, name, definition, created_at) "
                + "VALUES (?, ?, ?, 'DENTAL', 2, 'نسخة العيادة', ?, NOW(6))", copy, first.id(), first.id(),
                "{\"reviewed\": true, \"sections\": [{\"id\": \"s\", \"title\": \"t\", \"fields\": "
                        + "[{\"id\": \"note\", \"type\": \"text\", \"label\": \"x\"}]}]}");

        assertThat(mvc.perform(get(forms(patient)).session(second.doctor)).andReturn().getResponse().getStatus()).isEqualTo(404);
        assertThat(mvc.perform(get(forms(patient) + "/" + form).session(second.doctor)).andReturn().getResponse().getStatus())
                .isEqualTo(404);
        save(second.doctor, patient, form, body(Map.of("pain", "SEVERE"), 1, false, null), 404);
        save(second.doctor, patient, UUID.randomUUID().toString(), body(Map.of("pain", "SEVERE"), 0, false, null), 404);
        assertThat(read(get("/api/sync/changes").session(second.doctor), 200).path("diagnosisForms")).isEmpty();
        assertThat(read(get("/api/sync/snapshot").param("kind", "DIAGNOSIS_FORM").session(second.doctor), 200).path("items"))
                .isEmpty();

        // The other clinic's copy of the template is not theirs to read or use, and its form id is not theirs to take.
        assertThat(read(get("/api/diagnosis/templates").session(second.doctor), 200)).hasSize(1);
        String own = patient(second);
        Map<String, Object> onCopy = new LinkedHashMap<>(body(Map.of("note", "x"), 0, false, null));
        onCopy.put("templateId", copy);
        save(second.doctor, own, UUID.randomUUID().toString(), onCopy, 404);
        save(second.doctor, own, form, body(Map.of("pain", "SEVERE"), 0, false, null), 409);
        assertThat(read(get(forms(patient) + "/" + form).session(first.doctor), 200).path("answers").path("pain").asString())
                .isEqualTo("MILD");
        assertThat(read(get(forms(patient) + "/" + form).session(first.doctor), 200).path("version").asLong()).isEqualTo(1);
    }

    @Test
    void theSyncFeedCarriesEachPatientsFormsAndOnlyToThoseWhoMayReadThem() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String visit = visit(clinic.doctor, patient);
        String done = UUID.randomUUID().toString();
        String draft = UUID.randomUUID().toString();
        save(clinic.doctor, patient, done, body(Map.of("chiefComplaint", "ألم", "pain", "MILD"), 0, true, visit), 200);
        save(clinic.doctor, patient, draft, body(Map.of("pain", "SEVERE"), 0, false, null), 200);
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY);
        MockHttpSession accountant = member(clinic, PermissionTemplate.ACCOUNTANT);

        JsonNode changes = read(get("/api/sync/changes").param("after", "0").session(clinic.doctor), 200);
        assertThat(texts(changes.path("kinds"))).contains("DIAGNOSIS_FORM");
        assertThat(changes.path("diagnosisForms")).as("one item for the patient, not one per form").hasSize(1);
        JsonNode item = changes.path("diagnosisForms").get(0);
        assertThat(item.path("patientId").asString()).isEqualTo(patient);
        assertThat(item.path("forms")).hasSize(2);
        JsonNode synced = item.path("forms").get(0).path("id").asString().equals(done) ? item.path("forms").get(0)
                : item.path("forms").get(1);
        assertThat(synced.path("visitId").asString()).isEqualTo(visit);
        assertThat(synced.path("answers").path("chiefComplaint").asString()).isEqualTo("ألم");
        assertThat(synced.path("completedAt").isMissingNode()).isFalse();
        assertThat(synced.path("templateCode").asString()).isEqualTo("DENTAL");

        JsonNode page = read(get("/api/sync/snapshot").param("kind", "DIAGNOSIS_FORM").session(secretary), 200);
        assertThat(page.path("items")).hasSize(1);
        assertThat(page.path("items").get(0).path("forms")).hasSize(2);

        JsonNode theirs = read(get("/api/sync/changes").param("after", "0").session(accountant), 200);
        assertThat(texts(theirs.path("kinds"))).doesNotContain("DIAGNOSIS_FORM");
        assertThat(theirs.has("diagnosisForms")).as("a kind the caller may not read is left out").isFalse();
        assertThat(mvc.perform(get("/api/sync/snapshot").param("kind", "DIAGNOSIS_FORM").session(accountant)).andReturn()
                .getResponse().getStatus()).isEqualTo(403);
    }

    // ---- helpers ----

    private static String forms(String patient) {
        return "/api/patients/" + patient + "/diagnosis-forms";
    }

    private static Map<String, Object> finding(String tooth, String finding, String note) {
        var row = new LinkedHashMap<String, Object>();
        row.put("tooth", tooth);
        row.put("finding", finding);
        if (note != null) row.put("note", note);
        return row;
    }

    private static Map<String, Object> body(Map<String, Object> answers, long version, boolean complete, String visitId) {
        var request = new LinkedHashMap<String, Object>();
        request.put("templateId", DENTAL);
        request.put("answers", answers);
        if (visitId != null) request.put("visitId", visitId);
        request.put("version", version);
        request.put("complete", complete);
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

    private RequestBuilder saveRequest(MockHttpSession session, String patient, String form, Map<String, Object> request) {
        return put(forms(patient) + "/" + form).session(session).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(request));
    }

    private JsonNode save(MockHttpSession session, String patient, String form, Map<String, Object> request, int expected)
            throws Exception {
        return read(saveRequest(session, patient, form, request), expected);
    }

    private int putStatus(MockHttpSession session, String patient, String form, Map<String, Object> request)
            throws Exception {
        return mvc.perform(saveRequest(session, patient, form, request)).andReturn().getResponse().getStatus();
    }

    private Clinic clinic() throws Exception {
        String email = "diagnosis" + (seed++) + "@example.test";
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

    private String visit(MockHttpSession doctor, String patient) throws Exception {
        return read(post("/api/patients/" + patient + "/visits").session(doctor).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of(
                        "occurredAt", "2026-01-10T10:00:00+03:00", "notes", "فحص"))), 201).path("id").asString();
    }
}
