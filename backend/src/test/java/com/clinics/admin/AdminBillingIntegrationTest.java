package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.within;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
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
 * Self-registration, plans, and activation (D81) on real MySQL: a doctor registers and gets the trial the owner set;
 * when it ends the clinic reads but cannot write; the owner activates on a plan, directly or with a code that only
 * that clinic's doctor can use once; every activation records its amount; one address cannot register without limit.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.max-per-address-per-day=3",
        "clinics.admin.bootstrap-username=Owner", "clinics.admin.bootstrap-password=Synthetic-test-only-123!",
        "clinics.admin.secret-key=MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY="})
@AutoConfigureMockMvc
class AdminBillingIntegrationTest {
    private static final String PASSWORD = "Synthetic-test-only-123!";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired AdminBootstrap bootstrap;
    @Autowired AdminAuditLog audit;
    @Autowired SecretBox box;

    private int address;
    private int seed;
    private String token;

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
        expect(200, code("/admin/api/auth/enrol/confirm", enrolling, secret, step));
        token = body(expect(200, code("/admin/api/auth/mfa", login().path("token").asString(), secret, step + 1)))
                .path("token").asString();
    }

    @Test
    void aDoctorRegistersIntoTheTrialTheOwnerSetAndItsEndLeavesTheClinicReadOnly() throws Exception {
        JsonNode settings = body(expect(200, authed(get("/admin/api/settings"), token)));
        assertThat(settings.path("trialDays").asInt()).isEqualTo(14);
        expect(200, admin(put("/admin/api/settings"), Map.of("trialDays", 7, "supportWhatsapp", "+963 935 200 536")));

        Clinic clinic = register();
        JsonNode me = body(expect(200, get("/api/auth/me").session(clinic.doctor)));
        assertThat(me.path("license").path("status").asString()).isEqualTo("TRIAL");
        assertThat(Instant.parse(me.path("license").path("endsAt").asString()))
                .isCloseTo(Instant.now().plus(Duration.ofDays(7)), within(2, ChronoUnit.MINUTES));
        assertThat(me.path("supportWhatsapp").asString()).isEqualTo("+963935200536");
        createPatient(clinic, 201);

        // The administrator sees it as one the doctor made himself.
        JsonNode listed = body(expect(200, authed(get("/admin/api/clinics"), token))).get(0);
        assertThat(listed.path("selfRegistered").asBoolean()).isTrue();
        assertThat(listed.has("createdAt")).isTrue();

        // The trial reaches its date: nobody changed anything, the clock did.
        jdbc.update("UPDATE clinic_license SET trial_ends_at = UTC_TIMESTAMP(6) - INTERVAL 1 MINUTE WHERE clinic_id = ?", clinic.id);
        assertThat(mvc.perform(get("/api/patients").session(clinic.doctor)).andReturn().getResponse().getStatus()).isEqualTo(200);
        MvcResult refused = createPatient(clinic, 403);
        assertThat(body(refused).path("code").asString()).isEqualTo("LICENSE_READ_ONLY");
        assertThat(body(expect(200, get("/api/auth/me").session(clinic.doctor))).path("license").path("status").asString())
                .isEqualTo("EXPIRED");

        // With no trial at all, a new clinic needs activating before it can write.
        expect(200, admin(put("/admin/api/settings"), Map.of("trialDays", 0, "supportWhatsapp", "+963935200536")));
        Clinic untried = register();
        assertThat(body(expect(200, get("/api/auth/me").session(untried.doctor))).path("license").path("status").asString())
                .isEqualTo("EXPIRED");
        createPatient(untried, 403);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_audit WHERE action = 'SETTINGS_CHANGED'", Long.class)).isEqualTo(2);
    }

    @Test
    void theOwnerSetsHowLongAnExpiredClinicStaysReadOnlyAndTheChangeAppliesToClinicsAlreadyExpired() throws Exception {
        assertThat(body(expect(200, authed(get("/admin/api/settings"), token))).path("expiredReadOnlyDays").asInt()).isEqualTo(30);
        Clinic clinic = register();
        jdbc.update("UPDATE clinic_license SET trial_ends_at = UTC_TIMESTAMP(6) - INTERVAL 8 DAY WHERE clinic_id = ?", clinic.id);
        assertThat(body(createPatient(clinic, 403)).path("code").asString()).as("inside the 30 days").isEqualTo("LICENSE_READ_ONLY");

        JsonNode saved = body(expect(200, admin(put("/admin/api/settings"),
                Map.of("trialDays", 14, "supportWhatsapp", "+963935200536", "expiredReadOnlyDays", 7))));
        assertThat(saved.path("expiredReadOnlyDays").asInt()).isEqualTo(7);
        MvcResult blocked = mvc.perform(get("/api/patients").session(clinic.doctor)).andReturn();
        assertThat(blocked.getResponse().getStatus()).isEqualTo(403);
        assertThat(body(blocked).path("code").asString()).isEqualTo("LICENSE_BLOCKED");
        JsonNode adminView = body(expect(200, authed(get("/admin/api/clinics/" + clinic.id), token))).path("clinic").path("license").path("effective");
        assertThat(adminView.path("enforcement").asString()).isEqualTo("BLOCK");

        // Leaving the field out keeps it, and a longer period reopens the reading.
        expect(200, admin(put("/admin/api/settings"), Map.of("trialDays", 14, "supportWhatsapp", "+963935200536")));
        assertThat(jdbc.queryForObject("SELECT expired_read_only_days FROM platform_settings", Integer.class)).isEqualTo(7);
        expect(200, admin(put("/admin/api/settings"), Map.of("trialDays", 14, "supportWhatsapp", "+963935200536", "expiredReadOnlyDays", 10)));
        expect(200, get("/api/patients").session(clinic.doctor));
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_audit WHERE action = 'SETTINGS_CHANGED' AND details LIKE '%expired read-only 10 days'",
                Long.class)).isEqualTo(1);
    }

    @Test
    void activatingOnAPlanOpensTheClinicRecordsTheAmountAndARenewalKeepsTheDaysLeft() throws Exception {
        Clinic clinic = register();
        jdbc.update("UPDATE clinic_license SET trial_ends_at = UTC_TIMESTAMP(6) - INTERVAL 1 MINUTE WHERE clinic_id = ?", clinic.id);
        createPatient(clinic, 403);
        String monthly = plan("شهري", 30, "25", "USD");

        JsonNode first = body(expect(200, admin(post("/admin/api/clinics/" + clinic.id + "/activation"), Map.of("planId", monthly))));
        assertThat(first.path("clinic").path("license").path("effective").path("status").asString()).isEqualTo("ACTIVE");
        Instant until = Instant.parse(first.path("clinic").path("license").path("stored").path("validUntil").asString());
        assertThat(until).isCloseTo(Instant.now().plus(Duration.ofDays(30)), within(2, ChronoUnit.MINUTES));
        assertThat(first.path("payments")).hasSize(1);
        assertThat(first.path("payments").get(0).path("amount").decimalValue()).isEqualByComparingTo("25");
        assertThat(first.path("payments").get(0).path("currency").asString()).isEqualTo("USD");
        assertThat(first.path("payments").get(0).path("source").asString()).isEqualTo("DIRECT");
        createPatient(clinic, 201);

        // A renewal before the end adds to it, and the owner records what he actually took.
        JsonNode second = body(expect(200, admin(post("/admin/api/clinics/" + clinic.id + "/activation"),
                Map.of("planId", monthly, "amount", "250000", "currency", "SYP", "note", "خصم"))));
        assertThat(Instant.parse(second.path("clinic").path("license").path("stored").path("validUntil").asString()))
                .isEqualTo(until.plus(Duration.ofDays(30)));
        assertThat(second.path("payments")).hasSize(2);
        assertThat(second.path("payments").get(0).path("amount").decimalValue()).isEqualByComparingTo("250000");
        assertThat(second.path("payments").get(0).path("currency").asString()).isEqualTo("SYP");
        assertThat(Instant.parse(second.path("payments").get(0).path("periodStart").asString())).isEqualTo(until);

        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM license_event WHERE clinic_id = ? AND changed_by = (SELECT id FROM admin_user)",
                Long.class, clinic.id)).isEqualTo(2);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_audit WHERE action = 'CLINIC_ACTIVATED'", Long.class)).isEqualTo(2);
        assertThat(audit.verify()).isTrue();

        // A plan that is switched off, an unknown one, a bad amount, and an unknown clinic activate nothing.
        expect(200, admin(put("/admin/api/plans/" + monthly), Map.of("name", "شهري", "durationDays", 30, "price", "25",
                "currency", "USD", "active", false)));
        for (Map<String, Object> request : List.<Map<String, Object>>of(Map.of("planId", monthly), Map.of("planId", "nope"),
                Map.of("amount", "5"))) {
            assertThat(mvc.perform(admin(post("/admin/api/clinics/" + clinic.id + "/activation"), request)).andReturn()
                    .getResponse().getStatus()).as(request.toString()).isEqualTo(400);
        }
        String yearly = plan("سنوي", 365, "200", "USD");
        assertThat(mvc.perform(admin(post("/admin/api/clinics/" + clinic.id + "/activation"), Map.of("planId", yearly, "amount", "-1")))
                .andReturn().getResponse().getStatus()).isEqualTo(400);
        assertThat(mvc.perform(admin(post("/admin/api/clinics/00000000-0000-0000-0000-000000000000/activation"),
                Map.of("planId", yearly))).andReturn().getResponse().getStatus()).isEqualTo(404);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM subscription_payment", Long.class)).isEqualTo(2);
    }

    @Test
    void aCodeActivatesOnlyItsOwnClinicOnceAndIsNeverStored() throws Exception {
        Clinic clinic = register();
        Clinic other = register();
        for (Clinic each : List.of(clinic, other)) {
            jdbc.update("UPDATE clinic_license SET trial_ends_at = UTC_TIMESTAMP(6) - INTERVAL 1 MINUTE WHERE clinic_id = ?", each.id);
        }
        String monthly = plan("شهري", 30, "25", "USD");
        JsonNode issued = body(expect(201, admin(post("/admin/api/clinics/" + clinic.id + "/activation-codes"),
                Map.of("planId", monthly, "amount", "20"))));
        String code = issued.path("code").asString();
        assertThat(code).matches("[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}");
        assertThat(Instant.parse(issued.path("expiresAt").asString()))
                .isCloseTo(Instant.now().plus(Duration.ofDays(7)), within(2, ChronoUnit.MINUTES));
        // Making a code activates nothing and records no money; and the code is nowhere in the database.
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM subscription_payment", Long.class)).isZero();
        createPatient(clinic, 403);
        String bare = code.replace("-", "");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM activation_code WHERE code_hash IN (?, ?)", Long.class, code, bare)).isZero();
        assertThat(jdbc.queryForList("SELECT COALESCE(details, '') FROM admin_audit", String.class))
                .noneMatch(details -> details.contains(code) || details.contains(bare));

        // Another clinic's doctor cannot use it, and that does not spend it.
        MvcResult foreign = redeem(other, code);
        assertThat(foreign.getResponse().getStatus()).isEqualTo(400);
        assertThat(body(foreign).path("code").asString()).isEqualTo("INVALID_ACTIVATION_CODE");
        createPatient(other, 403);

        // Its own doctor types it as people do: lower case, spaces for dashes.
        JsonNode license = body(expect(200, redeemRequest(clinic, code.toLowerCase().replace('-', ' '))));
        assertThat(license.path("status").asString()).isEqualTo("ACTIVE");
        assertThat(license.has("enforcement")).isFalse();
        createPatient(clinic, 201);
        Map<String, Object> payment = jdbc.queryForMap("SELECT amount, currency, source FROM subscription_payment WHERE clinic_id = ?", clinic.id);
        assertThat(payment.get("amount").toString()).isEqualTo("20.00");
        assertThat(payment).containsEntry("currency", "USD").containsEntry("source", "CODE");

        // Once.
        assertThat(redeem(clinic, code).getResponse().getStatus()).isEqualTo(400);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM subscription_payment", Long.class)).isOne();

        // An expired code does nothing.
        String late = body(expect(201, admin(post("/admin/api/clinics/" + other.id + "/activation-codes"), Map.of("planId", monthly))))
                .path("code").asString();
        jdbc.update("UPDATE activation_code SET expires_at = UTC_TIMESTAMP(6) - INTERVAL 1 MINUTE WHERE clinic_id = ?", other.id);
        assertThat(redeem(other, late).getResponse().getStatus()).isEqualTo(400);
        createPatient(other, 403);
    }

    @Test
    void stoppingAClinicCancelsItsUnusedCodesAndABlockedClinicCanStillEnterANewOne() throws Exception {
        Clinic clinic = register();
        String monthly = plan("شهري", 30, "25", "USD");
        String old = body(expect(201, admin(post("/admin/api/clinics/" + clinic.id + "/activation-codes"), Map.of("planId", monthly))))
                .path("code").asString();
        expect(200, admin(put("/admin/api/clinics/" + clinic.id + "/license"), Map.of("status", "SUSPENDED", "reason", "مخالفة")));
        assertThat(mvc.perform(get("/api/patients").session(clinic.doctor)).andReturn().getResponse().getStatus()).isEqualTo(403);

        assertThat(redeem(clinic, old).getResponse().getStatus()).as("a code from before the suspension").isEqualTo(400);
        assertThat(mvc.perform(get("/api/patients").session(clinic.doctor)).andReturn().getResponse().getStatus()).isEqualTo(403);

        // The owner decides to let the clinic back in and makes a new code; the blocked doctor can enter it.
        String fresh = body(expect(201, admin(post("/admin/api/clinics/" + clinic.id + "/activation-codes"), Map.of("planId", monthly))))
                .path("code").asString();
        expect(200, redeemRequest(clinic, fresh));
        assertThat(mvc.perform(get("/api/patients").session(clinic.doctor)).andReturn().getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void wrongCodesLockTheClinicsAttemptsAndOnlyASignedInDoctorMayTry() throws Exception {
        Clinic clinic = register();
        String monthly = plan("شهري", 30, "25", "USD");
        String code = body(expect(201, admin(post("/admin/api/clinics/" + clinic.id + "/activation-codes"), Map.of("planId", monthly))))
                .path("code").asString();

        assertThat(mvc.perform(post("/api/auth/license/activate").with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("code", code)))).andReturn().getResponse().getStatus()).isEqualTo(401);
        assertThat(mvc.perform(post("/api/auth/license/activate").session(clinic.doctor).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("code", code)))).andReturn().getResponse().getStatus()).as("no CSRF token").isEqualTo(403);

        for (int attempt = 0; attempt < 5; attempt++) {
            assertThat(redeem(clinic, "AAAA-BBBB-CCC" + attempt).getResponse().getStatus()).isEqualTo(400);
        }
        MvcResult locked = redeem(clinic, code);
        assertThat(locked.getResponse().getStatus()).as("even the right code").isEqualTo(429);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM subscription_payment", Long.class)).isZero();
    }

    @Test
    void oneAddressRegistersOnlySoManyClinicsADay() throws Exception {
        for (int count = 0; count < 3; count++) {
            assertThat(registration("10.9.9.9").getResponse().getStatus()).isEqualTo(201);
        }
        MvcResult fourth = registration("10.9.9.9");
        assertThat(fourth.getResponse().getStatus()).isEqualTo(429);
        assertThat(body(fourth).path("code").asString()).isEqualTo("TOO_MANY_ATTEMPTS");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM clinics", Long.class)).isEqualTo(3);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM accounts", Long.class)).as("a refused registration leaves no account").isEqualTo(3);
        // Another address is not affected, the address itself is not stored, and yesterday's registrations do not count.
        assertThat(registration("10.9.9.10").getResponse().getStatus()).isEqualTo(201);
        assertThat(jdbc.queryForList("SELECT registered_address FROM clinics", String.class)).noneMatch(stored -> stored.contains("10.9"));
        jdbc.update("UPDATE clinics SET created_at = created_at - INTERVAL 25 HOUR");
        assertThat(registration("10.9.9.9").getResponse().getStatus()).isEqualTo(201);
    }

    @Test
    void settingsAndPlansRefuseWhatMakesNoSenseAndAnyoneButTheAdministrator() throws Exception {
        Clinic clinic = register();
        List<Map<String, Object>> badSettings = List.of(Map.of("trialDays", -1, "supportWhatsapp", "+963935200536"),
                Map.of("trialDays", 366, "supportWhatsapp", "+963935200536"), Map.of("trialDays", 14, "supportWhatsapp", "0935200536"),
                Map.of("trialDays", 14),
                Map.of("trialDays", 14, "supportWhatsapp", "+963935200536", "expiredReadOnlyDays", -1),
                Map.of("trialDays", 14, "supportWhatsapp", "+963935200536", "expiredReadOnlyDays", 366));
        for (Map<String, Object> request : badSettings) {
            assertThat(mvc.perform(admin(put("/admin/api/settings"), request)).andReturn().getResponse().getStatus())
                    .as(request.toString()).isEqualTo(400);
        }
        List<Map<String, Object>> badPlans = List.of(Map.of("name", " ", "durationDays", 30, "price", "1", "currency", "USD"),
                Map.of("name", "خطة", "durationDays", 0, "price", "1", "currency", "USD"),
                Map.of("name", "خطة", "durationDays", 30, "price", "-1", "currency", "USD"),
                Map.of("name", "خطة", "durationDays", 30, "price", "1.999", "currency", "USD"),
                Map.of("name", "خطة", "durationDays", 30, "price", "1", "currency", "EUR"),
                Map.of("name", "خطة", "durationDays", 30, "price", "1"));
        for (Map<String, Object> request : badPlans) {
            assertThat(mvc.perform(admin(post("/admin/api/plans"), request)).andReturn().getResponse().getStatus())
                    .as(request.toString()).isEqualTo(400);
        }
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM subscription_plan", Long.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT trial_days FROM platform_settings", Integer.class)).isEqualTo(14);
        assertThat(mvc.perform(admin(put("/admin/api/plans/00000000-0000-0000-0000-000000000000"), Map.of("name", "خطة",
                "durationDays", 30, "price", "1", "currency", "USD"))).andReturn().getResponse().getStatus()).isEqualTo(404);

        // A free plan is allowed, and the list shows it.
        String free = plan("مجاني", 90, "0", "SYP");
        JsonNode plans = body(expect(200, authed(get("/admin/api/plans"), token)));
        assertThat(plans).hasSize(1);
        assertThat(plans.get(0).path("id").asString()).isEqualTo(free);
        assertThat(plans.get(0).path("price").decimalValue()).isEqualByComparingTo("0");

        // A doctor's session and no token at all get nowhere.
        Map<String, Object> terms = Map.of("planId", free);
        List<MockHttpServletRequestBuilder> requests = List.of(get("/admin/api/settings"), get("/admin/api/plans"),
                jsonBody(put("/admin/api/settings"), Map.of("trialDays", 99, "supportWhatsapp", "+963935200536")),
                jsonBody(post("/admin/api/plans"), Map.of("name", "خطة", "durationDays", 30, "price", "1", "currency", "USD")),
                jsonBody(post("/admin/api/clinics/" + clinic.id + "/activation"), terms),
                jsonBody(post("/admin/api/clinics/" + clinic.id + "/activation-codes"), terms));
        for (MockHttpServletRequestBuilder request : requests) {
            assertThat(mvc.perform(request).andReturn().getResponse().getStatus()).isEqualTo(401);
            assertThat(mvc.perform(request.session(clinic.doctor).with(csrf())).andReturn().getResponse().getStatus()).isEqualTo(401);
        }
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM subscription_plan", Long.class)).isOne();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM activation_code", Long.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM subscription_payment", Long.class)).isZero();
    }

    // ---- helpers ----

    private MvcResult registration(String ip) throws Exception {
        String phone = "09440" + String.format("%05d", 10000 + seed++);
        return mvc.perform(post("/api/auth/register").with(csrf()).with(request -> {
            request.setRemoteAddr(ip);
            return request;
        }).contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("phone", phone,
                "password", TestAccounts.DOCTOR_PIN, "clinicName", "عيادة", "timezone", "Asia/Damascus", "name", "طبيب")))).andReturn();
    }

    /** A doctor who registered the clinic himself, from an address of his own, and signed in. */
    private Clinic register() throws Exception {
        MvcResult registered = registration("10.8." + (seed / 250) + "." + (seed % 250 + 1));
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
        String ip = "10.79." + (address / 250) + "." + (address++ % 250 + 1);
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
