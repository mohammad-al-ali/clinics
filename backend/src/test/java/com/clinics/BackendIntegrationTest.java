package com.clinics;

import static org.assertj.core.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import com.clinics.appointments.AppointmentService;
import com.clinics.identity.RegistrationService;
import com.clinics.patients.PatientService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

@SpringBootTest(webEnvironment=SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties={"server.servlet.session.cookie.secure=false"})
@AutoConfigureMockMvc
class BackendIntegrationTest {
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired AppointmentService bookings;
    @Autowired PasswordEncoder passwords;
    @Autowired PlatformTransactionManager transactions;
    @LocalServerPort int port;

    private static final String PASSWORD = "Synthetic-test-only-123!";
    private record Doctor(String clinic, MockHttpSession session) {}

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database")
                .startsWith("clinics_test_");
        jdbc.update("DELETE FROM appointments");
        jdbc.update("DELETE FROM patients");
        jdbc.update("DELETE FROM clinics");
        jdbc.update("DELETE FROM doctors");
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
        var register = client.send(java.net.http.HttpRequest.newBuilder(java.net.URI.create(base + "/api/auth/register"))
                .header("Content-Type", "application/json")
                .header(csrfToken.path("headerName").asText(), csrfToken.path("token").asText())
                .POST(java.net.http.HttpRequest.BodyPublishers.ofString(registration("http@example.test", "Asia/Baghdad")))
                .build(), java.net.http.HttpResponse.BodyHandlers.ofString());
        assertThat(register.statusCode()).isEqualTo(201);
        String form = "email=http%40example.test&password=" + java.net.URLEncoder.encode(PASSWORD, java.nio.charset.StandardCharsets.UTF_8);
        var login = client.send(java.net.http.HttpRequest.newBuilder(java.net.URI.create(base + "/api/auth/login"))
                .header("Content-Type", "application/x-www-form-urlencoded")
                .header(csrfToken.path("headerName").asText(), csrfToken.path("token").asText())
                .POST(java.net.http.HttpRequest.BodyPublishers.ofString(form)).build(),
                java.net.http.HttpResponse.BodyHandlers.ofString());
        assertThat(login.statusCode()).isEqualTo(204);
        var refreshed = client.send(java.net.http.HttpRequest.newBuilder(java.net.URI.create(base + "/api/auth/csrf"))
                .GET().build(), java.net.http.HttpResponse.BodyHandlers.ofString());
        JsonNode fresh = json.readTree(refreshed.body());
        String booking = json.writeValueAsString(Map.of("newPatient", Map.of("name", "اختبار HTTP", "phone", "000"),
                "arrivalAt", "2026-11-10T10:00:00+03:00"));
        var result = client.send(java.net.http.HttpRequest.newBuilder(java.net.URI.create(base + "/api/appointments"))
                .header("Content-Type", "application/json").header("Idempotency-Key", UUID.randomUUID().toString())
                .header(fresh.path("headerName").asText(), fresh.path("token").asText())
                .POST(java.net.http.HttpRequest.BodyPublishers.ofString(booking)).build(),
                java.net.http.HttpResponse.BodyHandlers.ofString());
        assertThat(result.statusCode()).isEqualTo(201);
        assertThat(json.readTree(result.body()).path("patientName").asText()).isEqualTo("اختبار HTTP");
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
                .header(token.path("headerName").asText(), token.path("token").asText())
                .contentType(MediaType.APPLICATION_JSON).content(registration("doctor@example.test", "Asia/Damascus")))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.clinic.timezone").value("Asia/Damascus"))
                .andExpect(content().string(org.hamcrest.Matchers.not(org.hamcrest.Matchers.containsString(PASSWORD))));
        String hash = jdbc.queryForObject("SELECT password_hash FROM doctors", String.class);
        assertThat(hash).isNotEqualTo(PASSWORD);
        assertThat(passwords.matches(PASSWORD, hash)).isTrue();
        String oldSessionId = anonymous.getId();
        var login = mvc.perform(post("/api/auth/login").session(anonymous)
                .header(token.path("headerName").asText(), token.path("token").asText())
                .param("email", "DOCTOR@EXAMPLE.TEST").param("password", PASSWORD))
                .andExpect(status().isNoContent()).andReturn();
        var session = (MockHttpSession) login.getRequest().getSession(false);
        assertThat(session.getId()).isNotEqualTo(oldSessionId);
        mvc.perform(get("/api/auth/me").session(session)).andExpect(status().isOk());
        // The pre-login token is cleared. Fetch a fresh token after authentication.
        JsonNode fresh = body(mvc.perform(get("/api/auth/csrf").session(session)).andReturn());
        mvc.perform(post("/api/auth/logout").session(session)
                .header(fresh.path("headerName").asText(), fresh.path("token").asText()))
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
        assertThat(count("doctors")).isEqualTo(1);
        assertThat(count("clinics")).isEqualTo(1);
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
        mvc.perform(get("/api/patients/" + patient.path("id").asText()).session(second.session()))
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
    void arrivalTimesMayCoincideAndDayFilteringUsesClinicTimezone() throws Exception {
        Doctor doctor = doctor("one@example.test");
        String id = patient(doctor, "Synthetic", "000").path("id").asText();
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
        String patient = patient(first, "Synthetic", "000").path("id").asText();
        var request = Map.of("patientId", patient, "arrivalAt", "2026-11-10T10:00:00+03:00");
        book(second, UUID.randomUUID().toString(), request).andExpect(status().isNotFound());
        JsonNode appointment = body(book(first, UUID.randomUUID().toString(), request).andReturn());
        String id = appointment.path("id").asText();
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
        String id = body(book(doctor, UUID.randomUUID().toString(), request).andReturn()).path("id").asText();
        mvc.perform(put("/api/appointments/" + id + "/schedule").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"arrivalAt\":\"2026-11-11T10:00:00+03:00\",\"version\":0}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.version").value(1));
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

    @Test
    void arrivalCanBeMarkedArrivedButNotReopened() throws Exception {
        Doctor doctor = doctor("one@example.test");
        String patient = patient(doctor, "Synthetic", "000").path("id").asText();
        String id = body(book(doctor, UUID.randomUUID().toString(), Map.of("patientId", patient,
                "arrivalAt", "2026-11-10T10:00:00+03:00")).andReturn()).path("id").asText();
        mvc.perform(patch("/api/appointments/" + id + "/status").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content("{\"status\":\"ARRIVED\",\"version\":0}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.status").value("ARRIVED"));
        mvc.perform(patch("/api/appointments/" + id + "/status").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content("{\"status\":\"BOOKED\",\"version\":1}"))
                .andExpect(status().isBadRequest());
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
        var request = new AppointmentService.Booking(null, new PatientService.PatientInput("Synthetic", "000"),
                java.time.OffsetDateTime.parse("2026-11-10T10:00:00+03:00"));
        assertThatThrownBy(() -> new TransactionTemplate(transactions).execute(status -> {
            bookings.book(doctor.clinic(), UUID.randomUUID(), request);
            throw new IllegalStateException("Simulated transaction failure");
        })).isInstanceOf(IllegalStateException.class);
        assertThat(count("patients")).isZero();
        assertThat(count("appointments")).isZero();
    }

    @Test
    void concurrentRetriesCreateOnlyOnePatientAndBooking() throws Exception {
        Doctor doctor = doctor("one@example.test");
        UUID key = UUID.randomUUID();
        var request = new AppointmentService.Booking(null, new PatientService.PatientInput("Concurrent synthetic", "000"),
                java.time.OffsetDateTime.parse("2026-11-10T10:00:00+03:00"));
        CountDownLatch start = new CountDownLatch(1);
        try (var executor = Executors.newFixedThreadPool(4)) {
            var futures = java.util.stream.IntStream.range(0, 4).mapToObj(index -> executor.submit(() -> {
                start.await();
                return bookings.book(doctor.clinic(), key, request).id();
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
        String patient = patient(first, "Synthetic", "000").path("id").asText();
        assertThatThrownBy(() -> jdbc.update("INSERT INTO appointments "
                + "(id, clinic_id, patient_id, arrival_at, idempotency_key, request_hash, created_at) "
                + "VALUES (?, ?, ?, '2026-11-10 10:00:00', ?, ?, NOW())",
                UUID.randomUUID().toString(), second.clinic(), patient, UUID.randomUUID().toString(), "a".repeat(64)))
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    private Doctor doctor(String email) throws Exception {
        var registered = registrations.register(new RegistrationService.Registration(email, PASSWORD, "عيادة تجريبية", "Asia/Baghdad"));
        var result = mvc.perform(post("/api/auth/login").with(csrf()).param("email", email).param("password", PASSWORD))
                .andExpect(status().isNoContent()).andReturn();
        return new Doctor(registered.clinic().id(), (MockHttpSession) result.getRequest().getSession(false));
    }

    private JsonNode patient(Doctor doctor, String name, String phone) throws Exception {
        return body(mvc.perform(post("/api/patients").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("name", name, "phone", phone))))
                .andExpect(status().isCreated()).andReturn());
    }

    private org.springframework.test.web.servlet.ResultActions book(Doctor doctor, String key, Map<String, ?> request) throws Exception {
        return mvc.perform(post("/api/appointments").session(doctor.session()).with(csrf())
                .header("Idempotency-Key", key).contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(request)));
    }

    private String registration(String email, String timezone) throws Exception {
        return json.writeValueAsString(Map.of("email", email, "password", PASSWORD, "clinicName", "عيادة تجريبية", "timezone", timezone));
    }

    private JsonNode body(MvcResult result) throws Exception { return json.readTree(result.getResponse().getContentAsByteArray()); }
    private long count(String table) { return jdbc.queryForObject("SELECT COUNT(*) FROM " + table, Long.class); }
}
