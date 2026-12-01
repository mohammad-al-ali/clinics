package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.atLeastOnce;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.io.InputStream;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.lang.reflect.Modifier;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.EnumSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowCallbackHandler;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.RequestBuilder;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.util.ClassUtils;
import org.yaml.snakeyaml.LoaderOptions;
import org.yaml.snakeyaml.Yaml;
import org.yaml.snakeyaml.constructor.SafeConstructor;
import com.clinics.appointments.AppointmentService;
import com.clinics.assistant.AssistantModel;
import com.clinics.assistant.AssistantService;
import com.clinics.attachments.AttachmentService;
import com.clinics.dental.DentalVisitService;
import com.clinics.finance.LedgerService;
import com.clinics.identity.Actor;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.Permission;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import com.clinics.patients.MedicalHistoryService;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;
import com.clinics.statistics.StatisticsService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * Staff accounts and permissions (docs/STAFF_ACCESS.md) on real MySQL: who may call each operation
 * of the contract, that money and medical alerts never reach a caller without the permission, that
 * a change by the doctor applies on the member's next request, and that clinics stay isolated for
 * every kind of caller. The assistant's model is scripted.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "assistant.per-doctor-per-minute=200"})
@AutoConfigureMockMvc
class StaffAccessIntegrationTest {
    private static final String PASSWORD = "Synthetic-test-only-123!";
    private static final String ZONE = "Asia/Damascus";
    private static final String DOCTOR = "doctor";
    private static final String SECRETARY = "secretary";
    private static final String SECRETARY_WITH_FINANCE = "secretary with finance";
    private static final Set<String> EVERYONE = Set.of(DOCTOR, SECRETARY, SECRETARY_WITH_FINANCE);
    private static final Set<String> DOCTOR_ONLY = Set.of(DOCTOR);
    private static final Set<String> WITH_FINANCE = Set.of(DOCTOR, SECRETARY_WITH_FINANCE);

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired StaffService staff;
    @Autowired ClinicContext clinics;
    @Autowired PlatformTransactionManager transactions;
    @Autowired PatientService patientService;
    @Autowired MedicalHistoryService medicalHistoryService;
    @Autowired AppointmentService appointmentService;
    @Autowired DentalVisitService dentalVisitService;
    @Autowired AttachmentService attachmentService;
    @Autowired LedgerService ledgerService;
    @Autowired StatisticsService statisticsService;
    @Autowired AssistantService assistantService;
    @MockitoBean AssistantModel model;

    /** One signed-in person. {@code kind} is the matrix column the person is tested as. */
    private record Caller(String kind, String email, MockHttpSession session) {
        Caller as(String otherKind) {
            return new Caller(otherKind, email, session);
        }
    }

    /** A clinic with its doctor and one secretary on the preset. */
    private record Team(String clinicId, Caller doctor, Caller secretary, String secretaryMembership) {}

    /** Records of one clinic for one request, and the person making it. */
    private record Fixture(Caller caller, String patient, String appointment, String attachment, String entry) {}

    private interface Request {
        RequestBuilder build(Fixture fixture) throws Exception;
    }

    /** One operation of the contract: the status of an allowed call, who is allowed, and a valid request. */
    private record Operation(int success, Set<String> allowed, Request request) {}

    @BeforeEach
    void clearDisposableDatabase() throws Exception {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("ledger_entries", "appointments", "audit_events", "patient_attachments",
                "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts")) {
            jdbc.update("DELETE FROM " + table);
        }
        when(model.available()).thenReturn(true);
        when(model.acceptsAudio()).thenReturn(true);
        modelCalls("reply", "{\"heard\": \"مرحبا\", \"kind\": \"GREETING\"}");
    }

    // ---- The role x operation matrix ----

    /**
     * Every operation of openapi.yaml with who may call it. An operation added to the contract
     * without a line here fails {@link #theMatrixCoversEveryOperationOfTheContract}.
     */
    private Map<String, Operation> matrix() {
        var matrix = new LinkedHashMap<String, Operation>();
        String day = today().plusDays(3).toString();
        matrix.put("GET /api/auth/csrf", new Operation(200, EVERYONE, f -> get("/api/auth/csrf").session(f.caller().session())));
        matrix.put("POST /api/auth/register", new Operation(201, EVERYONE, f -> post("/api/auth/register")
                .session(f.caller().session()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(body(Map.of("email", UUID.randomUUID() + "@example.test", "password", PASSWORD,
                        "clinicName", "عيادة أخرى", "timezone", ZONE)))));
        matrix.put("POST /api/auth/login", new Operation(204, EVERYONE, f -> post("/api/auth/login").with(csrf())
                .param("email", f.caller().email()).param("password", PASSWORD)));
        matrix.put("POST /api/auth/logout", new Operation(204, EVERYONE,
                f -> post("/api/auth/logout").session(login(f.caller().email())).with(csrf())));
        matrix.put("GET /api/auth/me", new Operation(200, EVERYONE, f -> get("/api/auth/me").session(f.caller().session())));

        matrix.put("GET /api/patients", new Operation(200, EVERYONE, f -> get("/api/patients").session(f.caller().session())));
        matrix.put("POST /api/patients", new Operation(201, EVERYONE, f -> write(post("/api/patients"), f,
                Map.of("name", "مريضة جديدة", "phone", "0944000222", "sex", "FEMALE", "birthDate", "1990-01-15"))));
        matrix.put("GET /api/patients/{id}", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient()).session(f.caller().session())));
        matrix.put("PUT /api/patients/{id}", new Operation(200, EVERYONE, f -> write(put("/api/patients/" + f.patient()), f,
                Map.of("name", "اسم معدّل", "phone", "0944000333", "sex", "FEMALE", "birthDate", "1990-01-15", "version", 0))));
        matrix.put("GET /api/patients/{id}/medical-history", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient() + "/medical-history").session(f.caller().session())));
        matrix.put("PUT /api/patients/{id}/medical-history", new Operation(200, DOCTOR_ONLY,
                f -> write(put("/api/patients/" + f.patient() + "/medical-history"), f,
                        Map.of("conditions", List.of("DIABETES"), "version", 0))));

        matrix.put("GET /api/appointments", new Operation(200, EVERYONE,
                f -> get("/api/appointments").param("date", day).session(f.caller().session())));
        matrix.put("POST /api/appointments", new Operation(201, EVERYONE, f -> write(post("/api/appointments"), f,
                Map.of("patientId", f.patient(), "arrivalAt", day + "T12:00:00+03:00"))
                .header("Idempotency-Key", UUID.randomUUID().toString())));
        matrix.put("GET /api/patients/{id}/appointments", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient() + "/appointments").session(f.caller().session())));
        matrix.put("GET /api/appointments/{id}", new Operation(200, EVERYONE,
                f -> get("/api/appointments/" + f.appointment()).session(f.caller().session())));
        matrix.put("PUT /api/appointments/{id}/schedule", new Operation(200, EVERYONE,
                f -> write(put("/api/appointments/" + f.appointment() + "/schedule"), f,
                        Map.of("arrivalAt", day + "T13:00:00+03:00", "version", 0))));
        matrix.put("PATCH /api/appointments/{id}/status", new Operation(200, EVERYONE,
                f -> write(patch("/api/appointments/" + f.appointment() + "/status"), f,
                        Map.of("status", "CANCELLED", "version", 0))));

        matrix.put("POST /api/patients/{id}/attachments", new Operation(201, DOCTOR_ONLY,
                f -> multipart("/api/patients/" + f.patient() + "/attachments").file(pdf())
                        .session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/patients/{id}/attachments", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient() + "/attachments").session(f.caller().session())));
        matrix.put("GET /api/patients/{id}/attachments/{attachmentId}", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient() + "/attachments/" + f.attachment()).session(f.caller().session())));

        matrix.put("POST /api/patients/{id}/visits", new Operation(201, DOCTOR_ONLY,
                f -> write(post("/api/patients/" + f.patient() + "/visits"), f,
                        Map.of("occurredAt", today().minusDays(1) + "T10:00:00+03:00", "notes", "فحص"))));
        matrix.put("GET /api/patients/{id}/visits", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient() + "/visits").session(f.caller().session())));

        matrix.put("POST /api/patients/{id}/payments", new Operation(201, WITH_FINANCE,
                f -> write(post("/api/patients/" + f.patient() + "/payments"), f, Map.of("amount", "5", "currency", "USD"))
                        .header("Idempotency-Key", UUID.randomUUID().toString())));
        matrix.put("POST /api/patients/{id}/charges", new Operation(201, WITH_FINANCE,
                f -> write(post("/api/patients/" + f.patient() + "/charges"), f, Map.of("amount", "5", "currency", "USD"))
                        .header("Idempotency-Key", UUID.randomUUID().toString())));
        matrix.put("GET /api/patients/{id}/ledger", new Operation(200, WITH_FINANCE,
                f -> get("/api/patients/" + f.patient() + "/ledger").session(f.caller().session())));
        matrix.put("POST /api/patients/{id}/ledger/{entryId}/reversal", new Operation(201, WITH_FINANCE,
                f -> write(post("/api/patients/" + f.patient() + "/ledger/" + f.entry() + "/reversal"), f,
                        Map.of("reason", "خطأ"))));
        matrix.put("GET /api/patients/{id}/balance", new Operation(200, WITH_FINANCE,
                f -> get("/api/patients/" + f.patient() + "/balance").session(f.caller().session())));

        matrix.put("GET /api/statistics/activity", new Operation(200, EVERYONE, f -> get("/api/statistics/activity")
                .param("from", today().toString()).param("to", today().toString()).session(f.caller().session())));

        matrix.put("GET /api/assistant/capabilities", new Operation(200, EVERYONE,
                f -> get("/api/assistant/capabilities").session(f.caller().session())));
        matrix.put("POST /api/assistant/drafts", new Operation(200, EVERYONE, f -> write(post("/api/assistant/drafts"), f,
                Map.of("requestId", UUID.randomUUID().toString(), "transcript", "مواعيد اليوم",
                        "context", Map.of("screen", "TODAY")))));
        matrix.put("POST /api/assistant/drafts/audio", new Operation(200, EVERYONE,
                f -> multipart("/api/assistant/drafts/audio")
                        .file(new MockMultipartFile("audio", "clip.wav", "audio/wav", oneSecondOfSilence()))
                        .file(new MockMultipartFile("request", "", "application/json", body(Map.of(
                                "requestId", UUID.randomUUID().toString(), "context", Map.of("screen", "TODAY")))))
                        .session(f.caller().session()).with(csrf())));
        matrix.put("POST /api/assistant/answers", new Operation(200, EVERYONE, f -> write(post("/api/assistant/answers"), f,
                Map.of("requestId", UUID.randomUUID().toString(), "question", Map.of("metric", "NEXT_APPOINTMENT"),
                        "patientId", f.patient()))));
        return matrix;
    }

    @Test
    @SuppressWarnings("unchecked")
    void theMatrixCoversEveryOperationOfTheContract() throws Exception {
        Map<String, Object> specification;
        try (InputStream input = Files.newInputStream(Path.of("openapi.yaml"))) {
            specification = new Yaml(new SafeConstructor(new LoaderOptions())).load(input);
        }
        var contract = new TreeSet<String>();
        ((Map<String, Map<String, Object>>) specification.get("paths")).forEach((path, operations) -> operations.keySet()
                .stream().filter(Set.of("get", "post", "put", "patch", "delete", "head", "options")::contains)
                .forEach(method -> contract.add(method.toUpperCase(java.util.Locale.ROOT) + " " + path)));
        assertThat(contract).as("openapi.yaml operations").isNotEmpty();
        assertThat(new TreeSet<>(matrix().keySet()))
                .as("Every operation of openapi.yaml needs an expected result for the doctor, the secretary preset, "
                        + "and a secretary with finance; and the matrix names no operation the contract lacks")
                .isEqualTo(contract);
        matrix().values().forEach(operation -> assertThat(operation.allowed()).contains(DOCTOR));
    }

    /**
     * The same secretary and the same session run the matrix twice: on the preset, and after the
     * doctor granted the two finance keys. The grant must open the finance operations and nothing else.
     */
    @Test
    void everyOperationIsAllowedOrRefusedAsTheMatrixSaysForTheDoctorTheSecretaryAndASecretaryWithFinance()
            throws Exception {
        Team team = team("matrix");
        var failures = new ArrayList<String>();
        runMatrix(team, team.doctor(), failures);
        runMatrix(team, team.secretary(), failures);
        grant(team, Permission.FINANCE_READ, Permission.FINANCE_WRITE);
        runMatrix(team, team.secretary().as(SECRETARY_WITH_FINANCE), failures);
        assertThat(failures).as("operations whose result differs from the matrix").isEmpty();
    }

    private void runMatrix(Team team, Caller caller, List<String> failures) throws Exception {
        for (var entry : matrix().entrySet()) {
            Operation operation = entry.getValue();
            Fixture fixture = fixture(team, caller);
            boolean allowed = operation.allowed().contains(caller.kind());
            RequestBuilder request = operation.request().build(fixture);
            Map<String, Long> before = allowed ? null : checksums();
            MvcResult result = mvc.perform(request).andReturn();
            int status = result.getResponse().getStatus();
            String label = entry.getKey() + " as " + caller.kind();
            if (allowed) {
                if (status != operation.success()) failures.add(label + ": expected " + operation.success() + ", got " + status);
                continue;
            }
            if (status != 403 || !"ACCESS_DENIED".equals(body(result).path("code").asString(""))) {
                failures.add(label + ": expected 403 ACCESS_DENIED, got " + status);
            }
            if (!checksums().equals(before)) failures.add(label + ": a refused request changed stored data");
        }
    }

    // ---- No money without FINANCE_READ ----

    @Test
    void aSecretaryNeverReceivesAFeeABalanceALedgerRowOrACollectedTotal() throws Exception {
        Team team = team("money");
        Caller doctor = team.doctor();
        Caller secretary = team.secretary();
        String leila = patient(doctor, "ليلى حسن", "0944000111");
        charge(doctor, leila, "77777", "SYP");
        pay(doctor, leila, "33333", "SYP");
        expect(201, write(post("/api/patients/" + leila + "/visits"), doctor, Map.of(
                "occurredAt", today().minusDays(1) + "T08:00:00+03:00", "notes", "حشوة",
                "fee", Map.of("amount", "61.37", "currency", "USD"))));
        String appointment = book(doctor, leila, today().plusDays(2) + "T10:00:00+03:00");
        String day = today().plusDays(2).toString();

        // The doctor sees the money, so its absence below is the permission and not missing data.
        String ownerStatistics = text(expect(200, statistics(doctor)));
        assertThat(ownerStatistics).contains("\"collected\"", "33333.00");
        assertThat(text(expect(200, get("/api/patients/" + leila + "/balance").session(doctor.session()))))
                .contains("44444.00", "61.37");

        var seen = new ArrayList<String>();
        for (MockHttpServletRequestBuilder read : List.of(
                get("/api/auth/me"), get("/api/patients"), get("/api/patients").param("q", "ليلى"),
                get("/api/patients/" + leila), get("/api/patients/" + leila + "/medical-history"),
                get("/api/patients/" + leila + "/visits"), get("/api/patients/" + leila + "/appointments"),
                get("/api/patients/" + leila + "/attachments"), get("/api/appointments").param("date", day),
                get("/api/appointments/" + appointment), get("/api/assistant/capabilities"), statistics(secretary))) {
            seen.add(text(expect(200, read.session(secretary.session()))));
        }
        seen.add(text(expect(200, write(put("/api/patients/" + leila), secretary, Map.of("name", "ليلى حسن",
                "phone", "0944000111", "sex", "FEMALE", "birthDate", "1990-01-15", "version", 0)))));
        seen.add(text(expect(200, write(put("/api/appointments/" + appointment + "/schedule"), secretary,
                Map.of("arrivalAt", today().plusDays(2) + "T11:00:00+03:00", "version", 0)))));

        // Statistics keep their counts and leave the money out, rather than showing zero.
        JsonNode statistics = body(expect(200, statistics(secretary)));
        assertThat(statistics.path("completedVisits").asInt()).isEqualTo(1);
        assertThat(statistics.path("newPatients").asInt()).isEqualTo(1);
        assertThat(statistics.has("collected")).isFalse();

        // The finance routes themselves are closed.
        for (String path : List.of("/balance", "/ledger")) {
            seen.add(text(expect(403, get("/api/patients/" + leila + path).session(secretary.session()))));
        }
        seen.add(text(expect(403, write(post("/api/patients/" + leila + "/payments"), secretary,
                Map.of("amount", "5", "currency", "USD")).header("Idempotency-Key", UUID.randomUUID().toString()))));

        // The assistant: finance functions are not offered to the model, and asking for them is refused.
        JsonNode help = body(expect(200, get("/api/assistant/capabilities").session(secretary.session()))).path("help");
        assertThat(titles(help)).contains("حجز موعد", "أسئلة عن العيادة").doesNotContain("تسجيل دفعة", "تسجيل زيارة");
        assertThat(titles(body(expect(200, get("/api/assistant/capabilities").session(doctor.session()))).path("help")))
                .contains("تسجيل دفعة", "تسجيل زيارة");

        modelCalls("record_payment", "{\"heard\": \"ليلى حسن دفعت خمسين ألف ليرة\", \"patient_name\": \"ليلى حسن\", "
                + "\"amount\": \"50000\", \"currency\": \"SYP\"}");
        JsonNode payment = body(expect(200, ask(secretary, "ليلى حسن دفعت خمسين ألف ليرة", null)));
        assertThat(payment.path("status").asString()).isEqualTo("ANSWER");
        assertThat(payment.path("answer").path("kind").asString()).isEqualTo("OUT_OF_SCOPE");
        assertThat(payment.has("draft")).isFalse();
        assertThat(titles(payment.path("answer").path("items"))).doesNotContain("تسجيل دفعة");
        seen.add(payment.toString());
        AssistantModel.Request offered = lastRequest();
        assertThat(offered.tools()).extracting(AssistantModel.Tool::name)
                .contains("answer_clinic_question", "open_patient").doesNotContain("record_payment", "record_visit");
        assertThat(json.writeValueAsString(offered.tools())).doesNotContain("PATIENT_BALANCE", "fee_amount", "باقي عل");

        modelCalls("answer_clinic_question", "{\"heard\": \"كم باقي على ليلى حسن\", \"metric\": \"PATIENT_BALANCE\", "
                + "\"patient_name\": \"ليلى حسن\"}");
        JsonNode balance = body(expect(200, ask(secretary, "كم باقي على ليلى حسن", null)));
        assertThat(balance.path("answer").path("kind").asString()).isEqualTo("OUT_OF_SCOPE");
        seen.add(balance.toString());

        // The client sending the balance question back, and a pinned payment, never reach the model.
        org.mockito.Mockito.clearInvocations(model);
        JsonNode sentBack = body(expect(200, write(post("/api/assistant/answers"), secretary, Map.of("requestId",
                UUID.randomUUID().toString(), "question", Map.of("metric", "PATIENT_BALANCE"), "patientId", leila))));
        assertThat(sentBack.path("answer").path("kind").asString()).isEqualTo("OUT_OF_SCOPE");
        seen.add(sentBack.toString());
        JsonNode pinned = body(expect(200, ask(secretary, "خمسين ألف ليرة من ليلى حسن", "record_payment")));
        assertThat(pinned.path("answer").path("kind").asString()).isEqualTo("OUT_OF_SCOPE");
        assertThat(pinned.has("draft")).isFalse();
        seen.add(pinned.toString());
        verify(model, never()).decide(any());

        // Every other question still answers, without money in it.
        for (String metric : List.of("APPOINTMENTS", "NEXT_APPOINTMENT", "LAST_VISIT", "VISIT_COUNT", "PATIENT_COUNT",
                "PATIENT_ALERTS")) {
            JsonNode answer = body(expect(200, write(post("/api/assistant/answers"), secretary, Map.of("requestId",
                    UUID.randomUUID().toString(), "question", Map.of("metric", metric), "patientId", leila))));
            assertThat(answer.path("answer").path("kind").asString()).as(metric).isEqualTo("DATA");
            seen.add(answer.toString());
        }

        // A secretary who may record visits, but not money, gets a visit draft without the fee that was said.
        grant(team, Permission.VISITS_WRITE);
        modelCalls("record_visit", "{\"heard\": \"سجل زيارة لليلى حسن حشوة والأجرة مية دولار\", \"patient_name\": "
                + "\"ليلى حسن\", \"procedures\": [\"FILLING:46\"], \"fee_amount\": \"100\", \"fee_currency\": \"USD\"}");
        JsonNode visit = body(expect(200, ask(secretary, "سجل زيارة لليلى حسن حشوة والأجرة مية دولار", null)));
        assertThat(visit.path("draft").path("target").asString()).isEqualTo("VISIT_CREATE");
        assertThat(visit.path("draft").path("fields").path("procedures").asString()).isEqualTo("FILLING:46");
        assertThat(visit.path("draft").path("fields").has("amount")).isFalse();
        assertThat(visit.path("draft").path("fields").has("currency")).isFalse();
        seen.add(visit.toString());
        var visitTool = lastRequest().tools().stream().filter(tool -> tool.name().equals("record_visit")).findFirst()
                .orElseThrow();
        assertThat(visitTool.parameters().path("properties").has("procedures")).isTrue();
        assertThat(visitTool.parameters().path("properties").has("fee_amount")).isFalse();
        assertThat(visitTool.parameters().path("properties").has("fee_currency")).isFalse();
        // Saving a visit with a fee is refused whole; the same visit without the fee is saved.
        long visits = count("dental_visits");
        seen.add(text(expect(403, write(post("/api/patients/" + leila + "/visits"), secretary, Map.of("occurredAt",
                today().minusDays(1) + "T09:00:00+03:00", "notes", "فحص", "fee", Map.of("amount", "9", "currency", "USD"))))));
        assertThat(count("dental_visits")).isEqualTo(visits);
        seen.add(text(expect(201, write(post("/api/patients/" + leila + "/visits"), secretary,
                Map.of("occurredAt", today().minusDays(1) + "T09:00:00+03:00", "notes", "فحص")))));
        seen.add(text(expect(200, get("/api/patients/" + leila + "/visits").session(secretary.session()))));

        assertThat(seen).hasSizeGreaterThan(25).allSatisfy(response -> assertThat(response).doesNotContain(
                "77777", "77,777", "33333", "33,333", "44444", "44,444", "61.37", "50000", "\"collected\"", "\"balance\"",
                "\"amount\"", "\"currency\"", "\"fee\"", "ل.س"));
    }

    @Test
    void grantingFinanceOpensTheMoneyAndRemovingItClosesItOnTheNextRequest() throws Exception {
        Team team = team("grant");
        Caller doctor = team.doctor();
        Caller secretary = team.secretary();
        String leila = patient(doctor, "ليلى حسن", "0944000111");
        charge(doctor, leila, "77777", "SYP");
        pay(doctor, leila, "33333", "SYP");
        String balancePath = "/api/patients/" + leila + "/balance";
        expect(403, get(balancePath).session(secretary.session()));

        // Reading only: the balance, the ledger, the collected total, and the assistant's balance answer open.
        grant(team, Permission.FINANCE_READ);
        assertThat(text(expect(200, get(balancePath).session(secretary.session())))).contains("44444.00");
        assertThat(body(expect(200, get("/api/patients/" + leila + "/ledger").session(secretary.session())))).hasSize(2);
        assertThat(text(expect(200, statistics(secretary)))).contains("\"collected\"", "33333.00");
        modelCalls("answer_clinic_question", "{\"heard\": \"كم باقي على ليلى حسن\", \"metric\": \"PATIENT_BALANCE\", "
                + "\"patient_name\": \"ليلى حسن\"}");
        assertThat(body(expect(200, ask(secretary, "كم باقي على ليلى حسن", null))).path("answer").path("text").asString())
                .isEqualTo("ليلى حسن: ليرة سورية عليه 44,444 ل.س.");
        assertThat(json.writeValueAsString(lastRequest().tools())).contains("PATIENT_BALANCE").doesNotContain("record_payment");
        // Recording stays closed: reading money is not permission to change it.
        expect(403, write(post("/api/patients/" + leila + "/payments"), secretary, Map.of("amount", "5", "currency", "USD"))
                .header("Idempotency-Key", UUID.randomUUID().toString()));
        assertThat(titles(body(expect(200, get("/api/assistant/capabilities").session(secretary.session()))).path("help")))
                .doesNotContain("تسجيل دفعة");

        // Writing too: a payment is recorded under the secretary's own account, and the assistant prepares one.
        grant(team, Permission.FINANCE_READ, Permission.FINANCE_WRITE);
        String entry = body(expect(201, write(post("/api/patients/" + leila + "/payments"), secretary,
                Map.of("amount", "4444", "currency", "SYP")).header("Idempotency-Key", UUID.randomUUID().toString())))
                .path("id").asString();
        String secretaryAccount = clinics.find(secretary.email()).orElseThrow().accountId();
        assertThat(jdbc.queryForObject("SELECT created_by FROM ledger_entries WHERE id = ?", String.class, entry))
                .isEqualTo(secretaryAccount).isNotEqualTo(clinics.find(doctor.email()).orElseThrow().accountId());
        assertThat(jdbc.queryForObject("SELECT actor_account_id FROM audit_events WHERE target_id = ? AND action = "
                + "'PAYMENT_RECORDED'", String.class, entry)).isEqualTo(secretaryAccount);
        modelCalls("record_payment", "{\"heard\": \"ليلى حسن دفعت خمسين ألف ليرة\", \"patient_name\": \"ليلى حسن\", "
                + "\"amount\": \"50000\", \"currency\": \"SYP\"}");
        JsonNode draft = body(expect(200, ask(secretary, "ليلى حسن دفعت خمسين ألف ليرة", null))).path("draft");
        assertThat(draft.path("target").asString()).isEqualTo("PAYMENT_CREATE");
        assertThat(draft.path("fields").path("amount").asString()).isEqualTo("50000.00");
        assertThat(lastRequest().tools()).extracting(AssistantModel.Tool::name).contains("record_payment");
        JsonNode me = body(expect(200, get("/api/auth/me").session(secretary.session())));
        assertThat(names(me.path("permissions"))).contains("FINANCE_READ", "FINANCE_WRITE").doesNotContain("STAFF_MANAGE");

        // The doctor takes the keys back: the same session is refused on its very next request.
        grant(team);
        expect(403, get(balancePath).session(secretary.session()));
        expect(403, get("/api/patients/" + leila + "/ledger").session(secretary.session()));
        expect(403, write(post("/api/patients/" + leila + "/payments"), secretary, Map.of("amount", "5", "currency", "USD"))
                .header("Idempotency-Key", UUID.randomUUID().toString()));
        expect(403, write(post("/api/patients/" + leila + "/ledger/" + entry + "/reversal"), secretary, Map.of()));
        assertThat(body(expect(200, statistics(secretary))).has("collected")).isFalse();
        assertThat(body(expect(200, ask(secretary, "ليلى حسن دفعت خمسين ألف ليرة", null))).path("answer").path("kind")
                .asString()).isEqualTo("OUT_OF_SCOPE");
        assertThat(names(body(expect(200, get("/api/auth/me").session(secretary.session()))).path("permissions")))
                .doesNotContain("FINANCE_READ", "FINANCE_WRITE");
    }

    // ---- Changes apply on the next request ----

    @Test
    void aRemovedPermissionAppliesOnTheNextRequestAndADisabledOrRemovedMemberIsRejected() throws Exception {
        Team team = team("next");
        Caller secretary = team.secretary();
        String patient = patient(team.doctor(), "مريضة", "0944000111");
        var update = Map.of("name", "مريضة", "phone", "0944000112", "sex", "FEMALE", "birthDate", "1990-01-15", "version", 0);

        // Who the caller is: the doctor holds every key; the secretary holds the preset.
        JsonNode doctorMe = body(expect(200, get("/api/auth/me").session(team.doctor().session())));
        assertThat(doctorMe.path("role").asString()).isEqualTo("DOCTOR");
        assertThat(doctorMe.path("accountId").asString()).isEqualTo(doctorMe.path("doctorId").asString());
        assertThat(doctorMe.has("jobTitle")).isFalse();
        assertThat(names(doctorMe.path("permissions"))).containsExactlyElementsOf(
                EnumSet.allOf(Permission.class).stream().map(Enum::name).toList());
        JsonNode me = body(expect(200, get("/api/auth/me").session(secretary.session())));
        assertThat(me.path("id").asString()).isEqualTo(team.clinicId());
        assertThat(me.path("role").asString()).isEqualTo("SECRETARY");
        assertThat(me.path("jobTitle").asString()).isEqualTo("سكرتيرة");
        assertThat(me.path("doctorId").asString()).isEqualTo(doctorMe.path("accountId").asString())
                .isNotEqualTo(me.path("accountId").asString());
        assertThat(names(me.path("permissions"))).containsExactly("PATIENTS_READ", "PATIENTS_WRITE", "APPOINTMENTS_READ",
                "APPOINTMENTS_WRITE", "MEDICAL_READ", "VISITS_READ", "FILES_READ", "STATISTICS_READ", "ASSISTANT_USE");

        expect(200, write(put("/api/patients/" + patient), secretary, update));
        var withoutWriting = EnumSet.copyOf(Role.SECRETARY.preset());
        withoutWriting.remove(Permission.PATIENTS_WRITE);
        staff.setPermissions(actor(team.doctor()), team.secretaryMembership(), withoutWriting);
        MvcResult refused = expect(403, write(put("/api/patients/" + patient), secretary,
                Map.of("name", "مريضة", "phone", "0944000113", "sex", "FEMALE", "birthDate", "1990-01-15", "version", 1)));
        assertThat(body(refused).path("code").asString()).isEqualTo("ACCESS_DENIED");
        expect(200, get("/api/patients/" + patient).session(secretary.session()));
        assertThat(names(body(expect(200, get("/api/auth/me").session(secretary.session()))).path("permissions")))
                .doesNotContain("PATIENTS_WRITE").contains("PATIENTS_READ");

        // Disabled: the open session stops with 401, signing in again fails, and the doctor is unaffected.
        staff.disable(actor(team.doctor()), team.secretaryMembership());
        MvcResult stopped = expect(401, get("/api/patients/" + patient).session(secretary.session()));
        assertThat(body(stopped).path("code").asString()).isEqualTo("AUTHENTICATION_REQUIRED");
        assertThat(secretary.session().isInvalid()).isTrue();
        MvcResult signIn = expect(401, post("/api/auth/login").with(csrf()).param("email", secretary.email())
                .param("password", PASSWORD));
        assertThat(body(signIn).path("code").asString()).isEqualTo("INVALID_CREDENTIALS");
        expect(200, get("/api/patients/" + patient).session(team.doctor().session()));

        // Removed altogether: the same.
        Team other = team("removed");
        expect(200, get("/api/patients").session(other.secretary().session()));
        jdbc.update("DELETE FROM membership_permissions WHERE membership_id = ?", other.secretaryMembership());
        jdbc.update("DELETE FROM clinic_memberships WHERE id = ?", other.secretaryMembership());
        expect(401, get("/api/patients").session(other.secretary().session()));
        // Every route of the API checks it, including one whose controller reads no clinic data.
        expect(200, get("/api/assistant/capabilities").session(other.doctor().session()));
        jdbc.update("DELETE FROM clinic_memberships WHERE clinic_id = ?", other.clinicId());
        expect(401, get("/api/assistant/capabilities").session(other.doctor().session()));
    }

    /**
     * Exactly one clinic is resolved for now. An account that somehow holds two active memberships
     * is refused rather than placed in one of them (fail closed), until choosing a clinic exists.
     */
    @Test
    void anAccountWithSeveralActiveMembershipsIsRefusedRatherThanPlacedInOneOfThem() throws Exception {
        Team first = team("several-a");
        Team second = team("several-b");
        String account = actor(first.secretary()).accountId();
        expect(200, get("/api/patients").session(first.secretary().session()));

        // The schema allows it: memberships are unique per clinic and account, not per account.
        String extra = UUID.randomUUID().toString();
        jdbc.update("INSERT INTO clinic_memberships (id, clinic_id, account_id, role, status, created_at) "
                + "VALUES (?, ?, ?, 'SECRETARY', 'ACTIVE', NOW(6))", extra, second.clinicId(), account);
        assertThat(clinics.find(first.secretary().email())).isEmpty();
        expect(401, get("/api/patients").session(first.secretary().session()));
        expect(401, post("/api/auth/login").with(csrf()).param("email", first.secretary().email())
                .param("password", PASSWORD));

        // A disabled second membership does not count; the account works in its one active clinic again.
        jdbc.update("UPDATE clinic_memberships SET status = 'DISABLED' WHERE id = ?", extra);
        MockHttpSession again = login(first.secretary().email());
        assertThat(body(expect(200, get("/api/auth/me").session(again))).path("id").asString()).isEqualTo(first.clinicId());
    }

    // ---- Medical alerts ----

    @Test
    void medicalAlertsReachOnlyACallerWithMedicalRead() throws Exception {
        Team team = team("alerts");
        Caller doctor = team.doctor();
        Caller secretary = team.secretary();
        String patient = patient(doctor, "ليلى حسن", "0944000111");
        expect(200, write(put("/api/patients/" + patient + "/medical-history"), doctor,
                Map.of("conditions", List.of("ANTICOAGULANT", "DIABETES"), "version", 0)));
        String day = today().plusDays(2).toString();
        String appointment = book(doctor, patient, day + "T10:00:00+03:00");
        List<MockHttpServletRequestBuilder> reads = List.of(get("/api/patients"), get("/api/patients/" + patient),
                get("/api/appointments").param("date", day), get("/api/appointments/" + appointment),
                get("/api/patients/" + patient + "/appointments"));

        // The preset reads the medical record, so the secretary sees the alerts as the doctor does.
        for (MockHttpServletRequestBuilder read : reads) {
            assertThat(text(expect(200, read.session(secretary.session())))).contains("ANTICOAGULANT");
        }

        var withoutMedical = EnumSet.copyOf(Role.SECRETARY.preset());
        withoutMedical.remove(Permission.MEDICAL_READ);
        staff.setPermissions(actor(doctor), team.secretaryMembership(), withoutMedical);
        for (MockHttpServletRequestBuilder read : reads) {
            assertThat(text(expect(200, read.session(secretary.session()))))
                    .doesNotContain("ANTICOAGULANT", "DIABETES", "lerts");
        }
        expect(403, get("/api/patients/" + patient + "/medical-history").session(secretary.session()));
        JsonNode answer = body(expect(200, write(post("/api/assistant/answers"), secretary, Map.of("requestId",
                UUID.randomUUID().toString(), "question", Map.of("metric", "PATIENT_ALERTS"), "patientId", patient))));
        assertThat(answer.path("answer").path("kind").asString()).isEqualTo("OUT_OF_SCOPE");
        assertThat(answer.toString()).doesNotContain("مميع", "سكري");
        assertThat(text(expect(200, get("/api/patients/" + patient).session(doctor.session())))).contains("ANTICOAGULANT");
    }

    // ---- Isolation between clinics ----

    /** One attempt on another clinic's record, and the permissions the operation needs in one's own clinic. */
    private record Foreign(String label, Set<Permission> needs, Request request) {}

    @Test
    void anotherClinicsRecordsAnswer404ForTheDoctorTheSecretaryAndASecretaryWithFinance() throws Exception {
        Team mine = team("mine");
        Team theirs = team("theirs");
        Fixture foreign = fixture(theirs, theirs.doctor());
        expect(201, write(post("/api/patients/" + foreign.patient() + "/visits"), theirs.doctor(),
                Map.of("occurredAt", today().minusDays(1) + "T10:00:00+03:00", "notes", "فحص")));
        expect(200, write(put("/api/patients/" + foreign.patient() + "/medical-history"), theirs.doctor(),
                Map.of("conditions", List.of("DIABETES"), "version", 0)));
        String p = "/api/patients/" + foreign.patient();
        String a = "/api/appointments/" + foreign.appointment();
        String day = today().plusDays(3).toString();
        var patientFields = Map.of("name", "اسم", "phone", "0", "sex", "MALE", "birthDate", "1990-01-01", "version", 0);
        List<Foreign> attempts = List.of(
                new Foreign("read patient", Set.of(Permission.PATIENTS_READ), f -> get(p).session(f.caller().session())),
                new Foreign("edit patient", Set.of(Permission.PATIENTS_WRITE), f -> write(put(p), f, patientFields)),
                new Foreign("read history", Set.of(Permission.MEDICAL_READ),
                        f -> get(p + "/medical-history").session(f.caller().session())),
                new Foreign("save history", Set.of(Permission.MEDICAL_WRITE),
                        f -> write(put(p + "/medical-history"), f, Map.of("conditions", List.of(), "version", 1))),
                new Foreign("patient appointments", Set.of(Permission.APPOINTMENTS_READ),
                        f -> get(p + "/appointments").session(f.caller().session())),
                new Foreign("read appointment", Set.of(Permission.APPOINTMENTS_READ), f -> get(a).session(f.caller().session())),
                new Foreign("book their patient", Set.of(Permission.APPOINTMENTS_WRITE),
                        f -> write(post("/api/appointments"), f, Map.of("patientId", foreign.patient(),
                                "arrivalAt", day + "T09:00:00+03:00")).header("Idempotency-Key", UUID.randomUUID().toString())),
                new Foreign("reschedule", Set.of(Permission.APPOINTMENTS_WRITE),
                        f -> write(put(a + "/schedule"), f, Map.of("arrivalAt", day + "T09:00:00+03:00", "version", 0))),
                new Foreign("change status", Set.of(Permission.APPOINTMENTS_WRITE),
                        f -> write(patch(a + "/status"), f, Map.of("status", "CANCELLED", "version", 0))),
                new Foreign("list visits", Set.of(Permission.VISITS_READ), f -> get(p + "/visits").session(f.caller().session())),
                new Foreign("record visit", Set.of(Permission.VISITS_WRITE), f -> write(post(p + "/visits"), f,
                        Map.of("occurredAt", today().minusDays(1) + "T10:00:00+03:00", "notes", "x"))),
                new Foreign("list files", Set.of(Permission.FILES_READ),
                        f -> get(p + "/attachments").session(f.caller().session())),
                new Foreign("open file", Set.of(Permission.FILES_READ),
                        f -> get(p + "/attachments/" + foreign.attachment()).session(f.caller().session())),
                new Foreign("upload file", Set.of(Permission.FILES_WRITE),
                        f -> multipart(p + "/attachments").file(pdf()).session(f.caller().session()).with(csrf())),
                new Foreign("balance", Set.of(Permission.FINANCE_READ), f -> get(p + "/balance").session(f.caller().session())),
                new Foreign("ledger", Set.of(Permission.FINANCE_READ), f -> get(p + "/ledger").session(f.caller().session())),
                new Foreign("pay", Set.of(Permission.FINANCE_WRITE), f -> write(post(p + "/payments"), f,
                        Map.of("amount", "5", "currency", "USD")).header("Idempotency-Key", UUID.randomUUID().toString())),
                new Foreign("charge", Set.of(Permission.FINANCE_WRITE), f -> write(post(p + "/charges"), f,
                        Map.of("amount", "5", "currency", "USD")).header("Idempotency-Key", UUID.randomUUID().toString())),
                new Foreign("reverse", Set.of(Permission.FINANCE_WRITE, Permission.FINANCE_READ),
                        f -> write(post(p + "/ledger/" + foreign.entry() + "/reversal"), f, Map.of())),
                new Foreign("assistant answer", Set.of(Permission.ASSISTANT_USE, Permission.PATIENTS_READ),
                        f -> write(post("/api/assistant/answers"), f, Map.of("requestId", UUID.randomUUID().toString(),
                                "question", Map.of("metric", "NEXT_APPOINTMENT"), "patientId", foreign.patient()))),
                new Foreign("assistant open record", Set.of(Permission.ASSISTANT_USE, Permission.PATIENTS_READ),
                        f -> write(post("/api/assistant/drafts"), f, Map.of("requestId", UUID.randomUUID().toString(),
                                "transcript", "مواعيد اليوم", "context", Map.of("screen", "PATIENT_RECORD",
                                        "patientId", foreign.patient())))));

        Map<String, Long> before = checksums();
        long theirAuditEvents = jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE clinic_id = ?", Long.class,
                theirs.clinicId());
        var failures = new ArrayList<String>();
        for (int round = 0; round < 3; round++) {
            if (round == 2) grant(mine, Permission.FINANCE_READ, Permission.FINANCE_WRITE);
            Caller caller = round == 0 ? mine.doctor() : round == 1 ? mine.secretary() : mine.secretary().as(SECRETARY_WITH_FINANCE);
            Actor actor = actor(caller);
            Fixture own = new Fixture(caller, null, null, null, null);
            for (Foreign attempt : attempts) {
                // With the permission the record is simply not there; without it the answer is 403 either way.
                int expected = actor.permissions().containsAll(attempt.needs()) ? 404 : 403;
                int status = mvc.perform(attempt.request().build(own)).andReturn().getResponse().getStatus();
                if (status != expected) {
                    failures.add(attempt.label() + " as " + caller.kind() + ": expected " + expected + ", got " + status);
                }
            }
            // Lists and counts hold nothing of the other clinic.
            assertThat(body(expect(200, get("/api/patients").session(caller.session()))).path("total").asInt()).isZero();
            assertThat(body(expect(200, get("/api/appointments").param("date", day).session(caller.session())))).isEmpty();
            JsonNode statistics = body(expect(200, statistics(caller)));
            assertThat(statistics.path("newPatients").asInt()).isZero();
            assertThat(statistics.path("completedVisits").asInt()).isZero();
            if (actor.can(Permission.FINANCE_READ)) {
                assertThat(statistics.path("collected").toString()).doesNotContain("10.00");
            }
        }
        assertThat(failures).as("attempts on another clinic's records").isEmpty();
        // Granting finance to my secretary wrote my clinic's permission rows and audit event, nothing of theirs.
        Map<String, Long> after = checksums();
        after.keySet().removeAll(Set.of("membership_permissions", "audit_events"));
        before.keySet().removeAll(Set.of("membership_permissions", "audit_events"));
        assertThat(after).as("The other clinic's records are untouched").isEqualTo(before);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE clinic_id = ?", Long.class,
                theirs.clinicId())).isEqualTo(theirAuditEvents);
    }

    // ---- Deny by default, at the entry of each application service ----

    /**
     * The URL rules are only a second layer, so this calls the services directly. Every public
     * operation of an application service must take the caller first and refuse a caller who holds
     * no permission before anything else, whatever the other arguments are. A new operation
     * without a check fails here.
     */
    @Test
    void everyOperationOfAnApplicationServiceRefusesACallerWithoutPermissions() throws Exception {
        Actor doctor = actor(team("deny").doctor());
        Actor nobody = new Actor(doctor.clinic(), UUID.randomUUID().toString(), Role.SECRETARY, null, Set.of());
        // Returns nothing: other services call it after their own check, to answer 404 for another clinic's patient.
        Set<String> withoutCaller = Set.of("PatientService.requireExists");
        var checked = new ArrayList<String>();
        for (Object service : List.of(patientService, medicalHistoryService, appointmentService, dentalVisitService,
                attachmentService, ledgerService, statisticsService, assistantService, staff)) {
            Class<?> type = ClassUtils.getUserClass(service);
            for (Method method : type.getDeclaredMethods()) {
                String name = type.getSimpleName() + "." + method.getName();
                if (!Modifier.isPublic(method.getModifiers()) || Modifier.isStatic(method.getModifiers())
                        || method.isSynthetic() || withoutCaller.contains(name)) {
                    continue;
                }
                assertThat(method.getParameterTypes()).as(name + " must take the caller first").isNotEmpty();
                assertThat(method.getParameterTypes()[0]).as(name + " must take the caller first").isEqualTo(Actor.class);
                Object[] arguments = new Object[method.getParameterCount()];
                arguments[0] = nobody;
                for (int index = 1; index < arguments.length; index++) {
                    Class<?> parameter = method.getParameterTypes()[index];
                    if (parameter == boolean.class) arguments[index] = false;
                    else if (parameter == int.class) arguments[index] = 0;
                    else if (parameter == long.class) arguments[index] = 0L;
                }
                // Inside a transaction, because some operations only run as part of another one.
                Throwable thrown = catchThrowable(() -> new TransactionTemplate(transactions).executeWithoutResult(status -> {
                    try {
                        method.invoke(service, arguments);
                    } catch (InvocationTargetException failure) {
                        if (failure.getCause() instanceof RuntimeException cause) throw cause;
                        throw new IllegalStateException(failure.getCause());
                    } catch (IllegalAccessException failure) {
                        throw new IllegalStateException(failure);
                    }
                }));
                assertThat(thrown).as(name + " must refuse a caller without permissions").isInstanceOf(ApiException.class);
                assertThat(((ApiException) thrown).status()).as(name).isEqualTo(HttpStatus.FORBIDDEN);
                assertThat(((ApiException) thrown).code()).as(name).isEqualTo("ACCESS_DENIED");
                checked.add(name);
            }
        }
        assertThat(checked).hasSizeGreaterThan(35).contains("LedgerService.balance", "LedgerService.chargeVisit",
                "PatientService.matchName", "AssistantService.answer", "StaffService.setPermissions",
                "StatisticsService.activity", "AttachmentService.download");
    }

    // ---- Who may manage staff ----

    @Test
    void onlyAHolderOfStaffManageChangesStaffAndNeverTheClinicsDoctorOrBeyondTheirOwnKeys() throws Exception {
        Team team = team("staff");
        Team other = team("staff-other");
        Actor doctor = actor(team.doctor());
        var second = new StaffService.NewMember("staff-second@example.test", PASSWORD, Role.SECRETARY, " ممرضة ", true);

        assertDenied(() -> staff.addMember(actor(team.secretary()), second));
        assertDenied(() -> staff.setPermissions(actor(team.secretary()), team.secretaryMembership(), Role.SECRETARY.preset()));
        assertDenied(() -> staff.disable(actor(team.secretary()), team.secretaryMembership()));

        // Only a secretary can be added for now, with a new email and a real password.
        assertStatus(HttpStatus.BAD_REQUEST, () -> staff.addMember(doctor, new StaffService.NewMember(
                "staff-doctor@example.test", PASSWORD, Role.DOCTOR, null, true)));
        assertStatus(HttpStatus.BAD_REQUEST, () -> staff.addMember(doctor, new StaffService.NewMember(
                "staff-short@example.test", "short", Role.SECRETARY, null, false)));
        assertThat(catchThrowable(() -> staff.addMember(doctor, new StaffService.NewMember(team.secretary().email(),
                PASSWORD, Role.SECRETARY, null, false)))).isInstanceOf(org.springframework.dao.DuplicateKeyException.class);
        assertThat(count("accounts")).as("a refused member leaves no account behind").isEqualTo(4);

        StaffService.Member nurse = staff.addMember(doctor, second);
        assertThat(nurse.jobTitle()).isEqualTo("ممرضة");
        assertThat(nurse.treatsPatients()).isTrue();
        assertThat(nurse.permissions()).isEqualTo(Role.SECRETARY.preset());
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = 'MEMBER_ADDED' AND target_id = ? "
                + "AND actor_account_id = ?", Long.class, nurse.id(), doctor.accountId())).isEqualTo(1);

        // The clinic's doctor cannot lose a permission or be disabled, even by someone who manages staff.
        String doctorMembership = jdbc.queryForObject("SELECT id FROM clinic_memberships WHERE clinic_id = ? AND account_id = ?",
                String.class, team.clinicId(), doctor.accountId());
        assertDenied(() -> staff.setPermissions(doctor, doctorMembership, Set.of()));
        assertDenied(() -> staff.disable(doctor, doctorMembership));
        grant(team, Permission.STAFF_MANAGE);
        Actor manager = actor(team.secretary());
        assertDenied(() -> staff.disable(manager, doctorMembership));
        assertDenied(() -> staff.setPermissions(manager, doctorMembership, Set.of()));
        // Nor does a manager change their own keys, or hand out a key they do not hold.
        assertDenied(() -> staff.setPermissions(manager, team.secretaryMembership(), EnumSet.allOf(Permission.class)));
        assertDenied(() -> staff.setPermissions(manager, nurse.id(), Set.of(Permission.FINANCE_READ)));
        assertThat(staff.setPermissions(manager, nurse.id(), Set.of(Permission.PATIENTS_READ)).permissions())
                .containsExactly(Permission.PATIENTS_READ);
        assertThat(names(body(expect(200, get("/api/auth/me").session(team.doctor().session()))).path("permissions")))
                .hasSize(Permission.values().length);

        // Another clinic's member is not there at all.
        assertStatus(HttpStatus.NOT_FOUND, () -> staff.disable(doctor, other.secretaryMembership()));
        assertStatus(HttpStatus.NOT_FOUND, () -> staff.setPermissions(doctor, other.secretaryMembership(), Set.of()));
        expect(200, get("/api/patients").session(other.secretary().session()));
    }

    // ---- Helpers ----

    private Team team(String tag) throws Exception {
        String doctorEmail = tag + "-doctor@example.test";
        String secretaryEmail = tag + "-secretary@example.test";
        var registered = registrations.register(new RegistrationService.Registration(doctorEmail, PASSWORD, "عيادة " + tag, ZONE));
        var member = staff.addMember(clinics.find(doctorEmail).orElseThrow(),
                new StaffService.NewMember(secretaryEmail, PASSWORD, Role.SECRETARY, "سكرتيرة", false));
        return new Team(registered.clinic().id(), new Caller(DOCTOR, doctorEmail, login(doctorEmail)),
                new Caller(SECRETARY, secretaryEmail, login(secretaryEmail)), member.id());
    }

    /** The secretary's keys become the preset plus {@code extra}; the doctor does it, as the screen of 1.2 will. */
    private void grant(Team team, Permission... extra) {
        var permissions = EnumSet.copyOf(Role.SECRETARY.preset());
        permissions.addAll(List.of(extra));
        staff.setPermissions(actor(team.doctor()), team.secretaryMembership(), permissions);
    }

    private Actor actor(Caller caller) {
        return clinics.find(caller.email()).orElseThrow();
    }

    private MockHttpSession login(String email) throws Exception {
        MvcResult result = mvc.perform(post("/api/auth/login").with(csrf()).param("email", email).param("password", PASSWORD))
                .andReturn();
        assertThat(result.getResponse().getStatus()).as("login of " + email).isEqualTo(204);
        return (MockHttpSession) result.getRequest().getSession(false);
    }

    /** Fresh records in the team's clinic, created by its doctor, for one request by {@code caller}. */
    private Fixture fixture(Team team, Caller caller) throws Exception {
        Caller doctor = team.doctor();
        String patient = patient(doctor, "مريضة تجريبية", "0944000111");
        String appointment = book(doctor, patient, today().plusDays(3) + "T10:00:00+03:00");
        String attachment = body(expect(201, multipart("/api/patients/" + patient + "/attachments").file(pdf())
                .session(doctor.session()).with(csrf()))).path("id").asString();
        return new Fixture(caller, patient, appointment, attachment, pay(doctor, patient, "10", "USD"));
    }

    private String patient(Caller caller, String name, String phone) throws Exception {
        return body(expect(201, write(post("/api/patients"), caller, Map.of("name", name, "phone", phone,
                "sex", "FEMALE", "birthDate", "1990-01-15")))).path("id").asString();
    }

    private String book(Caller caller, String patient, String arrivalAt) throws Exception {
        return body(expect(201, write(post("/api/appointments"), caller, Map.of("patientId", patient, "arrivalAt", arrivalAt))
                .header("Idempotency-Key", UUID.randomUUID().toString()))).path("id").asString();
    }

    private String pay(Caller caller, String patient, String amount, String currency) throws Exception {
        return body(expect(201, write(post("/api/patients/" + patient + "/payments"), caller,
                Map.of("amount", amount, "currency", currency)).header("Idempotency-Key", UUID.randomUUID().toString())))
                .path("id").asString();
    }

    private void charge(Caller caller, String patient, String amount, String currency) throws Exception {
        expect(201, write(post("/api/patients/" + patient + "/charges"), caller,
                Map.of("amount", amount, "currency", currency)).header("Idempotency-Key", UUID.randomUUID().toString()));
    }

    /** Yesterday and today in the clinic's zone. */
    private MockHttpServletRequestBuilder statistics(Caller caller) {
        return get("/api/statistics/activity").param("from", today().minusDays(1).toString())
                .param("to", today().toString()).session(caller.session());
    }

    private MockHttpServletRequestBuilder ask(Caller caller, String transcript, String action) throws Exception {
        var request = new LinkedHashMap<String, Object>();
        request.put("requestId", UUID.randomUUID().toString());
        request.put("transcript", transcript);
        request.put("context", Map.of("screen", "TODAY"));
        if (action != null) request.put("action", action);
        return write(post("/api/assistant/drafts"), caller, request);
    }

    private MockHttpServletRequestBuilder write(MockHttpServletRequestBuilder request, Fixture fixture, Map<String, ?> content)
            throws Exception {
        return write(request, fixture.caller(), content);
    }

    private MockHttpServletRequestBuilder write(MockHttpServletRequestBuilder request, Caller caller, Map<String, ?> content)
            throws Exception {
        return request.session(caller.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON).content(body(content));
    }

    private MvcResult expect(int status, RequestBuilder request) throws Exception {
        MvcResult result = mvc.perform(request).andReturn();
        assertThat(result.getResponse().getStatus())
                .as(result.getRequest().getMethod() + " " + result.getRequest().getRequestURI()).isEqualTo(status);
        return result;
    }

    private void modelCalls(String function, String arguments) throws Exception {
        when(model.decide(any())).thenReturn(AssistantModel.Decision.of(function, json.readTree(arguments)));
    }

    private AssistantModel.Request lastRequest() {
        var captor = ArgumentCaptor.forClass(AssistantModel.Request.class);
        verify(model, atLeastOnce()).decide(captor.capture());
        return captor.getValue();
    }

    private static void assertDenied(org.assertj.core.api.ThrowableAssert.ThrowingCallable call) {
        assertStatus(HttpStatus.FORBIDDEN, call);
    }

    private static void assertStatus(HttpStatus status, org.assertj.core.api.ThrowableAssert.ThrowingCallable call) {
        Throwable thrown = catchThrowable(call);
        assertThat(thrown).isInstanceOf(ApiException.class);
        assertThat(((ApiException) thrown).status()).isEqualTo(status);
    }

    private static List<String> titles(JsonNode items) {
        var titles = new ArrayList<String>();
        items.forEach(item -> titles.add(item.path("title").asString()));
        return titles;
    }

    private static List<String> names(JsonNode array) {
        var names = new ArrayList<String>();
        array.forEach(item -> names.add(item.asString()));
        return names;
    }

    private static MockMultipartFile pdf() {
        return new MockMultipartFile("file", "تقرير.pdf", "application/pdf",
                "%PDF-1.7\nSynthetic fixture".getBytes(StandardCharsets.US_ASCII));
    }

    /** A 16-bit mono 16 kHz WAV clip, long enough to be sent to the scripted model. */
    private static byte[] oneSecondOfSilence() {
        int data = 32_000;
        ByteBuffer buffer = ByteBuffer.allocate(44 + data).order(ByteOrder.LITTLE_ENDIAN);
        buffer.put("RIFF".getBytes(StandardCharsets.US_ASCII)).putInt(36 + data)
                .put("WAVE".getBytes(StandardCharsets.US_ASCII)).put("fmt ".getBytes(StandardCharsets.US_ASCII))
                .putInt(16).putShort((short) 1).putShort((short) 1).putInt(16_000).putInt(32_000)
                .putShort((short) 2).putShort((short) 16).put("data".getBytes(StandardCharsets.US_ASCII)).putInt(data);
        return buffer.array();
    }

    private static LocalDate today() {
        return LocalDate.now(ZoneId.of(ZONE));
    }

    private byte[] body(Map<String, ?> content) {
        return json.writeValueAsBytes(content);
    }

    private JsonNode body(MvcResult result) throws Exception {
        byte[] content = result.getResponse().getContentAsByteArray();
        return content.length == 0 ? json.createObjectNode() : json.readTree(content);
    }

    private static String text(MvcResult result) throws Exception {
        return result.getResponse().getContentAsString(StandardCharsets.UTF_8);
    }

    private long count(String table) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + table, Long.class);
    }

    private Map<String, Long> checksums() {
        var sums = new TreeMap<String, Long>();
        for (String table : jdbc.queryForList("SELECT table_name FROM information_schema.tables "
                + "WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE'", String.class)) {
            jdbc.query("CHECKSUM TABLE `" + table + "`", (RowCallbackHandler) row -> sums.put(table, row.getLong(2)));
        }
        return sums;
    }
}
