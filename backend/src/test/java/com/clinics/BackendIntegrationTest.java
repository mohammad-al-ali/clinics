package com.clinics;

import static org.assertj.core.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

import java.time.LocalDate;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import com.clinics.appointments.AppointmentService;
import com.clinics.identity.Actor;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.Permission;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import com.clinics.patients.PatientService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

@SpringBootTest(webEnvironment=SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties={"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class BackendIntegrationTest {
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired StaffService staff;
    @Autowired ClinicContext clinics;
    @Autowired AppointmentService bookings;
    @Autowired PasswordEncoder passwords;
    @Autowired PlatformTransactionManager transactions;
    @LocalServerPort int port;

    private static final String PASSWORD = TestAccounts.DOCTOR_PIN;
    private record Doctor(String clinic, String email, MockHttpSession session) {}

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database")
                .startsWith("clinics_test_");
        jdbc.update("DELETE FROM sync_log");
        jdbc.update("DELETE FROM appointments");
        jdbc.update("DELETE FROM login_throttle");
        jdbc.update("DELETE FROM audit_events");
        jdbc.update("DELETE FROM patient_attachments");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        jdbc.update("DELETE FROM ledger_entries");
        jdbc.update("DELETE FROM dental_visit_procedures");
        jdbc.update("DELETE FROM dental_visits");
        jdbc.update("DELETE FROM patient_medical_history_revisions");
        jdbc.update("DELETE FROM patient_medical_histories");
        jdbc.update("DELETE FROM patients");
        jdbc.update("DELETE FROM membership_permissions");
        jdbc.update("DELETE FROM clinic_memberships");
        jdbc.update("DELETE FROM clinics");
        jdbc.update("DELETE FROM accounts");
    }

    @Test
    void publicClientAssetsDoNotExposePatientApis() throws Exception {
        mvc.perform(get("/assets/nonexistent-test-file")).andExpect(status().isNotFound());
        mvc.perform(get("/api/patients")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/appointments")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/auth/me")).andExpect(status().isUnauthorized());
    }

    @Test
    void patientEditPreservesBookingsRejectsStaleWritesAndAuditsOnlySuccessfulChanges() throws Exception {
        Doctor owner = doctor("edit-owner@example.test");
        Doctor other = doctor("edit-other@example.test");
        var original = patient(owner, "Synthetic before", "000");
        String id = original.path("id").asString();
        String path = "/api/patients/" + id;
        String booking = body(book(owner, UUID.randomUUID().toString(),
                Map.of("patientId", id, "arrivalAt", "2026-11-10T10:00:00+03:00"))
                .andExpect(status().isCreated()).andReturn()).path("id").asString();
        String change = """
                {"name":" اسم تجريبي جديد ","phone":"001","sex":"MALE","birthDate":"1990-05-01","version":0}
                """;
        mvc.perform(put(path).session(owner.session()).contentType(MediaType.APPLICATION_JSON).content(change))
                .andExpect(status().isForbidden());
        // What a caller may do comes from the membership, not from a role in the session.
        mvc.perform(put(path).session(secretaryWithout(owner, "edit-staff@example.test", Permission.PATIENTS_WRITE))
                .with(csrf()).contentType(MediaType.APPLICATION_JSON).content(change))
                .andExpect(status().isForbidden()).andExpect(jsonPath("$.code").value("ACCESS_DENIED"));
        mvc.perform(put(path).with(user("nobody@example.test").roles("DOCTOR")).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(change)).andExpect(status().isUnauthorized());
        mvc.perform(put(path).session(other.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON).content(change))
                .andExpect(status().isNotFound());
        mvc.perform(put(path).session(owner.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON).content(change))
                .andExpect(status().isOk()).andExpect(jsonPath("$.id").value(id))
                .andExpect(jsonPath("$.createdAt").value(original.path("createdAt").asString()))
                .andExpect(jsonPath("$.name").value("اسم تجريبي جديد")).andExpect(jsonPath("$.version").value(1));
        mvc.perform(put(path).session(owner.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(change.replace("001", "002")))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("STALE_VERSION"));
        mvc.perform(get("/api/appointments/" + booking).session(owner.session()))
                .andExpect(status().isOk()).andExpect(jsonPath("$.patientId").value(id))
                .andExpect(jsonPath("$.patientPhone").value("001"));
        // Adding the secretary above is audited too; of the patient's edits only the successful one is.
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = 'PATIENT_UPDATED'", Long.class))
                .isEqualTo(1);
        assertThat(jdbc.queryForObject("""
                SELECT COUNT(*) FROM audit_events e JOIN clinics c
                  ON e.clinic_id = c.id AND e.actor_account_id = c.doctor_id
                WHERE e.clinic_id = ? AND e.target_id = ? AND e.target_version = 1
                  AND e.action = 'PATIENT_UPDATED'
                """, Long.class, owner.clinic(), id)).isEqualTo(1);
    }

    @Test
    void statisticsUseClinicLocalBoundariesAndNeverIncludeAnotherClinic() throws Exception {
        Doctor owner = doctor("stats-owner@example.test");
        Doctor other = doctor("stats-other@example.test");
        String patient = patient(owner, "Synthetic", "000").path("id").asString();
        String foreignPatient = patient(other, "Synthetic", "000").path("id").asString();
        String from = "2025-04-09T21:00:00Z";
        String until = "2025-04-10T21:00:00Z";
        String booking = body(book(owner, UUID.randomUUID().toString(), Map.of("patientId", patient, "arrivalAt", from))
                .andExpect(status().isCreated()).andReturn()).path("id").asString();
        mvc.perform(patch("/api/appointments/" + booking + "/status").session(owner.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content("{\"status\":\"ARRIVED\",\"version\":0}"))
                .andExpect(status().isOk());
        book(owner, UUID.randomUUID().toString(), Map.of("patientId", patient, "arrivalAt", until))
                .andExpect(status().isCreated());
        book(other, UUID.randomUUID().toString(), Map.of("patientId", foreignPatient, "arrivalAt", from))
                .andExpect(status().isCreated());
        String visitBody = "{\"occurredAt\":\"" + from + "\",\"notes\":\"Synthetic\"}";
        mvc.perform(post("/api/patients/" + patient + "/visits").session(owner.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(visitBody)).andExpect(status().isCreated());
        mvc.perform(post("/api/patients/" + foreignPatient + "/visits").session(other.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(visitBody)).andExpect(status().isCreated());
        String path = "/api/statistics/activity";
        mvc.perform(get(path).session(owner.session()).param("from", "2025-04-10").param("to", "2025-04-10"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.timezone").value("Asia/Baghdad"))
                .andExpect(jsonPath("$.appointments.booked").value(0))
                .andExpect(jsonPath("$.appointments.arrived").value(1))
                .andExpect(jsonPath("$.appointments.cancelled").value(0))
                .andExpect(jsonPath("$.completedVisits").value(1));
        mvc.perform(get(path).session(owner.session()).param("from", "2025-01-01").param("to", "2025-04-10"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void dentalHistoryPreservesMixedDentitionAndOrdersVisitsByOccurrence() throws Exception {
        Doctor owner = doctor("visits@example.test");
        String id = patient(owner, "Synthetic", "000").path("id").asString();
        String path = "/api/patients/" + id + "/visits";
        String mixed = """
                {"occurredAt":"2025-04-10T10:00:00+03:00","procedures":[
                  {"description":"حشوة","toothCode":"46"},
                  {"description":"فحص","toothCode":"84"},
                  {"description":"استشارة عامة"}
                ]}
                """;
        JsonNode saved = body(mvc.perform(post(path).session(owner.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(mixed))
                .andExpect(status().isCreated()).andReturn());
        String notesOnly = """
                {"occurredAt":"2025-04-09T07:00:00Z","notes":"ملاحظة تجريبية"}
                """;
        mvc.perform(post(path).session(owner.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(notesOnly)).andExpect(status().isCreated());
        JsonNode history = body(mvc.perform(get(path).session(owner.session()).param("size", "1"))
                .andExpect(status().isOk()).andExpect(jsonPath("$[0].occurredAt").value("2025-04-10T07:00:00Z"))
                .andExpect(jsonPath("$[0].procedures[0].toothCode").value("46"))
                .andExpect(jsonPath("$[0].procedures[1].toothCode").value("84"))
                .andExpect(jsonPath("$[0].procedures[2].description").value("استشارة عامة"))
                .andReturn());
        assertThat(history.size()).isEqualTo(1);
        assertThat(history.get(0)).isEqualTo(saved);
        assertThat(history.get(0).at("/procedures/2/toothCode").isNull()).isTrue();
        mvc.perform(get(path).session(owner.session()).param("page", "1").param("size", "1"))
                .andExpect(status().isOk()).andExpect(jsonPath("$[0].notes").value("ملاحظة تجريبية"))
                .andExpect(jsonPath("$[0].procedures").isEmpty());
    }

    @Test
    void dentalVisitsRequireDoctorRoleCsrfAndPatientOwnership() throws Exception {
        Doctor owner = doctor("visit-owner@example.test");
        Doctor other = doctor("visit-other@example.test");
        String id = patient(owner, "Synthetic", "000").path("id").asString();
        String sibling = patient(owner, "Synthetic sibling", "000").path("id").asString();
        String path = "/api/patients/" + id + "/visits";
        String data = """
                {"occurredAt":"2025-04-09T07:00:00Z","notes":"Synthetic note"}
                """;
        mvc.perform(get(path)).andExpect(status().isUnauthorized());
        mvc.perform(get(path).session(secretaryWithout(owner, "visit-staff@example.test", Permission.VISITS_READ)))
                .andExpect(status().isForbidden());
        mvc.perform(post(path).session(owner.session()).contentType(MediaType.APPLICATION_JSON).content(data))
                .andExpect(status().isForbidden());
        mvc.perform(post(path).session(other.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(data)).andExpect(status().isNotFound());
        mvc.perform(post(path).session(owner.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(data)).andExpect(status().isCreated());
        mvc.perform(get(path).session(other.session())).andExpect(status().isNotFound());
        mvc.perform(get("/api/patients/" + sibling + "/visits").session(owner.session()))
                .andExpect(status().isOk()).andExpect(content().json("[]"));
        assertThat(count("dental_visits")).isEqualTo(1);
    }

    @Test
    void dentalVisitsRejectInvalidToothCodesAndEmptyOrUndatedRecords() throws Exception {
        Doctor owner = doctor("invalid-visit@example.test");
        String id = patient(owner, "Synthetic", "000").path("id").asString();
        String path = "/api/patients/" + id + "/visits";
        String prefix = "{\"occurredAt\":\"2025-04-09T07:00:00Z\"";
        for (String invalid : List.of(prefix + "}",
                "{\"occurredAt\":\"2025-04-09T07:00:00\",\"notes\":\"Synthetic\"}",
                "{\"occurredAt\":\"9999-01-01T00:00:00Z\",\"notes\":\"Synthetic\"}",
                prefix + ",\"procedures\":[{\"description\":\"Synthetic\",\"toothCode\":\"56\"}]}",
                prefix + ",\"procedures\":[{\"description\":\"Synthetic\",\"toothCode\":46}]}",
                prefix + ",\"procedures\":[{\"description\":\" \"}]}")) {
            mvc.perform(post(path).session(owner.session()).with(csrf())
                    .contentType(MediaType.APPLICATION_JSON).content(invalid))
                    .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("VALIDATION_FAILED"));
        }
        assertThat(count("dental_visits")).isZero();
        assertThat(count("dental_visit_procedures")).isZero();
    }

    @Test
    void attachmentUploadListAndDownloadAreScopedToDoctorAndPatient() throws Exception {
        Doctor owner = doctor("owner@example.test");
        Doctor other = doctor("other@example.test");
        String id = patient(owner, "Synthetic", "000").path("id").asString();
        String sibling = patient(owner, "Synthetic sibling", "000").path("id").asString();
        String path = "/api/patients/" + id + "/attachments";
        byte[] bytes = "%PDF-1.7\nSynthetic fixture".getBytes(java.nio.charset.StandardCharsets.US_ASCII);
        var file = new MockMultipartFile("file", "../تقرير.pdf", "application/octet-stream", bytes);
        mvc.perform(multipart(path).file(file).session(owner.session())).andExpect(status().isForbidden());
        mvc.perform(multipart(path).file(file).session(other.session()).with(csrf()))
                .andExpect(status().isNotFound());
        var uploaded = body(mvc.perform(multipart(path).file(file).session(owner.session()).with(csrf()))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.filename").value("تقرير.pdf"))
                .andExpect(jsonPath("$.mediaType").value("application/pdf")).andReturn());
        String attachmentId = uploaded.path("id").asString();
        String download = path + "/" + attachmentId;
        mvc.perform(get(path).session(owner.session())).andExpect(status().isOk())
                .andExpect(jsonPath("$[0].id").value(attachmentId))
                .andExpect(jsonPath("$[0].content").doesNotExist());
        mvc.perform(get(download).session(owner.session())).andExpect(status().isOk())
                .andExpect(header().string("Cache-Control", "no-store"))
                .andExpect(header().string("X-Content-Type-Options", "nosniff"))
                .andExpect(header().string("Content-Disposition", org.hamcrest.Matchers.startsWith("attachment;")))
                .andExpect(content().bytes(bytes));
        mvc.perform(get(path).session(other.session())).andExpect(status().isNotFound());
        mvc.perform(get(download).session(other.session())).andExpect(status().isNotFound());
        mvc.perform(get("/api/patients/" + sibling + "/attachments/" + attachmentId).session(owner.session()))
                .andExpect(status().isNotFound());
        mvc.perform(get(download).session(secretaryWithout(owner, "files-staff@example.test", Permission.FILES_READ)))
                .andExpect(status().isForbidden());
        mvc.perform(get(download)).andExpect(status().isUnauthorized());
        assertThat(count("patient_attachments")).isEqualTo(1);
    }

    @Test
    void attachmentRejectsEmptySpoofedAndOversizedFiles() throws Exception {
        Doctor owner = doctor("owner@example.test");
        String id = patient(owner, "Synthetic", "000").path("id").asString();
        String path = "/api/patients/" + id + "/attachments";
        mvc.perform(multipart(path).session(owner.session()).with(csrf()))
                .andExpect(status().isBadRequest());
        mvc.perform(multipart(path).file(new MockMultipartFile("file", "empty.pdf", "application/pdf", new byte[0]))
                .session(owner.session()).with(csrf())).andExpect(status().isBadRequest());
        mvc.perform(multipart(path).file(new MockMultipartFile("file", "fake.pdf", "application/pdf", "<html>".getBytes()))
                .session(owner.session()).with(csrf())).andExpect(status().isUnsupportedMediaType());
        mvc.perform(multipart(path).file(new MockMultipartFile("file", "large.pdf", "application/pdf", new byte[5242881]))
                .session(owner.session()).with(csrf())).andExpect(status().isContentTooLarge());
        assertThat(count("patient_attachments")).isZero();
    }

    @Test
    void realHttpCookieAndCsrfJourneyCanRegisterLoginAndBook() throws Exception {
        var cookies = new java.net.CookieManager(null, java.net.CookiePolicy.ACCEPT_ALL);
        var client = java.net.http.HttpClient.newBuilder().cookieHandler(cookies).build();
        var base = "http://127.0.0.1:" + port;
        var initial = client.send(java.net.http.HttpRequest.newBuilder(java.net.URI.create(base + "/api/auth/csrf"))
                .GET().build(), java.net.http.HttpResponse.BodyHandlers.ofString());
        assertThat(initial.statusCode()).isEqualTo(200);
        assertThat(initial.headers().firstValue("Set-Cookie").orElseThrow()).contains("HttpOnly", "SameSite=Lax");
        JsonNode csrfToken = json.readTree(initial.body());
        String anonymousSessionId = sessionCookie(cookies);
        var register = client.send(java.net.http.HttpRequest.newBuilder(java.net.URI.create(base + "/api/auth/register"))
                .header("Content-Type", "application/json")
                .header(csrfToken.path("headerName").asString(), csrfToken.path("token").asString())
                .POST(java.net.http.HttpRequest.BodyPublishers.ofString(registration("http@example.test", "Asia/Baghdad")))
                .build(), java.net.http.HttpResponse.BodyHandlers.ofString());
        assertThat(register.statusCode()).isEqualTo(201);
        String form = "email=http%40example.test&password=" + java.net.URLEncoder.encode(PASSWORD, java.nio.charset.StandardCharsets.UTF_8);
        var login = client.send(java.net.http.HttpRequest.newBuilder(java.net.URI.create(base + "/api/auth/login"))
                .header("Content-Type", "application/x-www-form-urlencoded")
                .header(csrfToken.path("headerName").asString(), csrfToken.path("token").asString())
                .POST(java.net.http.HttpRequest.BodyPublishers.ofString(form)).build(),
                java.net.http.HttpResponse.BodyHandlers.ofString());
        assertThat(login.statusCode()).isEqualTo(204);
        // Session fixation protection in the real container: login issues a new session id.
        assertThat(sessionCookie(cookies)).isNotEqualTo(anonymousSessionId);
        var refreshed = client.send(java.net.http.HttpRequest.newBuilder(java.net.URI.create(base + "/api/auth/csrf"))
                .GET().build(), java.net.http.HttpResponse.BodyHandlers.ofString());
        JsonNode fresh = json.readTree(refreshed.body());
        String booking = json.writeValueAsString(Map.of("newPatient", Map.of("name", "اختبار HTTP", "phone", "000"),
                "arrivalAt", "2026-11-10T10:00:00+03:00"));
        var result = client.send(java.net.http.HttpRequest.newBuilder(java.net.URI.create(base + "/api/appointments"))
                .header("Content-Type", "application/json").header("Idempotency-Key", UUID.randomUUID().toString())
                .header(fresh.path("headerName").asString(), fresh.path("token").asString())
                .POST(java.net.http.HttpRequest.BodyPublishers.ofString(booking)).build(),
                java.net.http.HttpResponse.BodyHandlers.ofString());
        assertThat(result.statusCode()).isEqualTo(201);
        assertThat(json.readTree(result.body()).path("patientName").asString()).isEqualTo("اختبار HTTP");
        assertThat(count("appointments")).isEqualTo(1);
        assertThat(count("patients")).isEqualTo(1);
    }

    @Test
    void anonymousAccessAndCsrfAreEnforced() throws Exception {
        mvc.perform(get("/api/patients")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                .content(registration("anon@example.test", "Asia/Baghdad"))).andExpect(status().isForbidden());
        mvc.perform(post("/api/auth/login").param("email", "nobody@example.test").param("password", PASSWORD))
                .andExpect(status().isForbidden());
    }

    @Test
    void realCsrfSessionLoginAndLogoutWorkAndPasswordsStayPrivate() throws Exception {
        var initial = mvc.perform(get("/api/auth/csrf")).andExpect(status().isOk()).andReturn();
        var anonymous = (MockHttpSession) initial.getRequest().getSession(false);
        JsonNode token = body(initial);
        mvc.perform(post("/api/auth/register").session(anonymous)
                .header(token.path("headerName").asString(), token.path("token").asString())
                .contentType(MediaType.APPLICATION_JSON).content(registration("doctor@example.test", "Asia/Damascus")))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.clinic.timezone").value("Asia/Damascus"))
                .andExpect(content().string(org.hamcrest.Matchers.not(org.hamcrest.Matchers.containsString(PASSWORD))));
        String hash = jdbc.queryForObject("SELECT password_hash FROM accounts", String.class);
        assertThat(hash).isNotEqualTo(PASSWORD);
        assertThat(passwords.matches(PASSWORD, hash)).isTrue();
        String oldSessionId = anonymous.getId();
        var login = mvc.perform(post("/api/auth/login").session(anonymous).with(sessionIdFromCookie(anonymous))
                .header(token.path("headerName").asString(), token.path("token").asString())
                .param("email", "DOCTOR@EXAMPLE.TEST").param("password", PASSWORD))
                .andExpect(status().isNoContent()).andReturn();
        var session = (MockHttpSession) login.getRequest().getSession(false);
        assertThat(session.getId()).isNotEqualTo(oldSessionId);
        mvc.perform(get("/api/auth/me").session(session)).andExpect(status().isOk());
        // The pre-login token is cleared. Fetch a fresh token after authentication.
        JsonNode fresh = body(mvc.perform(get("/api/auth/csrf").session(session)).andReturn());
        mvc.perform(post("/api/auth/logout").session(session)
                .header(fresh.path("headerName").asString(), fresh.path("token").asString()))
                .andExpect(status().isNoContent());
        assertThat(session.isInvalid()).isTrue();
        mvc.perform(get("/api/auth/me")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/auth/login").with(csrf()).param("email", "doctor@example.test")
                .param("password", "incorrect")).andExpect(status().isUnauthorized());
    }

    @Test
    void registrationValidationAndDuplicateEmailDoNotCreateExtraClinics() throws Exception {
        mvc.perform(post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(registration("invalid@example.test", "Not/A_Timezone"))).andExpect(status().isBadRequest());
        doctor("doctor@example.test");
        mvc.perform(post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(registration("DOCTOR@example.test", "Asia/Baghdad"))).andExpect(status().isConflict());
        assertThat(count("accounts")).isEqualTo(1);
        assertThat(count("clinics")).isEqualTo(1);
    }

    @Test
    void theFullPatientFormNeedsFourFieldsAndQuickBookingLeavesTheRecordIncomplete() throws Exception {
        Doctor doctor = doctor("record@example.test");
        createPatient(doctor, Map.of("name", "اسم فقط", "phone", "000")).andExpect(status().isBadRequest());
        createPatient(doctor, Map.of("name", "جنس خاطئ", "phone", "000", "sex", "OTHER", "birthDate", "1990-01-01"))
                .andExpect(status().isBadRequest());
        createPatient(doctor, Map.of("name", "ميلاد مستقبلي", "phone", "000", "sex", "MALE",
                "birthDate", LocalDate.now().plusDays(2).toString())).andExpect(status().isBadRequest());
        createPatient(doctor, Map.of("name", "ميلاد قديم", "phone", "000", "sex", "MALE", "birthDate", "1899-12-31"))
                .andExpect(status().isBadRequest());
        createPatient(doctor, Map.of("name", "إحالة خاطئة", "phone", "000", "sex", "MALE", "birthDate", "1990-01-01",
                "referralSource", "RADIO")).andExpect(status().isBadRequest());
        assertThat(count("patients")).isZero();

        JsonNode full = body(createPatient(doctor, Map.of("name", " لينا حسن ", "phone", "0944000123", "sex", "FEMALE",
                "birthDate", "1991-03-04", "birthDateEstimated", true, "address", " المزة ", "occupation", "معلمة",
                "referralSource", "SOCIAL_MEDIA", "notes", "تفضّل المواعيد المسائية"))
                .andExpect(status().isCreated()).andReturn());
        assertThat(full.path("name").asString()).isEqualTo("لينا حسن");
        assertThat(full.path("sex").asString()).isEqualTo("FEMALE");
        assertThat(full.path("birthDate").asString()).isEqualTo("1991-03-04");
        assertThat(full.path("birthDateEstimated").asBoolean()).isTrue();
        assertThat(full.path("address").asString()).isEqualTo("المزة");
        assertThat(full.path("referralSource").asString()).isEqualTo("SOCIAL_MEDIA");
        assertThat(full.path("profileIncomplete").asBoolean()).isFalse();

        String quick = body(book(doctor, UUID.randomUUID().toString(), Map.of("newPatient",
                Map.of("name", "حجز سريع", "phone", "0944000456"), "arrivalAt", "2026-11-10T10:00:00+03:00"))
                .andExpect(status().isCreated()).andReturn()).path("patientId").asString();
        JsonNode incomplete = body(mvc.perform(get("/api/patients/" + quick).session(doctor.session()))
                .andExpect(status().isOk()).andReturn());
        assertThat(incomplete.path("profileIncomplete").asBoolean()).isTrue();
        assertThat(incomplete.has("sex")).isFalse();
        mvc.perform(put("/api/patients/" + quick).session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("name", "حجز سريع",
                        "phone", "0944000456", "version", 0))))
                .andExpect(status().isBadRequest());
        mvc.perform(put("/api/patients/" + quick).session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("name", "حجز سريع",
                        "phone", "0944000456", "sex", "MALE", "birthDate", "1985-06-07", "version", 0))))
                .andExpect(status().isOk()).andExpect(jsonPath("$.profileIncomplete").value(false))
                .andExpect(jsonPath("$.birthDateEstimated").value(false));

        // Newest first, and spelling variants of a name still match.
        mvc.perform(get("/api/patients").session(doctor.session()))
                .andExpect(jsonPath("$.items[0].name").value("حجز سريع"))
                .andExpect(jsonPath("$.items[1].name").value("لينا حسن"));
        patient(doctor, "فاطمة علي", "0944000789");
        mvc.perform(get("/api/patients").session(doctor.session()).param("q", "فاطمه على"))
                .andExpect(jsonPath("$.total").value(1)).andExpect(jsonPath("$.items[0].name").value("فاطمة علي"));

        // The database refuses an estimate without a date, whatever the API does.
        assertThatThrownBy(() -> jdbc.update("""
                INSERT INTO patients (id, clinic_id, name, phone, birth_date_estimated, created_at)
                VALUES (?, ?, 'مباشر', '000', TRUE, NOW(6))
                """, UUID.randomUUID().toString(), doctor.clinic()))
                .isInstanceOf(org.springframework.dao.DataAccessException.class)
                .hasMessageContaining("ck_patient_birth_estimate");
    }

    @Test
    void medicalHistoryIsOptionalVersionedKeptAndShownAsAlerts() throws Exception {
        Doctor doctor = doctor("medical@example.test");
        Doctor other = doctor("medical-other@example.test");
        String patient = patient(doctor, "مريضة تاريخ طبي", "0944000321").path("id").asString();
        String path = "/api/patients/" + patient + "/medical-history";
        mvc.perform(get(path).session(doctor.session())).andExpect(status().isOk())
                .andExpect(jsonPath("$.recorded").value(false)).andExpect(jsonPath("$.version").value(0));
        mvc.perform(get("/api/patients/" + patient).session(doctor.session()))
                .andExpect(jsonPath("$.medicalHistoryRecorded").value(false)).andExpect(jsonPath("$.alerts").isEmpty());

        String first = json.writeValueAsString(Map.of("conditions", List.of("SMOKING", "DIABETES", "ANTICOAGULANT"),
                "medications", " وارفارين ", "version", 0));
        mvc.perform(put(path).session(doctor.session()).contentType(MediaType.APPLICATION_JSON).content(first))
                .andExpect(status().isForbidden());
        mvc.perform(put(path).session(other.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON).content(first))
                .andExpect(status().isNotFound());
        mvc.perform(put(path).session(doctor.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(first.replace("SMOKING", "UNKNOWN_CODE"))).andExpect(status().isBadRequest());
        mvc.perform(put(path).session(doctor.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON).content(first))
                .andExpect(status().isOk()).andExpect(jsonPath("$.recorded").value(true))
                .andExpect(jsonPath("$.version").value(1))
                .andExpect(jsonPath("$.medications").value("وارفارين"))
                .andExpect(jsonPath("$.conditions[0]").value("ANTICOAGULANT"))
                .andExpect(jsonPath("$.conditions[2]").value("SMOKING"))
                .andExpect(jsonPath("$.alerts.length()").value(2))
                .andExpect(jsonPath("$.alerts[0]").value("ANTICOAGULANT"))
                .andExpect(jsonPath("$.alerts[1]").value("DIABETES"))
                .andExpect(jsonPath("$.reviewedAt").exists());
        mvc.perform(put(path).session(doctor.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON).content(first.replace("SMOKING", "ASTHMA")))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("STALE_VERSION"));
        mvc.perform(get(path).session(other.session())).andExpect(status().isNotFound());

        // Alerts travel with the patient and the day list, so cards and rows can show them.
        book(doctor, UUID.randomUUID().toString(), Map.of("patientId", patient, "arrivalAt", "2026-11-10T10:00:00+03:00"))
                .andExpect(status().isCreated());
        mvc.perform(get("/api/appointments").session(doctor.session()).param("date", "2026-11-10"))
                .andExpect(jsonPath("$[0].patientAlerts[0]").value("ANTICOAGULANT"))
                .andExpect(jsonPath("$[0].patientProfileIncomplete").value(false));
        mvc.perform(get("/api/patients").session(doctor.session()).param("q", "تاريخ"))
                .andExpect(jsonPath("$.items[0].alerts[1]").value("DIABETES"))
                .andExpect(jsonPath("$.items[0].medicalHistoryRecorded").value(true));

        // «لا توجد حالات معروفة»: an empty list, saved as a new version; the old answers stay in the revisions.
        mvc.perform(put(path).session(doctor.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"conditions\":[],\"version\":1}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.version").value(2))
                .andExpect(jsonPath("$.alerts").isEmpty()).andExpect(jsonPath("$.medications").doesNotExist());
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM patient_medical_history_revisions WHERE patient_id = ?",
                Long.class, patient)).isEqualTo(2);
        assertThat(jdbc.queryForObject("SELECT conditions FROM patient_medical_history_revisions WHERE patient_id = ? "
                + "AND version = 1", String.class, patient)).contains("ANTICOAGULANT");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE target_id = ? AND action = "
                + "'MEDICAL_HISTORY_SAVED'", Long.class, patient)).isEqualTo(2);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE target_id = ? AND action = "
                + "'MEDICAL_HISTORY_SAVED' AND target_version = 2", Long.class, patient)).isEqualTo(1);
    }

    @Test
    void patientSearchIsScopedAndSameNamesAndSharedPhonesAreAllowed() throws Exception {
        Doctor first = doctor("one@example.test");
        Doctor second = doctor("two@example.test");
        JsonNode patient = patient(first, "أحمد تجريبي", "+9640000000000");
        patient(first, "أحمد تجريبي", "+9640000000000");
        patient(second, "أحمد تجريبي", "+9630000000000");
        mvc.perform(get("/api/patients").session(first.session()).param("q", "أحمد"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.total").value(2))
                .andExpect(jsonPath("$.items.length()").value(2));
        mvc.perform(get("/api/patients/" + patient.path("id").asString()).session(second.session()))
                .andExpect(status().isNotFound());
        mvc.perform(get("/api/patients").session(first.session()).param("q", "%"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.total").value(0));
        mvc.perform(get("/api/patients").session(first.session()).param("size", "101"))
                .andExpect(status().isBadRequest());
        mvc.perform(post("/api/patients").session(first.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"name\":\"Synthetic\",\"phone\":\"000\",\"clinicId\":\"injected\"}"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void newPatientBookingIsIdempotentAndChangedRetryIsRejected() throws Exception {
        Doctor doctor = doctor("one@example.test");
        String key = UUID.randomUUID().toString();
        var request = Map.of("newPatient", Map.of("name", "مريض تجريبي", "phone", "000000"),
                "arrivalAt", "2026-11-10T10:00:00+03:00");
        JsonNode first = body(book(doctor, key, request).andExpect(status().isCreated()).andReturn());
        JsonNode retry = body(book(doctor, key, request).andExpect(status().isCreated()).andReturn());
        assertThat(retry.path("id")).isEqualTo(first.path("id"));
        assertThat(count("patients")).isEqualTo(1);
        assertThat(count("appointments")).isEqualTo(1);
        var equivalent = Map.of("newPatient", Map.of("name", " مريض تجريبي ", "phone", "000000"),
                "arrivalAt", "2026-11-10T07:00:00Z");
        book(doctor, key, equivalent).andExpect(status().isCreated());
        book(doctor, key, Map.of("newPatient", request.get("newPatient"), "arrivalAt", "2026-11-10T11:00:00+03:00"))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("IDEMPOTENCY_CONFLICT"));
    }

    @Test
    void aDeviceMayChooseTheIdOfThePatientItBooks() throws Exception {
        Doctor doctor = doctor("one@example.test");
        Doctor other = doctor("two@example.test");
        String patient = UUID.randomUUID().toString();
        String key = UUID.randomUUID().toString();
        var request = Map.of("newPatient", Map.of("name", "مريض تجريبي", "id", patient),
                "arrivalAt", "2026-11-10T10:00:00+03:00");
        JsonNode booked = body(book(doctor, key, request).andExpect(status().isCreated()).andReturn());
        assertThat(booked.path("patientId").asString()).isEqualTo(patient);
        book(doctor, key, request).andExpect(status().isCreated());
        assertThat(count("patients")).isEqualTo(1);
        // Taken, whoever holds it: one answer, which reveals nothing.
        for (Doctor each : List.of(doctor, other)) {
            book(each, UUID.randomUUID().toString(), request).andExpect(status().isConflict())
                    .andExpect(jsonPath("$.code").value("IDEMPOTENCY_CONFLICT"));
        }
        assertThat(count("appointments")).isEqualTo(1);
    }

    @Test
    void storedBookingFingerprintsKeepTheirFormat() throws Exception {
        // Hashes are stored with each key. If a JSON library upgrade changed property order or escaping,
        // retries of keys stored before the upgrade would be rejected as IDEMPOTENCY_CONFLICT.
        Doctor doctor = doctor("one@example.test");
        String newPatientKey = UUID.randomUUID().toString();
        book(doctor, newPatientKey, Map.of("newPatient", Map.of("name", " مريض/تجريبي \"أ\" ", "phone", "+964 000"),
                "arrivalAt", "2026-11-10T10:00:00.1234567+03:00")).andExpect(status().isCreated());
        assertThat(storedHash(newPatientKey)).isEqualTo(sha256("{\"patientId\":null,\"newPatient\":"
                + "{\"name\":\"مريض/تجريبي \\\"أ\\\"\",\"phone\":\"+964 000\"},\"arrivalAt\":\"2026-11-10T07:00:00.123456Z\"}"));
        String patient = patient(doctor, "Synthetic", "000").path("id").asString();
        String existingPatientKey = UUID.randomUUID().toString();
        book(doctor, existingPatientKey, Map.of("patientId", patient, "arrivalAt", "2026-11-10T10:00:00+03:00"))
                .andExpect(status().isCreated());
        assertThat(storedHash(existingPatientKey)).isEqualTo(sha256("{\"patientId\":\"" + patient
                + "\",\"newPatient\":null,\"arrivalAt\":\"2026-11-10T07:00:00Z\"}"));
    }

    @Test
    void arrivalTimesMayCoincideAndDayFilteringUsesClinicTimezone() throws Exception {
        Doctor doctor = doctor("one@example.test");
        String id = patient(doctor, "Synthetic", "000").path("id").asString();
        var request = Map.of("patientId", id, "arrivalAt", "2026-11-10T00:30:00+03:00");
        book(doctor, UUID.randomUUID().toString(), request).andExpect(status().isCreated())
                .andExpect(jsonPath("$.arrivalAt").value("2026-11-09T21:30:00Z"));
        book(doctor, UUID.randomUUID().toString(), request).andExpect(status().isCreated());
        mvc.perform(get("/api/appointments").session(doctor.session()).param("date", "2026-11-10"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(2));
        mvc.perform(get("/api/appointments").session(doctor.session()).param("date", "2026-11-09"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(0));
    }

    @Test
    void foreignPatientCannotBeBookedAndForeignAppointmentCannotBeReadOrModified() throws Exception {
        Doctor first = doctor("one@example.test");
        Doctor second = doctor("two@example.test");
        String patient = patient(first, "Synthetic", "000").path("id").asString();
        var request = Map.of("patientId", patient, "arrivalAt", "2026-11-10T10:00:00+03:00");
        book(second, UUID.randomUUID().toString(), request).andExpect(status().isNotFound());
        JsonNode appointment = body(book(first, UUID.randomUUID().toString(), request).andReturn());
        String id = appointment.path("id").asString();
        mvc.perform(get("/api/appointments/" + id).session(second.session())).andExpect(status().isNotFound());
        mvc.perform(patch("/api/appointments/" + id + "/status").session(second.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content("{\"status\":\"CANCELLED\",\"version\":0}"))
                .andExpect(status().isNotFound());
        mvc.perform(put("/api/appointments/" + id + "/schedule").session(second.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"arrivalAt\":\"2026-11-11T10:00:00+03:00\",\"version\":0}"))
                .andExpect(status().isNotFound());
        mvc.perform(get("/api/appointments").session(second.session()).param("date", "2026-11-10"))
                .andExpect(jsonPath("$.length()").value(0));
    }

    @Test
    void rescheduleIsVersionedAndCancellationKeepsPatientRecord() throws Exception {
        Doctor doctor = doctor("one@example.test");
        var request = Map.of("newPatient", Map.of("name", "Synthetic", "phone", "000"),
                "arrivalAt", "2026-11-10T10:00:00+03:00");
        String id = body(book(doctor, UUID.randomUUID().toString(), request).andReturn()).path("id").asString();
        mvc.perform(put("/api/appointments/" + id + "/schedule").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"arrivalAt\":\"2026-11-11T10:00:00+03:00\",\"version\":0}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.version").value(1));
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = 'APPOINTMENT_RESCHEDULED' "
                + "AND target_id = ? AND target_version = 1", Long.class, id)).isEqualTo(1);
        mvc.perform(patch("/api/appointments/" + id + "/status").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content("{\"status\":\"CANCELLED\",\"version\":0}"))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("STALE_VERSION"));
        mvc.perform(patch("/api/appointments/" + id + "/status").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content("{\"status\":\"CANCELLED\",\"version\":1}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.status").value("CANCELLED"));
        assertThat(count("patients")).isEqualTo(1);
        mvc.perform(put("/api/appointments/" + id + "/schedule").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"arrivalAt\":\"2026-11-11T11:00:00+03:00\",\"version\":2}"))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("INVALID_STATUS_TRANSITION"));
    }

    /** D69, D70, D73. */
    @Test
    void aBookingTakesAnyReasonAndANewPatientWithoutAPhoneAndTheClinicsReasonsBecomeSuggestions() throws Exception {
        Doctor doctor = doctor("one@example.test");
        Doctor other = doctor("two@example.test");
        String key = UUID.randomUUID().toString();
        var request = Map.of("newPatient", Map.of("name", " مريض بلا هاتف ", "phone", "  "),
                "arrivalAt", "2026-11-10T10:00:00+03:00", "reason", " تلبيسة مؤقتة ");
        JsonNode booked = body(book(doctor, key, request).andExpect(status().isCreated())
                .andExpect(jsonPath("$.reason").value("تلبيسة مؤقتة"))
                .andExpect(jsonPath("$.patientPhone").doesNotExist())
                .andExpect(jsonPath("$.patientProfileIncomplete").value(true)).andReturn());
        // The same booking without the blank phone is the same request, so a retry returns it.
        assertThat(body(book(doctor, key, Map.of("newPatient", Map.of("name", "مريض بلا هاتف"),
                "arrivalAt", "2026-11-10T10:00:00+03:00", "reason", "تلبيسة مؤقتة")).andExpect(status().isCreated())
                .andReturn()).path("id").asString()).isEqualTo(booked.path("id").asString());
        String patient = booked.path("patientId").asString();
        mvc.perform(get("/api/patients/" + patient).session(doctor.session())).andExpect(status().isOk())
                .andExpect(jsonPath("$.name").value("مريض بلا هاتف")).andExpect(jsonPath("$.phone").doesNotExist());
        mvc.perform(get("/api/patients").param("q", "بلا هاتف").session(doctor.session()))
                .andExpect(jsonPath("$.total").value(1));

        for (String reason : List.of("حشوة", "FILLING", "   ")) {
            book(doctor, UUID.randomUUID().toString(), Map.of("patientId", patient,
                    "arrivalAt", "2026-11-11T10:00:00+03:00", "reason", reason)).andExpect(status().isCreated());
        }
        book(doctor, UUID.randomUUID().toString(), Map.of("patientId", patient, "arrivalAt", "2026-11-11T10:00:00+03:00",
                "reason", "س".repeat(81))).andExpect(status().isBadRequest());
        book(doctor, UUID.randomUUID().toString(), Map.of("newPatient", Map.of("phone", "0944000111"),
                "arrivalAt", "2026-11-11T10:00:00+03:00")).andExpect(status().isBadRequest());

        mvc.perform(get("/api/appointments/reasons").session(doctor.session())).andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(2)).andExpect(jsonPath("$[0]").value("حشوة"))
                .andExpect(jsonPath("$[1]").value("تلبيسة مؤقتة"));
        mvc.perform(get("/api/appointments/reasons").session(other.session())).andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(0));
    }

    @Test
    void statusChangesFollowTheAllowedStepsCanBeUndoneAndAreAudited() throws Exception {
        Doctor doctor = doctor("one@example.test");
        Doctor other = doctor("two@example.test");
        String patient = patient(doctor, "Synthetic", "000").path("id").asString();
        String past = body(book(doctor, UUID.randomUUID().toString(), Map.of("patientId", patient,
                "arrivalAt", "2026-11-10T10:00:00+03:00", "reason", "FILLING", "note", " سن يؤلم "))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.reason").value("حشوة"))
                .andExpect(jsonPath("$.note").value("سن يؤلم")).andReturn()).path("id").asString();
        String future = body(book(doctor, UUID.randomUUID().toString(), Map.of("patientId", patient,
                "arrivalAt", LocalDate.now().plusDays(3) + "T10:00:00+03:00")).andReturn()).path("id").asString();

        // BOOKED -> NO_SHOW -> ARRIVED (late) -> BOOKED (undo) -> CANCELLED with a reason -> BOOKED.
        change(doctor, past, "NO_SHOW", 0, null).andExpect(status().isOk()).andExpect(jsonPath("$.status").value("NO_SHOW"));
        change(doctor, past, "CANCELLED", 1, null).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("INVALID_STATUS_TRANSITION"));
        change(doctor, past, "ARRIVED", 1, null).andExpect(status().isOk()).andExpect(jsonPath("$.status").value("ARRIVED"));
        change(doctor, past, "NO_SHOW", 2, null).andExpect(status().isConflict());
        change(doctor, past, "BOOKED", 2, null).andExpect(status().isOk()).andExpect(jsonPath("$.status").value("BOOKED"));
        change(doctor, past, "CANCELLED", 3, "سافر").andExpect(status().isOk())
                .andExpect(jsonPath("$.statusNote").value("سافر"));
        change(doctor, past, "BOOKED", 4, null).andExpect(status().isOk())
                .andExpect(jsonPath("$.statusNote").doesNotExist());
        change(doctor, past, "BOOKED", 5, null).andExpect(status().isConflict());
        change(doctor, past, "ARRIVED", 4, null).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("STALE_VERSION"));
        change(other, past, "ARRIVED", 5, null).andExpect(status().isNotFound());

        // A future arrival can be cancelled, but not marked as arrived or missed yet.
        change(doctor, future, "ARRIVED", 0, null).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("INVALID_STATUS_TRANSITION"));
        change(doctor, future, "NO_SHOW", 0, null).andExpect(status().isConflict());
        change(doctor, future, "CANCELLED", 0, null).andExpect(status().isOk());
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = 'APPOINTMENT_STATUS_CHANGED'",
                Long.class)).isEqualTo(6);

        // The record lists the patient's arrivals, upcoming and past, and only in its own clinic.
        mvc.perform(get("/api/patients/" + patient + "/appointments").session(doctor.session()).param("when", "PAST"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].id").value(past));
        mvc.perform(get("/api/patients/" + patient + "/appointments").session(doctor.session()))
                .andExpect(jsonPath("$.length()").value(1)).andExpect(jsonPath("$[0].status").value("CANCELLED"));
        mvc.perform(get("/api/patients/" + patient + "/appointments").session(other.session()))
                .andExpect(status().isNotFound());

        // The day list says when a visit was recorded that day, and statistics count no-shows.
        mvc.perform(post("/api/patients/" + patient + "/visits").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"occurredAt\":\"2026-11-10T11:00:00+03:00\",\"notes\":\"فحص\"}"))
                .andExpect(status().isCreated());
        mvc.perform(get("/api/appointments").session(doctor.session()).param("date", "2026-11-10"))
                .andExpect(jsonPath("$[0].visitRecorded").value(true));
        change(doctor, past, "NO_SHOW", 5, null).andExpect(status().isOk());
        mvc.perform(get("/api/statistics/activity").session(doctor.session())
                        .param("from", "2026-11-10").param("to", "2026-11-10"))
                .andExpect(jsonPath("$.appointments.noShow").value(1));
    }

    private org.springframework.test.web.servlet.ResultActions change(Doctor doctor, String id, String status, long version,
            String note) throws Exception {
        var body = new java.util.LinkedHashMap<String, Object>();
        body.put("status", status);
        body.put("version", version);
        if (note != null) body.put("statusNote", note);
        return mvc.perform(patch("/api/appointments/" + id + "/status").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(body)));
    }

    @Test
    void invalidBookingCannotLeaveAnOrphanPatient() throws Exception {
        Doctor doctor = doctor("one@example.test");
        book(doctor, UUID.randomUUID().toString(), Map.of("newPatient", Map.of("name", "Synthetic", "phone", "000"),
                "patientId", UUID.randomUUID().toString(), "arrivalAt", "2026-11-10T10:00:00+03:00"))
                .andExpect(status().isBadRequest());
        book(doctor, UUID.randomUUID().toString(), Map.of("newPatient", Map.of("name", "Synthetic", "phone", "000"),
                "arrivalAt", "2026-11-10T10:00:00"))
                .andExpect(status().isBadRequest());
        assertThat(count("patients")).isZero();
        var request = new AppointmentService.Booking(null, new PatientService.NewPatient("Synthetic", "000", null),
                java.time.OffsetDateTime.parse("2026-11-10T10:00:00+03:00"), null, null);
        assertThatThrownBy(() -> new TransactionTemplate(transactions).execute(status -> {
            bookings.book(actor(doctor), UUID.randomUUID(), request);
            throw new IllegalStateException("Simulated transaction failure");
        })).isInstanceOf(IllegalStateException.class);
        assertThat(count("patients")).isZero();
        assertThat(count("appointments")).isZero();
    }

    @Test
    void concurrentRetriesCreateOnlyOnePatientAndBooking() throws Exception {
        Doctor doctor = doctor("one@example.test");
        UUID key = UUID.randomUUID();
        var request = new AppointmentService.Booking(null, new PatientService.NewPatient("Concurrent synthetic", "000", null),
                java.time.OffsetDateTime.parse("2026-11-10T10:00:00+03:00"), null, null);
        Actor actor = actor(doctor);
        CountDownLatch start = new CountDownLatch(1);
        try (var executor = Executors.newFixedThreadPool(4)) {
            var futures = java.util.stream.IntStream.range(0, 4).mapToObj(index -> executor.submit(() -> {
                start.await();
                return bookings.book(actor, key, request).id();
            })).toList();
            start.countDown();
            var ids = new java.util.ArrayList<String>();
            for (var future : futures) ids.add(future.get(20, TimeUnit.SECONDS));
            assertThat(ids).containsOnly(ids.getFirst());
        }
        assertThat(count("patients")).isEqualTo(1);
        assertThat(count("appointments")).isEqualTo(1);
    }

    @Test
    void databaseForeignKeyRejectsCrossClinicPatientReference() throws Exception {
        Doctor first = doctor("one@example.test");
        Doctor second = doctor("two@example.test");
        String patient = patient(first, "Synthetic", "000").path("id").asString();
        assertThatThrownBy(() -> jdbc.update("INSERT INTO appointments "
                + "(id, clinic_id, patient_id, arrival_at, idempotency_key, request_hash, created_at) "
                + "VALUES (?, ?, ?, '2026-11-10 10:00:00', ?, ?, NOW())",
                UUID.randomUUID().toString(), second.clinic(), patient, UUID.randomUUID().toString(), "a".repeat(64)))
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    private org.springframework.test.web.servlet.ResultActions ledger(Doctor doctor, String patient, String path,
            String key, Map<String, ?> request) throws Exception {
        var builder = post("/api/patients/" + patient + path).session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(request));
        if (key != null) builder.header("Idempotency-Key", key);
        return mvc.perform(builder);
    }

    private void balance(Doctor doctor, String patient, String syp, String usd) throws Exception {
        mvc.perform(get("/api/patients/" + patient + "/balance").session(doctor.session()))
                .andExpect(status().isOk()).andExpect(jsonPath("$[?(@.currency=='SYP')].amount").value(syp))
                .andExpect(jsonPath("$[?(@.currency=='USD')].amount").value(usd));
    }

    @Test
    void accountsKeepEachCurrencySeparateAndCorrectMistakesByReversal() throws Exception {
        Doctor doctor = doctor("finance-one@example.test");
        Doctor other = doctor("finance-two@example.test");
        String patient = patient(doctor, "Synthetic", "000").path("id").asString();
        balance(doctor, patient, "0.00", "0.00");

        // A payment is retried with the same key: one entry. Another request under that key conflicts.
        String key = UUID.randomUUID().toString();
        Map<String, Object> pay = Map.of("amount", "50000", "currency", "SYP", "method", "CASH");
        String paid = body(ledger(doctor, patient, "/payments", key, pay).andExpect(status().isCreated())
                .andExpect(jsonPath("$.amount").value("50000.00")).andExpect(jsonPath("$.kind").value("PAYMENT"))
                .andReturn()).path("id").asString();
        ledger(doctor, patient, "/payments", key, pay).andExpect(status().isCreated()).andExpect(jsonPath("$.id").value(paid));
        ledger(doctor, patient, "/payments", key, Map.of("amount", "60000", "currency", "SYP"))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("IDEMPOTENCY_CONFLICT"));
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM ledger_entries", Long.class)).isEqualTo(1);
        ledger(doctor, patient, "/payments", null, pay).andExpect(status().isBadRequest());

        // Charges in both currencies keep separate balances, with no conversion.
        ledger(doctor, patient, "/charges", UUID.randomUUID().toString(), Map.of("amount", "100000", "currency", "SYP"))
                .andExpect(status().isCreated());
        ledger(doctor, patient, "/charges", UUID.randomUUID().toString(), Map.of("amount", "20.50", "currency", "USD",
                "note", "تقويم")).andExpect(status().isCreated());
        balance(doctor, patient, "50000.00", "20.50");

        // Invalid amounts, currencies, and dates are refused, and nothing is stored.
        for (Map<String, Object> bad : List.<Map<String, Object>>of(
                Map.of("amount", "0", "currency", "SYP"), Map.of("amount", "-5", "currency", "SYP"),
                Map.of("amount", "1.234", "currency", "SYP"), Map.of("amount", "abc", "currency", "USD"),
                Map.of("amount", "10", "currency", "IQD"), Map.of("amount", "1e3", "currency", "USD"),
                Map.of("amount", "10", "currency", "USD", "date", LocalDate.now().plusDays(2).toString()),
                Map.of("amount", "10", "currency", "USD", "method", "BARTER"))) {
            ledger(doctor, patient, "/payments", UUID.randomUUID().toString(), bad).andExpect(status().isBadRequest());
        }
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM ledger_entries", Long.class)).isEqualTo(3);

        // A reversal nets the entry out and keeps the original; it can happen once, and cannot itself be reversed.
        String reversal = body(ledger(doctor, patient, "/ledger/" + paid + "/reversal", null, Map.of("reason", "خطأ"))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.reversesId").value(paid))
                .andExpect(jsonPath("$.note").value("خطأ")).andReturn()).path("id").asString();
        balance(doctor, patient, "100000.00", "20.50");
        ledger(doctor, patient, "/ledger/" + paid + "/reversal", null, Map.of()).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("ALREADY_REVERSED"));
        ledger(doctor, patient, "/ledger/" + reversal + "/reversal", null, Map.of()).andExpect(status().isBadRequest());
        mvc.perform(get("/api/patients/" + patient + "/ledger").session(doctor.session()))
                .andExpect(jsonPath("$.length()").value(4))
                .andExpect(jsonPath("$[?(@.id=='" + paid + "')].reversed").value(true));

        // A visit's fee is one transaction with the visit: a bad fee saves neither.
        String visits = "/api/patients/" + patient + "/visits";
        mvc.perform(post(visits).session(doctor.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"occurredAt\":\"2026-11-10T11:00:00+03:00\",\"notes\":\"فحص\","
                        + "\"fee\":{\"amount\":\"-1\",\"currency\":\"USD\"}}")).andExpect(status().isBadRequest());
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM dental_visits", Long.class)).isZero();
        String visit = body(mvc.perform(post(visits).session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"occurredAt\":\"2026-11-10T11:00:00+03:00\",\"notes\":\"فحص\","
                        + "\"fee\":{\"amount\":\"75\",\"currency\":\"USD\"}}"))
                .andExpect(status().isCreated()).andReturn()).path("id").asString();
        balance(doctor, patient, "100000.00", "95.50");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM ledger_entries WHERE visit_id = ?", Long.class, visit))
                .isEqualTo(1);

        // Statistics: new patients, and payments collected per currency net of the reversal (50000 paid, then reversed).
        // The clinic's own date: from 21:00 UTC it is already tomorrow there.
        String today = LocalDate.now(java.time.ZoneId.of("Asia/Baghdad")).toString();
        ledger(doctor, patient, "/payments", UUID.randomUUID().toString(), Map.of("amount", "30000", "currency", "SYP"))
                .andExpect(status().isCreated());
        ledger(doctor, patient, "/payments", UUID.randomUUID().toString(), Map.of("amount", "10", "currency", "USD"))
                .andExpect(status().isCreated());
        mvc.perform(get("/api/statistics/activity").session(doctor.session()).param("from", today).param("to", today))
                .andExpect(jsonPath("$.newPatients").value(1))
                .andExpect(jsonPath("$.collected[?(@.currency=='SYP')].amount").value("30000.00"))
                .andExpect(jsonPath("$.collected[?(@.currency=='USD')].amount").value("10.00"));
        mvc.perform(get("/api/statistics/activity").session(other.session()).param("from", today).param("to", today))
                .andExpect(jsonPath("$.newPatients").value(0))
                .andExpect(jsonPath("$.collected[?(@.currency=='SYP')].amount").value("0.00"));

        // Another clinic sees nothing of this account.
        mvc.perform(get("/api/patients/" + patient + "/balance").session(other.session())).andExpect(status().isNotFound());
        mvc.perform(get("/api/patients/" + patient + "/ledger").session(other.session())).andExpect(status().isNotFound());
        ledger(other, patient, "/payments", UUID.randomUUID().toString(), pay).andExpect(status().isNotFound());
        ledger(other, patient, "/ledger/" + paid + "/reversal", null, Map.of()).andExpect(status().isNotFound());
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action IN "
                + "('PAYMENT_RECORDED', 'CHARGE_ADDED', 'LEDGER_ENTRY_REVERSED')", Long.class)).isEqualTo(7);
    }

    @Test
    void refundsHandMoneyBackAndTheClinicSeesWhoOwesWhom() throws Exception {
        Doctor doctor = doctor("refund-one@example.test");
        Doctor other = doctor("refund-two@example.test");
        String owing = patient(doctor, "Synthetic Owing", "001").path("id").asString();
        String ahead = patient(doctor, "Synthetic Ahead", "002").path("id").asString();
        String today = LocalDate.now(java.time.ZoneId.of("Asia/Baghdad")).toString();

        // One patient owes, the other paid ahead: each is on its own side of the list, with a total per currency.
        ledger(doctor, owing, "/charges", UUID.randomUUID().toString(), Map.of("amount", "70", "currency", "USD"))
                .andExpect(status().isCreated());
        ledger(doctor, ahead, "/payments", UUID.randomUUID().toString(), Map.of("amount", "50000", "currency", "SYP"))
                .andExpect(status().isCreated());
        balance(doctor, ahead, "-50000.00", "0.00");
        mvc.perform(get("/api/finance/balances").session(doctor.session()))
                .andExpect(status().isOk()).andExpect(jsonPath("$.patients.length()").value(1))
                .andExpect(jsonPath("$.patients[0].patientId").value(owing))
                .andExpect(jsonPath("$.patients[0].amount").value("70.00"))
                .andExpect(jsonPath("$.patients[0].lastEntry").value(today))
                .andExpect(jsonPath("$.totals[?(@.currency=='USD')].amount").value("70.00"))
                .andExpect(jsonPath("$.totals[?(@.currency=='SYP')].amount").value("0.00"));
        mvc.perform(get("/api/finance/balances").session(doctor.session()).param("side", "CREDIT"))
                .andExpect(jsonPath("$.patients.length()").value(1))
                .andExpect(jsonPath("$.patients[0].patientId").value(ahead))
                .andExpect(jsonPath("$.patients[0].amount").value("-50000.00"))
                .andExpect(jsonPath("$.totals[?(@.currency=='SYP')].amount").value("-50000.00"));
        mvc.perform(get("/api/finance/balances").session(doctor.session()).param("currency", "SYP"))
                .andExpect(jsonPath("$.patients.length()").value(0));
        mvc.perform(get("/api/finance/balances").session(other.session()))
                .andExpect(status().isOk()).andExpect(jsonPath("$.patients.length()").value(0));

        // A refund needs a reason and a positive amount; a refused one stores nothing.
        for (Map<String, Object> bad : List.<Map<String, Object>>of(
                Map.of("amount", "5", "currency", "SYP"),
                Map.of("amount", "5", "currency", "SYP", "reason", "  "),
                Map.of("amount", "0", "currency", "SYP", "reason", "x"))) {
            ledger(doctor, ahead, "/refunds", UUID.randomUUID().toString(), bad).andExpect(status().isBadRequest());
        }
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM ledger_entries", Long.class)).isEqualTo(2);

        // It hands money back: the credit shrinks and what was collected goes down. A retry is the same entry.
        String key = UUID.randomUUID().toString();
        Map<String, Object> refund = Map.of("amount", "20000", "currency", "SYP", "reason", "إرجاع");
        String refunded = body(ledger(doctor, ahead, "/refunds", key, refund)
                .andExpect(status().isCreated()).andExpect(jsonPath("$.kind").value("REFUND"))
                .andExpect(jsonPath("$.note").value("إرجاع"))
                .andExpect(jsonPath("$.method").value("CASH")).andReturn()).path("id").asString();
        ledger(doctor, ahead, "/refunds", key, refund).andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(refunded));
        balance(doctor, ahead, "-30000.00", "0.00");
        mvc.perform(get("/api/statistics/activity").session(doctor.session()).param("from", today).param("to", today))
                .andExpect(jsonPath("$.collected[?(@.currency=='SYP')].amount").value("30000.00"))
                .andExpect(jsonPath("$.collected[?(@.currency=='USD')].amount").value("0.00"));

        // A refund is undone like any entry, by a reversal.
        ledger(doctor, ahead, "/ledger/" + refunded + "/reversal", null, Map.of("reason", "خطأ"))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.kind").value("REFUND"));
        balance(doctor, ahead, "-50000.00", "0.00");

        // Another clinic cannot refund on this account.
        ledger(other, ahead, "/refunds", UUID.randomUUID().toString(), refund).andExpect(status().isNotFound());
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = 'REFUND_PAID'", Long.class))
                .isEqualTo(1);
    }

    private static final Map<String, Object> FORM = Map.of("name", "مريض تجريبي", "phone", "000000",
            "sex", "FEMALE", "birthDate", "1990-01-15");

    private org.springframework.test.web.servlet.ResultActions create(Doctor doctor, String path, String key,
            Object request) throws Exception {
        var builder = post(path).session(doctor.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(request));
        if (key != null) builder.header("Idempotency-Key", key);
        return mvc.perform(builder);
    }

    @Test
    void aDeviceThatWasOfflineCreatesRecordsWithItsOwnIdsAndMaySendThemAgain() throws Exception {
        Doctor doctor = doctor("offline-one@example.test");
        // Created offline in this order: the patient, then a booking and a payment that point at it.
        String patient = UUID.randomUUID().toString();
        create(doctor, "/api/patients", patient, FORM).andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(patient));
        String booking = UUID.randomUUID().toString();
        create(doctor, "/api/appointments", booking, Map.of("patientId", patient, "arrivalAt", "2026-11-10T10:00:00+03:00"))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.id").value(booking));
        String payment = UUID.randomUUID().toString();
        Map<String, Object> pay = Map.of("amount", "50000", "currency", "SYP", "method", "CASH");
        create(doctor, "/api/patients/" + patient + "/payments", payment, pay).andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(payment));

        // The connection dropped before the answers arrived, so everything is sent again: nothing doubles.
        create(doctor, "/api/patients", patient, FORM).andExpect(status().isCreated()).andExpect(jsonPath("$.id").value(patient));
        create(doctor, "/api/appointments", booking, Map.of("patientId", patient, "arrivalAt", "2026-11-10T10:00:00+03:00"))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.id").value(booking));
        create(doctor, "/api/patients/" + patient + "/payments", payment, pay).andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(payment));
        assertThat(count("patients")).isEqualTo(1);
        assertThat(count("appointments")).isEqualTo(1);
        assertThat(count("ledger_entries")).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = 'PATIENT_CREATED'", Long.class))
                .isEqualTo(1);
        balance(doctor, patient, "-50000.00", "0.00");

        // A different request under a used id is refused, and the stored record is not changed.
        create(doctor, "/api/patients", patient, Map.of("name", "اسم آخر", "phone", "111", "sex", "MALE",
                "birthDate", "1980-02-02")).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("IDEMPOTENCY_CONFLICT"));
        mvc.perform(get("/api/patients/" + patient).session(doctor.session()))
                .andExpect(jsonPath("$.name").value("مريض تجريبي"));
    }

    @Test
    void aVisitWithItsFeeIsSentAgainWithoutRecordingItTwice() throws Exception {
        Doctor doctor = doctor("offline-two@example.test");
        String patient = patient(doctor, "Synthetic", "000").path("id").asString();
        String visit = UUID.randomUUID().toString();
        String fee = UUID.randomUUID().toString();
        Map<String, Object> request = Map.of("occurredAt", "2026-10-15T10:00:00+03:00",
                "procedures", List.of(Map.of("description", "حشوة", "toothCode", "46")),
                "fee", Map.of("amount", "75000", "currency", "SYP"), "feeEntryId", fee);
        String path = "/api/patients/" + patient + "/visits";
        create(doctor, path, visit, request).andExpect(status().isCreated()).andExpect(jsonPath("$.id").value(visit))
                .andExpect(jsonPath("$.procedures[0].toothCode").value("46"));
        // The fee has the id the device gave it, so the device can refer to it before it hears back.
        mvc.perform(get("/api/patients/" + patient + "/ledger").session(doctor.session()))
                .andExpect(jsonPath("$[0].id").value(fee)).andExpect(jsonPath("$[0].visitId").value(visit));

        create(doctor, path, visit, request).andExpect(status().isCreated()).andExpect(jsonPath("$.id").value(visit))
                .andExpect(jsonPath("$.procedures.length()").value(1));
        assertThat(count("dental_visits")).isEqualTo(1);
        assertThat(count("ledger_entries")).isEqualTo(1);
        balance(doctor, patient, "75000.00", "0.00");

        Map<String, Object> other = Map.of("occurredAt", "2026-10-15T10:00:00+03:00", "notes", "ملاحظة أخرى");
        create(doctor, path, visit, other).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("IDEMPOTENCY_CONFLICT"));
        // Without a key a visit behaves as before: another request is another visit.
        create(doctor, path, null, other).andExpect(status().isCreated());
        assertThat(count("dental_visits")).isEqualTo(2);
    }

    @Test
    void aReversalSentAgainIsTheSameReversalAndAnotherOneIsRefused() throws Exception {
        Doctor doctor = doctor("offline-three@example.test");
        String patient = patient(doctor, "Synthetic", "000").path("id").asString();
        String entry = body(create(doctor, "/api/patients/" + patient + "/payments", UUID.randomUUID().toString(),
                Map.of("amount", "50000", "currency", "SYP")).andExpect(status().isCreated()).andReturn()).path("id").asString();
        String path = "/api/patients/" + patient + "/ledger/" + entry + "/reversal";
        String key = UUID.randomUUID().toString();
        Map<String, Object> reason = Map.of("reason", "خطأ في المبلغ");
        create(doctor, path, key, reason).andExpect(status().isCreated()).andExpect(jsonPath("$.id").value(key));
        // Sent again after it was recorded: the same reversal, not "already reversed".
        create(doctor, path, key, reason).andExpect(status().isCreated()).andExpect(jsonPath("$.id").value(key));
        create(doctor, path, key, Map.of("reason", "سبب آخر")).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("IDEMPOTENCY_CONFLICT"));
        // Another key for an entry that is already reversed is still refused.
        create(doctor, path, UUID.randomUUID().toString(), reason).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("ALREADY_REVERSED"));
        balance(doctor, patient, "0.00", "0.00");
        assertThat(count("ledger_entries")).isEqualTo(2);
    }

    @Test
    void anIdThatBelongsToAnotherClinicIsRefusedWithoutRevealingTheRecord() throws Exception {
        Doctor first = doctor("offline-four@example.test");
        Doctor second = doctor("offline-five@example.test");
        String id = UUID.randomUUID().toString();
        create(first, "/api/patients", id, FORM).andExpect(status().isCreated());
        // The second clinic picks the same id: it gets the same refusal as for any other request that
        // reuses an id, and the first clinic's patient is neither returned nor changed.
        create(second, "/api/patients", id, FORM).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("IDEMPOTENCY_CONFLICT"));
        // A booking key is the booking's id, so it cannot be another clinic's either.
        String key = UUID.randomUUID().toString();
        Map<String, Object> booking = Map.of("newPatient", Map.of("name", "اسم", "phone", "000"),
                "arrivalAt", "2026-11-10T10:00:00+03:00");
        create(first, "/api/appointments", key, booking).andExpect(status().isCreated());
        create(second, "/api/appointments", key, booking).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("IDEMPOTENCY_CONFLICT"));
        mvc.perform(get("/api/patients/" + id).session(second.session())).andExpect(status().isNotFound());
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM patients WHERE clinic_id = ?", Long.class, second.clinic()))
                .isZero();
    }

    private JsonNode pull(MockHttpSession session, String path) throws Exception {
        return body(mvc.perform(get(path).session(session)).andExpect(status().isOk()).andReturn());
    }

    /** Many other changes have happened since, so the few numbers a pull reads again no longer reach back. */
    private void passTheOverlap(Doctor doctor) {
        for (int index = 0; index < 120; index++) {
            jdbc.update("INSERT INTO sync_log (clinic_id, entity, entity_id) VALUES (?, 'PATIENT', ?)",
                    doctor.clinic(), UUID.randomUUID().toString());
        }
    }

    private static List<String> ids(JsonNode items, String field) {
        var found = new java.util.ArrayList<String>();
        for (JsonNode item : items) found.add(item.path(field).asString());
        return found;
    }

    @Test
    void aNewDeviceReadsEverythingInPagesAndThenOnlyWhatChanged() throws Exception {
        Doctor doctor = doctor("sync-one@example.test");
        List<String> created = new java.util.ArrayList<>();
        for (int index = 0; index < 3; index++) created.add(patient(doctor, "Synthetic " + index, "000").path("id").asString());

        // Much else happens in the clinic, then the device takes its first copy: pages by id, each patient
        // once, and the cursor is read before the first one.
        passTheOverlap(doctor);
        JsonNode first = pull(doctor.session(), "/api/sync/snapshot?kind=PATIENT&limit=2");
        assertThat(first.path("items")).hasSize(2);
        assertThat(first.path("next").asString()).isNotBlank();
        JsonNode second = pull(doctor.session(), "/api/sync/snapshot?kind=PATIENT&limit=2&after=" + first.path("next").asString());
        assertThat(second.path("items")).hasSize(1);
        assertThat(second.has("next")).isFalse();
        var read = new java.util.ArrayList<>(ids(first.path("items"), "id"));
        read.addAll(ids(second.path("items"), "id"));
        assertThat(read).containsExactlyInAnyOrderElementsOf(created);
        long cursor = first.path("cursor").asLong();
        JsonNode quiet = pull(doctor.session(), "/api/sync/changes?after=" + cursor);
        assertThat(quiet.path("patients")).isEmpty();

        // After that the device hears of exactly what changed, in the state it is in now.
        String booking = UUID.randomUUID().toString();
        create(doctor, "/api/appointments", booking, Map.of("patientId", created.get(0),
                "arrivalAt", Instant.now().plus(2, java.time.temporal.ChronoUnit.DAYS).toString())).andExpect(status().isCreated());
        mvc.perform(put("/api/patients/" + created.get(1)).session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("name", "اسم جديد",
                        "phone", "000", "sex", "FEMALE", "birthDate", "1990-01-15", "version", 0))))
                .andExpect(status().isOk());
        JsonNode changes = pull(doctor.session(), "/api/sync/changes?after=" + cursor);
        assertThat(ids(changes.path("appointments"), "id")).containsExactly(booking);
        assertThat(changes.path("appointments").get(0).path("status").asString()).isEqualTo("BOOKED");
        assertThat(changes.path("patients")).hasSize(1);
        assertThat(changes.path("patients").get(0).path("name").asString()).isEqualTo("اسم جديد");
        assertThat(changes.path("more").asBoolean()).isFalse();
        assertThat(changes.path("cursor").asLong()).isGreaterThan(cursor);
        // Asking again with the new cursor reads the same changes again, never a different state.
        JsonNode again = pull(doctor.session(), "/api/sync/changes?after=" + changes.path("cursor").asLong());
        assertThat(again.path("patients")).hasSize(1);
        assertThat(again.path("patients").get(0)).isEqualTo(changes.path("patients").get(0));
    }

    @Test
    void aSecretaryWithoutFinanceNeverReceivesTheLedgerNorTheMedicalHistory() throws Exception {
        Doctor doctor = doctor("sync-two@example.test");
        String patient = patient(doctor, "Synthetic", "000").path("id").asString();
        create(doctor, "/api/patients/" + patient + "/payments", UUID.randomUUID().toString(),
                Map.of("amount", "50000", "currency", "SYP")).andExpect(status().isCreated());
        mvc.perform(put("/api/patients/" + patient + "/medical-history").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of(
                        "conditions", List.of("HYPERTENSION"), "version", 0)))).andExpect(status().isOk());

        JsonNode own = pull(doctor.session(), "/api/sync/changes");
        assertThat(own.path("ledgerEntries")).hasSize(1);
        assertThat(own.path("medicalHistories")).hasSize(1);

        MockHttpSession secretary = secretaryWithout(doctor, "sync-secretary@example.test", Permission.FINANCE_READ);
        JsonNode theirs = pull(secretary, "/api/sync/changes");
        assertThat(theirs.path("patients")).hasSize(1);
        assertThat(theirs.has("ledgerEntries")).isFalse();
        assertThat(theirs.path("kinds").toString()).doesNotContain("LEDGER_ENTRY").contains("PATIENT");
        mvc.perform(get("/api/sync/snapshot?kind=LEDGER_ENTRY").session(secretary)).andExpect(status().isForbidden());

        MockHttpSession noMedical = secretaryWithout(doctor, "sync-nomedical@example.test", Permission.MEDICAL_READ);
        assertThat(pull(noMedical, "/api/sync/changes").has("medicalHistories")).isFalse();
        mvc.perform(get("/api/sync/snapshot?kind=MEDICAL_HISTORY").session(noMedical)).andExpect(status().isForbidden());
        mvc.perform(get("/api/sync/snapshot?kind=NOTHING").session(doctor.session())).andExpect(status().isBadRequest());
    }

    @Test
    void aClinicNeverHearsOfAnotherClinicsChanges() throws Exception {
        Doctor doctor = doctor("sync-three@example.test");
        Doctor other = doctor("sync-four@example.test");
        patient(doctor, "Synthetic", "000");
        JsonNode theirs = pull(other.session(), "/api/sync/changes");
        assertThat(theirs.path("patients")).isEmpty();
        assertThat(theirs.path("cursor").asLong()).isZero();
        assertThat(pull(other.session(), "/api/sync/snapshot?kind=PATIENT").path("items")).isEmpty();
    }

    @Test
    void reversingAPaymentAlsoSendsTheEntryThatIsNowReversedAndAFailedChangeSendsNothing() throws Exception {
        Doctor doctor = doctor("sync-five@example.test");
        String patient = patient(doctor, "Synthetic", "000").path("id").asString();
        String entry = body(create(doctor, "/api/patients/" + patient + "/payments", UUID.randomUUID().toString(),
                Map.of("amount", "50000", "currency", "SYP")).andExpect(status().isCreated()).andReturn()).path("id").asString();
        passTheOverlap(doctor);
        long cursor = pull(doctor.session(), "/api/sync/changes").path("cursor").asLong();

        String reversal = UUID.randomUUID().toString();
        create(doctor, "/api/patients/" + patient + "/ledger/" + entry + "/reversal", reversal, Map.of())
                .andExpect(status().isCreated());
        JsonNode changes = pull(doctor.session(), "/api/sync/changes?after=" + cursor);
        assertThat(ids(changes.path("ledgerEntries"), "id")).containsExactlyInAnyOrder(entry, reversal);

        // A change that is refused leaves nothing to send.
        String booking = UUID.randomUUID().toString();
        create(doctor, "/api/appointments", booking, Map.of("patientId", patient,
                "arrivalAt", Instant.now().plus(1, java.time.temporal.ChronoUnit.DAYS).toString())).andExpect(status().isCreated());
        passTheOverlap(doctor);
        long afterBooking = pull(doctor.session(), "/api/sync/changes?after=" + cursor).path("cursor").asLong();
        long before = count("sync_log");
        mvc.perform(patch("/api/appointments/" + booking + "/status").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("status", "CANCELLED", "version", 9))))
                .andExpect(status().isConflict());
        assertThat(count("sync_log")).isEqualTo(before);
        assertThat(pull(doctor.session(), "/api/sync/changes?after=" + afterBooking).path("appointments")).isEmpty();
    }

    @Test
    void aFirstCopyKeepsOnlyAppointmentsFromThirtyDaysBackToTwelveMonthsAhead() throws Exception {
        Doctor doctor = doctor("sync-six@example.test");
        String patient = patient(doctor, "Synthetic", "000").path("id").asString();
        Map<String, String> days = new java.util.LinkedHashMap<>();
        days.put("old", Instant.now().minus(60, java.time.temporal.ChronoUnit.DAYS).toString());
        days.put("soon", Instant.now().plus(2, java.time.temporal.ChronoUnit.DAYS).toString());
        days.put("far", Instant.now().plus(400, java.time.temporal.ChronoUnit.DAYS).toString());
        Map<String, String> booked = new java.util.LinkedHashMap<>();
        for (var day : days.entrySet()) {
            booked.put(day.getKey(), body(create(doctor, "/api/appointments", UUID.randomUUID().toString(),
                    Map.of("patientId", patient, "arrivalAt", day.getValue())).andExpect(status().isCreated()).andReturn())
                    .path("id").asString());
        }
        JsonNode copy = pull(doctor.session(), "/api/sync/snapshot?kind=APPOINTMENT");
        assertThat(ids(copy.path("items"), "id")).containsExactly(booked.get("soon"));
        // A change to any appointment is still sent, so the device can drop or keep it.
        assertThat(ids(pull(doctor.session(), "/api/sync/changes").path("appointments"), "id"))
                .containsExactlyInAnyOrderElementsOf(booked.values());
    }

    private Doctor doctor(String email) throws Exception {
        var registered = registrations.register(new RegistrationService.Registration(email, PASSWORD, "عيادة تجريبية", "Asia/Baghdad", "الدكتورة تجريبية"));
        var result = mvc.perform(post("/api/auth/login").with(csrf()).param("email", email).param("password", PASSWORD))
                .andExpect(status().isNoContent()).andReturn();
        return new Doctor(registered.clinic().id(), email, (MockHttpSession) result.getRequest().getSession(false));
    }

    private Actor actor(Doctor doctor) {
        return TestAccounts.find(clinics, jdbc, doctor.email()).orElseThrow();
    }

    /** A signed-in secretary of the doctor's clinic holding the preset except one permission. */
    private MockHttpSession secretaryWithout(Doctor doctor, String email, Permission missing) throws Exception {
        var member = staff.addMember(actor(doctor), TestAccounts.secretary(email));
        var permissions = new java.util.HashSet<>(Role.SECRETARY.preset());
        permissions.remove(missing);
        staff.setPermissions(actor(doctor), member.id(), Set.copyOf(permissions));
        return (MockHttpSession) mvc.perform(post("/api/auth/login").with(csrf())
                .param("identifier", TestAccounts.phone(email)).param("password", TestAccounts.PIN)).andExpect(status().isNoContent()).andReturn().getRequest().getSession(false);
    }

    private JsonNode patient(Doctor doctor, String name, String phone) throws Exception {
        return body(mvc.perform(post("/api/patients").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("name", name, "phone", phone,
                        "sex", "FEMALE", "birthDate", "1990-01-15"))))
                .andExpect(status().isCreated()).andReturn());
    }

    private org.springframework.test.web.servlet.ResultActions createPatient(Doctor doctor, Map<String, ?> body)
            throws Exception {
        return mvc.perform(post("/api/patients").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(body)));
    }

    private org.springframework.test.web.servlet.ResultActions book(Doctor doctor, String key, Map<String, ?> request) throws Exception {
        return mvc.perform(post("/api/appointments").session(doctor.session()).with(csrf())
                .header("Idempotency-Key", key).contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(request)));
    }

    private String registration(String email, String timezone) throws Exception {
        return json.writeValueAsString(Map.of("name", "الدكتورة تجريبية", "email", email, "password", PASSWORD, "clinicName", "عيادة تجريبية", "timezone", timezone));
    }

    /**
     * A browser sends its session cookie, so the container reports that id as requested. Since Spring
     * Framework 7.0.10 the mock request reports no valid requested session unless one is set, and
     * Spring Security only changes the id of a requested session at login.
     */
    private static org.springframework.test.web.servlet.request.RequestPostProcessor sessionIdFromCookie(
            MockHttpSession session) {
        return request -> {
            request.setRequestedSessionId(session.getId());
            return request;
        };
    }

    private static String sessionCookie(java.net.CookieManager cookies) {
        return cookies.getCookieStore().getCookies().stream().filter(cookie -> cookie.getName().equals("JSESSIONID"))
                .findFirst().orElseThrow().getValue();
    }

    private String storedHash(String idempotencyKey) {
        return jdbc.queryForObject("SELECT request_hash FROM appointments WHERE idempotency_key = ?", String.class,
                idempotencyKey);
    }

    private static String sha256(String text) throws Exception {
        return java.util.HexFormat.of().formatHex(java.security.MessageDigest.getInstance("SHA-256")
                .digest(text.getBytes(java.nio.charset.StandardCharsets.UTF_8)));
    }

    private JsonNode body(MvcResult result) throws Exception { return json.readTree(result.getResponse().getContentAsByteArray()); }
    private long count(String table) { return jdbc.queryForObject("SELECT COUNT(*) FROM " + table, Long.class); }
}
