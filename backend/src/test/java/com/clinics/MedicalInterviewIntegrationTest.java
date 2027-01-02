package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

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
import com.clinics.identity.ClinicContext;
import com.clinics.identity.PermissionTemplate;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * The medical interview on real MySQL (D80, increment 1a): four answer states with "no" never set by the server,
 * alerts derived from answers, medicines, and allergies, the sensitive-condition rule by role, the revisions, the
 * sync feed, and the rejection of codes the catalogue does not know.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class MedicalInterviewIntegrationTest {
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
        for (String table : List.of("sync_log", "login_throttle", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "clinic_list_items", "clinic_list_settings", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts")) {
            jdbc.update("DELETE FROM " + table);
        }
    }

    @Test
    void anAddedDiseaseIsListedOnceAndKeptOnThePatient() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic, "FEMALE");
        for (String name : List.of("متلازمة شوغرن", "متلازمه شوغرن")) {
            mvc.perform(post("/api/clinic-lists/diseases").session(clinic.doctor).with(csrf())
                    .contentType("application/json").content(json.writeValueAsString(Map.of("name", name))))
                    .andExpect(status().isOk());
        }
        JsonNode list = read(get("/api/clinic-lists/diseases").session(clinic.doctor), 200);
        assertThat(list.path("items")).hasSize(1);
        assertThat(list.path("items").path(0).asString()).isEqualTo("متلازمة شوغرن");

        Map<String, Object> request = new LinkedHashMap<>(body(0, null, null, null, null));
        request.put("otherConditions", List.of("متلازمة شوغرن"));
        assertThat(save(clinic.doctor, patient, request, 200).path("otherConditions").path(0).asString())
                .isEqualTo("متلازمة شوغرن");
        request.remove("otherConditions");
        request.put("version", 1);
        assertThat(save(clinic.doctor, patient, request, 200).path("otherConditions")).isEmpty();
    }

    @Test
    void aSecretaryAddsAnAreaForHerClinicOnlyAndANurseWhoRegistersNoPatientsIsRefused() throws Exception {
        Clinic clinic = clinic();
        Clinic other = clinic();
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY);
        MockHttpSession nurse = member(clinic, PermissionTemplate.NURSE);
        RequestBuilder add = post("/api/clinic-lists/areas").session(secretary).with(csrf())
                .contentType("application/json").content(json.writeValueAsString(Map.of("name", "حي الزهراء")));
        assertThat(texts(read(add, 200).path("items"))).containsExactly("حي الزهراء");

        assertThat(texts(read(get("/api/clinic-lists/areas").session(secretary), 200).path("items")))
                .containsExactly("حي الزهراء");
        assertThat(texts(read(get("/api/clinic-lists/areas").session(clinic.doctor), 200).path("items")))
                .containsExactly("حي الزهراء");
        // A list of its own: the same word is not an occupation, and the other clinic has neither.
        assertThat(read(get("/api/clinic-lists/occupations").session(secretary), 200).path("items")).isEmpty();
        assertThat(read(get("/api/clinic-lists/areas").session(other.doctor), 200).path("items")).isEmpty();
        // The nurse's preset has no PATIENTS_WRITE.
        assertThat(mvc.perform(get("/api/clinic-lists/areas").session(nurse)).andReturn().getResponse().getStatus())
                .isEqualTo(403);
        assertThat(mvc.perform(post("/api/clinic-lists/areas").session(nurse).with(csrf())
                .contentType("application/json").content(json.writeValueAsString(Map.of("name", "حي آخر"))))
                .andReturn().getResponse().getStatus()).isEqualTo(403);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM clinic_list_items WHERE kind = 'AREA'", Long.class))
                .isEqualTo(1);
    }


    @Test
    void aRemovedNameLeavesTheChoicesOfItsClinicAndComesBackWhenAdded() throws Exception {
        Clinic clinic = clinic();
        Clinic other = clinic();
        list(clinic, true, "procedures", "زراعة", 200);
        // A built-in name has no row until it is removed; another spelling of it is the same name.
        JsonNode removed = list(clinic, false, "procedures", "أشعة", 200);
        assertThat(texts(removed.path("items"))).containsExactly("زراعة");
        assertThat(texts(removed.path("hidden"))).containsExactly("أشعة");
        assertThat(list(clinic, false, "procedures", "اشعه", 200)).isEqualTo(removed);

        JsonNode both = list(clinic, false, "procedures", "زراعة", 200);
        assertThat(both.path("items")).isEmpty();
        assertThat(texts(both.path("hidden"))).containsExactlyInAnyOrder("أشعة", "زراعة");
        JsonNode elsewhere = read(get("/api/clinic-lists/procedures").session(other.doctor), 200);
        assertThat(elsewhere.path("hidden")).isEmpty();

        JsonNode back = list(clinic, true, "procedures", "زراعة", 200);
        assertThat(texts(back.path("items"))).containsExactly("زراعة");
        assertThat(texts(back.path("hidden"))).containsExactly("أشعة");
    }

    @Test
    void eachListHasItsOwnLongestName() throws Exception {
        Clinic clinic = clinic();
        String medicine = "م".repeat(120);
        assertThat(texts(list(clinic, true, "medicines", medicine, 200).path("items"))).containsExactly(medicine);
        list(clinic, true, "medicines", medicine + "م", 400);
        list(clinic, true, "doses", "ج".repeat(61), 400);
        list(clinic, true, "procedures", "ج".repeat(81), 400);
        list(clinic, false, "doses", " ", 400);
    }

    private JsonNode list(Clinic clinic, boolean add, String list, String name, int expected) throws Exception {
        String url = "/api/clinic-lists/" + list;
        return read(add ? post(url).session(clinic.doctor).with(csrf()).contentType("application/json")
                        .content(json.writeValueAsString(Map.of("name", name)))
                : delete(url).param("name", name).session(clinic.doctor).with(csrf()), expected);
    }
    @Test
    void aQuestionAnsweredNoIsStoredAsNoAndAQuestionNotAskedStaysAbsent() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic, "FEMALE");

        JsonNode before = read(get(path(patient)).session(clinic.doctor), 200);
        assertThat(before.path("recorded").asBoolean()).isFalse();
        assertThat(before.path("answers")).isEmpty();
        assertThat(before.path("steps")).isEmpty();

        Map<String, Object> answers = new LinkedHashMap<>();
        answers.put("SURGERIES", Map.of("answer", "NO"));
        answers.put("UNDER_TREATMENT", Map.of("answer", "YES", "detail", "  علاج السكري  "));
        answers.put("EASY_BRUISING", Map.of("answer", "UNKNOWN"));
        JsonNode saved = save(clinic.doctor, patient, body(0, answers, null, null, null), 200);

        assertThat(saved.path("answers").path("SURGERIES").path("answer").asString()).isEqualTo("NO");
        assertThat(saved.path("answers").path("UNDER_TREATMENT").path("answer").asString()).isEqualTo("YES");
        assertThat(saved.path("answers").path("UNDER_TREATMENT").path("detail").asString()).isEqualTo("علاج السكري");
        assertThat(saved.path("answers").path("EASY_BRUISING").path("answer").asString()).isEqualTo("UNKNOWN");
        assertThat(saved.path("answers").has("SURGERIES")).isTrue();
        assertThat(saved.path("answers").has("HOSPITALISED_5Y")).as("never asked, so never \"no\"").isFalse();
        assertThat(saved.path("answers").has("PRIOR_TRANSFUSION")).isFalse();
        // The stored column holds exactly what was answered.
        JsonNode stored = json.readTree(jdbc.queryForObject("SELECT answers FROM patient_medical_histories WHERE patient_id = ?",
                String.class, patient));
        assertThat(stored.size()).isEqualTo(3);
        assertThat(stored.has("SURGERIES") && stored.has("UNDER_TREATMENT") && stored.has("EASY_BRUISING")).isTrue();
        assertThat(read(get(path(patient)).session(clinic.doctor), 200)).isEqualTo(saved);
    }

    @Test
    void alertsAreRaisedByYesAnswersMedicinesAndAllergiesAndNeverByNoOrUnknown() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic, "FEMALE");
        Map<String, Object> answers = new LinkedHashMap<>();
        answers.put("UNDER_TREATMENT", Map.of("answer", "YES"));
        answers.put("CLOTTING_DISORDER", Map.of("answer", "YES"));
        answers.put("BLEED_AFTER_EXTRACTION", Map.of("answer", "NO"));
        answers.put("EASY_BRUISING", Map.of("answer", "UNKNOWN"));
        answers.put("SURGERIES", Map.of("answer", "YES", "detail", "استئصال اللوزتين"));
        List<Map<String, Object>> medicines = List.of(
                Map.of("class", "ANTICOAGULANT", "name", "وارفارين", "dose", "5 ملغ", "frequency", "مرة يوميًا"),
                Map.of("class", "ANTIBIOTIC", "name", "أموكسيسيلين"),
                Map.of("class", "CORTISONE"));
        List<Map<String, Object>> allergies = List.of(
                Map.of("class", "ALLERGY_SULFA", "reaction", "RASH", "severity", "MILD"),
                Map.of("class", "ALLERGY_OTHER", "reaction", "SWELLING", "severity", "SEVERE", "note", "مادة تجريبية"));

        JsonNode saved = save(clinic.doctor, patient, body(0, answers, null, medicines, allergies), 200);

        assertThat(texts(saved.path("conditions"))).as("conditions are only what the doctor ticked").isEmpty();
        assertThat(texts(saved.path("alerts"))).containsExactly("ANTICOAGULANT", "BLEEDING_DISORDER", "ALLERGY_SULFA",
                "ALLERGY_SEVERE", "LONG_TERM_STEROIDS", "ALLERGY_OTHER", "UNDER_TREATMENT");
        assertThat(texts(saved.path("alerts"))).doesNotContain("BLEED_AFTER_EXTRACTION", "EASY_BRUISING");
        assertThat(saved.path("medicines")).hasSize(3);
        assertThat(saved.path("medicines").get(0).path("class").asString()).isEqualTo("ANTICOAGULANT");
        assertThat(saved.path("medicines").get(0).path("dose").asString()).isEqualTo("5 ملغ");
        assertThat(saved.path("allergies").get(1).path("severity").asString()).isEqualTo("SEVERE");

        // The patient record and the day list carry the derived alerts too, with no extra request.
        book(clinic, patient);
        JsonNode patientJson = read(get("/api/patients/" + patient).session(clinic.doctor), 200);
        assertThat(texts(patientJson.path("alerts"))).isEqualTo(texts(saved.path("alerts")));
        assertThat(patientJson.path("medicalHistoryRecorded").asBoolean()).isTrue();
        JsonNode day = read(get("/api/appointments").param("date", "2026-11-10").session(clinic.doctor), 200);
        assertThat(texts(day.get(0).path("patientAlerts"))).isEqualTo(texts(saved.path("alerts")));

        // Answers that raise nothing leave the alerts to what is ticked.
        Map<String, Object> quiet = new LinkedHashMap<>();
        quiet.put("UNDER_TREATMENT", Map.of("answer", "NO"));
        quiet.put("PREGNANCY", Map.of("answer", "UNKNOWN"));
        quiet.put("CONTACT_LENSES", Map.of("answer", "YES"));
        JsonNode again = save(clinic.doctor, patient, body(1, quiet, null, List.of(Map.of("class", "ANTIHYPERTENSIVE")),
                List.of()), 200);
        assertThat(again.path("alerts")).isEmpty();
    }

    @Test
    void anaphylaxisOrASevereReactionRaisesAHighAlertForAnyAllergyAndAMildOneDoesNot() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic, "MALE");
        JsonNode mild = save(clinic.doctor, patient, body(0, null, null, null, List.of(
                Map.of("class", "ALLERGY_IODINE", "reaction", "RASH", "severity", "MODERATE"),
                Map.of("class", "ALLERGY_CODEINE_HYPNOTIC"))), 200);
        assertThat(texts(mild.path("alerts"))).containsExactly("ALLERGY_IODINE", "ALLERGY_CODEINE_HYPNOTIC");

        JsonNode anaphylaxis = save(clinic.doctor, patient, body(1, null, null, null, List.of(
                Map.of("class", "ALLERGY_IODINE", "reaction", "ANAPHYLAXIS"))), 200);
        assertThat(texts(anaphylaxis.path("alerts"))).containsExactly("ALLERGY_SEVERE", "ALLERGY_IODINE");

        JsonNode severe = save(clinic.doctor, patient, body(2, null, null, null, List.of(
                Map.of("class", "ALLERGY_LATEX", "severity", "SEVERE"))), 200);
        assertThat(texts(severe.path("alerts"))).containsExactly("ALLERGY_LATEX", "ALLERGY_SEVERE");
    }

    @Test
    void theDiseaseStepStaysNotAskedUntilTheClientSendsItAndTheServerNeverMarksIt() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic, "FEMALE");

        // Nothing ticked and nothing said about the step: still not asked, though the list is empty.
        JsonNode first = save(clinic.doctor, patient, body(0, null, null, null, null), 200);
        assertThat(first.path("conditions")).isEmpty();
        assertThat(first.path("steps").has("DISEASES")).isFalse();
        // Ticking a disease does not mark the step either.
        JsonNode ticked = save(clinic.doctor, patient, Map.of("conditions", List.of("DIABETES"), "version", 1), 200);
        assertThat(ticked.path("steps")).isEmpty();

        JsonNode asked = save(clinic.doctor, patient, body(2, null, Map.of("DISEASES", "ASKED"), null, null), 200);
        assertThat(asked.path("steps").path("DISEASES").asString()).isEqualTo("ASKED");
        assertThat(asked.path("conditions")).as("an asked step with nothing ticked means none").isEmpty();

        JsonNode unknown = save(clinic.doctor, patient, body(3, null,
                Map.of("DISEASES", "UNKNOWN", "MEDICINES", "ASKED", "ALLERGIES", "ASKED"), List.of(), List.of()), 200);
        assertThat(unknown.path("steps").path("DISEASES").asString()).isEqualTo("UNKNOWN");
        assertThat(unknown.path("steps").path("MEDICINES").asString()).isEqualTo("ASKED");
        assertThat(unknown.path("medicines")).as("asked with an empty list is the explicit «no medicines»").isEmpty();
        assertThat(jdbc.queryForObject("SELECT medicines FROM patient_medical_histories WHERE patient_id = ?", String.class,
                patient)).as("an empty list is not stored as a value").isNull();
    }

    @Test
    void aRequestInTheOldShapeStillWorksAndClearsTheInterviewFields() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic, "FEMALE");
        save(clinic.doctor, patient, body(0, Map.of("SURGERIES", Map.of("answer", "NO")), Map.of("DISEASES", "ASKED"),
                List.of(Map.of("class", "INSULIN")), List.of(Map.of("class", "ALLERGY_SULFA"))), 200);

        // What today's clients send: conditions, medications, details, version.
        JsonNode old = save(clinic.doctor, patient, Map.of("conditions", List.of("SMOKING", "DIABETES", "ANTICOAGULANT"),
                "medications", " وارفارين ", "details", "ملاحظة", "version", 1), 200);
        assertThat(old.path("version").asLong()).isEqualTo(2);
        assertThat(texts(old.path("conditions"))).containsExactly("ANTICOAGULANT", "DIABETES", "SMOKING");
        assertThat(texts(old.path("alerts"))).containsExactly("ANTICOAGULANT", "DIABETES");
        assertThat(old.path("medications").asString()).isEqualTo("وارفارين");
        assertThat(old.path("answers")).as("replace semantics: what is left out is cleared").isEmpty();
        assertThat(old.path("steps")).isEmpty();
        assertThat(old.path("medicines")).isEmpty();
        assertThat(old.path("allergies")).isEmpty();
        assertThat(texts(old.path("alerts"))).doesNotContain("INSULIN", "ALLERGY_SULFA");

        // The first save in the old shape works on a patient with no history, and an empty list still means none known.
        String other = patient(clinic, "MALE");
        JsonNode none = save(clinic.doctor, other, Map.of("conditions", List.of(), "version", 0), 200);
        assertThat(none.path("recorded").asBoolean()).isTrue();
        assertThat(none.path("alerts")).isEmpty();
        assertThat(none.path("answers")).isEmpty();
        assertThat(save(clinic.doctor, other, Map.of("conditions", List.of("SMOKING"), "version", 0), 409).path("code").asString())
                .isEqualTo("STALE_VERSION");
    }

    @Test
    void everyRevisionKeepsTheInterviewItWasSavedWith() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic, "FEMALE");
        save(clinic.doctor, patient, body(0, Map.of("BLEED_AFTER_EXTRACTION", Map.of("answer", "YES")),
                Map.of("DISEASES", "ASKED"), List.of(Map.of("class", "NITROGLYCERIN", "name", "نتروغليسرين")),
                List.of(Map.of("class", "ALLERGY_PENICILLIN", "reaction", "RASH"))), 200);
        save(clinic.doctor, patient, Map.of("conditions", List.of(), "version", 1), 200);

        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM patient_medical_history_revisions WHERE patient_id = ?",
                Long.class, patient)).isEqualTo(2);
        Map<String, Object> first = jdbc.queryForMap("SELECT answers, steps, medicines, allergies, alert_codes FROM "
                + "patient_medical_history_revisions WHERE patient_id = ? AND version = 1", patient);
        assertThat(first.get("answers").toString()).contains("BLEED_AFTER_EXTRACTION").contains("YES");
        assertThat(first.get("steps").toString()).contains("DISEASES").contains("ASKED");
        assertThat(first.get("medicines").toString()).contains("NITROGLYCERIN");
        assertThat(first.get("allergies").toString()).contains("ALLERGY_PENICILLIN");
        assertThat(first.get("alert_codes").toString()).contains("BLEED_AFTER_EXTRACTION", "NITROGLYCERIN", "ALLERGY_PENICILLIN");
        Map<String, Object> second = jdbc.queryForMap("SELECT answers, alert_codes FROM patient_medical_history_revisions "
                + "WHERE patient_id = ? AND version = 2", patient);
        assertThat(second.get("answers")).isNull();
        assertThat(second.get("alert_codes").toString()).isEqualTo("[]");
        // The audit event never holds a condition: it has no column that could.
        assertThat(jdbc.queryForList("SELECT column_name FROM information_schema.columns WHERE table_schema = DATABASE() "
                + "AND table_name = 'audit_events'", String.class)).noneMatch(name -> name.contains("condition")
                        || name.contains("answer") || name.contains("detail"));
    }

    @Test
    void theClinicsDoctorSeesSensitiveConditionsByNameAndEveryoneElseSeesReviewWithDoctor() throws Exception {
        Clinic clinic = clinic();
        MockHttpSession nurse = member(clinic, PermissionTemplate.NURSE);
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY);
        String patient = patient(clinic, "FEMALE");
        save(clinic.doctor, patient, Map.of("conditions", List.of("HIV", "DIABETES", "SYPHILIS", "HEPATITIS", "SMOKING"),
                "version", 0), 200);
        book(clinic, patient);

        // The doctor reads the names.
        JsonNode own = read(get(path(patient)).session(clinic.doctor), 200);
        assertThat(texts(own.path("conditions"))).contains("HEPATITIS", "HIV", "SYPHILIS", "DIABETES");
        assertThat(texts(own.path("alerts"))).contains("HIV", "SYPHILIS", "HEPATITIS").doesNotContain("REVIEW_WITH_DOCTOR");

        for (MockHttpSession reader : List.of(nurse, secretary)) {
            JsonNode history = read(get(path(patient)).session(reader), 200);
            assertThat(texts(history.path("conditions"))).containsExactly("DIABETES", "SMOKING", "REVIEW_WITH_DOCTOR");
            assertThat(texts(history.path("alerts"))).containsExactly("DIABETES", "REVIEW_WITH_DOCTOR");
            assertThat(history.toString()).doesNotContain("HIV", "SYPHILIS", "HEPATITIS");

            JsonNode record = read(get("/api/patients/" + patient).session(reader), 200);
            assertThat(texts(record.path("alerts"))).containsExactly("DIABETES", "REVIEW_WITH_DOCTOR");
            JsonNode found = read(get("/api/patients").param("q", "مريضة").session(reader), 200);
            assertThat(found.path("items").get(0).path("alerts").toString()).doesNotContain("HIV", "SYPHILIS", "HEPATITIS")
                    .contains("REVIEW_WITH_DOCTOR");
            JsonNode day = read(get("/api/appointments").param("date", "2026-11-10").session(reader), 200);
            assertThat(texts(day.get(0).path("patientAlerts"))).containsExactly("DIABETES", "REVIEW_WITH_DOCTOR");

            JsonNode changes = read(get("/api/sync/changes").session(reader), 200);
            JsonNode feed = changes.path("medicalHistories").get(0);
            assertThat(texts(feed.path("conditions"))).containsExactly("DIABETES", "SMOKING", "REVIEW_WITH_DOCTOR");
            assertThat(texts(feed.path("alerts"))).containsExactly("DIABETES", "REVIEW_WITH_DOCTOR");
            JsonNode snapshot = read(get("/api/sync/snapshot").param("kind", "MEDICAL_HISTORY").session(reader), 200);
            assertThat(snapshot.path("items").toString()).doesNotContain("HIV", "SYPHILIS", "HEPATITIS");
        }
        // The doctor's own copies still carry the names.
        assertThat(texts(read(get("/api/patients/" + patient).session(clinic.doctor), 200).path("alerts")))
                .contains("HIV", "SYPHILIS", "HEPATITIS");
        assertThat(texts(read(get("/api/sync/changes").session(clinic.doctor), 200).path("medicalHistories").get(0)
                .path("alerts"))).contains("HIV");
        assertThat(texts(read(get("/api/appointments").param("date", "2026-11-10").session(clinic.doctor), 200).get(0)
                .path("patientAlerts"))).contains("HIV");
        // Nobody sets REVIEW_WITH_DOCTOR: it is only ever a view.
        save(clinic.doctor, patient, Map.of("conditions", List.of("REVIEW_WITH_DOCTOR"), "version", 1), 400);
    }

    @Test
    void aSaveByANurseKeepsTheStoredSensitiveConditionsAndIgnoresAnyTheySend() throws Exception {
        Clinic clinic = clinic();
        MockHttpSession nurse = member(clinic, PermissionTemplate.NURSE);
        String patient = patient(clinic, "FEMALE");
        save(clinic.doctor, patient, Map.of("conditions", List.of("HIV", "HEPATITIS"), "version", 0), 200);

        // What a nurse's screen holds is what she was shown, with REVIEW_WITH_DOCTOR in place of the names.
        JsonNode shown = read(get(path(patient)).session(nurse), 200);
        assertThat(texts(shown.path("conditions"))).containsExactly("REVIEW_WITH_DOCTOR");
        JsonNode saved = save(nurse, patient, Map.of("conditions", List.of("ASTHMA", "REVIEW_WITH_DOCTOR"),
                "version", shown.path("version").asLong()), 200);
        assertThat(texts(saved.path("conditions"))).containsExactly("ASTHMA", "REVIEW_WITH_DOCTOR");
        assertThat(storedConditions(patient)).containsExactlyInAnyOrder("HEPATITIS", "HIV", "ASTHMA");

        // Clearing everything she can see leaves what she cannot.
        save(nurse, patient, Map.of("conditions", List.of(), "version", 2), 200);
        assertThat(storedConditions(patient)).containsExactlyInAnyOrder("HEPATITIS", "HIV");
        // A sensitive code she sends is ignored, not stored.
        save(nurse, patient, Map.of("conditions", List.of("SYPHILIS"), "version", 3), 200);
        assertThat(storedConditions(patient)).containsExactlyInAnyOrder("HEPATITIS", "HIV");
        // The alerts, which the nurse's revisions also hold, keep them too.
        assertThat(jdbc.queryForObject("SELECT alert_codes FROM patient_medical_histories WHERE patient_id = ?", String.class,
                patient)).contains("HIV").contains("HEPATITIS");

        // The doctor can still read and change them.
        JsonNode doctorView = read(get(path(patient)).session(clinic.doctor), 200);
        assertThat(texts(doctorView.path("conditions"))).containsExactlyInAnyOrder("HEPATITIS", "HIV");
        JsonNode cleared = save(clinic.doctor, patient, Map.of("conditions", List.of(), "version", 4), 200);
        assertThat(cleared.path("conditions")).isEmpty();
        assertThat(storedConditions(patient)).isEmpty();
    }

    @Test
    void codesTheCatalogueDoesNotKnowAreRefusedAndNothingIsStored() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic, "MALE");
        var yes = Map.of("answer", "YES");
        List<Map<String, Object>> refused = List.of(
                body(0, Map.of("NOT_A_QUESTION", yes), null, null, null),
                body(0, Map.of("SURGERIES", Map.of("answer", "MAYBE")), null, null, null),
                body(0, Map.of("SURGERIES", Map.of()), null, null, null),
                body(0, Map.of("SURGERIES", Map.of("answer", "NO", "detail", "x")), null, null, null),
                body(0, Map.of("CONTACT_LENSES", Map.of("answer", "YES", "detail", "x")), null, null, null),
                body(0, Map.of("PREGNANCY", yes), null, null, null),
                body(0, Map.of("SURGERIES", Map.of("answer", "YES", "detail", "x".repeat(301))), null, null, null),
                body(0, null, Map.of("NOT_A_STEP", "ASKED"), null, null),
                body(0, null, Map.of("DISEASES", "MAYBE"), null, null),
                body(0, null, null, List.of(Map.of("class", "NOT_A_CLASS")), null),
                body(0, null, null, List.of(Map.of("name", "no class")), null),
                body(0, null, null, List.of(Map.of("class", "INSULIN", "name", "x".repeat(81))), null),
                body(0, null, null, null, List.of(Map.of("class", "ALLERGY_NOT_KNOWN"))),
                body(0, null, null, null, List.of(Map.of("class", "ALLERGY_SULFA", "reaction", "EXPLOSION"))),
                body(0, null, null, null, List.of(Map.of("class", "ALLERGY_SULFA", "severity", "TERRIBLE"))),
                body(0, null, null, null, List.of(Map.of("class", "ALLERGY_SULFA", "note", "x".repeat(201)))),
                body(0, null, null, manyMedicines(31), null),
                body(0, null, null, null, manyAllergies(21)),
                Map.of("conditions", List.of("NOT_A_CONDITION"), "version", 0),
                // A code that only an answer, a medicine, or an allergy raises cannot be ticked.
                Map.of("conditions", List.of("ALLERGY_SEVERE"), "version", 0),
                Map.of("conditions", List.of("INSULIN"), "version", 0));
        for (Map<String, Object> request : refused) {
            assertThat(putStatus(clinic.doctor, patient, request)).as(request.toString()).isEqualTo(400);
        }
        assertThat(read(get(path(patient)).session(clinic.doctor), 200).path("recorded").asBoolean()).isFalse();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM patient_medical_history_revisions", Long.class)).isZero();

        // A female-only question is fine for a female patient, and for one whose sex is not recorded yet.
        String female = patient(clinic, "FEMALE");
        save(clinic.doctor, female, body(0, Map.of("PREGNANCY", yes, "BREASTFEEDING", Map.of("answer", "NO")), null, null, null), 200);
        String quick = tree(mvc.perform(post("/api/appointments").session(clinic.doctor).with(csrf())
                .header("Idempotency-Key", UUID.randomUUID().toString()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("newPatient", Map.of("name", "حجز سريع"),
                        "arrivalAt", "2026-11-11T10:00:00+03:00")))).andReturn()).path("patientId").asString();
        save(clinic.doctor, quick, body(0, Map.of("POSSIBLE_PREGNANCY", yes), null, null, null), 200);
    }

    @Test
    void theSyncFeedCarriesTheWholeInterviewForAnOfflineDevice() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic, "FEMALE");
        save(clinic.doctor, patient, body(0, Map.of("SURGERIES", Map.of("answer", "NO"),
                        "SERIOUS_ILLNESS", Map.of("answer", "YES", "detail", "ورم")), Map.of("MEDICINES", "ASKED"),
                List.of(Map.of("class", "HEART_DRUG", "name", "دواء")),
                List.of(Map.of("class", "ALLERGY_LATEX", "reaction", "RASH", "severity", "MILD", "note", "قفازات"))), 200);

        JsonNode feed = read(get("/api/sync/changes").session(clinic.doctor), 200).path("medicalHistories").get(0);
        assertThat(feed.path("patientId").asString()).isEqualTo(patient);
        assertThat(feed.path("answers").path("SURGERIES").path("answer").asString()).isEqualTo("NO");
        assertThat(feed.path("answers").path("SERIOUS_ILLNESS").path("detail").asString()).isEqualTo("ورم");
        assertThat(feed.path("answers").has("EASY_BRUISING")).isFalse();
        assertThat(feed.path("steps").path("MEDICINES").asString()).isEqualTo("ASKED");
        assertThat(feed.path("medicines").get(0).path("class").asString()).isEqualTo("HEART_DRUG");
        assertThat(feed.path("allergies").get(0).path("note").asString()).isEqualTo("قفازات");
        assertThat(texts(feed.path("alerts"))).containsExactly("ALLERGY_LATEX", "HEART_DRUG", "SERIOUS_ILLNESS");
        JsonNode snapshot = read(get("/api/sync/snapshot").param("kind", "MEDICAL_HISTORY").session(clinic.doctor), 200)
                .path("items").get(0);
        assertThat(snapshot).isEqualTo(feed);
    }

    @Test
    void oneClinicNeverReadsOrChangesAnotherClinicsInterview() throws Exception {
        Clinic first = clinic();
        Clinic second = clinic();
        String patient = patient(first, "FEMALE");
        save(first.doctor, patient, body(0, Map.of("SURGERIES", Map.of("answer", "YES")), null,
                List.of(Map.of("class", "INSULIN")), null), 200);

        assertThat(putStatus(second.doctor, patient, body(0, Map.of("SURGERIES", Map.of("answer", "NO")), null, null, null)))
                .isEqualTo(404);
        assertThat(mvc.perform(get(path(patient)).session(second.doctor)).andReturn().getResponse().getStatus()).isEqualTo(404);
        JsonNode theirs = read(get("/api/sync/changes").session(second.doctor), 200);
        assertThat(theirs.path("medicalHistories")).isEmpty();
        assertThat(read(get("/api/sync/snapshot").param("kind", "MEDICAL_HISTORY").session(second.doctor), 200).path("items"))
                .isEmpty();
        // The other clinic's own patient is unaffected by the first one's answers.
        String own = patient(second, "FEMALE");
        JsonNode untouched = read(get(path(own)).session(second.doctor), 200);
        assertThat(untouched.path("recorded").asBoolean()).isFalse();
        assertThat(untouched.path("answers")).isEmpty();
        assertThat(read(get(path(patient)).session(first.doctor), 200).path("answers").path("SURGERIES").path("answer")
                .asString()).isEqualTo("YES");
    }

    // ---- helpers ----

    private static String path(String patient) {
        return "/api/patients/" + patient + "/medical-history";
    }

    private static List<Map<String, Object>> manyMedicines(int count) {
        var list = new ArrayList<Map<String, Object>>();
        for (int index = 0; index < count; index++) list.add(Map.of("class", "OTHER_DRUG"));
        return list;
    }

    private static List<Map<String, Object>> manyAllergies(int count) {
        var list = new ArrayList<Map<String, Object>>();
        for (int index = 0; index < count; index++) list.add(Map.of("class", "ALLERGY_OTHER"));
        return list;
    }

    /** A full request: a null part is left out of the JSON, as a client that does not know it would. */
    private static Map<String, Object> body(long version, Map<String, Object> answers, Map<String, Object> steps,
                                            List<Map<String, Object>> medicines, List<Map<String, Object>> allergies) {
        var request = new LinkedHashMap<String, Object>();
        request.put("conditions", List.of());
        if (answers != null) request.put("answers", answers);
        if (steps != null) request.put("steps", steps);
        if (medicines != null) request.put("medicines", medicines);
        if (allergies != null) request.put("allergies", allergies);
        request.put("version", version);
        return request;
    }

    private List<String> texts(JsonNode array) {
        var found = new ArrayList<String>();
        for (JsonNode item : array) found.add(item.asString());
        return found;
    }

    private List<String> storedConditions(String patient) {
        return texts(json.readTree(jdbc.queryForObject("SELECT conditions FROM patient_medical_histories WHERE patient_id = ?",
                String.class, patient)));
    }

    private JsonNode tree(MvcResult result) throws Exception {
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }

    /** Performs the request, expects the status, and returns the JSON the server answered. */
    private JsonNode read(RequestBuilder request, int expected) throws Exception {
        MvcResult result = mvc.perform(request).andReturn();
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString(StandardCharsets.UTF_8))
                .isEqualTo(expected);
        return tree(result);
    }

    private RequestBuilder saveRequest(MockHttpSession session, String patient, Map<String, Object> request) {
        return put(path(patient)).session(session).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(request));
    }

    private JsonNode save(MockHttpSession session, String patient, Map<String, Object> request, int expected)
            throws Exception {
        return read(saveRequest(session, patient, request), expected);
    }

    private int putStatus(MockHttpSession session, String patient, Map<String, Object> request) throws Exception {
        return mvc.perform(saveRequest(session, patient, request)).andReturn().getResponse().getStatus();
    }

    private Clinic clinic() throws Exception {
        String email = "interview" + (seed++) + "@example.test";
        var registered = registrations.register(new RegistrationService.Registration(email, TestAccounts.DOCTOR_PIN,
                "عيادة تجريبية", "Asia/Baghdad", "الدكتورة تجريبية"));
        MvcResult login = mvc.perform(post("/api/auth/login").with(csrf()).param("email", email)
                .param("password", TestAccounts.DOCTOR_PIN)).andReturn();
        assertThat(login.getResponse().getStatus()).isEqualTo(204);
        return new Clinic(registered.clinic().id(), email, (MockHttpSession) login.getRequest().getSession(false));
    }

    /** A signed-in member of the clinic on one of the doctor's templates. */
    private MockHttpSession member(Clinic clinic, PermissionTemplate template) throws Exception {
        String phone = TestAccounts.phone("member" + (seed++));
        staff.addMember(TestAccounts.find(clinics, jdbc, clinic.email()).orElseThrow(), new StaffService.NewMember(
                "موظف تجريبي", phone, TestAccounts.PIN, Role.SECRETARY, null, true, null, template));
        MvcResult login = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", phone)
                .param("password", TestAccounts.PIN)).andReturn();
        assertThat(login.getResponse().getStatus()).isEqualTo(204);
        return (MockHttpSession) login.getRequest().getSession(false);
    }

    private String patient(Clinic clinic, String sex) throws Exception {
        return read(post("/api/patients").session(clinic.doctor).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("name", "مريضة تجريبية", "phone", "0944000321", "sex", sex,
                        "birthDate", "1990-01-15"))), 201).path("id").asString();
    }

    private void book(Clinic clinic, String patient) throws Exception {
        assertThat(mvc.perform(post("/api/appointments").session(clinic.doctor).with(csrf())
                .header("Idempotency-Key", UUID.randomUUID().toString()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("patientId", patient, "arrivalAt", "2026-11-10T10:00:00+03:00"))))
                .andReturn().getResponse().getStatus()).isEqualTo(201);
    }

}
