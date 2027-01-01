package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.time.temporal.ChronoUnit;
import java.time.Instant;
import java.time.Duration;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.EnumSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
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
 * Prescriptions on real MySQL (C4): gap-free numbers per clinic (also under concurrent issues), idempotent issue by a
 * device-chosen id, cancellation, the paged list, the clinic's own medicine suggestions, the allergy warning (a text
 * match that never blocks and never names a sensitive condition), who may read and who may write, clinic isolation,
 * the audit events, and the sync feed.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class PrescriptionIntegrationTest {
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
        for (String table : List.of("sync_log", "login_throttle", "prescription_lines", "prescriptions",
                "prescription_counters", "clinic_phones", "diagnosis_form_history", "diagnosis_forms", "tooth_state_history",
                "tooth_states", "ledger_entries", "appointments", "audit_events", "patient_attachments",
                "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts")) {
            jdbc.update("DELETE FROM " + table);
        }
    }

    @Test
    void severalLinesKeepTheirOrderAndEachClinicNumbersFromOneWithoutGaps() throws Exception {
        Clinic first = clinic();
        Clinic second = clinic();
        String patient = patient(first);
        String key = UUID.randomUUID().toString();

        JsonNode issued = issue(first.doctor, patient, key, Map.of("lines", List.of(
                line("  Amoxicillin 500 mg ", "كبسولة", "كل ٨ ساعات", "٥ أيام", "بعد الأكل"),
                line("Ibuprofen 400 mg", null, "عند الألم", null, null),
                line("   Paracetamol", null, null, null, null)), "note", " مراجعة بعد خمسة أيام "), 201);
        assertThat(issued.path("id").asString()).isEqualTo(key);
        assertThat(issued.path("number").asLong()).isEqualTo(1);
        assertThat(issued.path("status").asString()).isEqualTo("ISSUED");
        assertThat(issued.path("note").asString()).isEqualTo("مراجعة بعد خمسة أيام");
        assertThat(issued.path("visitId").isNull()).isTrue();
        assertThat(issued.path("cancelledAt").isNull()).isTrue();
        assertThat(issued.path("warnings").isArray()).as("an issue always carries its warnings").isTrue();
        JsonNode lines = issued.path("lines");
        assertThat(lines).hasSize(3);
        assertThat(lines.get(0).path("medicine").asString()).isEqualTo("Amoxicillin 500 mg");
        assertThat(lines.get(0).path("dose").asString()).isEqualTo("كبسولة");
        assertThat(lines.get(0).path("duration").asString()).isEqualTo("٥ أيام");
        assertThat(lines.get(1).path("dose").isNull()).isTrue();
        assertThat(lines.get(2).path("medicine").asString()).isEqualTo("Paracetamol");

        assertThat(issue(first.doctor, patient, UUID.randomUUID().toString(), body(line("A", null, null, null, null)), 201)
                .path("number").asLong()).isEqualTo(2);
        assertThat(issue(second.doctor, patient(second), UUID.randomUUID().toString(),
                body(line("A", null, null, null, null)), 201).path("number").asLong())
                .as("another clinic has its own numbers").isEqualTo(1);

        // A request that fails before it is stored does not use a number.
        issue(first.doctor, patient, UUID.randomUUID().toString(), Map.of("lines", List.of()), 400);
        issue(first.doctor, patient, UUID.randomUUID().toString(), body(line("   ", null, null, null, null)), 400);
        issue(first.doctor, patient, UUID.randomUUID().toString(), body(line("x".repeat(121), null, null, null, null)), 400);
        issue(first.doctor, patient, UUID.randomUUID().toString(), Map.of("lines", java.util.Collections.nCopies(21,
                line("A", null, null, null, null))), 400);
        issue(first.doctor, patient, UUID.randomUUID().toString(), Map.of("lines", List.of(line("A", null, null, null, null)),
                "visitId", UUID.randomUUID().toString()), 404);
        assertThat(issue(first.doctor, patient, UUID.randomUUID().toString(), body(line("B", null, null, null, null)), 201)
                .path("number").asLong()).as("no gap after refused requests").isEqualTo(3);

        assertThat(jdbc.queryForList("SELECT target_id FROM audit_events WHERE action = 'PRESCRIPTION_ISSUED' "
                + "AND clinic_id = ? ORDER BY occurred_at", String.class, first.id())).hasSize(3).contains(key);
        assertThat(jdbc.queryForObject("SELECT last_number FROM prescription_counters WHERE clinic_id = ?", Long.class,
                first.id())).isEqualTo(3);
    }

    @Test
    void concurrentIssuesOfOneClinicGetDistinctNumbersWithoutGaps() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        int issues = 6;
        ExecutorService pool = Executors.newFixedThreadPool(issues);
        try {
            var futures = new ArrayList<Future<Long>>();
            for (int index = 0; index < issues; index++) {
                String key = UUID.randomUUID().toString();
                Callable<Long> task = () -> issue(clinic.doctor, patient, key, body(line("Amoxicillin", null, null, null, null)),
                        201).path("number").asLong();
                futures.add(pool.submit(task));
            }
            var numbers = new TreeSet<Long>();
            for (Future<Long> future : futures) numbers.add(future.get());
            assertThat(numbers).containsExactly(1L, 2L, 3L, 4L, 5L, 6L);
        } finally {
            pool.shutdownNow();
        }
        assertThat(jdbc.queryForObject("SELECT COUNT(DISTINCT number) FROM prescriptions WHERE clinic_id = ?", Long.class,
                clinic.id())).isEqualTo(issues);
    }

    @Test
    void theSameRequestAgainReturnsTheSamePrescriptionAndAnotherRequestWithThatIdIsAConflict() throws Exception {
        Clinic clinic = clinic();
        Clinic other = clinic();
        String patient = patient(clinic);
        String neighbour = patient(clinic);
        String key = UUID.randomUUID().toString();
        Map<String, Object> request = body(line("Amoxicillin 500", "كبسولة", null, null, null));
        JsonNode first = issue(clinic.doctor, patient, key, request, 201);

        // Spacing around the text does not make it another request.
        JsonNode again = issue(clinic.doctor, patient, key, body(line(" Amoxicillin 500 ", "كبسولة", null, null, null)), 201);
        assertThat(again.path("id").asString()).isEqualTo(first.path("id").asString());
        assertThat(again.path("number").asLong()).isEqualTo(1);
        assertThat(again.path("issuedAt").asString()).isEqualTo(first.path("issuedAt").asString());
        assertThat(count("prescriptions")).isEqualTo(1);
        assertThat(count("prescription_lines")).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = 'PRESCRIPTION_ISSUED'", Long.class))
                .as("a repeat is not a second issue").isEqualTo(1);
        assertThat(count("sync_log WHERE entity = 'PRESCRIPTION'")).isEqualTo(1);

        assertThat(issue(clinic.doctor, patient, key, body(line("Amoxicillin 500", "كبسولتان", null, null, null)), 409)
                .path("code").asString()).isEqualTo("IDEMPOTENCY_CONFLICT");
        assertThat(issue(clinic.doctor, patient, key, body(line("Amoxicillin 500", "كبسولة", null, null, null),
                line("Ibuprofen", null, null, null, null)), 409).path("code").asString()).isEqualTo("IDEMPOTENCY_CONFLICT");
        issue(clinic.doctor, neighbour, key, request, 409);
        issue(other.doctor, patient(other), key, request, 409);
        assertThat(count("prescriptions")).isEqualTo(1);
        assertThat(issue(clinic.doctor, patient, UUID.randomUUID().toString(), request, 201).path("number").asLong())
                .as("a conflict gives its number back").isEqualTo(2);

        // After a cancellation the same request still returns the stored prescription, now cancelled.
        cancel(clinic.doctor, patient, key, "خطأ", 200);
        JsonNode afterCancel = issue(clinic.doctor, patient, key, request, 201);
        assertThat(afterCancel.path("status").asString()).isEqualTo("CANCELLED");
        assertThat(count("prescriptions")).isEqualTo(2);
    }

    @Test
    void aCancellationNeedsAReasonKeepsTheNumberAndIsIdempotent() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String neighbour = patient(clinic);
        String id = UUID.randomUUID().toString();
        issue(clinic.doctor, patient, id, body(line("Amoxicillin", null, null, null, null)), 201);

        cancel(clinic.doctor, patient, id, null, 400);
        cancel(clinic.doctor, patient, id, "   ", 400);
        cancel(clinic.doctor, patient, id, "x".repeat(501), 400);
        cancel(clinic.doctor, neighbour, id, "خطأ", 404);
        assertThat(fetch(clinic.doctor, patient, id).path("status").asString()).isEqualTo("ISSUED");

        JsonNode cancelled = cancel(clinic.doctor, patient, id, "  كتب الدواء لمريض آخر ", 200);
        assertThat(cancelled.path("status").asString()).isEqualTo("CANCELLED");
        assertThat(cancelled.path("cancelReason").asString()).isEqualTo("كتب الدواء لمريض آخر");
        assertThat(cancelled.path("cancelledAt").isNull()).isFalse();
        assertThat(cancelled.path("cancelledBy").isNull()).isFalse();
        assertThat(cancelled.path("number").asLong()).isEqualTo(1);
        assertThat(cancelled.path("lines")).as("the lines stay").hasSize(1);
        assertThat(cancelled.has("warnings")).isFalse();

        JsonNode twice = cancel(clinic.doctor, patient, id, "سبب آخر", 200);
        assertThat(twice.path("cancelReason").asString()).as("the first reason is kept").isEqualTo("كتب الدواء لمريض آخر");
        assertThat(twice.path("cancelledAt").asString()).isEqualTo(cancelled.path("cancelledAt").asString());
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = 'PRESCRIPTION_CANCELLED' "
                + "AND target_id = ?", Long.class, id)).isEqualTo(1);
        assertThat(count("sync_log WHERE entity = 'PRESCRIPTION' AND entity_id = '" + id + "'")).as("issue and cancel").isEqualTo(2);

        assertThat(issue(clinic.doctor, patient, UUID.randomUUID().toString(), body(line("B", null, null, null, null)), 201)
                .path("number").asLong()).as("a cancelled number is never reused").isEqualTo(2);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = 'PRESCRIPTION_CANCELLED' "
                + "AND target_id = ? AND target_version = 0", Long.class, id)).isEqualTo(1);
    }

    @Test
    void thePatientsPrescriptionsAreListedNewestFirstInPagesAndOneIsReadByItsId() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String neighbour = patient(clinic);
        var ids = new ArrayList<String>();
        for (int index = 0; index < 5; index++) {
            ids.add(issue(clinic.doctor, patient, UUID.randomUUID().toString(),
                    body(line("Medicine " + index, null, null, null, null)), 201).path("id").asString());
        }
        issue(clinic.doctor, neighbour, UUID.randomUUID().toString(), body(line("Other", null, null, null, null)), 201);
        cancel(clinic.doctor, patient, ids.get(1), "خطأ", 200);

        JsonNode page0 = read(get(list(patient)).param("size", "2").session(clinic.doctor), 200);
        JsonNode page1 = read(get(list(patient)).param("size", "2").param("page", "1").session(clinic.doctor), 200);
        JsonNode page2 = read(get(list(patient)).param("size", "2").param("page", "2").session(clinic.doctor), 200);
        assertThat(numbers(page0)).as("newest first").containsExactly(5L, 4L);
        assertThat(numbers(page1)).containsExactly(3L, 2L);
        assertThat(numbers(page2)).containsExactly(1L);
        assertThat(read(get(list(patient)).param("size", "2").param("page", "3").session(clinic.doctor), 200)).isEmpty();
        JsonNode all = read(get(list(patient)).session(clinic.doctor), 200);
        assertThat(all).hasSize(5);
        assertThat(all.get(0).path("lines").get(0).path("medicine").asString()).isEqualTo("Medicine 4");
        assertThat(all.get(3).path("status").asString()).isEqualTo("CANCELLED");
        assertThat(all.get(0).has("warnings")).as("a read has warningCount, not warnings").isFalse();
        assertThat(all.get(0).path("warningCount").asInt()).isZero();
        read(get(list(patient)).param("size", "0").session(clinic.doctor), 400);
        read(get(list(patient)).param("size", "101").session(clinic.doctor), 400);
        assertThat(read(get(list(patient(clinic))).session(clinic.doctor), 200)).isEmpty();

        assertThat(fetch(clinic.doctor, patient, ids.get(2)).path("number").asLong()).isEqualTo(3);
        read(get(list(neighbour) + "/" + ids.get(2)).session(clinic.doctor), 404);
        read(get(list(patient) + "/" + UUID.randomUUID()).session(clinic.doctor), 404);
    }

    @Test
    void theSuggestionsAreTheClinicsOwnIssuedNamesMostUsedFirstAndFilteredWithoutDiacriticsOrDigitForms() throws Exception {
        Clinic clinic = clinic();
        Clinic other = clinic();
        String patient = patient(clinic);
        assertThat(read(get("/api/prescriptions/medicines").session(clinic.doctor), 200)).as("no bundled list").isEmpty();
        for (String name : List.of("Amoxicillin", "Amoxicillin", "Amoxicillin", "Co-Amoxiclav", "Co-Amoxiclav",
                "Co-Amoxiclav", "Co-Amoxiclav", "Paracetamol", "Paracetamol", "Ibuprofen", "أُموكسيسيلين ٥٠٠",
                "اموكسيسيلين 500")) {
            issue(clinic.doctor, patient, UUID.randomUUID().toString(), body(line(name, null, null, null, null)), 201);
        }
        String cancelled = UUID.randomUUID().toString();
        issue(clinic.doctor, patient, cancelled, body(line("Zinnat", null, null, null, null)), 201);
        cancel(clinic.doctor, patient, cancelled, "خطأ", 200);
        issue(other.doctor, patient(other), UUID.randomUUID().toString(), body(line("Amoxapine", null, null, null, null)), 201);

        List<String> all = suggest(clinic.doctor, null, null);
        assertThat(all).as("most used first; spellings that fold alike are one name; nothing cancelled or foreign")
                .hasSize(5).startsWith("Co-Amoxiclav", "Amoxicillin").endsWith("Ibuprofen")
                .doesNotContain("Zinnat", "Amoxapine");
        assertThat(suggest(clinic.doctor, "AMOX", null)).as("a word that starts with it counts as a prefix")
                .containsExactly("Co-Amoxiclav", "Amoxicillin");
        assertThat(suggest(clinic.doctor, "oxic", null)).as("contains only").containsExactly("Co-Amoxiclav", "Amoxicillin");
        assertThat(suggest(clinic.doctor, "i", null).get(0)).as("a prefix comes before a mere substring").isEqualTo("Ibuprofen");
        assertThat(suggest(clinic.doctor, "اموكسي", null)).as("hamza and diacritics are ignored").hasSize(1);
        assertThat(suggest(clinic.doctor, "500", null)).as("Arabic-Indic and ASCII digits are the same").hasSize(1);
        assertThat(suggest(clinic.doctor, "zzz", null)).isEmpty();
        assertThat(suggest(clinic.doctor, null, 2)).hasSize(2);
        read(get("/api/prescriptions/medicines").param("limit", "51").session(clinic.doctor), 400);
        assertThat(suggest(other.doctor, "amox", null)).containsExactly("Amoxapine");
    }

    @Test
    void anAllergyWarningIsATextMatchThatNeverBlocksAndNeverNamesASensitiveCondition() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        history(clinic.doctor, patient, List.of("HIV", "SYPHILIS", "HEPATITIS"), List.of(
                Map.of("class", "ALLERGY_PENICILLIN", "reaction", "RASH", "severity", "MILD"),
                Map.of("class", "ALLERGY_OTHER", "severity", "SEVERE", "note", "Ibuprofen / ديكلوفيناك")));
        Map<String, Object> request = body(line("Penicillin V 500", null, null, null, null),
                line("Amoxicillin 500", null, null, null, null), line("ibuprofen 400", null, null, null, null),
                line("Paracetamol", null, null, null, null), line("ديكلوفيناك ٥٠", null, null, null, null),
                line("ibu", null, null, null, null), line("ib", null, null, null, null));

        JsonNode check = read(post(list(patient) + "/check").session(clinic.doctor).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(request)), 200);
        assertThat(count("prescriptions")).as("a check saves nothing").isZero();
        assertThat(warningLines(check.path("warnings"))).containsExactly(0, 2, 4, 5);
        assertThat(check.path("warnings").get(0).path("allergy").path("class").asString()).isEqualTo("ALLERGY_PENICILLIN");
        assertThat(check.path("warnings").get(1).path("allergy").path("class").asString()).isEqualTo("ALLERGY_OTHER");
        assertThat(check.toString()).as("only an allergy is ever named").doesNotContain("HIV", "SYPHILIS", "HEPATITIS",
                "REVIEW_WITH_DOCTOR");

        // Issuing with warnings succeeds, returns them, and the audit event says how many were shown.
        String id = UUID.randomUUID().toString();
        JsonNode issued = issue(clinic.doctor, patient, id, request, 201);
        assertThat(warningLines(issued.path("warnings"))).containsExactly(0, 2, 4, 5);
        assertThat(issued.path("warningCount").asInt()).isEqualTo(4);
        assertThat(issued.toString()).doesNotContain("HIV", "SYPHILIS", "HEPATITIS");
        assertThat(jdbc.queryForObject("SELECT target_version FROM audit_events WHERE action = 'PRESCRIPTION_ISSUED' "
                + "AND target_id = ?", Long.class, id)).isEqualTo(4);
        assertThat(warningLines(issue(clinic.doctor, patient, id, request, 201).path("warnings"))).containsExactly(0, 2, 4, 5);
        assertThat(fetch(clinic.doctor, patient, id).path("warningCount").asInt()).isEqualTo(4);
        assertThat(read(get("/api/sync/snapshot").param("kind", "PRESCRIPTION").session(clinic.doctor), 200)
                .path("items").get(0).path("warningCount").asInt()).as("a device shows it too").isEqualTo(4);

        // A medicine that is named like a sensitive condition does not warn: only allergies are read.
        JsonNode named = read(post(list(patient) + "/check").session(clinic.doctor).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(body(
                        line("HIV", null, null, null, null), line("Hepatitis B", null, null, null, null)))), 200);
        assertThat(named.path("warnings")).isEmpty();

        // No allergy recorded, or a patient with no history at all: no warning and no error.
        String bare = patient(clinic);
        assertThat(read(post(list(bare) + "/check").session(clinic.doctor).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(request)), 200)
                .path("warnings")).isEmpty();

        // An allergy ticked on the checklist of an older history is matched by the substance its class names.
        String older = patient(clinic);
        history(clinic.doctor, older, List.of("ALLERGY_LATEX"), null);
        assertThat(warningLines(read(post(list(older) + "/check").session(clinic.doctor).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(body(
                        line("Latex gloves", null, null, null, null), line("Paracetamol", null, null, null, null)))), 200)
                .path("warnings"))).containsExactly(0);
    }

    @Test
    void aCallerWhoMayNotReadTheMedicalHistoryLearnsOnlyWhichLineMatched() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        history(clinic.doctor, patient, List.of("HIV"), List.of(Map.of("class", "ALLERGY_SULFA", "reaction", "RASH")));
        Map<String, Object> request = body(line("Sulfa drug", null, null, null, null));
        MockHttpSession withHistory = memberWith(clinic, EnumSet.of(Permission.PRESCRIPTIONS_WRITE, Permission.MEDICAL_READ));
        MockHttpSession withoutHistory = memberWith(clinic, EnumSet.of(Permission.PRESCRIPTIONS_WRITE));

        JsonNode seen = issue(withHistory, patient, UUID.randomUUID().toString(), request, 201);
        assertThat(seen.path("warnings").get(0).path("allergy").path("class").asString()).isEqualTo("ALLERGY_SULFA");
        JsonNode hidden = issue(withoutHistory, patient, UUID.randomUUID().toString(), request, 201);
        assertThat(hidden.path("warnings")).hasSize(1);
        assertThat(hidden.path("warnings").get(0).path("line").asInt()).isZero();
        assertThat(hidden.path("warnings").get(0).has("allergy")).isFalse();
        assertThat(hidden.toString()).doesNotContain("ALLERGY_SULFA", "RASH", "HIV");
    }

    @Test
    void theDoctorNurseSecretaryAndAGrantedSecretaryEachDoOnlyWhatTheirKeysAllow() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String id = UUID.randomUUID().toString();
        issue(clinic.doctor, patient, id, body(line("Amoxicillin", null, null, null, null)), 201);
        MockHttpSession nurse = member(clinic, PermissionTemplate.NURSE);
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY);
        MockHttpSession accountant = member(clinic, PermissionTemplate.ACCOUNTANT);
        MockHttpSession granted = memberWith(clinic, EnumSet.of(Permission.PATIENTS_READ, Permission.PRESCRIPTIONS_WRITE));
        Map<String, Object> request = body(line("Ibuprofen", null, null, null, null));
        long before = count("prescriptions");

        // The nurse reads and cannot write.
        assertThat(read(get(list(patient)).session(nurse), 200)).hasSize(1);
        assertThat(fetch(nurse, patient, id).path("number").asLong()).isEqualTo(1);
        issue(nurse, patient, UUID.randomUUID().toString(), request, 403);
        cancel(nurse, patient, id, "x", 403);
        read(post(list(patient) + "/check").session(nurse).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(request)), 403);
        read(get("/api/prescriptions/medicines").session(nurse), 403);

        // The secretary preset and the accountant hold neither key.
        for (MockHttpSession none : List.of(secretary, accountant)) {
            read(get(list(patient)).session(none), 403);
            read(get(list(patient) + "/" + id).session(none), 403);
            issue(none, patient, UUID.randomUUID().toString(), request, 403);
            cancel(none, patient, id, "x", 403);
            read(get("/api/prescriptions/medicines").session(none), 403);
        }
        assertThat(count("prescriptions")).as("a refused request changes nothing").isEqualTo(before);
        assertThat(fetch(clinic.doctor, patient, id).path("status").asString()).isEqualTo("ISSUED");

        // A secretary the doctor granted PRESCRIPTIONS_WRITE issues, checks, suggests, and cancels, and still cannot read.
        JsonNode byGranted = issue(granted, patient, UUID.randomUUID().toString(), request, 201);
        read(post(list(patient) + "/check").session(granted).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(request)), 200);
        assertThat(texts(read(get("/api/prescriptions/medicines").session(granted), 200))).contains("Amoxicillin", "Ibuprofen");
        read(get(list(patient)).session(granted), 403);
        cancel(granted, patient, byGranted.path("id").asString(), "خطأ", 200);
        assertThat(jdbc.queryForObject("SELECT issued_by <> ? FROM prescriptions WHERE id = ?", Boolean.class,
                jdbc.queryForObject("SELECT doctor_id FROM clinics WHERE id = ?", String.class, clinic.id()),
                byGranted.path("id").asString())).as("recorded as the secretary's own act").isTrue();
    }

    @Test
    void oneClinicNeverReadsCancelsOrNumbersAgainstAnotherClinicsPrescriptions() throws Exception {
        Clinic first = clinic();
        Clinic second = clinic();
        String patient = patient(first);
        String id = UUID.randomUUID().toString();
        issue(first.doctor, patient, id, body(line("Amoxicillin", null, null, null, null)), 201);
        String ownPatient = patient(second);

        read(get(list(patient)).session(second.doctor), 404);
        read(get(list(patient) + "/" + id).session(second.doctor), 404);
        cancel(second.doctor, patient, id, "خطأ", 404);
        issue(second.doctor, patient, UUID.randomUUID().toString(), body(line("A", null, null, null, null)), 404);
        read(post(list(patient) + "/check").session(second.doctor).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(body(line("A", null, null, null, null)))), 404);
        read(get(list(ownPatient) + "/" + id).session(second.doctor), 404);
        cancel(second.doctor, ownPatient, id, "خطأ", 404);
        assertThat(issue(second.doctor, ownPatient, id, body(line("Amoxicillin", null, null, null, null)), 409)
                .path("code").asString()).as("another clinic's id is not theirs to take").isEqualTo("IDEMPOTENCY_CONFLICT");
        assertThat(read(get("/api/prescriptions/medicines").session(second.doctor), 200)).isEmpty();
        assertThat(read(get("/api/sync/changes").session(second.doctor), 200).path("prescriptions")).isEmpty();
        assertThat(read(get("/api/sync/snapshot").param("kind", "PRESCRIPTION").session(second.doctor), 200).path("items"))
                .isEmpty();

        assertThat(issue(second.doctor, ownPatient, UUID.randomUUID().toString(), body(line("A", null, null, null, null)), 201)
                .path("number").asLong()).as("their numbers do not follow ours").isEqualTo(1);
        JsonNode mine = fetch(first.doctor, patient, id);
        assertThat(mine.path("status").asString()).isEqualTo("ISSUED");
        assertThat(mine.path("number").asLong()).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT last_number FROM prescription_counters WHERE clinic_id = ?", Long.class,
                first.id())).isEqualTo(1);
    }

    @Test
    void aVisitOfThePatientCanBeLinkedAndAnotherPatientsVisitCannot() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String neighbour = patient(clinic);
        String visit = visit(clinic.doctor, patient);
        String theirs = visit(clinic.doctor, neighbour);
        Map<String, Object> request = new LinkedHashMap<>(body(line("A", null, null, null, null)));
        request.put("visitId", visit);
        assertThat(issue(clinic.doctor, patient, UUID.randomUUID().toString(), request, 201).path("visitId").asString())
                .isEqualTo(visit);
        request.put("visitId", theirs);
        issue(clinic.doctor, patient, UUID.randomUUID().toString(), request, 404);
        assertThat(count("prescriptions")).isEqualTo(1);
    }

    @Test
    void theSyncFeedCarriesEachPrescriptionWithItsLinesToWhoMayReadThemAndNoOne() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String done = UUID.randomUUID().toString();
        String cancelled = UUID.randomUUID().toString();
        issue(clinic.doctor, patient, done, body(line("Amoxicillin", "كبسولة", null, null, null)), 201);
        issue(clinic.doctor, patient, cancelled, body(line("Ibuprofen", null, null, null, null)), 201);
        cancel(clinic.doctor, patient, cancelled, "خطأ", 200);
        MockHttpSession nurse = member(clinic, PermissionTemplate.NURSE);
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY);

        JsonNode changes = read(get("/api/sync/changes").param("after", "0").session(clinic.doctor), 200);
        assertThat(texts(changes.path("kinds"))).contains("PRESCRIPTION");
        assertThat(changes.path("prescriptions")).as("one item for each prescription").hasSize(2);
        JsonNode item = changes.path("prescriptions").get(0).path("id").asString().equals(done)
                ? changes.path("prescriptions").get(0) : changes.path("prescriptions").get(1);
        assertThat(item.path("patientId").asString()).isEqualTo(patient);
        assertThat(item.path("number").asLong()).isEqualTo(1);
        assertThat(item.path("lines").get(0).path("dose").asString()).isEqualTo("كبسولة");
        JsonNode gone = changes.path("prescriptions").get(0).path("id").asString().equals(cancelled)
                ? changes.path("prescriptions").get(0) : changes.path("prescriptions").get(1);
        assertThat(gone.path("status").asString()).isEqualTo("CANCELLED");
        assertThat(gone.path("cancelReason").asString()).isEqualTo("خطأ");

        JsonNode page = read(get("/api/sync/snapshot").param("kind", "PRESCRIPTION").session(nurse), 200);
        assertThat(page.path("items")).hasSize(2);
        JsonNode theirs = read(get("/api/sync/changes").param("after", "0").session(secretary), 200);
        assertThat(texts(theirs.path("kinds"))).doesNotContain("PRESCRIPTION");
        assertThat(theirs.has("prescriptions")).as("a kind the caller may not read is left out").isFalse();
        read(get("/api/sync/snapshot").param("kind", "PRESCRIPTION").session(secretary), 403);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action IN ('PRESCRIPTION_ISSUED', "
                + "'PRESCRIPTION_CANCELLED')", Long.class)).isEqualTo(3);
    }

    // ---- helpers ----

    private static String list(String patient) {
        return "/api/patients/" + patient + "/prescriptions";
    }

    private long count(String tableAndWhere) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + tableAndWhere, Long.class);
    }

    @Test
    void aPhoneNumbersWhatItWritesWithItsOwnCodeAndItsTimeIsKept() throws Exception {
        Clinic clinic = clinic();
        Clinic other = clinic();
        String patient = patient(clinic);
        String device = UUID.randomUUID().toString();
        assertThat(phone(clinic, device)).isEqualTo(1);
        assertThat(phone(clinic, UUID.randomUUID().toString())).isEqualTo(2);
        assertThat(phone(clinic, device)).isEqualTo(1);
        assertThat(phone(other, device)).as("a code belongs to one clinic").isEqualTo(1);

        String written = Instant.now().minus(Duration.ofDays(2)).truncatedTo(ChronoUnit.SECONDS).toString();
        var request = Map.<String, Object>of("lines", List.of(line("Paracetamol", null, null, null, null)),
                "phone", Map.of("code", 2, "number", 1), "issuedAt", written);
        String key = UUID.randomUUID().toString();
        JsonNode issued = issue(clinic.doctor(), patient, key, request, 201);
        assertThat(issued.path("phoneCode").asInt()).isEqualTo(2);
        assertThat(issued.path("phoneNumber").asInt()).isEqualTo(1);
        assertThat(issued.path("number").asLong()).isEqualTo(1);
        assertThat(issued.path("issuedAt").asString()).isEqualTo(written);
        assertThat(issue(clinic.doctor(), patient, key, request, 201).path("number").asLong()).isEqualTo(1);
        // The phone's number is taken once, and only by a phone of the clinic.
        issue(clinic.doctor(), patient, UUID.randomUUID().toString(), request, 409);
        issue(clinic.doctor(), patient, UUID.randomUUID().toString(), Map.of("lines", request.get("lines"),
                "phone", Map.of("code", 9, "number", 1)), 400);
    }

    private int phone(Clinic clinic, String device) throws Exception {
        return read(post("/api/phones").session(clinic.doctor()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("deviceId", device))), 200).path("code").asInt();
    }

    private static Map<String, Object> line(String medicine, String dose, String frequency, String duration, String note) {
        var line = new LinkedHashMap<String, Object>();
        line.put("medicine", medicine);
        if (dose != null) line.put("dose", dose);
        if (frequency != null) line.put("frequency", frequency);
        if (duration != null) line.put("duration", duration);
        if (note != null) line.put("note", note);
        return line;
    }

    @SafeVarargs
    private static Map<String, Object> body(Map<String, Object>... lines) {
        return Map.of("lines", List.of(lines));
    }

    private List<String> texts(JsonNode array) {
        var found = new ArrayList<String>();
        for (JsonNode item : array) found.add(item.asString());
        return found;
    }

    private List<Long> numbers(JsonNode array) {
        var found = new ArrayList<Long>();
        for (JsonNode item : array) found.add(item.path("number").asLong());
        return found;
    }

    private List<Integer> warningLines(JsonNode warnings) {
        var found = new ArrayList<Integer>();
        for (JsonNode warning : warnings) found.add(warning.path("line").asInt());
        return found;
    }

    private JsonNode read(RequestBuilder request, int expected) throws Exception {
        MvcResult result = mvc.perform(request).andReturn();
        String body = result.getResponse().getContentAsString(StandardCharsets.UTF_8);
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(expected);
        return body.isBlank() ? json.createObjectNode() : json.readTree(body);
    }

    private JsonNode issue(MockHttpSession session, String patient, String key, Map<String, Object> request, int expected)
            throws Exception {
        return read(post(list(patient)).session(session).with(csrf()).header("Idempotency-Key", key)
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(request)), expected);
    }

    private JsonNode cancel(MockHttpSession session, String patient, String id, String reason, int expected) throws Exception {
        var request = new LinkedHashMap<String, Object>();
        if (reason != null) request.put("reason", reason);
        return read(post(list(patient) + "/" + id + "/cancel").session(session).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(request)), expected);
    }

    private JsonNode fetch(MockHttpSession session, String patient, String id) throws Exception {
        return read(get(list(patient) + "/" + id).session(session), 200);
    }

    private List<String> suggest(MockHttpSession session, String typed, Integer limit) throws Exception {
        var request = get("/api/prescriptions/medicines").session(session);
        if (typed != null) request = request.param("q", typed);
        if (limit != null) request = request.param("limit", limit.toString());
        return texts(read(request, 200));
    }

    private void history(MockHttpSession doctor, String patient, List<String> conditions, List<Map<String, Object>> allergies)
            throws Exception {
        var request = new LinkedHashMap<String, Object>();
        request.put("conditions", conditions);
        if (allergies != null) request.put("allergies", allergies);
        request.put("version", 0);
        read(put("/api/patients/" + patient + "/medical-history").session(doctor).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(request)), 200);
    }

    private Clinic clinic() throws Exception {
        String email = "prescription" + (seed++) + "@example.test";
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
        return signIn(phone);
    }

    /** A staff member whose keys are exactly {@code permissions}, set by the doctor. */
    private MockHttpSession memberWith(Clinic clinic, Set<Permission> permissions) throws Exception {
        String phone = TestAccounts.phone("granted" + (seed++));
        var doctor = TestAccounts.find(clinics, jdbc, clinic.email()).orElseThrow();
        var member = staff.addMember(doctor, new StaffService.NewMember("موظف تجريبي", phone, TestAccounts.PIN,
                Role.SECRETARY, null, false));
        staff.setPermissions(doctor, member.id(), permissions);
        return signIn(phone);
    }

    private MockHttpSession signIn(String phone) throws Exception {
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
