package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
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
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import com.clinics.TestAccounts;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * The administrator's clinic and licence routes (docs/PLATFORM_READINESS.md, P3b) on real MySQL, with public
 * registration closed as in production: only the administrator creates a clinic; a licence change reaches the clinic's
 * open session on its next request; revoking needs a fresh code; nothing but an administrator's full token gets in;
 * every change is in the licence history and the chained audit.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=false",
        "clinics.admin.bootstrap-username=Owner", "clinics.admin.bootstrap-password=Synthetic-test-only-123!",
        "clinics.admin.secret-key=MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY="})
@AutoConfigureMockMvc
class AdminClinicsIntegrationTest {
    private static final String PASSWORD = "Synthetic-test-only-123!";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired AdminBootstrap bootstrap;
    @Autowired AdminAuditLog audit;
    @Autowired SecretBox box;

    private int address;
    private int seed;
    private byte[] secret;
    private long step;
    private String token;
    /** A recovery code, for a step-up: the authenticator accepts only the steps around now, and two are used by signing in. */
    private String recovery;

    @BeforeEach
    void freshDatabaseAndASignedInAdministrator() throws Exception {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("sync_log", "login_throttle", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts", "admin_session", "admin_recovery_code", "admin_audit", "admin_user")) {
            jdbc.update("DELETE FROM " + table);
        }
        jdbc.update("UPDATE admin_audit_head SET hash = ?", "0".repeat(64));
        bootstrap.run(null);

        String enrolling = login().path("token").asString();
        expect(200, authed(post("/admin/api/auth/enrol/start"), enrolling));
        secret = box.open(jdbc.queryForObject("SELECT totp_pending FROM admin_user", byte[].class));
        step = Totp.stepAt(Instant.now());
        recovery = body(expect(200, code("/admin/api/auth/enrol/confirm", enrolling))).get(0).asString();
        token = body(expect(200, code("/admin/api/auth/mfa", login().path("token").asString()))).path("token").asString();
    }

    @Test
    void onlyTheAdministratorCreatesAClinicAndItsDoctorSignsInUnderTheLicenceGiven() throws Exception {
        // Public registration is closed, as in production.
        assertThat(mvc.perform(post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("email", "self@example.test", "password", TestAccounts.DOCTOR_PIN,
                        "clinicName", "عيادة", "timezone", "Asia/Damascus", "name", "طبيب")))).andReturn().getResponse().getStatus())
                .isEqualTo(403);

        Instant trialEnd = Instant.now().plus(Duration.ofDays(30));
        JsonNode created = body(expect(201, authedBody(post("/admin/api/clinics"), newClinic("0944000111",
                Map.of("status", "TRIAL", "trialEndsAt", trialEnd.toString())))));
        String id = created.path("clinic").path("id").asString();
        assertThat(created.path("clinic").path("name").asString()).isEqualTo("عيادة الاختبار");
        assertThat(created.path("clinic").path("doctor").path("phone").asString()).isEqualTo("+963944000111");
        assertThat(created.path("clinic").path("activeMembers").asInt()).isEqualTo(1);
        assertThat(created.path("clinic").path("license").path("effective").path("status").asString()).isEqualTo("TRIAL");
        assertThat(created.path("clinic").path("license").path("effective").has("enforcement")).isFalse();
        assertThat(created.toString()).as("the PIN never comes back").doesNotContain(TestAccounts.DOCTOR_PIN);

        // One licence event, made by the administrator, and one audit entry.
        assertThat(created.path("events")).hasSize(1);
        assertThat(created.path("events").get(0).path("to").asString()).isEqualTo("TRIAL");
        assertThat(jdbc.queryForObject("SELECT changed_by FROM license_event WHERE clinic_id = ?", String.class, id))
                .isEqualTo(jdbc.queryForObject("SELECT id FROM admin_user", String.class));
        assertThat(actions()).contains("CLINIC_CREATED");
        assertThat(jdbc.queryForObject("SELECT details FROM admin_audit WHERE action = 'CLINIC_CREATED'", String.class))
                .doesNotContain(TestAccounts.DOCTOR_PIN);
        assertThat(audit.verify()).isTrue();

        // The doctor signs in with the PIN the administrator set, and works inside the trial.
        MockHttpSession doctor = signIn("0944000111");
        JsonNode me = body(expect(200, get("/api/auth/me").session(doctor)));
        assertThat(me.path("license").path("status").asString()).isEqualTo("TRIAL");
        assertThat(mvc.perform(get("/api/patients").session(doctor)).andReturn().getResponse().getStatus()).isEqualTo(200);

        // The list shows it; the same phone cannot make a second clinic.
        JsonNode list = body(expect(200, authed(get("/admin/api/clinics"), token)));
        assertThat(list).hasSize(1);
        assertThat(list.get(0).path("id").asString()).isEqualTo(id);
        MvcResult again = mvc.perform(authedBody(post("/admin/api/clinics"), newClinic("0944000111", Map.of("status", "ACTIVE"))))
                .andReturn();
        assertThat(again.getResponse().getStatus()).isEqualTo(409);
        assertThat(body(again).path("code").asString()).isEqualTo("PHONE_TAKEN");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM clinics", Long.class)).isOne();
    }

    @Test
    void suspendingBlocksTheClinicsOpenSessionOnItsNextRequestAndReactivatingRestoresIt() throws Exception {
        String id = clinic("0944000222");
        MockHttpSession doctor = signIn("0944000222");
        long patientsBefore = createPatient(doctor, 201);

        JsonNode suspended = body(expect(200, authedBody(put("/admin/api/clinics/" + id + "/license"),
                Map.of("status", "SUSPENDED", "reason", "لم يدفع"))));
        assertThat(suspended.path("clinic").path("license").path("effective").path("enforcement").asString()).isEqualTo("BLOCK");
        MvcResult blocked = mvc.perform(get("/api/patients").session(doctor)).andReturn();
        assertThat(blocked.getResponse().getStatus()).isEqualTo(403);
        assertThat(body(blocked).path("code").asString()).isEqualTo("LICENSE_BLOCKED");

        // An ended licence the owner leaves readable: reads stay, writes are refused.
        expect(200, authedBody(put("/admin/api/clinics/" + id + "/license"), Map.of("status", "EXPIRED")));
        assertThat(mvc.perform(get("/api/patients").session(doctor)).andReturn().getResponse().getStatus()).isEqualTo(200);
        createPatient(doctor, 403);

        Instant until = Instant.now().plus(Duration.ofDays(365));
        JsonNode active = body(expect(200, authedBody(put("/admin/api/clinics/" + id + "/license"),
                Map.of("status", "ACTIVE", "plan", "standard", "validUntil", until.toString(), "reason", "دفع سنة"))));
        assertThat(active.path("clinic").path("license").path("effective").path("status").asString()).isEqualTo("ACTIVE");
        assertThat(active.path("clinic").path("license").path("stored").path("plan").asString()).isEqualTo("standard");
        createPatient(doctor, 201);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM patients", Long.class)).as("no status deleted anything")
                .isEqualTo(patientsBefore + 1);

        // The history is newest first and complete, and the audit holds each change with its reason.
        JsonNode events = active.path("events");
        assertThat(List.of(events.get(0).path("to").asString(), events.get(1).path("to").asString(),
                events.get(2).path("to").asString(), events.get(3).path("to").asString()))
                .containsExactly("ACTIVE", "EXPIRED", "SUSPENDED", "ACTIVE");
        assertThat(events.get(2).path("reason").asString()).isEqualTo("لم يدفع");
        assertThat(jdbc.queryForList("SELECT details FROM admin_audit WHERE action = 'LICENSE_CHANGED' ORDER BY seq", String.class))
                .hasSize(3).first().asString().startsWith("ACTIVE > SUSPENDED").contains("لم يدفع");
        assertThat(audit.verify()).isTrue();

        // A licence that reaches its date expires by the clock, and the list says so without anyone changing it.
        jdbc.update("UPDATE clinic_license SET valid_until = UTC_TIMESTAMP(6) - INTERVAL 1 MINUTE WHERE clinic_id = ?", id);
        JsonNode listed = body(expect(200, authed(get("/admin/api/clinics"), token))).get(0).path("license");
        assertThat(listed.path("stored").path("status").asString()).isEqualTo("ACTIVE");
        assertThat(listed.path("effective").path("status").asString()).isEqualTo("EXPIRED");
        assertThat(listed.path("effective").path("enforcement").asString()).isEqualTo("READ_ONLY");
    }

    @Test
    void revokingNeedsAFreshCodeAndWithoutOneNothingChanges() throws Exception {
        String id = clinic("0944000333");
        // The sign-in's own proof is older than the step-up window.
        jdbc.update("UPDATE admin_session SET mfa_at = UTC_TIMESTAMP(6) - INTERVAL 6 MINUTE");
        MvcResult refused = mvc.perform(authedBody(put("/admin/api/clinics/" + id + "/license"), Map.of("status", "REVOKED")))
                .andReturn();
        assertThat(refused.getResponse().getStatus()).isEqualTo(401);
        assertThat(body(refused).path("code").asString()).isEqualTo("STEP_UP_REQUIRED");
        assertThat(jdbc.queryForObject("SELECT status FROM clinic_license WHERE clinic_id = ?", String.class, id)).isEqualTo("ACTIVE");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM license_event WHERE clinic_id = ?", Long.class, id)).isOne();
        // A change that is not a revocation does not ask.
        expect(200, authedBody(put("/admin/api/clinics/" + id + "/license"), Map.of("status", "SUSPENDED")));

        expect(204, json(authed(post("/admin/api/auth/step-up"), token), Map.of("code", recovery)).with(from()));
        JsonNode revoked = body(expect(200, authedBody(put("/admin/api/clinics/" + id + "/license"),
                Map.of("status", "REVOKED", "enforcement", "READ_ONLY"))));
        assertThat(revoked.path("clinic").path("license").path("effective").path("enforcement").asString())
                .as("a revoked clinic is always blocked").isEqualTo("BLOCK");
        MvcResult blocked = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", "0944000333")
                .param("password", TestAccounts.DOCTOR_PIN)).andReturn();
        MockHttpSession doctor = (MockHttpSession) blocked.getRequest().getSession(false);
        assertThat(mvc.perform(get("/api/patients").session(doctor)).andReturn().getResponse().getStatus()).isEqualTo(403);
    }

    @Test
    void nothingButAnAdministratorsFullTokenReachesTheClinicRoutes() throws Exception {
        String id = clinic("0944000444");
        MockHttpSession doctor = signIn("0944000444");
        String challenge = login().path("token").asString();
        Map<String, Object> suspend = Map.of("status", "SUSPENDED");

        List<MockHttpServletRequestBuilder> anonymous = List.of(get("/admin/api/clinics"), get("/admin/api/clinics/" + id),
                json(put("/admin/api/clinics/" + id + "/license"), suspend),
                json(post("/admin/api/clinics"), newClinic("0944000445", Map.of("status", "ACTIVE"))));
        for (MockHttpServletRequestBuilder request : anonymous) {
            assertThat(mvc.perform(request).andReturn().getResponse().getStatus()).isEqualTo(401);
        }
        // The doctor's own session, a password-only challenge, and a made-up token are all refused.
        assertThat(mvc.perform(get("/admin/api/clinics").session(doctor)).andReturn().getResponse().getStatus()).isEqualTo(401);
        assertThat(mvc.perform(json(put("/admin/api/clinics/" + id + "/license"), suspend).session(doctor).with(csrf()))
                .andReturn().getResponse().getStatus()).isEqualTo(401);
        assertThat(mvc.perform(authed(get("/admin/api/clinics"), challenge)).andReturn().getResponse().getStatus()).isEqualTo(401);
        assertThat(mvc.perform(authed(json(put("/admin/api/clinics/" + id + "/license"), suspend), "not-a-token"))
                .andReturn().getResponse().getStatus()).isEqualTo(401);

        assertThat(jdbc.queryForObject("SELECT status FROM clinic_license WHERE clinic_id = ?", String.class, id)).isEqualTo("ACTIVE");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM clinics", Long.class)).isOne();
        assertThat(mvc.perform(get("/api/patients").session(doctor)).andReturn().getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void theAdministratorSeesWhoAClinicIsAndNothingOfItsPatients() throws Exception {
        String id = clinic("0944000555");
        MockHttpSession doctor = signIn("0944000555");
        createPatient(doctor, 201);

        String list = expect(200, authed(get("/admin/api/clinics"), token)).getResponse().getContentAsString(StandardCharsets.UTF_8);
        String details = expect(200, authed(get("/admin/api/clinics/" + id), token)).getResponse()
                .getContentAsString(StandardCharsets.UTF_8);
        for (String answer : List.of(list, details)) {
            assertThat(answer).contains("عيادة الاختبار").doesNotContain("مريض سري").doesNotContain("0933000999");
        }
        assertThat(body(expect(200, authed(get("/admin/api/clinics/" + id), token))).path("clinic").properties().stream()
                .map(Map.Entry::getKey).toList())
                .containsExactlyInAnyOrder("id", "name", "timezone", "doctor", "activeMembers", "license", "createdAt", "selfRegistered");
        // An ACTIVE licence with no end date has no days left to show.
    }

    @Test
    void aRequestThatMakesNoSenseIsRefusedAndChangesNothing() throws Exception {
        String id = clinic("0944000666");
        String past = Instant.now().minus(Duration.ofDays(1)).toString();
        String future = Instant.now().plus(Duration.ofDays(10)).toString();
        List<Map<String, Object>> refused = List.of(
                Map.of("status", "TRIAL"),
                Map.of("status", "TRIAL", "trialEndsAt", past),
                Map.of("status", "ACTIVE", "validUntil", past),
                Map.of("status", "PAUSED"),
                Map.of("reason", "no status"),
                Map.of("status", "ACTIVE", "enforcement", "DELETE"),
                Map.of("status", "ACTIVE", "plan", "خطة"),
                Map.of("status", "SUSPENDED", "reason", "x".repeat(201)));
        for (Map<String, Object> request : refused) {
            assertThat(mvc.perform(authedBody(put("/admin/api/clinics/" + id + "/license"), request)).andReturn().getResponse()
                    .getStatus()).as(request.toString()).isEqualTo(400);
        }
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM license_event WHERE clinic_id = ?", Long.class, id)).isOne();
        assertThat(mvc.perform(authedBody(put("/admin/api/clinics/00000000-0000-0000-0000-000000000000/license"),
                Map.of("status", "SUSPENDED"))).andReturn().getResponse().getStatus()).isEqualTo(404);
        assertThat(mvc.perform(authed(get("/admin/api/clinics/00000000-0000-0000-0000-000000000000"), token)).andReturn()
                .getResponse().getStatus()).isEqualTo(404);

        // A new clinic cannot start unusable, with an obvious PIN, with no way to sign in, or with a bad timezone.
        Map<String, Object> obviousPin = newClinic("0944000667", Map.of("status", "ACTIVE"));
        obviousPin.put("pin", "12345678");
        Map<String, Object> unreachable = newClinic("0944000667", Map.of("status", "ACTIVE"));
        unreachable.remove("phone");
        Map<String, Object> badZone = newClinic("0944000667", Map.of("status", "ACTIVE"));
        badZone.put("timezone", "Mars/Olympus");
        for (Map<String, Object> request : List.of(newClinic("0944000667", Map.of("status", "SUSPENDED")),
                newClinic("0944000667", Map.of("status", "TRIAL")), obviousPin, unreachable, badZone,
                newClinic("12345", Map.of("status", "TRIAL", "trialEndsAt", future)))) {
            assertThat(mvc.perform(authedBody(post("/admin/api/clinics"), request)).andReturn().getResponse().getStatus())
                    .as(request.toString()).isEqualTo(400);
        }
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM clinics", Long.class)).isOne();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM accounts", Long.class)).as("a refused clinic leaves no account").isOne();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_audit WHERE action = 'CLINIC_CREATED'", Long.class)).isOne();
    }

    // ---- helpers ----

    private Map<String, Object> newClinic(String phone, Map<String, Object> license) {
        var request = new LinkedHashMap<String, Object>();
        request.put("clinicName", " عيادة الاختبار ");
        request.put("timezone", "Asia/Damascus");
        request.put("doctorName", "الدكتور تجريبي");
        request.put("phone", phone);
        request.put("pin", TestAccounts.DOCTOR_PIN);
        request.put("license", license);
        return request;
    }

    /** An ACTIVE clinic with no end date, created through the route. */
    private String clinic(String phone) throws Exception {
        return body(expect(201, authedBody(post("/admin/api/clinics"), newClinic(phone, Map.of("status", "ACTIVE")))))
                .path("clinic").path("id").asString();
    }

    private MockHttpSession signIn(String phone) throws Exception {
        MvcResult login = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", phone)
                .param("password", TestAccounts.DOCTOR_PIN)).andReturn();
        assertThat(login.getResponse().getStatus()).isEqualTo(204);
        return (MockHttpSession) login.getRequest().getSession(false);
    }

    /** Tries to create a patient, expects the status, and returns how many patients exist afterwards. */
    private long createPatient(MockHttpSession doctor, int expected) throws Exception {
        expect(expected, post("/api/patients").session(doctor).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("name", "مريض سري " + (seed++), "phone", "0933000999", "sex", "MALE",
                        "birthDate", "1990-01-15"))));
        return jdbc.queryForObject("SELECT COUNT(*) FROM patients", Long.class);
    }

    private JsonNode login() throws Exception {
        return body(expect(200, json(post("/admin/api/auth/login"), Map.of("username", "owner", "password", PASSWORD)).with(from())));
    }

    /** Sends the next unused authenticator code with the given token. */
    private MockHttpServletRequestBuilder code(String path, String bearer) {
        String code = String.format("%06d", Totp.code(secret, step++, 6));
        return json(authed(post(path), bearer), Map.of("code", code)).with(from());
    }

    /** Each request comes from its own address, so the address lock of one test step never reaches another. */
    private org.springframework.test.web.servlet.request.RequestPostProcessor from() {
        String ip = "10.78." + (address / 250) + "." + (address++ % 250 + 1);
        return request -> {
            request.setRemoteAddr(ip);
            return request;
        };
    }

    private MockHttpServletRequestBuilder json(MockHttpServletRequestBuilder builder, Object value) {
        return builder.contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(value));
    }

    private MockHttpServletRequestBuilder authed(MockHttpServletRequestBuilder builder, String bearer) {
        return builder.header("Authorization", "Bearer " + bearer);
    }

    private MockHttpServletRequestBuilder authedBody(MockHttpServletRequestBuilder builder, Object value) {
        return json(authed(builder, token), value);
    }

    private MvcResult expect(int expected, MockHttpServletRequestBuilder builder) throws Exception {
        MvcResult result = mvc.perform(builder).andReturn();
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString(StandardCharsets.UTF_8)).isEqualTo(expected);
        return result;
    }

    private JsonNode body(MvcResult result) throws Exception {
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }

    private List<String> actions() throws Exception {
        var names = new java.util.ArrayList<String>();
        body(expect(200, authed(get("/admin/api/audit"), token))).forEach(entry -> names.add(entry.path("action").asString()));
        return names;
    }
}
