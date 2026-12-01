package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.HexFormat;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.UUID;
import java.util.function.Function;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.RequestBuilder;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.SecurityProperties;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * Increment 1.4 on real MySQL: durable sign-in throttling, changing one's own password, the password
 * policy, the audit trail and its read endpoint, health, and the security headers. The address limit is
 * lowered to 8 so that locking an address needs few bcrypt checks; every test uses addresses of its own.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true",
        "clinics.security.max-failures-per-ip=8"})
@AutoConfigureMockMvc
class SecurityHardeningIntegrationTest {
    private static final String PASSWORD = "Synthetic-test-only-123!";
    private static final String NEW_PASSWORD = "Brand-new-secret-456!";
    private static final String ZONE = "Asia/Damascus";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired StaffService staff;
    @Autowired ClinicContext clinics;

    private record Person(String email, MockHttpSession session) {}

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("login_throttle", "ledger_entries", "appointments", "audit_events", "patient_attachments",
                "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts")) {
            jdbc.update("DELETE FROM " + table);
        }
    }

    // ---- Login throttling ----

    @Test
    void fiveFailuresLockAnEmailAnd429AnswersEvenTheRightPasswordWithoutCheckingIt() throws Exception {
        Person doctor = doctor("lock");
        String ip = "10.1.0.1";
        for (int attempt = 1; attempt <= 5; attempt++) {
            MvcResult wrong = attempt(doctor.email(), "wrong-password-" + attempt, ip);
            assertThat(wrong.getResponse().getStatus()).as("failure " + attempt).isEqualTo(401);
            assertThat(code(wrong)).isEqualTo("INVALID_CREDENTIALS");
        }
        long logins = count("audit_events WHERE action = 'LOGIN'");

        MvcResult locked = attempt(doctor.email(), PASSWORD, ip);
        assertThat(locked.getResponse().getStatus()).isEqualTo(429);
        assertThat(code(locked)).isEqualTo("TOO_MANY_ATTEMPTS");
        assertThat(locked.getResponse().getContentType()).contains("application/problem+json");
        assertThat(Long.parseLong(locked.getResponse().getHeader("Retry-After"))).isBetween(800L, 900L);
        // The password was not even checked: nothing was counted, signed in, or audited.
        assertThat(failures("EMAIL", doctor.email())).isEqualTo(5);
        assertThat(count("audit_events WHERE action = 'LOGIN'")).isEqualTo(logins);
        // The lock is on the email, not on the person's other addresses, and not on other emails.
        assertThat(attempt(doctor.email(), PASSWORD, "10.1.0.2").getResponse().getStatus()).isEqualTo(429);
        Person other = doctor("lock-other");
        assertThat(attempt(other.email(), PASSWORD, ip).getResponse().getStatus()).isEqualTo(204);
        // The key stored is a digest, whatever the email was.
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM login_throttle WHERE kind = 'EMAIL' AND key_hash = ?",
                Long.class, sha256(doctor.email()))).isEqualTo(1);
    }

    @Test
    void anUnknownEmailIsCountedAndAnsweredLikeAWrongPasswordUntilBothAre429() throws Exception {
        Person known = doctor("known");
        String unknown = "nobody-" + UUID.randomUUID() + "@example.test";
        for (int attempt = 1; attempt <= 5; attempt++) {
            MvcResult wrongPassword = attempt(known.email(), "wrong-" + attempt, "10.1.1.1");
            MvcResult wrongEmail = attempt(unknown, "wrong-" + attempt, "10.1.1.2");
            assertThat(wrongEmail.getResponse().getStatus()).isEqualTo(wrongPassword.getResponse().getStatus()).isEqualTo(401);
            assertThat(text(wrongEmail)).isEqualTo(text(wrongPassword));
        }
        MvcResult lockedKnown = attempt(known.email(), PASSWORD, "10.1.1.1");
        MvcResult lockedUnknown = attempt(unknown, PASSWORD, "10.1.1.2");
        assertThat(lockedUnknown.getResponse().getStatus()).isEqualTo(lockedKnown.getResponse().getStatus()).isEqualTo(429);
        assertThat(text(lockedUnknown)).isEqualTo(text(lockedKnown));
        assertThat(lockedUnknown.getResponse().getHeader("Retry-After")).isNotBlank();
        // Email case and surrounding spaces name the same key.
        assertThat(attempt("  " + known.email().toUpperCase(Locale.ROOT) + " ", PASSWORD, "10.1.1.3").getResponse().getStatus())
                .isEqualTo(429);
    }

    @Test
    void aLockEndsAfterItsDurationAndTheCountStartsAgain() throws Exception {
        Person doctor = doctor("expire");
        String ip = "10.1.2.1";
        for (int attempt = 1; attempt <= 5; attempt++) attempt(doctor.email(), "wrong-" + attempt, ip);
        assertThat(attempt(doctor.email(), PASSWORD, ip).getResponse().getStatus()).isEqualTo(429);

        // Fifteen minutes pass: the lock is over, and one more failure is the first of a new count.
        jdbc.update("UPDATE login_throttle SET locked_until = ? WHERE locked_until IS NOT NULL", past(1));
        assertThat(attempt(doctor.email(), "wrong-again", ip).getResponse().getStatus()).isEqualTo(401);
        assertThat(failures("EMAIL", doctor.email())).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT locked_until FROM login_throttle WHERE kind = 'EMAIL' AND key_hash = ?",
                java.sql.Timestamp.class, sha256(doctor.email()))).isNull();
        assertThat(attempt(doctor.email(), PASSWORD, ip).getResponse().getStatus()).isEqualTo(204);
        assertThat(count("login_throttle WHERE kind = 'EMAIL'")).isZero();
    }

    @Test
    void failuresOutsideTheWindowDoNotAdd() throws Exception {
        Person doctor = doctor("window");
        String ip = "10.1.3.1";
        for (int attempt = 1; attempt <= 3; attempt++) attempt(doctor.email(), "wrong-" + attempt, ip);
        assertThat(failures("EMAIL", doctor.email())).isEqualTo(3);
        jdbc.update("UPDATE login_throttle SET window_started_at = ?", past(16));
        attempt(doctor.email(), "wrong-4", ip);
        assertThat(failures("EMAIL", doctor.email())).isEqualTo(1);
    }

    @Test
    void aSuccessfulSignInClearsTheEmailCount() throws Exception {
        Person doctor = doctor("clear");
        String ip = "10.1.4.1";
        for (int attempt = 1; attempt <= 4; attempt++) attempt(doctor.email(), "wrong-" + attempt, ip);
        assertThat(failures("EMAIL", doctor.email())).isEqualTo(4);
        assertThat(attempt(doctor.email(), PASSWORD, ip).getResponse().getStatus()).isEqualTo(204);
        assertThat(count("login_throttle WHERE kind = 'EMAIL'")).isZero();
        // Without the clearing, the next failures would reach five and lock the email.
        for (int attempt = 1; attempt <= 3; attempt++) {
            assertThat(attempt(doctor.email(), "wrong-after-" + attempt, ip).getResponse().getStatus()).isEqualTo(401);
        }
        assertThat(failures("EMAIL", doctor.email())).isEqualTo(3);
        // The address kept counting: it does not forgive.
        assertThat(failures("IP", ip)).isEqualTo(7);
    }

    @Test
    void oneAddressIsLockedAfterTooManyFailuresForDifferentEmailsAndOthersAreNot() throws Exception {
        Person doctor = doctor("address");
        String ip = "10.2.0.1";
        for (int attempt = 1; attempt <= 8; attempt++) {
            assertThat(attempt("stranger-" + attempt + "@example.test", "wrong-" + attempt, ip).getResponse().getStatus())
                    .as("failure " + attempt).isEqualTo(401);
        }
        MvcResult locked = attempt(doctor.email(), PASSWORD, ip);
        assertThat(locked.getResponse().getStatus()).isEqualTo(429);
        assertThat(code(locked)).isEqualTo("TOO_MANY_ATTEMPTS");
        assertThat(Long.parseLong(locked.getResponse().getHeader("Retry-After"))).isBetween(800L, 900L);
        assertThat(attempt(doctor.email(), PASSWORD, "10.2.0.2").getResponse().getStatus()).isEqualTo(204);

        // The table holds digests only: no email and no address.
        String stored = String.join("\n", jdbc.queryForList("SELECT CONCAT_WS('|', kind, key_hash, failures, "
                + "window_started_at, locked_until) FROM login_throttle", String.class));
        assertThat(stored).contains(sha256(ip)).doesNotContain("@", "stranger", ip, "example");
    }

    @Test
    void theClientAddressComesFromTheForwardedHeaderBehindAProxy() throws Exception {
        Person doctor = doctor("proxy");
        mvc.perform(post("/api/auth/login").with(csrf()).with(from("10.9.9.9")).header("X-Forwarded-For", "203.0.113.9")
                .param("email", doctor.email()).param("password", "wrong")).andReturn();
        assertThat(failures("IP", "203.0.113.9")).isEqualTo(1);
        assertThat(count("login_throttle WHERE kind = 'IP' AND key_hash = '" + sha256("10.9.9.9") + "'")).isZero();
    }

    // ---- Changing one's own password ----

    @Test
    void changingYourOwnPasswordEndsTheOtherSessionsAndKeepsThisOne() throws Exception {
        Person doctor = doctor("change");
        MockHttpSession otherBrowser = signIn(doctor.email(), PASSWORD, "10.3.0.1");
        Person neighbour = doctor("change-neighbour");
        assertThat(status(get("/api/auth/me").session(otherBrowser))).isEqualTo(200);

        MvcResult changed = mvc.perform(passwordChange(doctor.session(), PASSWORD, NEW_PASSWORD, "10.3.0.2")).andReturn();
        assertThat(changed.getResponse().getStatus()).isEqualTo(204);
        assertThat(changed.getResponse().getContentAsString()).isEmpty();

        assertThat(status(get("/api/auth/me").session(doctor.session()))).as("the calling session").isEqualTo(200);
        MvcResult ended = mvc.perform(get("/api/auth/me").session(otherBrowser)).andReturn();
        assertThat(ended.getResponse().getStatus()).as("the other session").isEqualTo(401);
        assertThat(code(ended)).isEqualTo("AUTHENTICATION_REQUIRED");
        assertThat(status(get("/api/auth/me").session(neighbour.session()))).as("another account").isEqualTo(200);
        assertThat(attempt(doctor.email(), PASSWORD, "10.3.0.3").getResponse().getStatus()).isEqualTo(401);
        assertThat(attempt(doctor.email(), NEW_PASSWORD, "10.3.0.3").getResponse().getStatus()).isEqualTo(204);

        // The session that changed it can change it again, with the new password as the current one.
        assertThat(mvc.perform(passwordChange(doctor.session(), NEW_PASSWORD, PASSWORD, "10.3.0.2")).andReturn()
                .getResponse().getStatus()).isEqualTo(204);
        assertThat(status(get("/api/auth/me").session(doctor.session()))).isEqualTo(200);

        String account = clinics.find(doctor.email()).orElseThrow().accountId();
        assertThat(jdbc.queryForList("SELECT target_id FROM audit_events WHERE action = 'PASSWORD_CHANGED' "
                + "AND actor_account_id = ?", String.class, account)).containsExactly(account, account);
        String stored = String.join("\n", jdbc.queryForList("SELECT CONCAT_WS('|', id, clinic_id, actor_account_id, action, "
                + "target_id, target_version, occurred_at) FROM audit_events", String.class));
        assertThat(stored).doesNotContain(PASSWORD, NEW_PASSWORD);
    }

    @Test
    void aSecretaryChangesHerOwnPasswordWithoutAnyPermission() throws Exception {
        Person doctor = doctor("own-secretary");
        staff.addMember(clinics.find(doctor.email()).orElseThrow(),
                new StaffService.NewMember("own-secretary-staff@example.test", PASSWORD, Role.SECRETARY, null, false,
                        Set.of()));
        MockHttpSession secretary = signIn("own-secretary-staff@example.test", PASSWORD, "10.3.1.1");
        assertThat(status(get("/api/patients").session(secretary))).as("she holds no keys").isEqualTo(403);
        assertThat(mvc.perform(passwordChange(secretary, PASSWORD, NEW_PASSWORD, "10.3.1.1")).andReturn()
                .getResponse().getStatus()).isEqualTo(204);
        assertThat(attempt("own-secretary-staff@example.test", NEW_PASSWORD, "10.3.1.2").getResponse().getStatus())
                .isEqualTo(204);
    }

    @Test
    void aWrongCurrentPasswordIsAFailedSignInThatEventuallyLocksTheAccount() throws Exception {
        Person doctor = doctor("wrong-current");
        String ip = "10.3.2.1";
        String hash = hashOf(doctor.email());
        for (int attempt = 1; attempt <= 5; attempt++) {
            MvcResult refused = mvc.perform(passwordChange(doctor.session(), "wrong-" + attempt, NEW_PASSWORD, ip)).andReturn();
            assertThat(refused.getResponse().getStatus()).as("attempt " + attempt).isEqualTo(400);
            assertThat(code(refused)).isEqualTo("INVALID_CURRENT_PASSWORD");
            assertThat(text(refused)).doesNotContain("wrong-" + attempt, NEW_PASSWORD);
        }
        assertThat(failures("EMAIL", doctor.email())).isEqualTo(5);
        assertThat(hashOf(doctor.email())).as("nothing changed").isEqualTo(hash);

        // Locked now, for the change and for signing in alike, even with the right password.
        MvcResult locked = mvc.perform(passwordChange(doctor.session(), PASSWORD, NEW_PASSWORD, ip)).andReturn();
        assertThat(locked.getResponse().getStatus()).isEqualTo(429);
        assertThat(code(locked)).isEqualTo("TOO_MANY_ATTEMPTS");
        assertThat(Long.parseLong(locked.getResponse().getHeader("Retry-After"))).isBetween(800L, 900L);
        assertThat(attempt(doctor.email(), PASSWORD, "10.3.2.2").getResponse().getStatus()).isEqualTo(429);
        assertThat(hashOf(doctor.email())).isEqualTo(hash);

        jdbc.update("UPDATE login_throttle SET locked_until = ? WHERE locked_until IS NOT NULL", past(1));
        assertThat(mvc.perform(passwordChange(doctor.session(), PASSWORD, NEW_PASSWORD, ip)).andReturn().getResponse()
                .getStatus()).isEqualTo(204);
        assertThat(count("login_throttle WHERE kind = 'EMAIL'")).isZero();
    }

    @Test
    void changingAPasswordNeedsASessionAndAValidBody() throws Exception {
        Person doctor = doctor("change-bad");
        String ip = "10.3.3.1";
        MvcResult anonymous = mvc.perform(post("/api/auth/password").with(csrf()).with(from(ip))
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(
                        Map.of("currentPassword", PASSWORD, "newPassword", NEW_PASSWORD)))).andReturn();
        assertThat(anonymous.getResponse().getStatus()).isEqualTo(401);
        assertThat(code(anonymous)).isEqualTo("AUTHENTICATION_REQUIRED");

        MvcResult noCsrf = mvc.perform(post("/api/auth/password").session(doctor.session()).with(from(ip))
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(
                        Map.of("currentPassword", PASSWORD, "newPassword", NEW_PASSWORD)))).andReturn();
        assertThat(noCsrf.getResponse().getStatus()).isEqualTo(403);

        for (Map<String, ?> body : List.of(Map.of("currentPassword", PASSWORD), Map.of("newPassword", NEW_PASSWORD),
                Map.of("currentPassword", PASSWORD, "newPassword", "Short-1"),
                Map.of("currentPassword", PASSWORD, "newPassword", "x".repeat(73)),
                Map.of("currentPassword", "", "newPassword", NEW_PASSWORD))) {
            MvcResult invalid = mvc.perform(post("/api/auth/password").session(doctor.session()).with(csrf()).with(from(ip))
                    .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(body))).andReturn();
            assertThat(invalid.getResponse().getStatus()).as(body.toString()).isEqualTo(400);
            assertThat(code(invalid)).isEqualTo("VALIDATION_FAILED");
        }
        assertThat(failures("EMAIL", doctor.email())).as("a malformed request is not a failed sign-in").isZero();
        assertThat(attempt(doctor.email(), PASSWORD, ip).getResponse().getStatus()).isEqualTo(204);
    }

    // ---- The password policy ----

    private record Weak(String label, Function<String, String> password, String reason) {}

    @Test
    void thePasswordPolicyHoldsWhereverAPasswordIsChosen() throws Exception {
        List<Weak> weak = List.of(
                new Weak("a common password", email -> "Password1234", "TOO_COMMON"),
                new Weak("a keyboard walk", email -> "1q2w3e4r5t6y", "TOO_COMMON"),
                new Weak("one repeated character", email -> "kkkkkkkkkkkkkk", "TOO_COMMON"),
                new Weak("the email's local part", email -> email.substring(0, email.indexOf('@')), "SAME_AS_EMAIL"),
                new Weak("the email in capitals", email -> email.toUpperCase(Locale.ROOT), "SAME_AS_EMAIL"));

        Person doctor = doctor("policy-change");
        Person owner = doctor("policy-owner");
        String member = staff.addMember(clinics.find(owner.email()).orElseThrow(), new StaffService.NewMember(
                "policy-reset-member@example.test", PASSWORD, Role.SECRETARY, null, false)).id();
        long accounts = count("accounts");
        String ownerHash = hashOf(doctor.email());
        String memberHash = hashOf("policy-reset-member@example.test");
        var failures = new ArrayList<String>();

        for (Weak rule : weak) {
            String registered = "policy-register-user@example.test";
            check(failures, rule, "register", post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsBytes(Map.of("email", registered, "password", rule.password().apply(registered),
                            "clinicName", "عيادة", "timezone", ZONE))), rule.password().apply(registered));
            String added = "policy-staff-user@example.test";
            check(failures, rule, "add staff", post("/api/staff").session(owner.session()).with(csrf())
                    .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(
                            Map.of("email", added, "password", rule.password().apply(added)))),
                    rule.password().apply(added));
            String reset = "policy-reset-member@example.test";
            check(failures, rule, "reset staff password", post("/api/staff/" + member + "/password").session(owner.session())
                    .with(csrf()).contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(
                            Map.of("password", rule.password().apply(reset)))), rule.password().apply(reset));
            check(failures, rule, "change own password", passwordChange(doctor.session(), PASSWORD,
                    rule.password().apply(doctor.email()), "10.4.0.1"), rule.password().apply(doctor.email()));
        }
        assertThat(failures).isEmpty();
        assertThat(count("accounts")).as("a refused password creates nothing").isEqualTo(accounts);
        assertThat(hashOf(doctor.email())).isEqualTo(ownerHash);
        assertThat(hashOf("policy-reset-member@example.test")).isEqualTo(memberHash);
        assertThat(status(get("/api/auth/me").session(doctor.session()))).as("a refused change ends no session").isEqualTo(200);
        assertThat(failures("EMAIL", doctor.email())).as("a weak new password is not a failed sign-in").isZero();

        // A password that follows the policy is accepted by each of them.
        String good = "correct horse battery staple";
        assertThat(mvc.perform(post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("email", "policy-register-ok@example.test", "password", good,
                        "clinicName", "عيادة", "timezone", ZONE)))).andReturn().getResponse().getStatus()).isEqualTo(201);
        assertThat(mvc.perform(post("/api/staff").session(owner.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("email", "policy-staff-ok@example.test", "password", good))))
                .andReturn().getResponse().getStatus()).isEqualTo(201);
        assertThat(mvc.perform(post("/api/staff/" + member + "/password").session(owner.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("password", good))).with(from("10.4.0.2")))
                .andReturn().getResponse().getStatus()).isEqualTo(204);
        assertThat(mvc.perform(passwordChange(doctor.session(), PASSWORD, good, "10.4.0.1")).andReturn().getResponse().getStatus())
                .isEqualTo(204);
    }

    private void check(List<String> failures, Weak rule, String endpoint, RequestBuilder request, String password)
            throws Exception {
        MvcResult result = mvc.perform(request).andReturn();
        String label = endpoint + " with " + rule.label();
        JsonNode body = json.readTree(text(result));
        if (result.getResponse().getStatus() != 400 || !"WEAK_PASSWORD".equals(body.path("code").asString(""))
                || !rule.reason().equals(body.path("reason").asString(""))) {
            failures.add(label + ": expected 400 WEAK_PASSWORD " + rule.reason() + ", got " + result.getResponse().getStatus()
                    + " " + body.path("code").asString("") + " " + body.path("reason").asString(""));
        }
        if (text(result).contains(password)) failures.add(label + ": the response repeats the password");
    }

    // ---- Registration ----

    @Test
    void registrationWorksWhenTheServerEnablesItAndStillNeedsACsrfToken() throws Exception {
        var request = json.writeValueAsBytes(Map.of("email", "open@example.test", "password", PASSWORD,
                "clinicName", "عيادة", "timezone", ZONE));
        MvcResult noToken = mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON).content(request))
                .andReturn();
        assertThat(noToken.getResponse().getStatus()).isEqualTo(403);
        assertThat(code(noToken)).as("not the closed-registration answer").isNotEqualTo("REGISTRATION_CLOSED");
        assertThat(mvc.perform(post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON).content(request))
                .andReturn().getResponse().getStatus()).isEqualTo(201);
    }

    // ---- The audit trail ----

    @Test
    void eachNewAuditActionIsWrittenOnceAndHoldsNoPatientText() throws Exception {
        Person doctor = doctor("trail");
        String ip = "10.5.0.1";
        String patientName = "اسم-مريض-فريد";
        String patient = created(doctor, "/api/patients", Map.of("name", patientName, "phone", "0999888777",
                "sex", "FEMALE", "birthDate", "1990-01-15"));
        assertThat(status(get("/api/patients/" + patient).session(doctor.session()))).isEqualTo(200);
        // A search is not an event, and never stores what was searched for.
        assertThat(status(get("/api/patients").param("q", "فريد").session(doctor.session()))).isEqualTo(200);
        assertThat(status(put("/api/patients/" + patient + "/medical-history").session(doctor.session()).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("conditions",
                        List.of("DIABETES"), "medications", "دواء-سري-فريد", "version", 0))))).isEqualTo(200);
        assertThat(status(get("/api/patients/" + patient + "/medical-history").session(doctor.session()))).isEqualTo(200);

        String key = UUID.randomUUID().toString();
        var booking = Map.of("newPatient", Map.of("name", "مريض-سريع-فريد", "phone", "0999111222"),
                "arrivalAt", LocalDate.now(ZoneId.of(ZONE)).plusDays(2) + "T10:00:00+03:00");
        MvcResult booked = mvc.perform(post("/api/appointments").session(doctor.session()).with(csrf())
                .header("Idempotency-Key", key).contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(booking)))
                .andReturn();
        assertThat(booked.getResponse().getStatus()).isEqualTo(201);
        String appointment = json.readTree(text(booked)).path("id").asString();
        MvcResult replay = mvc.perform(post("/api/appointments").session(doctor.session()).with(csrf())
                .header("Idempotency-Key", key).contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(booking)))
                .andReturn();
        assertThat(replay.getResponse().getStatus()).isEqualTo(201);
        assertThat(json.readTree(text(replay)).path("id").asString()).isEqualTo(appointment);

        String visit = created(doctor, "/api/patients/" + patient + "/visits", Map.of("occurredAt",
                Instant.now().minusSeconds(3600).toString(), "notes", "ملاحظات-سرية-فريدة"));
        MvcResult uploaded = mvc.perform(multipart("/api/patients/" + patient + "/attachments")
                .file(new MockMultipartFile("file", "تقرير-سري.pdf", "application/pdf",
                        "%PDF-1.7\nSynthetic fixture".getBytes(StandardCharsets.US_ASCII)))
                .session(doctor.session()).with(csrf())).andReturn();
        assertThat(uploaded.getResponse().getStatus()).isEqualTo(201);
        String attachment = json.readTree(text(uploaded)).path("id").asString();
        assertThat(status(get("/api/patients/" + patient + "/attachments").session(doctor.session()))).isEqualTo(200);
        assertThat(status(get("/api/patients/" + patient + "/attachments/" + attachment).session(doctor.session())))
                .isEqualTo(200);

        // A failed sign-in is a counter, not an event.
        assertThat(attempt(doctor.email(), "wrong-password", ip).getResponse().getStatus()).isEqualTo(401);
        assertThat(mvc.perform(passwordChange(doctor.session(), PASSWORD, NEW_PASSWORD, ip)).andReturn().getResponse()
                .getStatus()).isEqualTo(204);
        assertThat(status(post("/api/auth/logout").session(doctor.session()).with(csrf()))).isEqualTo(204);
        assertThat(attempt(doctor.email(), NEW_PASSWORD, ip).getResponse().getStatus()).isEqualTo(204);

        Map<String, Long> counts = new TreeMap<>();
        jdbc.query("SELECT action, COUNT(*) AS n FROM audit_events GROUP BY action",
                (org.springframework.jdbc.core.RowCallbackHandler) row -> counts.put(row.getString("action"), row.getLong("n")));
        assertThat(counts).containsExactlyInAnyOrderEntriesOf(Map.ofEntries(
                Map.entry("LOGIN", 2L), Map.entry("LOGOUT", 1L), Map.entry("PASSWORD_CHANGED", 1L),
                Map.entry("PATIENT_CREATED", 2L), Map.entry("PATIENT_VIEWED", 2L), Map.entry("MEDICAL_HISTORY_SAVED", 1L),
                Map.entry("APPOINTMENT_BOOKED", 1L), Map.entry("VISIT_RECORDED", 1L), Map.entry("ATTACHMENT_UPLOADED", 1L),
                Map.entry("ATTACHMENT_DOWNLOADED", 1L)));

        String account = clinics.find(doctor.email()).orElseThrow().accountId();
        assertThat(targets("PATIENT_CREATED")).contains(patient).hasSize(2);
        assertThat(targets("PATIENT_VIEWED")).containsExactly(patient, patient);
        assertThat(targets("APPOINTMENT_BOOKED")).containsExactly(appointment);
        assertThat(targets("VISIT_RECORDED")).containsExactly(visit);
        assertThat(targets("ATTACHMENT_UPLOADED")).containsExactly(attachment);
        assertThat(targets("ATTACHMENT_DOWNLOADED")).containsExactly(attachment);
        assertThat(targets("LOGIN")).containsExactly(account, account);
        assertThat(targets("LOGOUT")).containsExactly(account);
        assertThat(jdbc.queryForList("SELECT DISTINCT actor_account_id FROM audit_events", String.class)).containsExactly(account);
        assertThat(jdbc.queryForList("SELECT DISTINCT clinic_id FROM audit_events", String.class))
                .containsExactly(clinics.find(doctor.email()).orElseThrow().clinicId());

        String stored = String.join("\n", jdbc.queryForList("SELECT CONCAT_WS('|', id, clinic_id, actor_account_id, action, "
                + "target_id, target_version, occurred_at) FROM audit_events", String.class));
        assertThat(stored).doesNotContain("فريد", "0999888777", "0999111222", "سري", "DIABETES", ".pdf", PASSWORD, NEW_PASSWORD, "wrong-password");
    }

    @Test
    void aRefusedOrMissingReadWritesNoEventAndASecretaryIsRecordedUnderHerOwnAccount() throws Exception {
        Person doctor = doctor("refused-a");
        Person stranger = doctor("refused-b");
        String patient = created(doctor, "/api/patients", Map.of("name", "مريض", "phone", "0999000111", "sex", "MALE",
                "birthDate", "1990-01-15"));
        staff.addMember(clinics.find(doctor.email()).orElseThrow(),
                new StaffService.NewMember("refused-secretary@example.test", PASSWORD, Role.SECRETARY, null, false));
        MockHttpSession secretary = signIn("refused-secretary@example.test", PASSWORD, "10.5.1.1");
        long before = count("audit_events WHERE action <> 'LOGIN'");

        assertThat(status(get("/api/patients/" + patient).session(stranger.session()))).as("another clinic").isEqualTo(404);
        assertThat(status(get("/api/patients/" + UUID.randomUUID()).session(doctor.session()))).as("missing").isEqualTo(404);
        assertThat(status(get("/api/patients/" + patient + "/medical-history").session(stranger.session()))).isEqualTo(404);
        assertThat(status(get("/api/patients/" + patient + "/attachments/" + UUID.randomUUID()).session(doctor.session())))
                .isEqualTo(404);
        assertThat(status(multipart("/api/patients/" + patient + "/attachments")
                .file(new MockMultipartFile("file", "a.pdf", "application/pdf", "%PDF-1.7".getBytes(StandardCharsets.US_ASCII)))
                .session(secretary).with(csrf()))).as("a secretary holds no FILES_WRITE").isEqualTo(403);
        assertThat(status(post("/api/patients/" + patient + "/visits").session(secretary).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("occurredAt",
                        Instant.now().minusSeconds(60).toString(), "notes", "x"))))).isEqualTo(403);
        assertThat(count("audit_events WHERE action <> 'LOGIN'")).isEqualTo(before);

        assertThat(status(get("/api/patients/" + patient).session(secretary))).isEqualTo(200);
        assertThat(jdbc.queryForList("SELECT actor_account_id FROM audit_events WHERE action = 'PATIENT_VIEWED'", String.class))
                .containsExactly(clinics.find("refused-secretary@example.test").orElseThrow().accountId());
    }

    @Test
    void theAuditTrailIsReadNewestFirstInPagesAndNeverAcrossClinics() throws Exception {
        Person first = doctor("trail-a");
        Person second = doctor("trail-b");
        String clinicA = clinics.find(first.email()).orElseThrow().clinicId();
        String accountA = clinics.find(first.email()).orElseThrow().accountId();
        String clinicB = clinics.find(second.email()).orElseThrow().clinicId();
        String accountB = clinics.find(second.email()).orElseThrow().accountId();
        LocalDateTime base = LocalDateTime.now(ZoneOffset.UTC).minusHours(1).truncatedTo(ChronoUnit.MICROS);
        for (int i = 0; i < 7; i++) event(clinicA, accountA, "PATIENT_VIEWED", base.plusSeconds(i));
        for (int i = 0; i < 59; i++) event(clinicB, accountB, "VISIT_RECORDED", base.plusSeconds(i));

        List<String> expected = jdbc.queryForList("SELECT CONCAT(action, '|', target_id) FROM audit_events WHERE clinic_id = ? "
                + "ORDER BY occurred_at DESC, id DESC", String.class, clinicA);
        assertThat(expected).hasSize(8); // the sign-in and seven events

        var paged = new ArrayList<String>();
        String before = null;
        while (true) {
            var request = get("/api/audit").param("limit", "3").session(first.session());
            if (before != null) request = request.param("before", before);
            MvcResult page = mvc.perform(request).andReturn();
            assertThat(page.getResponse().getStatus()).isEqualTo(200);
            JsonNode events = json.readTree(text(page));
            assertThat(events.size()).isLessThanOrEqualTo(3);
            if (events.isEmpty()) break;
            for (JsonNode event : events) {
                var fields = new TreeSet<String>();
                event.properties().forEach(field -> fields.add(field.getKey()));
                assertThat(fields).containsExactly("action", "actorAccountId", "actorEmail", "occurredAt", "targetId");
                assertThat(event.path("actorAccountId").asString()).isEqualTo(accountA);
                assertThat(event.path("actorEmail").asString()).isEqualTo(first.email());
                paged.add(event.path("action").asString() + "|" + event.path("targetId").asString());
            }
            before = events.get(events.size() - 1).path("occurredAt").asString();
        }
        assertThat(paged).as("every event once, newest first").containsExactlyElementsOf(expected);

        // The other clinic's events, its account, and its email never appear.
        String everything = text(mvc.perform(get("/api/audit").param("limit", "100").session(first.session())).andReturn());
        assertThat(everything).doesNotContain(accountB, second.email(), "VISIT_RECORDED");

        // The default page is 50 and the largest is 100; the other clinic's doctor sees only its own.
        assertThat(json.readTree(text(mvc.perform(get("/api/audit").session(second.session())).andReturn())).size()).isEqualTo(50);
        JsonNode all = json.readTree(text(mvc.perform(get("/api/audit").param("limit", "100").session(second.session()))
                .andReturn()));
        assertThat(all.size()).isEqualTo(60);
        for (JsonNode event : all) assertThat(event.path("actorAccountId").asString()).isEqualTo(accountB);
        for (String limit : List.of("0", "101", "-1", "many")) {
            assertThat(status(get("/api/audit").param("limit", limit).session(first.session()))).as("limit " + limit).isEqualTo(400);
        }
        assertThat(status(get("/api/audit").param("before", "yesterday").session(first.session()))).isEqualTo(400);
        assertThat(json.readTree(text(mvc.perform(get("/api/audit").param("before", base.toInstant(ZoneOffset.UTC).toString())
                .session(first.session())).andReturn())).size()).isZero();
        assertThat(clinicA).isNotEqualTo(clinicB);
    }

    @Test
    void onlyTheDoctorReadsTheAuditTrailAndASignedOutCallerDoesNot() throws Exception {
        Person doctor = doctor("trail-access");
        staff.addMember(clinics.find(doctor.email()).orElseThrow(),
                new StaffService.NewMember("trail-secretary@example.test", PASSWORD, Role.SECRETARY, null, false));
        MockHttpSession secretary = signIn("trail-secretary@example.test", PASSWORD, "10.5.2.1");
        MvcResult denied = mvc.perform(get("/api/audit").session(secretary)).andReturn();
        assertThat(denied.getResponse().getStatus()).isEqualTo(403);
        assertThat(code(denied)).isEqualTo("ACCESS_DENIED");
        assertThat(status(get("/api/audit"))).isEqualTo(401);
        assertThat(status(get("/api/audit").session(doctor.session()))).isEqualTo(200);
    }

    // ---- Health ----

    @Test
    void healthAnswersUpWithoutASessionAndRevealsNothingElse() throws Exception {
        MvcResult result = mvc.perform(get("/api/health")).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        assertThat(result.getResponse().getHeader("Cache-Control")).contains("no-store");
        assertThat(result.getResponse().getContentType()).startsWith("application/json");
        assertThat(json.readTree(text(result))).isEqualTo(json.readTree("{\"status\":\"UP\"}"));
        // No token or session is needed, and a session that has ended does not turn it into a 401.
        Person doctor = doctor("health");
        jdbc.update("UPDATE accounts SET password_hash = ? WHERE email = ?", "$2a$12$replaced", doctor.email());
        assertThat(status(get("/api/auth/me").session(doctor.session()))).isEqualTo(401);
        assertThat(status(get("/api/health").session(doctor.session()))).isEqualTo(200);
    }

    // ---- Security headers ----

    private static final String PERMISSIONS = "camera=(self), microphone=(self), geolocation=()";

    @Test
    void everyKindOfResponseCarriesTheSecurityHeaders() throws Exception {
        Person doctor = doctor("headers");
        List<RequestBuilder> requests = List.of(
                get("/api/auth/csrf"), get("/api/health"), get("/api/patients"), get("/index.html"), get("/no/such/file.js"),
                get("/api/auth/me").session(doctor.session()), get("/api/audit").session(doctor.session()),
                post("/api/auth/login").param("email", doctor.email()).param("password", PASSWORD),
                post("/api/auth/login").with(csrf()).param("email", doctor.email()).param("password", "wrong")
                        .with(from("10.6.0.1")));
        for (RequestBuilder request : requests) {
            MvcResult result = mvc.perform(request).andReturn();
            var response = result.getResponse();
            String label = result.getRequest().getMethod() + " " + result.getRequest().getRequestURI() + " "
                    + response.getStatus();
            assertThat(response.getHeader("Content-Security-Policy")).as(label).isEqualTo(SecurityProperties.DEFAULT_CSP);
            assertThat(response.getHeader("X-Content-Type-Options")).as(label).isEqualTo("nosniff");
            assertThat(response.getHeader("Referrer-Policy")).as(label).isEqualTo("no-referrer");
            assertThat(response.getHeader("Permissions-Policy")).as(label).isEqualTo(PERMISSIONS);
            assertThat(response.getHeader("X-Frame-Options")).as(label).isEqualTo("DENY");
            assertThat(response.getHeader("Strict-Transport-Security")).as(label + " over plain HTTP").isNull();
        }
        // A locked sign-in answers with them too.
        for (int attempt = 0; attempt < 5; attempt++) attempt(doctor.email(), "wrong", "10.6.0.2");
        MvcResult locked = attempt(doctor.email(), PASSWORD, "10.6.0.2");
        assertThat(locked.getResponse().getStatus()).isEqualTo(429);
        assertThat(locked.getResponse().getHeader("Content-Security-Policy")).isEqualTo(SecurityProperties.DEFAULT_CSP);
        assertThat(locked.getResponse().getHeader("X-Frame-Options")).isEqualTo("DENY");
    }

    @Test
    void strictTransportSecurityOnlyOnASecureRequestAndBehindAProxyFromTheForwardedScheme() throws Exception {
        for (RequestBuilder request : List.of(get("/api/auth/csrf").secure(true),
                get("/api/auth/csrf").header("X-Forwarded-Proto", "https"))) {
            MvcResult result = mvc.perform(request).andReturn();
            assertThat(result.getResponse().getHeader("Strict-Transport-Security")).startsWith("max-age=31536000")
                    .doesNotContain("includeSubDomains");
        }
        assertThat(mvc.perform(get("/api/auth/csrf").header("X-Forwarded-Proto", "http")).andReturn().getResponse()
                .getHeader("Strict-Transport-Security")).isNull();
    }

    @Test
    void apiResponsesStayUncachedAndAnAttachmentIsNotStoredByBrowsers() throws Exception {
        Person doctor = doctor("cache");
        String patient = created(doctor, "/api/patients", Map.of("name", "مريض", "phone", "0999000222", "sex", "MALE",
                "birthDate", "1990-01-15"));
        MvcResult uploaded = mvc.perform(multipart("/api/patients/" + patient + "/attachments")
                .file(new MockMultipartFile("file", "a.pdf", "application/pdf", "%PDF-1.7".getBytes(StandardCharsets.US_ASCII)))
                .session(doctor.session()).with(csrf())).andReturn();
        String attachment = json.readTree(text(uploaded)).path("id").asString();
        for (String path : List.of("/api/auth/me", "/api/patients/" + patient, "/api/audit",
                "/api/patients/" + patient + "/attachments/" + attachment)) {
            assertThat(mvc.perform(get(path).session(doctor.session())).andReturn().getResponse().getHeader("Cache-Control"))
                    .as(path).contains("no-store");
        }
        assertThat(mvc.perform(get("/api/auth/csrf")).andReturn().getResponse().getHeader("Cache-Control")).contains("no-store");
    }

    // ---- Helpers ----

    /** A clinic's doctor, registered through the service (the super admin's path) and signed in. */
    private Person doctor(String tag) throws Exception {
        String email = tag + "@example.test";
        registrations.register(new RegistrationService.Registration(email, PASSWORD, "عيادة " + tag, ZONE));
        return new Person(email, signIn(email, PASSWORD, "127.0.0.1"));
    }

    private MockHttpSession signIn(String email, String password, String address) throws Exception {
        MvcResult result = attempt(email, password, address);
        assertThat(result.getResponse().getStatus()).as("sign-in of " + email).isEqualTo(204);
        return (MockHttpSession) result.getRequest().getSession(false);
    }

    private MvcResult attempt(String email, String password, String address) throws Exception {
        return mvc.perform(post("/api/auth/login").with(csrf()).with(from(address)).param("email", email)
                .param("password", password)).andReturn();
    }

    private RequestBuilder passwordChange(MockHttpSession session, String current, String next, String address)
            throws Exception {
        return post("/api/auth/password").session(session).with(csrf()).with(from(address))
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(
                        Map.of("currentPassword", current, "newPassword", next)));
    }

    private static RequestPostProcessor from(String address) {
        return request -> {
            request.setRemoteAddr(address);
            return request;
        };
    }

    private String created(Person person, String path, Map<String, ?> body) throws Exception {
        MvcResult result = mvc.perform(post(path).session(person.session()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(body))).andReturn();
        assertThat(result.getResponse().getStatus()).as("POST " + path).isEqualTo(201);
        return json.readTree(text(result)).path("id").asString();
    }

    private int status(RequestBuilder request) throws Exception {
        return mvc.perform(request).andReturn().getResponse().getStatus();
    }

    private String code(MvcResult result) throws Exception {
        return json.readTree(text(result)).path("code").asString("");
    }

    private static String text(MvcResult result) throws Exception {
        return result.getResponse().getContentAsString(StandardCharsets.UTF_8);
    }

    private long failures(String kind, String value) throws Exception {
        String key = sha256(kind.equals("EMAIL") ? value.strip().toLowerCase(Locale.ROOT) : value);
        List<Long> rows = jdbc.queryForList("SELECT failures FROM login_throttle WHERE kind = ? AND key_hash = ?", Long.class,
                kind, key);
        return rows.isEmpty() ? 0 : rows.get(0);
    }

    private long count(String tableAndFilter) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + tableAndFilter, Long.class);
    }

    private List<String> targets(String action) {
        return jdbc.queryForList("SELECT target_id FROM audit_events WHERE action = ? ORDER BY occurred_at, id", String.class,
                action);
    }

    private String hashOf(String email) {
        return jdbc.queryForObject("SELECT password_hash FROM accounts WHERE email = ?", String.class, email);
    }

    private void event(String clinic, String account, String action, LocalDateTime at) {
        jdbc.update("INSERT INTO audit_events (id, clinic_id, actor_account_id, action, target_id, target_version, "
                + "occurred_at) VALUES (?, ?, ?, ?, ?, 0, ?)", UUID.randomUUID().toString(), clinic, account, action,
                UUID.randomUUID().toString(), at);
    }

    private static LocalDateTime past(int minutes) {
        return LocalDateTime.now(ZoneOffset.UTC).minus(minutes, ChronoUnit.MINUTES);
    }

    private static String sha256(String text) throws Exception {
        return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(text.getBytes(StandardCharsets.UTF_8)));
    }
}
