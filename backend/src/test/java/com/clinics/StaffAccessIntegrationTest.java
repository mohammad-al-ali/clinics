package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.atLeastOnce;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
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
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "assistant.per-doctor-per-minute=200",
        "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class StaffAccessIntegrationTest {
    private static final String PASSWORD = TestAccounts.DOCTOR_PIN;
    private static final String ZONE = "Asia/Damascus";
    /** The name every doctor of these tests registers with; it is required since D63. */
    private static final String DOCTOR_NAME = "الدكتورة تجريبية";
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
    @Autowired com.clinics.prescriptions.PrescriptionService prescriptionService;
    @Autowired com.clinics.plan.TreatmentPlanService treatmentPlanService;
    @Autowired AttachmentService attachmentService;
    @Autowired LedgerService ledgerService;
    @Autowired StatisticsService statisticsService;
    @Autowired com.clinics.licensing.Subscriptions subscriptions;
    @Autowired AssistantService assistantService;
    @MockitoBean AssistantModel model;

    /**
     * One signed-in person. {@code kind} is the matrix column the person is tested as; {@code identifier} is
     * the email of a doctor or the phone of a secretary, and {@code password} the PIN that goes with it.
     */
    private record Caller(String kind, String identifier, String password, MockHttpSession session) {
        Caller as(String otherKind) {
            return new Caller(otherKind, identifier, password, session);
        }
    }

    /** A clinic with its doctor and one secretary on the preset. */
    private record Team(String clinicId, Caller doctor, Caller secretary, String secretaryMembership) {}

    /** Records of one clinic for one request, and the person making it. */
    private record Fixture(Caller caller, String patient, String appointment, String attachment, String entry,
                           String member, String form, String prescription, String expense) {
        /** The same records, with a spare staff member the staff operations of the matrix may change. */
        Fixture withMember(String spare) {
            return new Fixture(caller, patient, appointment, attachment, entry, spare, form, prescription, expense);
        }
    }

    /** The built-in dental diagnosis template (V28). */
    private static final String DENTAL_TEMPLATE = "8b0f6c3e-5a1d-4e7b-9c24-d1a9e0000001";

    private static Map<String, Object> diagnosisForm() {
        return Map.of("templateId", DENTAL_TEMPLATE, "answers", Map.of("chiefComplaint", "ألم", "pain", "MILD"),
                "version", 0, "complete", false);
    }

    private static Map<String, Object> planItem() {
        return Map.of("description", "حشوة", "status", "PROPOSED", "sortOrder", 0, "version", 0);
    }

    private static Map<String, Object> prescriptionBody() {
        return Map.of("lines", List.of(Map.of("medicine", "Amoxicillin 500 mg", "frequency", "كل ٨ ساعات")));
    }

    private static Map<String, Object> expense() {
        return Map.of("amount", "7", "currency", "USD", "category", "إيجار");
    }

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
                "accounts", "login_throttle", "legal_acceptances", "legal_documents")) {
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
        matrix.put("GET /api/app/policy", new Operation(200, EVERYONE,
                f -> get("/api/app/policy?app=DOCTOR&build=1").session(f.caller().session())));
        // CI's machine route is not a clinic operation: it answers by its own token, and without one configured (as here) 404 to everybody.
        matrix.put("POST /api/app/releases", new Operation(404, EVERYONE,
                f -> post("/api/app/releases").session(f.caller().session()).contentType("application/json").content("{}")));
        matrix.put("GET /api/auth/csrf", new Operation(200, EVERYONE, f -> get("/api/auth/csrf").session(f.caller().session())));
        matrix.put("POST /api/auth/register", new Operation(201, EVERYONE, f -> post("/api/auth/register")
                .session(f.caller().session()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(body(Map.of("name", "طبيبة أخرى", "email", UUID.randomUUID() + "@example.test", "password", PASSWORD,
                        "clinicName", "عيادة أخرى", "timezone", ZONE)))));
        matrix.put("POST /api/auth/login", new Operation(204, EVERYONE, f -> post("/api/auth/login").with(csrf())
                .param("identifier", f.caller().identifier()).param("password", f.caller().password())));
        matrix.put("POST /api/auth/logout", new Operation(204, EVERYONE,
                f -> post("/api/auth/logout").session(login(f.caller())).with(csrf())));
        // Remembering a device and coming back on it (D106): no cookie is sent here, so nobody comes back.
        matrix.put("POST /api/auth/remember", new Operation(204, EVERYONE,
                f -> write(post("/api/auth/remember"), f, Map.of("idleMinutes", 15))));
        matrix.put("DELETE /api/auth/remember", new Operation(204, EVERYONE,
                f -> delete("/api/auth/remember").session(f.caller().session()).with(csrf())));
        matrix.put("POST /api/auth/resume", new Operation(401, EVERYONE, f -> post("/api/auth/resume").with(csrf())));
        matrix.put("GET /api/auth/me", new Operation(200, EVERYONE, f -> get("/api/auth/me").session(f.caller().session())));
        // Everyone's own display name, sent as it already is so the rest of the matrix sees the same people. The clinic's
        // name, which only the clinic's doctor changes, is in OwnProfileIntegrationTest.
        matrix.put("PATCH /api/auth/me", new Operation(200, EVERYONE, f -> write(patch("/api/auth/me"), f,
                Map.of("name", f.caller().kind().equals(DOCTOR) ? DOCTOR_NAME : "سكرتيرة تجريبية"))));
        // The new password is the same text, so the later requests of the matrix can still sign in. The caller's own
        // session survives the change; only the account's other sessions end. A doctor's is a PIN like a secretary's (D61).
        matrix.put("POST /api/auth/password", new Operation(204, EVERYONE, f -> write(post("/api/auth/password"), f,
                Map.of("currentPassword", f.caller().password(), "newPassword", f.caller().password()))));
        // Everyone's own photo: stored first, so that the read and the removal find it (D75).
        matrix.put("POST /api/auth/photo", new Operation(204, EVERYONE, f -> multipart("/api/auth/photo").file(photo())
                .session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/auth/photo", new Operation(200, EVERYONE,
                f -> get("/api/auth/photo").session(f.caller().session())));
        matrix.put("DELETE /api/auth/photo", new Operation(204, EVERYONE,
                f -> delete("/api/auth/photo").session(f.caller().session()).with(csrf())));
        // The doctor enters a code the owner made for this clinic; anyone else is refused before the code is looked at (D81).
        matrix.put("POST /api/auth/license/activate", new Operation(200, DOCTOR_ONLY, f -> write(post("/api/auth/license/activate"), f,
                Map.of("code", f.caller().kind().equals(DOCTOR) ? activationCode(f.patient()) : "AAAA-BBBB-CCCC"))));
        matrix.put("GET /api/health", new Operation(200, EVERYONE, f -> get("/api/health")));
        // The terms and the privacy policy (D103): everyone reads and accepts for their own account. Nothing is published
        // here, so there is no current version to accept and the answer is the refusal of a stale one, for everybody alike.
        matrix.put("GET /api/app/legal", new Operation(200, EVERYONE, f -> get("/api/app/legal").session(f.caller().session())));
        matrix.put("GET /api/legal/pending", new Operation(200, EVERYONE,
                f -> get("/api/legal/pending").session(f.caller().session())));
        matrix.put("POST /api/legal/acceptances", new Operation(409, EVERYONE,
                f -> write(post("/api/legal/acceptances"), f, Map.of("terms", 1))));
        matrix.put("GET /api/audit", new Operation(200, DOCTOR_ONLY, f -> get("/api/audit").session(f.caller().session())));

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

        matrix.put("GET /api/clinic-lists/procedures", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/clinic-lists/procedures").session(f.caller().session())));
        matrix.put("POST /api/clinic-lists/procedures", new Operation(200, DOCTOR_ONLY,
                f -> write(post("/api/clinic-lists/procedures"), f, Map.of("name", "بند"))));
        matrix.put("DELETE /api/clinic-lists/procedures", new Operation(200, DOCTOR_ONLY,
                f -> delete("/api/clinic-lists/procedures").param("name", "بند").session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/clinic-lists/diseases", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/clinic-lists/diseases").session(f.caller().session())));
        matrix.put("POST /api/clinic-lists/diseases", new Operation(200, DOCTOR_ONLY,
                f -> write(post("/api/clinic-lists/diseases"), f, Map.of("name", "بند"))));
        matrix.put("PUT /api/clinic-lists/diseases/settings", new Operation(200, DOCTOR_ONLY,
                f -> write(put("/api/clinic-lists/diseases/settings"), f, Map.of("name", "بند", "level", "HIGH"))));
        matrix.put("DELETE /api/clinic-lists/diseases", new Operation(200, DOCTOR_ONLY,
                f -> delete("/api/clinic-lists/diseases").param("name", "بند").session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/clinic-lists/allergies", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/clinic-lists/allergies").session(f.caller().session())));
        matrix.put("POST /api/clinic-lists/allergies", new Operation(200, DOCTOR_ONLY,
                f -> write(post("/api/clinic-lists/allergies"), f, Map.of("name", "بند"))));
        matrix.put("PUT /api/clinic-lists/allergies/settings", new Operation(200, DOCTOR_ONLY,
                f -> write(put("/api/clinic-lists/allergies/settings"), f, Map.of("name", "بند", "level", "HIGH"))));
        matrix.put("DELETE /api/clinic-lists/allergies", new Operation(200, DOCTOR_ONLY,
                f -> delete("/api/clinic-lists/allergies").param("name", "بند").session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/clinic-lists/areas", new Operation(200, EVERYONE,
                f -> get("/api/clinic-lists/areas").session(f.caller().session())));
        matrix.put("POST /api/clinic-lists/areas", new Operation(200, EVERYONE,
                f -> write(post("/api/clinic-lists/areas"), f, Map.of("name", "بند"))));
        matrix.put("DELETE /api/clinic-lists/areas", new Operation(200, EVERYONE,
                f -> delete("/api/clinic-lists/areas").param("name", "بند").session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/clinic-lists/occupations", new Operation(200, EVERYONE,
                f -> get("/api/clinic-lists/occupations").session(f.caller().session())));
        matrix.put("POST /api/clinic-lists/occupations", new Operation(200, EVERYONE,
                f -> write(post("/api/clinic-lists/occupations"), f, Map.of("name", "بند"))));
        matrix.put("DELETE /api/clinic-lists/occupations", new Operation(200, EVERYONE,
                f -> delete("/api/clinic-lists/occupations").param("name", "بند").session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/clinic-lists/visit-reasons", new Operation(200, EVERYONE,
                f -> get("/api/clinic-lists/visit-reasons").session(f.caller().session())));
        matrix.put("POST /api/clinic-lists/visit-reasons", new Operation(200, EVERYONE,
                f -> write(post("/api/clinic-lists/visit-reasons"), f, Map.of("name", "بند"))));
        matrix.put("DELETE /api/clinic-lists/visit-reasons", new Operation(200, EVERYONE,
                f -> delete("/api/clinic-lists/visit-reasons").param("name", "بند").session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/clinic-lists/medicines", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/clinic-lists/medicines").session(f.caller().session())));
        matrix.put("POST /api/clinic-lists/medicines", new Operation(200, DOCTOR_ONLY,
                f -> write(post("/api/clinic-lists/medicines"), f, Map.of("name", "بند"))));
        matrix.put("DELETE /api/clinic-lists/medicines", new Operation(200, DOCTOR_ONLY,
                f -> delete("/api/clinic-lists/medicines").param("name", "بند").session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/clinic-lists/doses", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/clinic-lists/doses").session(f.caller().session())));
        matrix.put("POST /api/clinic-lists/doses", new Operation(200, DOCTOR_ONLY,
                f -> write(post("/api/clinic-lists/doses"), f, Map.of("name", "بند"))));
        matrix.put("DELETE /api/clinic-lists/doses", new Operation(200, DOCTOR_ONLY,
                f -> delete("/api/clinic-lists/doses").param("name", "بند").session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/clinic-lists/frequencies", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/clinic-lists/frequencies").session(f.caller().session())));
        matrix.put("POST /api/clinic-lists/frequencies", new Operation(200, DOCTOR_ONLY,
                f -> write(post("/api/clinic-lists/frequencies"), f, Map.of("name", "بند"))));
        matrix.put("DELETE /api/clinic-lists/frequencies", new Operation(200, DOCTOR_ONLY,
                f -> delete("/api/clinic-lists/frequencies").param("name", "بند").session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/clinic-lists/durations", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/clinic-lists/durations").session(f.caller().session())));
        matrix.put("POST /api/clinic-lists/durations", new Operation(200, DOCTOR_ONLY,
                f -> write(post("/api/clinic-lists/durations"), f, Map.of("name", "بند"))));
        matrix.put("DELETE /api/clinic-lists/durations", new Operation(200, DOCTOR_ONLY,
                f -> delete("/api/clinic-lists/durations").param("name", "بند").session(f.caller().session()).with(csrf())));

        matrix.put("GET /api/appointments", new Operation(200, EVERYONE,
                f -> get("/api/appointments").param("date", day).session(f.caller().session())));
        matrix.put("POST /api/appointments", new Operation(201, EVERYONE, f -> write(post("/api/appointments"), f,
                Map.of("patientId", f.patient(), "arrivalAt", day + "T12:00:00+03:00"))
                .header("Idempotency-Key", UUID.randomUUID().toString())));
        matrix.put("GET /api/patients/{id}/appointments", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient() + "/appointments").session(f.caller().session())));
        matrix.put("GET /api/appointments/reasons", new Operation(200, EVERYONE,
                f -> get("/api/appointments/reasons").session(f.caller().session())));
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

        matrix.put("GET /api/patients/{id}/tooth-chart", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient() + "/tooth-chart").session(f.caller().session())));
        matrix.put("PUT /api/patients/{id}/tooth-chart/{tooth}", new Operation(200, DOCTOR_ONLY,
                f -> write(put("/api/patients/" + f.patient() + "/tooth-chart/36"), f,
                        Map.of("state", "CARIES", "surfaces", List.of("OCCLUSAL"), "version", 0))));
        matrix.put("GET /api/patients/{id}/tooth-chart/{tooth}/history", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient() + "/tooth-chart/36/history").session(f.caller().session())));

        matrix.put("GET /api/diagnosis/templates", new Operation(200, EVERYONE,
                f -> get("/api/diagnosis/templates").session(f.caller().session())));
        matrix.put("GET /api/patients/{id}/diagnosis-forms", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient() + "/diagnosis-forms").session(f.caller().session())));
        matrix.put("GET /api/patients/{id}/diagnosis-forms/{formId}", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient() + "/diagnosis-forms/" + f.form()).session(f.caller().session())));
        matrix.put("PUT /api/patients/{id}/diagnosis-forms/{formId}", new Operation(200, DOCTOR_ONLY,
                f -> write(put("/api/patients/" + f.patient() + "/diagnosis-forms/" + UUID.randomUUID()), f,
                        diagnosisForm())));

        // The treatment plan is read with VISITS_READ and written with VISITS_WRITE; money in it follows FINANCE_*.
        matrix.put("GET /api/patients/{id}/treatment-plan", new Operation(200, EVERYONE,
                f -> get("/api/patients/" + f.patient() + "/treatment-plan").session(f.caller().session())));
        matrix.put("PUT /api/patients/{id}/treatment-plan/items/{itemId}", new Operation(200, DOCTOR_ONLY,
                f -> write(put("/api/patients/" + f.patient() + "/treatment-plan/items/" + UUID.randomUUID()), f,
                        planItem())));

        // Prescriptions: nobody but the doctor holds a key in the secretary preset or its finance extension.
        matrix.put("POST /api/patients/{id}/prescriptions", new Operation(201, DOCTOR_ONLY,
                f -> write(post("/api/patients/" + f.patient() + "/prescriptions"), f, prescriptionBody())
                        .header("Idempotency-Key", UUID.randomUUID().toString())));
        matrix.put("POST /api/phones", new Operation(200, DOCTOR_ONLY, f -> write(post("/api/phones"), f,
                Map.of("deviceId", UUID.randomUUID().toString()))));
        matrix.put("GET /api/patients/{id}/prescriptions", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/patients/" + f.patient() + "/prescriptions").session(f.caller().session())));
        matrix.put("POST /api/patients/{id}/prescriptions/check", new Operation(200, DOCTOR_ONLY,
                f -> write(post("/api/patients/" + f.patient() + "/prescriptions/check"), f, prescriptionBody())));
        matrix.put("GET /api/patients/{id}/prescriptions/{prescriptionId}", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/patients/" + f.patient() + "/prescriptions/" + f.prescription()).session(f.caller().session())));
        matrix.put("POST /api/patients/{id}/prescriptions/{prescriptionId}/cancel", new Operation(200, DOCTOR_ONLY,
                f -> write(post("/api/patients/" + f.patient() + "/prescriptions/" + f.prescription() + "/cancel"), f,
                        Map.of("reason", "خطأ"))));
        matrix.put("GET /api/prescriptions/medicines", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/prescriptions/medicines").param("q", "amox").session(f.caller().session())));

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
        // Handing money back is the doctor's alone: FINANCE_REFUND is in no template (D95).
        matrix.put("POST /api/patients/{id}/refunds", new Operation(201, DOCTOR_ONLY,
                f -> write(post("/api/patients/" + f.patient() + "/refunds"), f,
                        Map.of("amount", "5", "currency", "USD", "reason", "إرجاع"))
                        .header("Idempotency-Key", UUID.randomUUID().toString())));
        matrix.put("GET /api/finance/balances", new Operation(200, WITH_FINANCE,
                f -> get("/api/finance/balances").session(f.caller().session())));
        matrix.put("GET /api/finance/payments", new Operation(200, WITH_FINANCE,
                f -> get("/api/finance/payments").param("from", today().toString()).param("to", today().toString())
                        .session(f.caller().session())));
        // What the clinic spends is the doctor's until granted: its keys are in no template, and the finance keys do not
        // open it (D107).
        matrix.put("GET /api/expenses", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/expenses").param("from", today().toString()).param("to", today().toString())
                        .session(f.caller().session())));
        matrix.put("GET /api/expenses/summary", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/expenses/summary").param("from", today().toString()).param("to", today().toString())
                        .session(f.caller().session())));
        matrix.put("POST /api/expenses", new Operation(201, DOCTOR_ONLY,
                f -> write(post("/api/expenses"), f, expense()).header("Idempotency-Key", UUID.randomUUID().toString())));
        matrix.put("POST /api/expenses/{id}/correction", new Operation(201, DOCTOR_ONLY,
                f -> write(post("/api/expenses/" + f.expense() + "/correction"), f, expense())
                        .header("Idempotency-Key", UUID.randomUUID().toString())));
        matrix.put("POST /api/expenses/{id}/cancel", new Operation(200, DOCTOR_ONLY,
                f -> post("/api/expenses/" + f.expense() + "/cancel").session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/expenses/categories", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/expenses/categories").session(f.caller().session())));
        matrix.put("POST /api/expenses/categories", new Operation(200, DOCTOR_ONLY,
                f -> write(post("/api/expenses/categories"), f, Map.of("name", "ضيافة"))));
        matrix.put("DELETE /api/expenses/categories", new Operation(200, DOCTOR_ONLY,
                f -> delete("/api/expenses/categories").param("name", "ضيافة").session(f.caller().session()).with(csrf())));
        // Prices are financial data (D33, D109).
        matrix.put("GET /api/price-list", new Operation(200, WITH_FINANCE,
                f -> get("/api/price-list").session(f.caller().session())));
        matrix.put("PUT /api/price-list", new Operation(200, WITH_FINANCE,
                f -> write(put("/api/price-list"), f, Map.of("currency", "USD", "version", 0,
                        "items", List.of(Map.of("name", "حشوة", "price", "25"))))));
        // The letterhead is printed for patients: everyone reads it, and only the clinic's doctor changes it (D112).
        matrix.put("GET /api/letterhead", new Operation(200, EVERYONE,
                f -> get("/api/letterhead").session(f.caller().session())));
        matrix.put("PUT /api/letterhead", new Operation(200, DOCTOR_ONLY,
                f -> write(put("/api/letterhead"), f, Map.of("doctorName", "د. تجربة", "version", 0))));
        matrix.put("POST /api/letterhead/logo", new Operation(200, DOCTOR_ONLY, f -> multipart("/api/letterhead/logo")
                .file(photo()).session(f.caller().session()).with(csrf())));
        matrix.put("GET /api/letterhead/logo", new Operation(200, EVERYONE, f -> {
            jdbc.update("INSERT IGNORE INTO clinic_logos (clinic_id, logo_id, media_type, size_bytes, content, updated_at) "
                    + "SELECT clinic_id, UUID(), 'image/jpeg', 3, x'FFD8FF', UTC_TIMESTAMP(6) FROM patients WHERE id = ?", f.patient());
            return get("/api/letterhead/logo").session(f.caller().session());
        }));
        matrix.put("DELETE /api/letterhead/logo", new Operation(204, DOCTOR_ONLY,
                f -> delete("/api/letterhead/logo").session(f.caller().session()).with(csrf())));
        // The changes are open to everyone but carry only the kinds the caller may read; a page of money is not.
        matrix.put("GET /api/sync/changes", new Operation(200, EVERYONE,
                f -> get("/api/sync/changes").session(f.caller().session())));
        matrix.put("GET /api/sync/snapshot", new Operation(200, WITH_FINANCE,
                f -> get("/api/sync/snapshot").param("kind", "LEDGER_ENTRY").session(f.caller().session())));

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

        matrix.put("GET /api/staff", new Operation(200, DOCTOR_ONLY, f -> get("/api/staff").session(f.caller().session())));
        matrix.put("GET /api/staff/templates", new Operation(200, DOCTOR_ONLY,
                f -> get("/api/staff/templates").session(f.caller().session())));
        matrix.put("POST /api/staff", new Operation(201, DOCTOR_ONLY, f -> write(post("/api/staff"), f,
                Map.of("name", "موظفة جديدة", "phone", TestAccounts.phone(UUID.randomUUID().toString()),
                        "pin", TestAccounts.PIN))));
        matrix.put("PATCH /api/staff/{id}", new Operation(200, DOCTOR_ONLY,
                f -> write(patch("/api/staff/" + f.member()), f, Map.of("jobTitle", "مساعدة"))));
        matrix.put("POST /api/staff/{id}/password", new Operation(204, DOCTOR_ONLY,
                f -> write(post("/api/staff/" + f.member() + "/password"), f, Map.of("pin", TestAccounts.PIN))));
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
        // The administrator's routes take no clinic account at all; AdminClinicsIntegrationTest shows a doctor refused there.
        ((Map<String, Map<String, Object>>) specification.get("paths")).forEach((path, operations) -> operations.keySet()
                .stream().filter(method -> !path.startsWith("/admin/")).filter(Set.of("get", "post", "put", "patch", "delete", "head", "options")::contains)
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
        // A member the staff operations change, who is nobody the matrix signs in as.
        String spare = staff.addMember(actor(team.doctor()), TestAccounts.secretary("matrix-spare")).id();
        var failures = new ArrayList<String>();
        runMatrix(team, spare, team.doctor(), failures);
        runMatrix(team, spare, team.secretary(), failures);
        grant(team, Permission.FINANCE_READ, Permission.FINANCE_WRITE);
        runMatrix(team, spare, team.secretary().as(SECRETARY_WITH_FINANCE), failures);
        assertThat(failures).as("operations whose result differs from the matrix").isEmpty();
    }

    private void runMatrix(Team team, String spare, Caller caller, List<String> failures) throws Exception {
        for (var entry : matrix().entrySet()) {
            Operation operation = entry.getValue();
            Fixture fixture = fixture(team, caller).withMember(spare);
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
        assertThat(titles(help)).contains("حجز موعد", "أسئلة عن العيادة").doesNotContain("تسجيل دفعة", "تسجيل مراجعة");
        assertThat(titles(body(expect(200, get("/api/assistant/capabilities").session(doctor.session()))).path("help")))
                .contains("تسجيل دفعة", "تسجيل مراجعة");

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
        String secretaryAccount = TestAccounts.find(clinics, jdbc, secretary.identifier()).orElseThrow().accountId();
        assertThat(jdbc.queryForObject("SELECT created_by FROM ledger_entries WHERE id = ?", String.class, entry))
                .isEqualTo(secretaryAccount).isNotEqualTo(TestAccounts.find(clinics, jdbc, doctor.identifier()).orElseThrow().accountId());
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
        MvcResult signIn = expect(401, post("/api/auth/login").with(csrf()).param("identifier", secretary.identifier())
                .param("password", secretary.password()));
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
        assertThat(TestAccounts.find(clinics, jdbc, first.secretary().identifier())).isEmpty();
        expect(401, get("/api/patients").session(first.secretary().session()));
        expect(401, post("/api/auth/login").with(csrf()).param("identifier", first.secretary().identifier())
                .param("password", first.secretary().password()));

        // A disabled second membership does not count; the account works in its one active clinic again.
        jdbc.update("UPDATE clinic_memberships SET status = 'DISABLED' WHERE id = ?", extra);
        MockHttpSession again = login(first.secretary());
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
        String foreignItem = UUID.randomUUID().toString();
        expect(200, write(put(p + "/treatment-plan/items/" + foreignItem), theirs.doctor(), planItem()));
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
                new Foreign("list diagnosis forms", Set.of(Permission.VISITS_READ),
                        f -> get(p + "/diagnosis-forms").session(f.caller().session())),
                new Foreign("read diagnosis form", Set.of(Permission.VISITS_READ),
                        f -> get(p + "/diagnosis-forms/" + foreign.form()).session(f.caller().session())),
                new Foreign("save diagnosis form", Set.of(Permission.VISITS_WRITE),
                        f -> write(put(p + "/diagnosis-forms/" + UUID.randomUUID()), f, diagnosisForm())),
                new Foreign("overwrite their diagnosis form", Set.of(Permission.VISITS_WRITE),
                        f -> write(put(p + "/diagnosis-forms/" + foreign.form()), f, diagnosisForm())),
                new Foreign("read treatment plan", Set.of(Permission.VISITS_READ),
                        f -> get(p + "/treatment-plan").session(f.caller().session())),
                new Foreign("save treatment plan item", Set.of(Permission.VISITS_WRITE),
                        f -> write(put(p + "/treatment-plan/items/" + UUID.randomUUID()), f, planItem())),
                new Foreign("overwrite their treatment plan item", Set.of(Permission.VISITS_WRITE),
                        f -> write(put(p + "/treatment-plan/items/" + foreignItem), f, planItem())),
                new Foreign("list prescriptions", Set.of(Permission.PRESCRIPTIONS_READ),
                        f -> get(p + "/prescriptions").session(f.caller().session())),
                new Foreign("read prescription", Set.of(Permission.PRESCRIPTIONS_READ),
                        f -> get(p + "/prescriptions/" + foreign.prescription()).session(f.caller().session())),
                new Foreign("issue a prescription", Set.of(Permission.PRESCRIPTIONS_WRITE),
                        f -> write(post(p + "/prescriptions"), f, prescriptionBody())
                                .header("Idempotency-Key", UUID.randomUUID().toString())),
                new Foreign("check a prescription", Set.of(Permission.PRESCRIPTIONS_WRITE),
                        f -> write(post(p + "/prescriptions/check"), f, prescriptionBody())),
                new Foreign("cancel their prescription", Set.of(Permission.PRESCRIPTIONS_WRITE),
                        f -> write(post(p + "/prescriptions/" + foreign.prescription() + "/cancel"), f,
                                Map.of("reason", "x"))),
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
            Fixture own = new Fixture(caller, null, null, null, null, null, null, null, null);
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
        for (Object service : List.of(patientService, medicalHistoryService, appointmentService, dentalVisitService, prescriptionService,
                treatmentPlanService, attachmentService, ledgerService, statisticsService, assistantService, staff)) {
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
        var second = new StaffService.NewMember("ممرضة ثانية", TestAccounts.phone("staff-second"), TestAccounts.PIN,
                Role.SECRETARY, " ممرضة ", true);

        assertDenied(() -> staff.addMember(actor(team.secretary()), second));
        assertDenied(() -> staff.setPermissions(actor(team.secretary()), team.secretaryMembership(), Role.SECRETARY.preset()));
        assertDenied(() -> staff.disable(actor(team.secretary()), team.secretaryMembership()));

        // Only a secretary can be added for now, with a new phone, a name, and a real PIN.
        assertStatus(HttpStatus.BAD_REQUEST, () -> staff.addMember(doctor, new StaffService.NewMember(
                "طبيب", TestAccounts.phone("staff-doctor"), TestAccounts.PIN, Role.DOCTOR, null, true)));
        assertStatus(HttpStatus.BAD_REQUEST, () -> staff.addMember(doctor, new StaffService.NewMember(
                "قصيرة", TestAccounts.phone("staff-short"), "short", Role.SECRETARY, null, false)));
        assertStatus(HttpStatus.BAD_REQUEST, () -> staff.addMember(doctor, new StaffService.NewMember(
                "بلا رقم", "0112345678", TestAccounts.PIN, Role.SECRETARY, null, false)));
        assertStatus(HttpStatus.CONFLICT, () -> staff.addMember(doctor, new StaffService.NewMember(
                "مكررة", team.secretary().identifier(), TestAccounts.PIN, Role.SECRETARY, null, false)));
        assertThat(count("accounts")).as("a refused member leaves no account behind").isEqualTo(4);

        StaffService.Member nurse = staff.addMember(doctor, second);
        assertThat(nurse.jobTitle()).isEqualTo("ممرضة");
        assertThat(nurse.treatsPatients()).isTrue();
        assertThat(nurse.permissions()).isEqualTo(Role.SECRETARY.preset());
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = 'STAFF_ADDED' AND target_id = ? "
                + "AND actor_account_id = ?", Long.class, nurse.id(), doctor.accountId())).isEqualTo(1);

        // The clinic's doctor cannot lose a permission or be disabled, even by someone who manages staff.
        String doctorMembership = jdbc.queryForObject("SELECT id FROM clinic_memberships WHERE clinic_id = ? AND account_id = ?",
                String.class, team.clinicId(), doctor.accountId());
        assertStatus(HttpStatus.CONFLICT, () -> staff.setPermissions(doctor, doctorMembership, Set.of()));
        assertStatus(HttpStatus.CONFLICT, () -> staff.disable(doctor, doctorMembership));
        // STAFF_MANAGE is never granted through the service. A stored row, which only a direct write
        // can make, is still honoured as access but never lets the holder touch the doctor.
        assertStatus(HttpStatus.BAD_REQUEST, () -> staff.setPermissions(doctor, team.secretaryMembership(),
                Set.of(Permission.STAFF_MANAGE)));
        jdbc.update("INSERT INTO membership_permissions (clinic_id, membership_id, permission) VALUES (?, ?, 'STAFF_MANAGE')",
                team.clinicId(), team.secretaryMembership());
        Actor manager = actor(team.secretary());
        assertThat(manager.can(Permission.STAFF_MANAGE)).isTrue();
        assertStatus(HttpStatus.CONFLICT, () -> staff.disable(manager, doctorMembership));
        assertStatus(HttpStatus.CONFLICT, () -> staff.setPermissions(manager, doctorMembership, Set.of()));
        assertStatus(HttpStatus.CONFLICT, () -> staff.setPassword(manager, doctorMembership, PASSWORD + "x"));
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

    // ---- The staff endpoints ----

    @Test
    void theDoctorAddsASecretaryWhoUsesOnlyWhatWasGrantedAndIsSignedOutWhenDisabled() throws Exception {
        Team team = team("api");
        Caller doctor = team.doctor();
        String patient = patient(doctor, "مريضة", "0944000111");
        String balancePath = "/api/patients/" + patient + "/balance";

        // The name is trimmed and the phone normalised from Arabic-Indic digits; the preset applies when no keys are sent.
        MvcResult created = expect(201, write(post("/api/staff"), doctor, Map.of("name", "  ممرضة API ",
                "phone", "٠٩٣٣ ٤٥٦ ٧٨٩", "pin", TestAccounts.PIN, "jobTitle", "ممرضة")));
        JsonNode nurse = body(created);
        assertThat(nurse.path("name").asString()).isEqualTo("ممرضة API");
        assertThat(nurse.path("phone").asString()).isEqualTo("+963933456789");
        assertThat(nurse.has("email")).isTrue();
        assertThat(nurse.path("email").isNull()).isTrue();
        assertThat(nurse.path("role").asString()).isEqualTo("SECRETARY");
        assertThat(nurse.path("jobTitle").asString()).isEqualTo("ممرضة");
        assertThat(nurse.path("status").asString()).isEqualTo("ACTIVE");
        assertThat(names(nurse.path("permissions"))).containsExactlyElementsOf(
                Role.SECRETARY.preset().stream().sorted().map(Enum::name).toList());
        assertThat(text(created)).contains("\"isClinicDoctor\":false").doesNotContain("\"clinicDoctor\"", "password", "\"pin\"",
                TestAccounts.PIN);
        String id = nurse.path("id").asString();
        Caller she = new Caller(SECRETARY, "0933456789", TestAccounts.PIN, login("0933456789", TestAccounts.PIN));

        // The list: the clinic's doctor first with every key, then the members, each with the fields of the contract.
        MvcResult listing = expect(200, get("/api/staff").session(doctor.session()));
        JsonNode members = body(listing);
        assertThat(members).hasSize(3);
        assertThat(members.get(0).path("isClinicDoctor").asBoolean()).isTrue();
        assertThat(members.get(0).path("role").asString()).isEqualTo("DOCTOR");
        // The doctor is shown by the name she registered with (D63), and has no phone.
        assertThat(members.get(0).path("name").asString()).isEqualTo(DOCTOR_NAME);
        assertThat(members.get(0).path("email").asString()).isEqualTo("api-doctor@example.test");
        assertThat(members.get(0).path("phone").isNull()).isTrue();
        assertThat(members.get(2).path("name").asString()).isEqualTo("ممرضة API");
        assertThat(members.get(2).path("phone").asString()).isEqualTo("+963933456789");
        assertThat(members.get(2).path("email").isNull()).isTrue();
        assertThat(names(members.get(0).path("permissions"))).hasSize(Permission.values().length);
        assertThat(members.get(2).path("id").asString()).isEqualTo(id);
        assertThat(text(listing)).doesNotContain("password", "\"pin\"", PASSWORD, TestAccounts.PIN, "$2");

        // No finance until the doctor grants it; then the same session can; revoking closes it on her next request.
        expect(403, get(balancePath).session(she.session()));
        var withFinance = new ArrayList<>(names(nurse.path("permissions")));
        withFinance.add("FINANCE_READ");
        JsonNode granted = body(expect(200, write(patch("/api/staff/" + id), doctor, Map.of("permissions", withFinance))));
        assertThat(names(granted.path("permissions"))).contains("FINANCE_READ");
        expect(200, get(balancePath).session(she.session()));
        expect(200, write(patch("/api/staff/" + id), doctor, Map.of("permissions", names(nurse.path("permissions")))));
        expect(403, get(balancePath).session(she.session()));
        expect(200, get("/api/patients").session(she.session()));

        // The title: absent stays, null clears.
        expect(200, write(patch("/api/staff/" + id), doctor, Map.of("permissions", names(nurse.path("permissions")))));
        assertThat(body(expect(200, get("/api/auth/me").session(she.session()))).path("jobTitle").asString()).isEqualTo("ممرضة");
        JsonNode cleared = body(expect(200, write(patch("/api/staff/" + id), doctor,
                java.util.Collections.singletonMap("jobTitle", null))));
        assertThat(cleared.has("jobTitle")).isFalse();

        // Disabled: signed out on the next request, cannot sign in; enabled again: can, with the same keys.
        JsonNode disabled = body(expect(200, write(patch("/api/staff/" + id), doctor, Map.of("status", "DISABLED"))));
        assertThat(disabled.path("status").asString()).isEqualTo("DISABLED");
        assertThat(body(expect(401, get("/api/patients").session(she.session()))).path("code").asString())
                .isEqualTo("AUTHENTICATION_REQUIRED");
        assertThat(she.session().isInvalid()).isTrue();
        assertThat(body(expect(401, post("/api/auth/login").with(csrf()).param("identifier", she.identifier())
                .param("password", she.password()))).path("code").asString()).isEqualTo("INVALID_CREDENTIALS");
        assertThat(body(expect(200, get("/api/staff").session(doctor.session()))).get(2).path("status").asString())
                .isEqualTo("DISABLED");
        JsonNode enabled = body(expect(200, write(patch("/api/staff/" + id), doctor, Map.of("status", "ACTIVE"))));
        assertThat(enabled.path("status").asString()).isEqualTo("ACTIVE");
        MockHttpSession again = login(she);
        assertThat(names(body(expect(200, get("/api/auth/me").session(again))).path("permissions")))
                .containsExactlyElementsOf(Role.SECRETARY.preset().stream().sorted().map(Enum::name).toList());
        expect(403, get("/api/staff").session(again));
    }

    /**
     * A session records the password it was opened with. The doctor's new temporary password gives
     * the account a new hash, so every session opened with the old one stops on its next request.
     */
    @Test
    void aTemporaryPasswordLocksOutTheOldPasswordAndEndsTheOldSessions() throws Exception {
        Team team = team("reset");
        Caller doctor = team.doctor();
        Caller secretary = team.secretary();
        MockHttpSession second = login(secretary);
        String fresh = "48291736";
        expect(200, get("/api/patients").session(secretary.session()));
        expect(200, get("/api/patients").session(second));

        MvcResult reset = expect(204, write(post("/api/staff/" + team.secretaryMembership() + "/password"), doctor,
                Map.of("pin", fresh)));
        assertThat(text(reset)).isEmpty();

        for (MockHttpSession old : List.of(secretary.session(), second)) {
            assertThat(body(expect(401, get("/api/patients").session(old))).path("code").asString())
                    .isEqualTo("AUTHENTICATION_REQUIRED");
            assertThat(old.isInvalid()).isTrue();
        }
        assertThat(body(expect(401, post("/api/auth/login").with(csrf()).param("identifier", secretary.identifier())
                .param("password", secretary.password()))).path("code").asString()).isEqualTo("INVALID_CREDENTIALS");
        MockHttpSession next = login(secretary.identifier(), fresh);
        expect(200, get("/api/patients").session(next));
        // Her next password change by the doctor ends that session too; the doctor's own session is untouched.
        expect(204, write(post("/api/staff/" + team.secretaryMembership() + "/password"), doctor,
                Map.of("pin", secretary.password())));
        expect(401, get("/api/patients").session(next));
        expect(200, get("/api/staff").session(doctor.session()));
        expect(200, get("/api/patients").session(login(secretary)));

        // The stored hash is a hash, not the password, and the response of a refused request never echoes it.
        String hash = jdbc.queryForObject("SELECT password_hash FROM accounts WHERE id = ?", String.class,
                actor(secretary).accountId());
        assertThat(hash).startsWith("$2").doesNotContain(fresh, secretary.password());
        String shortPin = "7391826";
        MvcResult tooShort = expect(400, write(post("/api/staff/" + team.secretaryMembership() + "/password"), doctor,
                Map.of("pin", shortPin)));
        assertThat(text(tooShort)).doesNotContain(shortPin);
        expect(200, get("/api/patients").session(login(secretary)));
    }

    @Test
    void staffOfAnotherClinicAreNeverListedOrEditable() throws Exception {
        Team mine = team("iso-mine");
        Team theirs = team("iso-theirs");
        JsonNode listed = body(expect(200, get("/api/staff").session(mine.doctor().session())));
        assertThat(listed).hasSize(2);
        assertThat(listed.toString()).doesNotContain("iso-theirs", theirs.secretaryMembership());
        String theirDoctorMembership = jdbc.queryForObject(
                "SELECT id FROM clinic_memberships WHERE clinic_id = ? AND role = 'DOCTOR'", String.class, theirs.clinicId());

        Map<String, Long> before = checksums();
        for (String member : List.of(theirs.secretaryMembership(), theirDoctorMembership, UUID.randomUUID().toString())) {
            problem(404, "NOT_FOUND", write(patch("/api/staff/" + member), mine.doctor(), Map.of("jobTitle", "x")));
            problem(404, "NOT_FOUND", write(patch("/api/staff/" + member), mine.doctor(), Map.of("status", "DISABLED")));
            problem(404, "NOT_FOUND", write(patch("/api/staff/" + member), mine.doctor(),
                    Map.of("permissions", List.of("FINANCE_READ"))));
            problem(404, "NOT_FOUND", write(post("/api/staff/" + member + "/password"), mine.doctor(),
                    Map.of("pin", "48291736")));
            problem(404, "NOT_FOUND", write(patch("/api/staff/" + member), mine.doctor(), Map.of("name", "اسم")));
        }
        assertThat(checksums()).as("nothing of the other clinic changed").isEqualTo(before);
        expect(200, get("/api/patients").session(theirs.secretary().session()));
        login(theirs.secretary());
    }

    @Test
    void theDoctorCannotGrantStaffManageOrUnknownKeysOrWeakPinsOrBadOrTakenPhonesOrTouchTheClinicsDoctor() throws Exception {
        Team team = team("refuse");
        Caller doctor = team.doctor();
        String member = team.secretaryMembership();
        String doctorMembership = jdbc.queryForObject(
                "SELECT id FROM clinic_memberships WHERE clinic_id = ? AND role = 'DOCTOR'", String.class, team.clinicId());
        Map<String, Long> before = checksums();

        problem(400, "PERMISSION_NOT_GRANTABLE", write(post("/api/staff"), doctor, newStaff("grant",
                "permissions", List.of("PATIENTS_READ", "STAFF_MANAGE"))));
        problem(400, "PERMISSION_NOT_GRANTABLE", write(patch("/api/staff/" + member), doctor,
                Map.of("permissions", List.of("STAFF_MANAGE"))));
        problem(400, "UNKNOWN_PERMISSION", write(post("/api/staff"), doctor, newStaff("unknown",
                "permissions", List.of("PATIENTS_READ", "NOT_A_KEY"))));
        problem(400, "UNKNOWN_PERMISSION", write(patch("/api/staff/" + member), doctor,
                Map.of("permissions", List.of("NOT_A_KEY"))));
        problem(400, "UNKNOWN_PERMISSION", write(patch("/api/staff/" + member), doctor,
                Map.of("permissions", List.of("patients_read"))));
        problem(400, "UNKNOWN_TEMPLATE", write(post("/api/staff"), doctor, newStaff("template", "template", "DOCTOR")));
        problem(400, "UNKNOWN_TEMPLATE", write(post("/api/staff"), doctor, newStaff("template", "template", "nurse")));
        // A PIN that is not eight digits or is obvious is a weak password with a generic reason; a phone that is not a
        // Syrian mobile number is invalid; a missing, too-long, or unknown field is a malformed request.
        for (String pin : List.of("7391826", "739182645", "7391826a", "")) {
            JsonNode refused = body(expect(400, write(post("/api/staff"), doctor, newStaff("pin", "pin", pin))));
            assertThat(refused.path("code").asString()).as("PIN [" + pin + "]")
                    .isEqualTo(pin.isEmpty() ? "VALIDATION_FAILED" : "WEAK_PASSWORD");
            if (!pin.isEmpty()) assertThat(refused.path("reason").asString()).isEqualTo("PIN_FORMAT");
        }
        for (String pin : List.of("11111111", "12345678", "87654321", "23456789")) {
            JsonNode refused = body(expect(400, write(post("/api/staff"), doctor, newStaff("pin", "pin", pin))));
            assertThat(refused.path("code").asString()).isEqualTo("WEAK_PASSWORD");
            assertThat(refused.path("reason").asString()).as(pin).isEqualTo("PIN_OBVIOUS");
            assertThat(refused.toString()).doesNotContain(pin);
        }
        problem(400, "WEAK_PASSWORD", write(post("/api/staff"), doctor, Map.of("name", "ن", "phone", "0933123456",
                "pin", "33123456")));
        for (String phone : List.of("0112345678", "+966112345678", "12345", "abc")) {
            problem(400, "INVALID_PHONE", write(post("/api/staff"), doctor, newStaff("phone", "phone", phone)));
        }
        problem(400, "VALIDATION_FAILED", write(post("/api/staff"), doctor, newStaff("long", "pin", "x".repeat(73))));
        problem(400, "VALIDATION_FAILED", write(post("/api/staff"), doctor,
                newStaff("title", "jobTitle", "x".repeat(81))));
        problem(400, "VALIDATION_FAILED", write(post("/api/staff"), doctor, newStaff("name", "name", " ")));
        problem(400, "VALIDATION_FAILED", write(post("/api/staff"), doctor, newStaff("name", "name", "x".repeat(81))));
        problem(400, "VALIDATION_FAILED", write(post("/api/staff"), doctor, newStaff("role", "role", "DOCTOR")));
        problem(400, "VALIDATION_FAILED", write(post("/api/staff"), doctor,
                newStaff("email", "email", "someone@example.test")));
        problem(400, "VALIDATION_FAILED", write(post("/api/staff"), doctor,
                Map.of("name", "بلا هاتف", "pin", TestAccounts.PIN)));
        problem(400, "WEAK_PASSWORD", write(post("/api/staff/" + member + "/password"), doctor, Map.of("pin", "Short-1")));
        problem(400, "VALIDATION_FAILED", write(post("/api/staff/" + member + "/password"), doctor,
                Map.of("password", TestAccounts.PIN)));
        problem(400, "VALIDATION_FAILED", write(post("/api/staff/" + member + "/password"), doctor, Map.of()));
        problem(400, "VALIDATION_FAILED", write(patch("/api/staff/" + member), doctor, Map.of()));
        problem(400, "VALIDATION_FAILED", write(patch("/api/staff/" + member), doctor, Map.of("colour", "red")));
        problem(400, "VALIDATION_FAILED", write(patch("/api/staff/" + member), doctor, Map.of("phone", "0933123456")));
        problem(400, "VALIDATION_FAILED", write(patch("/api/staff/" + member), doctor, Map.of("status", "PAUSED")));
        problem(400, "VALIDATION_FAILED", write(patch("/api/staff/" + member), doctor, Map.of("jobTitle", "x".repeat(81))));
        problem(400, "VALIDATION_FAILED", write(patch("/api/staff/" + member), doctor, Map.of("jobTitle", 5)));
        problem(400, "VALIDATION_FAILED", write(patch("/api/staff/" + member), doctor, Map.of("name", 5)));
        problem(400, "VALIDATION_FAILED", write(patch("/api/staff/" + member), doctor, Map.of("name", " ")));
        problem(400, "VALIDATION_FAILED", write(patch("/api/staff/" + member), doctor, Map.of("name", "x".repeat(81))));
        problem(400, "VALIDATION_FAILED", write(patch("/api/staff/" + member), doctor, Map.of("permissions", List.of(5))));
        // The clinic's own doctor: not edited, disabled, or given a PIN, by the doctor either.
        problem(409, "CLINIC_DOCTOR_PROTECTED", write(patch("/api/staff/" + doctorMembership), doctor, Map.of("jobTitle", "x")));
        problem(409, "CLINIC_DOCTOR_PROTECTED", write(patch("/api/staff/" + doctorMembership), doctor, Map.of("name", "x")));
        problem(409, "CLINIC_DOCTOR_PROTECTED", write(patch("/api/staff/" + doctorMembership), doctor, Map.of("status", "DISABLED")));
        problem(409, "CLINIC_DOCTOR_PROTECTED", write(patch("/api/staff/" + doctorMembership), doctor, Map.of("permissions", List.of())));
        problem(409, "CLINIC_DOCTOR_PROTECTED", write(post("/api/staff/" + doctorMembership + "/password"), doctor,
                Map.of("pin", "48291736")));
        // A phone that has an account answers PHONE_TAKEN in any spelling, whoever holds it.
        problem(409, "PHONE_TAKEN", write(post("/api/staff"), doctor, newStaff("taken", "phone", team.secretary().identifier())));
        problem(409, "PHONE_TAKEN", write(post("/api/staff"), doctor, newStaff("taken", "phone", "  +963 "
                + team.secretary().identifier().substring(1) + " ")));
        assertThat(checksums()).as("refused requests change nothing").isEqualTo(before);
        login(doctor);

        // A disabled member keeps the phone taken, and a refused member leaves no account behind.
        expect(200, write(patch("/api/staff/" + member), doctor, Map.of("status", "DISABLED")));
        problem(409, "PHONE_TAKEN", write(post("/api/staff"), doctor, newStaff("taken", "phone", team.secretary().identifier())));
        assertThat(count("accounts")).isEqualTo(2);

        // A secretary with every key but STAFF_MANAGE still gets 403 on every staff operation.
        expect(200, write(patch("/api/staff/" + member), doctor, Map.of("status", "ACTIVE")));
        var everyOtherKey = EnumSet.complementOf(EnumSet.of(Permission.STAFF_MANAGE));
        grant(team, everyOtherKey.toArray(Permission[]::new));
        Caller secretary = team.secretary();
        before = checksums();
        problem(403, "ACCESS_DENIED", get("/api/staff").session(secretary.session()));
        problem(403, "ACCESS_DENIED", get("/api/staff/templates").session(secretary.session()));
        problem(403, "ACCESS_DENIED", write(post("/api/staff"), secretary, newStaff("by-secretary")));
        problem(403, "ACCESS_DENIED", write(patch("/api/staff/" + member), secretary, Map.of("jobTitle", "x")));
        problem(403, "ACCESS_DENIED", write(patch("/api/staff/" + member), secretary, Map.of("name", "x")));
        problem(403, "ACCESS_DENIED", write(post("/api/staff/" + doctorMembership + "/password"), secretary,
                Map.of("pin", "48291736")));
        assertThat(checksums()).isEqualTo(before);
    }

    @Test
    void staffChangesAreAuditedForTheActingAccountWithoutAnyPassword() throws Exception {
        Team team = team("audit");
        Caller doctor = team.doctor();
        String doctorAccount = actor(doctor).accountId();
        String first = "19283746";
        String second = "58392017";
        String id = body(expect(201, write(post("/api/staff"), doctor, Map.of("name", "موظفة التدقيق",
                "phone", "0933 777 888", "pin", first, "permissions", List.of("PATIENTS_READ"))))).path("id").asString();
        expect(200, write(patch("/api/staff/" + id), doctor, Map.of("jobTitle", "مساعدة", "permissions",
                List.of("PATIENTS_READ", "FINANCE_READ"))));
        // Saying the same again changes nothing and is not audited.
        expect(200, write(patch("/api/staff/" + id), doctor, Map.of("jobTitle", "مساعدة", "permissions",
                List.of("FINANCE_READ", "PATIENTS_READ"))));
        expect(200, write(patch("/api/staff/" + id), doctor, Map.of("status", "DISABLED")));
        expect(200, write(patch("/api/staff/" + id), doctor, Map.of("status", "DISABLED")));
        expect(200, write(patch("/api/staff/" + id), doctor, Map.of("status", "ACTIVE")));
        expect(204, write(post("/api/staff/" + id + "/password"), doctor, Map.of("pin", second)));

        assertThat(jdbc.queryForList("SELECT action FROM audit_events WHERE target_id = ?", String.class, id))
                .containsExactlyInAnyOrder("STAFF_ADDED", "STAFF_UPDATED", "STAFF_DISABLED", "STAFF_ENABLED", "STAFF_PASSWORD_SET");
        assertThat(jdbc.queryForList("SELECT DISTINCT actor_account_id FROM audit_events WHERE target_id = ?", String.class, id))
                .containsExactly(doctorAccount);
        assertThat(jdbc.queryForList("SELECT DISTINCT clinic_id FROM audit_events WHERE target_id = ?", String.class, id))
                .containsExactly(team.clinicId());
        String stored = String.join("\n", jdbc.queryForList("SELECT CONCAT_WS('|', id, clinic_id, actor_account_id, action, "
                + "target_id, target_version, occurred_at) FROM audit_events", String.class));
        assertThat(stored).isNotBlank().doesNotContain(first, second, PASSWORD);
        String hash = jdbc.queryForObject("SELECT password_hash FROM accounts WHERE phone = '+963933777888'", String.class);
        assertThat(hash).startsWith("$2").doesNotContain(first, second);
        // Nothing that could be logged carries the password.
        assertThat(new StaffService.NewMember("a", "0933777888", first, Role.SECRETARY, null, false).toString())
                .doesNotContain(first);
        assertThat(new com.clinics.identity.StaffController.NewStaff("a", "0933777888", first, null, null, null).toString())
                .doesNotContain(first);
        assertThat(new com.clinics.identity.StaffController.NewPin(first).toString()).doesNotContain(first);
    }

    // ---- Helpers ----

    /** The response has this status and this problem code. */
    private void problem(int status, String code, RequestBuilder request) throws Exception {
        MvcResult result = expect(status, request);
        assertThat(body(result).path("code").asString()).as(result.getRequest().getMethod() + " "
                + result.getRequest().getRequestURI()).isEqualTo(code);
    }

    /** A clinic whose doctor signs in by email and PIN and whose secretary signs in by phone and PIN. */
    /** A valid new-staff body for this seed (its own phone, the shared PIN), with the given fields replaced or added. */
    private static Map<String, Object> newStaff(String seed, Object... replaced) {
        var body = new LinkedHashMap<String, Object>();
        body.put("name", "موظفة " + seed);
        body.put("phone", TestAccounts.phone(seed));
        body.put("pin", TestAccounts.PIN);
        for (int i = 0; i < replaced.length; i += 2) body.put((String) replaced[i], replaced[i + 1]);
        return body;
    }

    private Team team(String tag) throws Exception {
        String doctorEmail = tag + "-doctor@example.test";
        String secretaryPhone = TestAccounts.phone(tag + "-secretary");
        var registered = registrations.register(new RegistrationService.Registration(doctorEmail, PASSWORD, "عيادة " + tag, ZONE,
                DOCTOR_NAME));
        var member = staff.addMember(TestAccounts.find(clinics, jdbc, doctorEmail).orElseThrow(),
                TestAccounts.secretary(tag + "-secretary"));
        return new Team(registered.clinic().id(),
                new Caller(DOCTOR, doctorEmail, PASSWORD, login(doctorEmail, PASSWORD)),
                new Caller(SECRETARY, secretaryPhone, TestAccounts.PIN, login(secretaryPhone, TestAccounts.PIN)),
                member.id());
    }

    /** The secretary's keys become the preset plus {@code extra}; the doctor does it, as the screen of 1.2 will. */
    private void grant(Team team, Permission... extra) {
        var permissions = EnumSet.copyOf(Role.SECRETARY.preset());
        permissions.addAll(List.of(extra));
        staff.setPermissions(actor(team.doctor()), team.secretaryMembership(), permissions);
    }

    private Actor actor(Caller caller) {
        return TestAccounts.find(clinics, jdbc, caller.identifier()).orElseThrow();
    }

    private MockHttpSession login(Caller caller) throws Exception {
        return login(caller.identifier(), caller.password());
    }

    private MockHttpSession login(String identifier, String password) throws Exception {
        MvcResult result = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", identifier)
                .param("password", password)).andReturn();
        assertThat(result.getResponse().getStatus()).as("login of " + identifier).isEqualTo(204);
        return (MockHttpSession) result.getRequest().getSession(false);
    }

    /** Fresh records in the team's clinic, created by its doctor, for one request by {@code caller}. */
    /** A fresh activation code for the clinic that owns the patient, as the owner would make it. */
    private String activationCode(String patient) {
        String clinic = jdbc.queryForObject("SELECT clinic_id FROM patients WHERE id = ?", String.class, patient);
        var plan = subscriptions.createPlan(new com.clinics.licensing.Subscriptions.PlanInput("خطة " + UUID.randomUUID(), 30,
                java.math.BigDecimal.TEN, com.clinics.finance.Currency.USD, true));
        return subscriptions.issueCode(clinic, new com.clinics.licensing.Subscriptions.Terms(plan.id(), null, null, null),
                UUID.randomUUID().toString()).code();
    }

    private Fixture fixture(Team team, Caller caller) throws Exception {
        Caller doctor = team.doctor();
        String patient = patient(doctor, "مريضة تجريبية", "0944000111");
        String appointment = book(doctor, patient, today().plusDays(3) + "T10:00:00+03:00");
        String attachment = body(expect(201, multipart("/api/patients/" + patient + "/attachments").file(pdf())
                .session(doctor.session()).with(csrf()))).path("id").asString();
        String form = UUID.randomUUID().toString();
        expect(200, write(put("/api/patients/" + patient + "/diagnosis-forms/" + form), doctor, diagnosisForm()));
        String prescription = UUID.randomUUID().toString();
        expect(201, write(post("/api/patients/" + patient + "/prescriptions"), doctor, prescriptionBody())
                .header("Idempotency-Key", prescription));
        return new Fixture(caller, patient, appointment, attachment, pay(doctor, patient, "10", "USD"), null, form,
                prescription, body(expect(201, write(post("/api/expenses"), doctor, expense())
                        .header("Idempotency-Key", UUID.randomUUID().toString()))).path("id").asString());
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

    /** The smallest content the photo route accepts: the JPEG signature. */
    private static MockMultipartFile photo() {
        return new MockMultipartFile("file", "me.jpg", "image/jpeg", new byte[] {(byte) 0xff, (byte) 0xd8, (byte) 0xff});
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
