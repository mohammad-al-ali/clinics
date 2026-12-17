package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.ArrayList;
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
import com.clinics.identity.RegistrationService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * The administrator's sign-in (docs/PLATFORM_READINESS.md, P3a) on real MySQL: the password alone only allows setting up
 * the authenticator; afterwards a code is needed, once; tokens of the wrong kind do nothing; a clinic's session and an
 * administrator's token cannot stand in for each other; failures lock; the audit chain notices tampering.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true",
        "clinics.admin.bootstrap-username=Owner", "clinics.admin.bootstrap-password=Synthetic-test-only-123!",
        "clinics.admin.secret-key=MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY="})
@AutoConfigureMockMvc
class AdminAuthIntegrationTest {
    private static final String PASSWORD = "Synthetic-test-only-123!";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired AdminBootstrap bootstrap;
    @Autowired AdminAccounts accounts;
    @Autowired AdminSessions sessions;
    @Autowired AdminAuditLog audit;
    @Autowired SecretBox box;
    @Autowired RegistrationService registrations;

    private int address;

    @BeforeEach
    void freshAdministrator() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        for (String table : List.of("login_throttle", "admin_session", "admin_recovery_code", "admin_audit", "admin_user")) {
            jdbc.update("DELETE FROM " + table);
        }
        jdbc.update("UPDATE admin_audit_head SET hash = ?", "0".repeat(64));
        bootstrap.run(null);
    }

    // ---- The first sign-in sets up the authenticator ----

    @Test
    void thePasswordAloneOnlyAllowsSettingUpTheAuthenticatorAndThenACodeIsAlwaysNeeded() throws Exception {
        JsonNode login = login("owner", PASSWORD);
        assertThat(login.path("state").asString()).isEqualTo("ENROLMENT_REQUIRED");
        String enrolling = login.path("token").asString();
        // That token can do nothing but enrol.
        assertThat(status(get("/admin/api/me"), enrolling)).isEqualTo(401);
        assertThat(status(get("/admin/api/audit"), enrolling)).isEqualTo(401);
        assertThat(status(codeRequest("/admin/api/auth/mfa", "123456"), enrolling)).isEqualTo(401);

        JsonNode started = body(expect(200, authed(post("/admin/api/auth/enrol/start"), enrolling)));
        assertThat(started.path("uri").asString()).startsWith("otpauth://totp/Clinics:owner?secret=").contains("issuer=Clinics");
        byte[] secret = pendingSecret();
        assertThat(started.path("secret").asString()).isEqualTo(Totp.base32(secret));
        assertThat(jdbc.queryForObject("SELECT totp_pending FROM admin_user", byte[].class))
                .as("the secret is sealed in the database, never stored plain").isNotEqualTo(secret).hasSizeGreaterThan(secret.length);

        long step = Totp.stepAt(Instant.now());
        assertThat(status(codeRequest("/admin/api/auth/enrol/confirm", "000000"), enrolling)).as("a wrong code").isEqualTo(401);
        JsonNode codes = body(expect(200, codeRequest("/admin/api/auth/enrol/confirm", six(secret, step)).apply(enrolling)));
        assertThat(codes).hasSize(AdminAccounts.RECOVERY_CODES);
        assertThat(status(get("/admin/api/me"), enrolling)).as("the enrolment token is spent").isEqualTo(401);

        // The next sign-in needs a code. The one just used cannot be used again; the next step's can.
        String challenge = login("owner", PASSWORD).path("token").asString();
        assertThat(login("owner", PASSWORD).path("state").asString()).isEqualTo("MFA_REQUIRED");
        assertThat(status(get("/admin/api/me"), challenge)).as("the challenge is not a session").isEqualTo(401);
        assertThat(status(codeRequest("/admin/api/auth/mfa", six(secret, step)), challenge)).as("a code used for the enrolment").isEqualTo(401);
        JsonNode session = body(expect(200, codeRequest("/admin/api/auth/mfa", six(secret, step + 1)).apply(challenge)));
        String token = session.path("token").asString();
        assertThat(session.path("expiresInSeconds").asLong()).isEqualTo(900);
        assertThat(body(expect(200, authed(get("/admin/api/me"), token))).path("username").asString()).isEqualTo("owner");
        assertThat(status(get("/admin/api/me"), challenge)).as("the challenge is spent").isEqualTo(401);

        List<String> actions = actions(token);
        assertThat(actions).contains("ADMIN_CREATED", "ADMIN_MFA_ENROLLED", "ADMIN_LOGIN");
        assertThat(audit.verify()).isTrue();
        // No token or code is ever stored in the clear.
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_session WHERE token_hash = ?", Long.class, token)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_session WHERE token_hash = ?", Long.class, AdminSessions.hash(token))).isOne();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_recovery_code WHERE code_hash = ?", Long.class, codes.get(0).asString())).isZero();
    }

    @Test
    void aWrongPasswordAndAnUnknownUserAnswerAlike() throws Exception {
        MvcResult wrong = mvc.perform(json(post("/admin/api/auth/login"), Map.of("username", "owner", "password", "not-the-password-1")).with(from())).andReturn();
        MvcResult unknown = mvc.perform(json(post("/admin/api/auth/login"), Map.of("username", "nobody", "password", "not-the-password-1")).with(from())).andReturn();
        for (MvcResult result : List.of(wrong, unknown)) {
            assertThat(result.getResponse().getStatus()).isEqualTo(401);
            assertThat(body(result).path("code").asString()).isEqualTo("INVALID_CREDENTIALS");
        }
        assertThat(wrong.getResponse().getContentAsString(StandardCharsets.UTF_8))
                .isEqualTo(unknown.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }

    @Test
    void repeatedFailuresLockTheNameWhateverTheAddress() throws Exception {
        for (int attempt = 0; attempt < 5; attempt++) {
            assertThat(mvc.perform(json(post("/admin/api/auth/login"), Map.of("username", "owner", "password", "wrong-password-" + attempt)).with(from()))
                    .andReturn().getResponse().getStatus()).isEqualTo(401);
        }
        MvcResult locked = mvc.perform(json(post("/admin/api/auth/login"), Map.of("username", "owner", "password", PASSWORD)).with(from())).andReturn();
        assertThat(locked.getResponse().getStatus()).as("even the right password").isEqualTo(429);
        assertThat(locked.getResponse().getHeader("Retry-After")).isNotNull();
    }

    // ---- The second factor ----

    @Test
    void fiveWrongCodesEndTheChallengeAndARecoveryCodeWorksOnce() throws Exception {
        Enrolled enrolled = enrol();
        String challenge = login("owner", PASSWORD).path("token").asString();
        for (int attempt = 0; attempt < 5; attempt++) {
            assertThat(status(codeRequest("/admin/api/auth/mfa", "00000" + attempt), challenge)).isEqualTo(401);
        }
        assertThat(status(codeRequest("/admin/api/auth/mfa", six(enrolled.secret, enrolled.step + 1)), challenge))
                .as("the challenge died after five wrong codes").isEqualTo(401);

        // A different person at a different address is not locked out by that, but the name is: wait out the lock by clearing it here.
        jdbc.update("DELETE FROM login_throttle");
        String recovery = enrolled.codes.get(0);
        String second = login("owner", PASSWORD).path("token").asString();
        JsonNode session = body(expect(200, codeRequest("/admin/api/auth/mfa", recovery.toLowerCase()).apply(second)));
        assertThat(session.path("token").asString()).isNotEmpty();
        assertThat(actions(session.path("token").asString())).contains("ADMIN_RECOVERY_CODE_USED");
        String third = login("owner", PASSWORD).path("token").asString();
        assertThat(status(codeRequest("/admin/api/auth/mfa", recovery), third)).as("a recovery code is used up").isEqualTo(401);
    }

    @Test
    void aSensitiveActionNeedsTheSecondFactorToBeRecentAndAStepUpRestoresIt() throws Exception {
        Enrolled enrolled = enrol();
        String token = fullSession(enrolled, 0);
        var principal = sessions.authenticate(token).orElseThrow();
        AdminSessions.requireRecentSecondFactor(principal);

        jdbc.update("UPDATE admin_session SET mfa_at = UTC_TIMESTAMP(6) - INTERVAL 10 MINUTE WHERE token_hash = ?", AdminSessions.hash(token));
        var stale = sessions.authenticate(token).orElseThrow();
        assertThatThrownBy(() -> AdminSessions.requireRecentSecondFactor(stale)).hasMessageContaining("authenticator");

        assertThat(status(codeRequest("/admin/api/auth/step-up", "000000"), token)).isEqualTo(401);
        expect(204, authedBody(post("/admin/api/auth/step-up"), token, Map.of("code", enrolled.codes.get(1))));
        AdminSessions.requireRecentSecondFactor(sessions.authenticate(token).orElseThrow());
        assertThat(actions(token)).contains("ADMIN_STEP_UP");
    }

    // ---- Tokens and sessions ----

    @Test
    void aClinicsSessionAndAnAdministratorsTokenCannotStandInForEachOther() throws Exception {
        String email = "doctor-for-admin-test@example.test";
        registrations.register(new RegistrationService.Registration(email, TestAccounts.DOCTOR_PIN, "عيادة", "Asia/Damascus", "الدكتورة تجريبية"));
        MvcResult clinicLogin = mvc.perform(post("/api/auth/login").with(csrf()).param("email", email).param("password", TestAccounts.DOCTOR_PIN)).andReturn();
        assertThat(clinicLogin.getResponse().getStatus()).isEqualTo(204);
        MockHttpSession clinicSession = (MockHttpSession) clinicLogin.getRequest().getSession(false);
        assertThat(mvc.perform(get("/admin/api/me").session(clinicSession)).andReturn().getResponse().getStatus())
                .as("a clinic's cookie means nothing to the admin routes").isEqualTo(401);

        String token = fullSession(enrol(), 0);
        assertThat(status(get("/api/auth/me"), token)).as("an administrator's token means nothing to the clinic routes").isEqualTo(401);
        assertThat(mvc.perform(get("/admin/api/me").header("Authorization", "Bearer " + token)).andReturn().getResponse().getHeader("Set-Cookie"))
                .as("the admin routes set no cookie and keep no servlet session").isNull();
    }

    @Test
    void loggingOutDisablingAndExpiryAllEndATokenOnTheNextRequest() throws Exception {
        Enrolled enrolled = enrol();
        String token = fullSession(enrolled, 0);
        expect(204, authed(post("/admin/api/auth/logout"), token));
        assertThat(status(get("/admin/api/me"), token)).isEqualTo(401);

        String second = fullSession(enrolled, 0, "owner", enrolled.codes.get(2));
        jdbc.update("UPDATE admin_user SET status = 'DISABLED'");
        assertThat(status(get("/admin/api/me"), second)).as("a disabled administrator's open token").isEqualTo(401);
        assertThat(mvc.perform(json(post("/admin/api/auth/login"), Map.of("username", "owner", "password", PASSWORD)).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(401);
        jdbc.update("UPDATE admin_user SET status = 'ACTIVE'");

        String third = fullSession(enrolled, 0, "owner", enrolled.codes.get(3));
        jdbc.update("UPDATE admin_session SET expires_at = UTC_TIMESTAMP(6) - INTERVAL 1 SECOND WHERE token_hash = ?", AdminSessions.hash(third));
        assertThat(status(get("/admin/api/me"), third)).as("idle too long").isEqualTo(401);

        String fourth = fullSession(enrolled, 0, "owner", enrolled.codes.get(4));
        jdbc.update("UPDATE admin_session SET created_at = UTC_TIMESTAMP(6) - INTERVAL 13 HOUR WHERE token_hash = ?", AdminSessions.hash(fourth));
        assertThat(status(get("/admin/api/me"), fourth)).as("older than twelve hours, however active").isEqualTo(401);
        assertThat(status(get("/admin/api/me"), "not-a-token")).isEqualTo(401);
        assertThat(mvc.perform(get("/admin/api/me")).andReturn().getResponse().getStatus()).isEqualTo(401);
    }

    // ---- The audit chain, the bootstrap, and the sealed secret ----

    @Test
    void theAuditChainNoticesAnEditedOrRemovedRow() {
        for (int i = 0; i < 4; i++) audit.record(null, AdminAuditLog.Action.LICENSE_CHANGED, "clinic", "c" + i, "ACTIVE>SUSPENDED");
        assertThat(audit.verify()).isTrue();

        Long middle = jdbc.queryForObject("SELECT seq FROM admin_audit WHERE target_id = 'c1'", Long.class);
        jdbc.update("UPDATE admin_audit SET details = 'ACTIVE>ACTIVE' WHERE seq = ?", middle);
        assertThat(audit.verify()).as("an edited row").isFalse();
        jdbc.update("UPDATE admin_audit SET details = 'ACTIVE>SUSPENDED' WHERE seq = ?", middle);
        assertThat(audit.verify()).isTrue();

        jdbc.update("DELETE FROM admin_audit WHERE seq = ?", middle);
        assertThat(audit.verify()).as("a removed row").isFalse();
    }

    @Test
    void theBootstrapCreatesTheFirstAdministratorOnlyOnceAndNeverReplacesOne() {
        assertThat(accounts.count()).isEqualTo(1);
        String hash = jdbc.queryForObject("SELECT password_hash FROM admin_user", String.class);
        bootstrap.run(null);
        assertThat(accounts.count()).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT password_hash FROM admin_user", String.class)).isEqualTo(hash);
        assertThat(accounts.find("OWNER")).as("names are not case sensitive").isPresent();
        assertThatThrownBy(() -> accounts.create("second", "short")).hasMessageContaining("stronger");
    }

    @Test
    void theSealedSecretOpensOnlyWithTheKeyAndDetectsChange() {
        byte[] plain = "twenty bytes of data".getBytes(StandardCharsets.US_ASCII);
        byte[] sealed = box.seal(plain);
        assertThat(sealed).isNotEqualTo(plain);
        assertThat(box.open(sealed)).isEqualTo(plain);
        assertThat(box.seal(plain)).as("a fresh nonce each time").isNotEqualTo(sealed);
        sealed[sealed.length - 1] ^= 1;
        assertThatThrownBy(() -> box.open(sealed)).isInstanceOf(IllegalStateException.class);
    }

    // ---- helpers ----

    private record Enrolled(byte[] secret, long step, List<String> codes) {}

    /** Signs in, sets up the authenticator, and returns the secret, the step used up, and the recovery codes. */
    private Enrolled enrol() throws Exception {
        String enrolling = login("owner", PASSWORD).path("token").asString();
        expect(200, authed(post("/admin/api/auth/enrol/start"), enrolling));
        byte[] secret = pendingSecret();
        long step = Totp.stepAt(Instant.now());
        JsonNode codes = body(expect(200, codeRequest("/admin/api/auth/enrol/confirm", six(secret, step)).apply(enrolling)));
        List<String> list = new ArrayList<>();
        codes.forEach(code -> list.add(code.asString()));
        return new Enrolled(secret, step, list);
    }

    private String fullSession(Enrolled enrolled, long stepOffset) throws Exception {
        return fullSession(enrolled, stepOffset, "owner", null);
    }

    /** A signed-in token: with a recovery code when one is given, otherwise with the next unused authenticator step. */
    private String fullSession(Enrolled enrolled, long stepOffset, String username, String recovery) throws Exception {
        String challenge = login(username, PASSWORD).path("token").asString();
        String code = recovery != null ? recovery : six(enrolled.secret, enrolled.step + 1 + stepOffset);
        return body(expect(200, codeRequest("/admin/api/auth/mfa", code).apply(challenge))).path("token").asString();
    }

    private byte[] pendingSecret() {
        return box.open(jdbc.queryForObject("SELECT totp_pending FROM admin_user", byte[].class));
    }

    private static String six(byte[] secret, long step) {
        return String.format("%06d", Totp.code(secret, step, 6));
    }

    private JsonNode login(String username, String password) throws Exception {
        return body(expect(200, json(post("/admin/api/auth/login"), Map.of("username", username, "password", password)).with(from())));
    }

    /** Each request comes from its own address, so the address lock of one test step never reaches another. */
    private org.springframework.test.web.servlet.request.RequestPostProcessor from() {
        String ip = "10.77." + (address / 250) + "." + (address++ % 250 + 1);
        return request -> {
            request.setRemoteAddr(ip);
            return request;
        };
    }

    private MockHttpServletRequestBuilder json(MockHttpServletRequestBuilder builder, Object value) {
        return builder.contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(value));
    }

    private MockHttpServletRequestBuilder authed(MockHttpServletRequestBuilder builder, String token) {
        return builder.header("Authorization", "Bearer " + token);
    }

    private MockHttpServletRequestBuilder authedBody(MockHttpServletRequestBuilder builder, String token, Object value) {
        return json(authed(builder, token), value);
    }

    private java.util.function.Function<String, MockHttpServletRequestBuilder> codeRequest(String path, String code) {
        return token -> authedBody(post(path), token, Map.of("code", code)).with(from());
    }

    private int status(MockHttpServletRequestBuilder builder, String token) throws Exception {
        return mvc.perform(authed(builder, token)).andReturn().getResponse().getStatus();
    }

    private int status(java.util.function.Function<String, MockHttpServletRequestBuilder> request, String token) throws Exception {
        return mvc.perform(request.apply(token)).andReturn().getResponse().getStatus();
    }

    private MvcResult expect(int expected, MockHttpServletRequestBuilder builder) throws Exception {
        MvcResult result = mvc.perform(builder).andReturn();
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString(StandardCharsets.UTF_8)).isEqualTo(expected);
        return result;
    }

    private JsonNode body(MvcResult result) throws Exception {
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }

    private List<String> actions(String token) throws Exception {
        List<String> names = new ArrayList<>();
        body(expect(200, authed(get("/admin/api/audit"), token))).forEach(entry -> names.add(entry.path("action").asString()));
        return names;
    }
}
