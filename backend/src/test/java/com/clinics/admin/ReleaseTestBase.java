package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import com.clinics.TestAccounts;
import com.clinics.updates.UpdatePolicies;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * What the update-policy tests share, on real MySQL: a clean database, a signed-in administrator whose second factor was just
 * proven, clinics registered through the public route, and releases written straight into the table. A test that writes
 * the policy tables directly calls {@link #changed()} so the server's short-lived copy is read again.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false",
        "clinics.admin.bootstrap-username=Owner", "clinics.admin.bootstrap-password=Synthetic-test-only-123!",
        "clinics.admin.secret-key=MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY="})
@AutoConfigureMockMvc
abstract class ReleaseTestBase {
    static final String PASSWORD = "Synthetic-test-only-123!";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired AdminBootstrap bootstrap;
    @Autowired AdminAuditLog audit;
    @Autowired SecretBox box;
    @Autowired UpdatePolicies policies;

    int address;
    int seed;
    String token;

    record Clinic(String id, String phone, MockHttpSession doctor) {}

    @BeforeEach
    void freshDatabaseAndASignedInAdministrator() throws Exception {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("sync_log", "login_throttle", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts", "subscription_plan", "admin_session", "admin_recovery_code", "admin_audit", "admin_user", "app_release")) {
            jdbc.update("DELETE FROM " + table);
        }
        jdbc.update("UPDATE admin_audit_head SET hash = ?", "0".repeat(64));
        jdbc.update("UPDATE app_policy SET min_build = 0, maintenance_message = NULL, maintenance_until = NULL, version = 0");
        jdbc.update("UPDATE platform_settings SET trial_days = 14, support_whatsapp = '+963935200536', expired_read_only_days = 30");
        bootstrap.run(null);
        changed();

        String enrolling = login().path("token").asString();
        expect(200, authed(post("/admin/api/auth/enrol/start"), enrolling));
        byte[] secret = box.open(jdbc.queryForObject("SELECT totp_pending FROM admin_user", byte[].class));
        long step = Totp.stepAt(Instant.now());
        expect(200, code("/admin/api/auth/enrol/confirm", enrolling, secret, step));
        token = body(expect(200, code("/admin/api/auth/mfa", login().path("token").asString(), secret, step + 1))).path("token").asString();
    }

    /** The server read the policy tables again from now on. */
    void changed() {
        policies.invalidate();
    }

    /** Writes a release into the table as it would be after the owner's steps; a published one was published an hour ago. */
    void seed(String app, int build, String status, String requirement, Instant mandatoryFrom, int rollout) {
        jdbc.update("INSERT INTO app_release (app, build, version_name, apk_url, sha256, size_bytes, notes_ar, status, requirement, "
                        + "mandatory_from, rollout_percent, created_at, published_at, updated_at, version) "
                        + "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP(6) - INTERVAL 2 HOUR, "
                        + "IF(? IN ('PUBLISHED', 'PAUSED', 'REVOKED'), UTC_TIMESTAMP(6) - INTERVAL 1 HOUR, NULL), UTC_TIMESTAMP(6), 0)",
                app, build, "1." + build, "https://example.test/clinics-" + build + ".apk", "ab".repeat(32), 1000L + build,
                "ملاحظات الإصدار " + build, status, requirement,
                mandatoryFrom == null ? null : LocalDateTime.ofInstant(mandatoryFrom, ZoneOffset.UTC), rollout, status);
        changed();
    }

    void seed(int build, String status) {
        seed("DOCTOR", build, status, "OPTIONAL", null, 100);
    }

    void minBuild(String app, int value) {
        jdbc.update("UPDATE app_policy SET min_build = ? WHERE app = ?", value, app);
        changed();
    }

    // ---- requests ----

    /** The public policy route from an address of its own, so the per-address limit of one call never reaches another. */
    JsonNode policy(String query) throws Exception {
        return body(expect(200, get("/api/app/policy?" + query).with(from())));
    }

    MvcResult policyResult(String query) throws Exception {
        return mvc.perform(get("/api/app/policy?" + query).with(from())).andReturn();
    }

    /** A doctor who registered the clinic himself, from an address of his own, and signed in. */
    Clinic register() throws Exception {
        String phone = "09441" + String.format("%05d", 10000 + seed++);
        String ip = "10.8." + (seed / 250) + "." + (seed % 250 + 1);
        MvcResult registered = mvc.perform(post("/api/auth/register").with(csrf()).with(request -> {
            request.setRemoteAddr(ip);
            return request;
        }).contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("phone", phone,
                "password", TestAccounts.DOCTOR_PIN, "clinicName", "عيادة", "timezone", "Asia/Damascus", "name", "طبيب")))).andReturn();
        assertThat(registered.getResponse().getStatus()).as(registered.getResponse().getContentAsString()).isEqualTo(201);
        MvcResult signedIn = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", phone)
                .param("password", TestAccounts.DOCTOR_PIN)).andReturn();
        assertThat(signedIn.getResponse().getStatus()).isEqualTo(204);
        return new Clinic(body(registered).path("clinic").path("id").asString(), phone, (MockHttpSession) signedIn.getRequest().getSession(false));
    }

    /** The owner's step-up as the second factor just proven; the real route is covered with the administrator's sign-in. */
    void secondFactorFresh() {
        jdbc.update("UPDATE admin_session SET mfa_at = UTC_TIMESTAMP(6)");
    }

    void secondFactorStale() {
        jdbc.update("UPDATE admin_session SET mfa_at = UTC_TIMESTAMP(6) - INTERVAL 6 MINUTE");
    }

    JsonNode login() throws Exception {
        return body(expect(200, jsonBody(post("/admin/api/auth/login"), Map.of("username", "owner", "password", PASSWORD)).with(from())));
    }

    MockHttpServletRequestBuilder code(String path, String bearer, byte[] secret, long step) {
        return jsonBody(authed(post(path), bearer), Map.of("code", String.format("%06d", Totp.code(secret, step, 6)))).with(from());
    }

    /** Each request comes from its own address, so no per-address limit of one step reaches another. */
    RequestPostProcessor from() {
        String ip = "10.79." + (address / 250) + "." + (address++ % 250 + 1);
        return request -> {
            request.setRemoteAddr(ip);
            return request;
        };
    }

    MockHttpServletRequestBuilder jsonBody(MockHttpServletRequestBuilder builder, Object value) {
        return builder.contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(value));
    }

    MockHttpServletRequestBuilder authed(MockHttpServletRequestBuilder builder, String bearer) {
        return builder.header("Authorization", "Bearer " + bearer);
    }

    MockHttpServletRequestBuilder admin(MockHttpServletRequestBuilder builder, Object value) {
        return jsonBody(authed(builder, token), value);
    }

    MvcResult expect(int expected, MockHttpServletRequestBuilder builder) throws Exception {
        MvcResult result = mvc.perform(builder).andReturn();
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString(StandardCharsets.UTF_8)).isEqualTo(expected);
        return result;
    }

    JsonNode body(MvcResult result) throws Exception {
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }

    String codeOf(MvcResult result) throws Exception {
        return body(result).path("code").asString();
    }
}
