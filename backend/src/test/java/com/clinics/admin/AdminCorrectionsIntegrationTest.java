package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.within;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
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
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * What the owner uses to put things right (D81), on real MySQL: more days without a payment, a payment voided, one
 * unused code cancelled, a doctor's forgotten PIN replaced, and his own password and recovery codes renewed. The
 * ones that could open a clinic or the administrator's account to someone else need the second factor proven again.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false",
        "clinics.admin.bootstrap-username=Owner", "clinics.admin.bootstrap-password=Synthetic-test-only-123!",
        "clinics.admin.secret-key=MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY="})
@AutoConfigureMockMvc
class AdminCorrectionsIntegrationTest {
    private static final String PASSWORD = "Synthetic-test-only-123!";
    private static final String NEW_PIN = "40719358";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired AdminBootstrap bootstrap;
    @Autowired AdminAuditLog audit;
    @Autowired SecretBox box;

    private int address;
    private int seed;
    private String token;
    /** Recovery codes, for step-ups: the authenticator accepts each time step once and signing in used two. */
    private final List<String> recovery = new ArrayList<>();

    private record Clinic(String id, String phone, MockHttpSession doctor) {}

    @BeforeEach
    void freshDatabaseAndASignedInAdministrator() throws Exception {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("sync_log", "login_throttle", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts", "subscription_plan", "admin_session", "admin_recovery_code", "admin_audit", "admin_user")) {
            jdbc.update("DELETE FROM " + table);
        }
        jdbc.update("UPDATE admin_audit_head SET hash = ?", "0".repeat(64));
        jdbc.update("UPDATE platform_settings SET trial_days = 14, support_whatsapp = '+963935200536', expired_read_only_days = 30");
        bootstrap.run(null);

        String enrolling = login().path("token").asString();
        expect(200, authed(post("/admin/api/auth/enrol/start"), enrolling));
        byte[] secret = box.open(jdbc.queryForObject("SELECT totp_pending FROM admin_user", byte[].class));
        long step = Totp.stepAt(Instant.now());
        recovery.clear();
        body(expect(200, code("/admin/api/auth/enrol/confirm", enrolling, secret, step))).forEach(code -> recovery.add(code.asString()));
        token = body(expect(200, code("/admin/api/auth/mfa", login().path("token").asString(), secret, step + 1)))
                .path("token").asString();
    }

    @Test
    void daysAreAddedToATrialOrAPaidPeriodWithoutAPaymentAndALapsedTrialStartsAgain() throws Exception {
        Clinic clinic = register();
        JsonNode extended = body(expect(200, admin(post("/admin/api/clinics/" + clinic.id + "/extension"),
                Map.of("days", 10, "reason", "asked for more time"))));
        assertThat(extended.path("clinic").path("license").path("effective").path("status").asString()).isEqualTo("TRIAL");
        assertThat(Instant.parse(extended.path("clinic").path("license").path("effective").path("endsAt").asString()))
                .as("added to the fourteen days it had").isCloseTo(Instant.now().plus(Duration.ofDays(24)), within(2, ChronoUnit.MINUTES));
        assertThat(extended.path("payments")).as("a gift records no revenue").isEmpty();
        assertThat(extended.path("events").get(0).path("reason").asString()).isEqualTo("extended 10 days; asked for more time");

        // A trial that ran out starts again from now, and the clinic can write once more.
        jdbc.update("UPDATE clinic_license SET trial_ends_at = UTC_TIMESTAMP(6) - INTERVAL 3 DAY WHERE clinic_id = ?", clinic.id);
        createPatient(clinic, 403);
        JsonNode restarted = body(expect(200, admin(post("/admin/api/clinics/" + clinic.id + "/extension"), Map.of("days", 5))));
        assertThat(Instant.parse(restarted.path("clinic").path("license").path("effective").path("endsAt").asString()))
                .isCloseTo(Instant.now().plus(Duration.ofDays(5)), within(2, ChronoUnit.MINUTES));
        assertThat(restarted.path("clinic").path("daysLeft").asInt()).isEqualTo(5);
        createPatient(clinic, 201);

        // A paid period is extended the same way and stays ACTIVE.
        String monthly = plan("شهري", 30, "25", "USD");
        expect(200, admin(post("/admin/api/clinics/" + clinic.id + "/activation"), Map.of("planId", monthly)));
        JsonNode paid = body(expect(200, admin(post("/admin/api/clinics/" + clinic.id + "/extension"), Map.of("days", 7))));
        assertThat(paid.path("clinic").path("license").path("effective").path("status").asString()).isEqualTo("ACTIVE");
        assertThat(Instant.parse(paid.path("clinic").path("license").path("effective").path("endsAt").asString()))
                .isCloseTo(Instant.now().plus(Duration.ofDays(37)), within(2, ChronoUnit.MINUTES));
        assertThat(paid.path("payments")).hasSize(1);

        // Refused, with nothing changed: no days, too many, a stopped clinic, a licence with no end, an unknown clinic.
        long events = jdbc.queryForObject("SELECT COUNT(*) FROM license_event WHERE clinic_id = ?", Long.class, clinic.id);
        for (Object days : List.of(0, -3, 3661)) {
            expect(400, admin(post("/admin/api/clinics/" + clinic.id + "/extension"), Map.of("days", days)));
        }
        expect(200, admin(put("/admin/api/clinics/" + clinic.id + "/license"), Map.of("status", "SUSPENDED")));
        expect(400, admin(post("/admin/api/clinics/" + clinic.id + "/extension"), Map.of("days", 5)));
        expect(200, admin(put("/admin/api/clinics/" + clinic.id + "/license"), Map.of("status", "ACTIVE")));
        expect(400, admin(post("/admin/api/clinics/" + clinic.id + "/extension"), Map.of("days", 5)));
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM license_event WHERE clinic_id = ?", Long.class, clinic.id))
                .isEqualTo(events + 2);
        expect(404, admin(post("/admin/api/clinics/00000000-0000-0000-0000-000000000000/extension"), Map.of("days", 5)));
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void aVoidedPaymentStaysOnRecordButIsNoLongerRevenueAndTheLicenceIsNotTouched() throws Exception {
        Clinic clinic = register();
        String monthly = plan("شهري", 30, "25", "USD");
        expect(200, admin(post("/admin/api/clinics/" + clinic.id + "/activation"), Map.of("planId", monthly)));
        JsonNode mistaken = body(expect(200, admin(post("/admin/api/clinics/" + clinic.id + "/activation"),
                Map.of("planId", monthly, "amount", "250")))).path("payments").get(0);
        assertThat(mistaken.path("amount").decimalValue()).isEqualByComparingTo("250");
        assertThat(revenue()).containsExactly("USD 275.00 x2");
        String until = jdbc.queryForObject("SELECT CAST(valid_until AS CHAR) FROM clinic_license WHERE clinic_id = ?", String.class, clinic.id);

        JsonNode voided = body(expect(200, admin(post("/admin/api/payments/" + mistaken.path("id").asString() + "/void"),
                Map.of("reason", "typed 250 instead of 25"))));
        assertThat(voided.has("voidedAt")).isTrue();
        assertThat(voided.path("voidReason").asString()).isEqualTo("typed 250 instead of 25");

        assertThat(revenue()).containsExactly("USD 25.00 x1");
        JsonNode dashboard = body(expect(200, authed(get("/admin/api/dashboard"), token))).path("revenue");
        assertThat(dashboard.path("thisMonth").get(0).path("amount").decimalValue()).isEqualByComparingTo("25");
        assertThat(dashboard.path("byPlan").get(0).path("payments").asInt()).isEqualTo(1);
        // Both rows are still listed, the void one marked.
        JsonNode listed = body(expect(200, authed(get("/admin/api/payments"), token)));
        assertThat(listed).hasSize(2);
        assertThat(listed.get(0).path("payment").has("voidedAt")).isTrue();
        assertThat(listed.get(1).path("payment").has("voidedAt")).isFalse();
        assertThat(body(expect(200, authed(get("/admin/api/clinics/" + clinic.id), token))).path("payments")).hasSize(2);
        assertThat(jdbc.queryForObject("SELECT CAST(valid_until AS CHAR) FROM clinic_license WHERE clinic_id = ?", String.class, clinic.id))
                .as("voiding corrects the money record only").isEqualTo(until);

        MvcResult again = expect(409, admin(post("/admin/api/payments/" + mistaken.path("id").asString() + "/void"), Map.of()));
        assertThat(body(again).path("code").asString()).isEqualTo("ALREADY_VOIDED");
        expect(404, admin(post("/admin/api/payments/00000000-0000-0000-0000-000000000000/void"), Map.of()));
        assertThat(audit.latest(1).get(0).action()).isEqualTo(AdminAuditLog.Action.PAYMENT_VOIDED);
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void unusedCodesAreListedByTheirLastCharactersAndOneCanBeCancelledAlone() throws Exception {
        Clinic clinic = register();
        Clinic other = register();
        String monthly = plan("شهري", 30, "25", "USD");
        String first = body(expect(201, admin(post("/admin/api/clinics/" + clinic.id + "/activation-codes"), Map.of("planId", monthly))))
                .path("code").asString();
        String second = body(expect(201, admin(post("/admin/api/clinics/" + clinic.id + "/activation-codes"),
                Map.of("planId", monthly, "amount", "20")))).path("code").asString();

        JsonNode codes = body(expect(200, authed(get("/admin/api/clinics/" + clinic.id), token))).path("codes");
        assertThat(codes).hasSize(2);
        List<String> hints = new ArrayList<>();
        codes.forEach(code -> hints.add(code.path("hint").asString()));
        assertThat(hints).containsExactlyInAnyOrder(first.substring(10), second.substring(10));
        assertThat(codes.toString()).as("only the last four characters leave the server").doesNotContain(first).doesNotContain(second)
                .doesNotContain(first.substring(0, 9));
        assertThat(body(expect(200, authed(get("/admin/api/clinics/" + other.id), token))).path("codes")).isEmpty();

        String firstId = null;
        for (JsonNode code : codes) if (code.path("hint").asString().equals(first.substring(10))) firstId = code.path("id").asString();
        // Not through another clinic's address.
        expect(404, authed(delete("/admin/api/clinics/" + other.id + "/activation-codes/" + firstId), token));
        expect(204, authed(delete("/admin/api/clinics/" + clinic.id + "/activation-codes/" + firstId), token));
        expect(404, authed(delete("/admin/api/clinics/" + clinic.id + "/activation-codes/" + firstId), token));

        assertThat(body(redeem(clinic, first)).path("code").asString()).isEqualTo("INVALID_ACTIVATION_CODE");
        assertThat(redeem(clinic, second).getResponse().getStatus()).as("the other code still works").isEqualTo(200);
        assertThat(body(expect(200, authed(get("/admin/api/clinics/" + clinic.id), token))).path("codes")).isEmpty();
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void aDoctorsForgottenPinIsReplacedOnlyAfterAFreshCodeAndHisOpenSessionEnds() throws Exception {
        Clinic clinic = register();
        createPatient(clinic, 201);
        jdbc.update("UPDATE admin_session SET mfa_at = UTC_TIMESTAMP(6) - INTERVAL 6 MINUTE");
        MvcResult refused = expect(401, admin(put("/admin/api/clinics/" + clinic.id + "/doctor-pin"), Map.of("pin", NEW_PIN)));
        assertThat(body(refused).path("code").asString()).isEqualTo("STEP_UP_REQUIRED");
        assertThat(signIn(clinic.phone, TestAccounts.DOCTOR_PIN)).as("nothing changed").isEqualTo(204);

        stepUp();
        MvcResult weak = expect(400, admin(put("/admin/api/clinics/" + clinic.id + "/doctor-pin"), Map.of("pin", "12345678")));
        assertThat(body(weak).path("code").asString()).isEqualTo("WEAK_PASSWORD");
        expect(404, admin(put("/admin/api/clinics/00000000-0000-0000-0000-000000000000/doctor-pin"), Map.of("pin", NEW_PIN)));
        expect(204, admin(put("/admin/api/clinics/" + clinic.id + "/doctor-pin"), Map.of("pin", NEW_PIN)));

        assertThat(mvc.perform(get("/api/patients").session(clinic.doctor)).andReturn().getResponse().getStatus())
                .as("the session opened with the old PIN ends").isEqualTo(401);
        assertThat(signIn(clinic.phone, TestAccounts.DOCTOR_PIN)).isEqualTo(401);
        assertThat(signIn(clinic.phone, NEW_PIN)).isEqualTo(204);

        var entry = audit.latest(1).get(0);
        assertThat(entry.action()).isEqualTo(AdminAuditLog.Action.DOCTOR_PIN_RESET);
        assertThat(entry.targetId()).isEqualTo(clinic.id);
        assertThat(jdbc.queryForList("SELECT COALESCE(details, '') FROM admin_audit", String.class))
                .as("the PIN is never written down").noneMatch(details -> details.contains(NEW_PIN));
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void theAdministratorChangesHisPasswordWithTheOldOneAndAFreshCodeAndEveryTokenEnds() throws Exception {
        String next = "Another-synthetic-456!";
        Map<String, String> change = Map.of("currentPassword", PASSWORD, "newPassword", next);
        jdbc.update("UPDATE admin_session SET mfa_at = UTC_TIMESTAMP(6) - INTERVAL 6 MINUTE");
        assertThat(body(expect(401, admin(post("/admin/api/auth/password"), change).with(from()))).path("code").asString())
                .isEqualTo("STEP_UP_REQUIRED");

        stepUp();
        MvcResult wrong = expect(400, admin(post("/admin/api/auth/password"),
                Map.of("currentPassword", "not-the-password-1!", "newPassword", next)).with(from()));
        assertThat(body(wrong).path("code").asString()).isEqualTo("INVALID_CURRENT_PASSWORD");
        MvcResult weak = expect(400, admin(post("/admin/api/auth/password"),
                Map.of("currentPassword", PASSWORD, "newPassword", "short")).with(from()));
        assertThat(body(weak).path("code").asString()).isEqualTo("WEAK_PASSWORD");
        assertThat(login().path("state").asString()).as("the old password still signs in").isEqualTo("MFA_REQUIRED");

        expect(204, admin(post("/admin/api/auth/password"), change).with(from()));
        expect(401, authed(get("/admin/api/me"), token));
        expect(401, jsonBody(post("/admin/api/auth/login"), Map.of("username", "owner", "password", PASSWORD)).with(from()));
        JsonNode step = body(expect(200, jsonBody(post("/admin/api/auth/login"), Map.of("username", "owner", "password", next)).with(from())));
        assertThat(step.path("state").asString()).isEqualTo("MFA_REQUIRED");
        assertThat(jdbc.queryForList("SELECT action FROM admin_audit", String.class)).contains("ADMIN_PASSWORD_CHANGED");
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void newRecoveryCodesReplaceTheOldOnes() throws Exception {
        jdbc.update("UPDATE admin_session SET mfa_at = UTC_TIMESTAMP(6) - INTERVAL 6 MINUTE");
        assertThat(body(expect(401, authed(post("/admin/api/auth/recovery-codes"), token))).path("code").asString())
                .isEqualTo("STEP_UP_REQUIRED");
        stepUp();
        List<String> renewed = new ArrayList<>();
        body(expect(200, authed(post("/admin/api/auth/recovery-codes"), token))).forEach(code -> renewed.add(code.asString()));
        assertThat(renewed).hasSize(AdminAccounts.RECOVERY_CODES).doesNotContainAnyElementsOf(recovery);

        expect(401, jsonBody(authed(post("/admin/api/auth/step-up"), token), Map.of("code", recovery.get(3))).with(from()));
        expect(204, jsonBody(authed(post("/admin/api/auth/step-up"), token), Map.of("code", renewed.get(0))).with(from()));
        assertThat(jdbc.queryForList("SELECT COALESCE(details, '') FROM admin_audit", String.class))
                .noneMatch(details -> renewed.stream().anyMatch(details::contains));
    }

    @Test
    void noneOfItIsOpenToAClinicOrToNobody() throws Exception {
        Clinic clinic = register();
        List<MockHttpServletRequestBuilder> requests = List.of(
                post("/admin/api/clinics/" + clinic.id + "/extension"), put("/admin/api/clinics/" + clinic.id + "/doctor-pin"),
                post("/admin/api/payments/" + clinic.id + "/void"), delete("/admin/api/clinics/" + clinic.id + "/activation-codes/" + clinic.id),
                post("/admin/api/auth/password"), post("/admin/api/auth/recovery-codes"));
        for (MockHttpServletRequestBuilder request : requests) {
            assertThat(mvc.perform(jsonBody(request, Map.of("days", 5, "pin", NEW_PIN)).session(clinic.doctor).with(csrf()))
                    .andReturn().getResponse().getStatus()).isEqualTo(401);
        }
        assertThat(signIn(clinic.phone, TestAccounts.DOCTOR_PIN)).isEqualTo(204);
    }

    // ---- helpers ----

    /** Proves the second factor again with an unused recovery code. */
    private void stepUp() throws Exception {
        expect(204, jsonBody(authed(post("/admin/api/auth/step-up"), token), Map.of("code", recovery.remove(0))).with(from()));
    }

    private int signIn(String phone, String pin) throws Exception {
        return mvc.perform(post("/api/auth/login").with(csrf()).with(from()).param("identifier", phone).param("password", pin))
                .andReturn().getResponse().getStatus();
    }

    /** All-time revenue as the overview reports it. */
    private List<String> revenue() throws Exception {
        List<String> found = new ArrayList<>();
        body(expect(200, authed(get("/admin/api/dashboard"), token))).path("revenue").path("allTime").forEach(row -> found.add(
                row.path("currency").asString() + " " + row.path("amount").decimalValue().setScale(2) + " x" + row.path("payments").asLong()));
        return found;
    }

    private MvcResult registration(String ip) throws Exception {
        String phone = "09441" + String.format("%05d", 10000 + seed++);
        return mvc.perform(post("/api/auth/register").with(csrf()).with(request -> {
            request.setRemoteAddr(ip);
            return request;
        }).contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("phone", phone,
                "password", TestAccounts.DOCTOR_PIN, "clinicName", "عيادة", "timezone", "Asia/Damascus", "name", "طبيب")))).andReturn();
    }

    /** A doctor who registered the clinic himself, from an address of his own, and signed in. */
    private Clinic register() throws Exception {
        MvcResult registered = registration("10.82." + (seed / 250) + "." + (seed % 250 + 1));
        assertThat(registered.getResponse().getStatus()).as(registered.getResponse().getContentAsString()).isEqualTo(201);
        String phone = body(registered).path("phone").asString();
        MvcResult signedIn = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", phone)
                .param("password", TestAccounts.DOCTOR_PIN)).andReturn();
        assertThat(signedIn.getResponse().getStatus()).isEqualTo(204);
        return new Clinic(body(registered).path("clinic").path("id").asString(), phone,
                (MockHttpSession) signedIn.getRequest().getSession(false));
    }

    private String plan(String name, int days, String price, String currency) throws Exception {
        return body(expect(201, admin(post("/admin/api/plans"), Map.of("name", name, "durationDays", days, "price", price,
                "currency", currency)))).path("id").asString();
    }

    private MockHttpServletRequestBuilder redeemRequest(Clinic clinic, String code) {
        return post("/api/auth/license/activate").session(clinic.doctor).with(csrf()).with(from())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("code", code)));
    }

    private MvcResult redeem(Clinic clinic, String code) throws Exception {
        return mvc.perform(redeemRequest(clinic, code)).andReturn();
    }

    private MvcResult createPatient(Clinic clinic, int expected) throws Exception {
        return expect(expected, post("/api/patients").session(clinic.doctor).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("name", "مريض " + (seed++), "phone", "0933000999", "sex", "MALE",
                        "birthDate", "1990-01-15"))));
    }

    private JsonNode login() throws Exception {
        return body(expect(200, jsonBody(post("/admin/api/auth/login"), Map.of("username", "owner", "password", PASSWORD)).with(from())));
    }

    private MockHttpServletRequestBuilder code(String path, String bearer, byte[] secret, long step) {
        return jsonBody(authed(post(path), bearer), Map.of("code", String.format("%06d", Totp.code(secret, step, 6)))).with(from());
    }

    /** Each request comes from its own address, so the address lock of one step never reaches another. */
    private org.springframework.test.web.servlet.request.RequestPostProcessor from() {
        String ip = "10.81." + (address / 250) + "." + (address++ % 250 + 1);
        return request -> {
            request.setRemoteAddr(ip);
            return request;
        };
    }

    private MockHttpServletRequestBuilder jsonBody(MockHttpServletRequestBuilder builder, Object value) {
        return builder.contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(value));
    }

    private MockHttpServletRequestBuilder authed(MockHttpServletRequestBuilder builder, String bearer) {
        return builder.header("Authorization", "Bearer " + bearer);
    }

    private MockHttpServletRequestBuilder admin(MockHttpServletRequestBuilder builder, Object value) {
        return jsonBody(authed(builder, token), value);
    }

    private MvcResult expect(int expected, MockHttpServletRequestBuilder builder) throws Exception {
        MvcResult result = mvc.perform(builder).andReturn();
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString(StandardCharsets.UTF_8)).isEqualTo(expected);
        return result;
    }

    private JsonNode body(MvcResult result) throws Exception {
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }
}
