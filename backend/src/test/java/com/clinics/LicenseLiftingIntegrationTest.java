package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.AfterEach;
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
import com.clinics.admin.AdminBilling;
import com.clinics.admin.AdminClinics;
import com.clinics.admin.AdminSessions;
import com.clinics.finance.Currency;
import com.clinics.identity.RegistrationService;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.LicenseStatus;
import com.clinics.licensing.Subscriptions;
import com.clinics.shared.ApiException;
import tools.jackson.databind.ObjectMapper;

/**
 * Giving a clinic back its use needs the same proof as taking it away (L6), and the two quiet ways a licence is changed
 * leave a trace (L8): the owner's codes cancelled when he stops a clinic, and the doctor entering a code.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class LicenseLiftingIntegrationTest {
    private static final String PIN = TestAccounts.DOCTOR_PIN;

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired LicenseService licenses;
    @Autowired Subscriptions subscriptions;
    @Autowired AdminClinics adminClinics;
    @Autowired AdminBilling billing;

    private String plan;
    private final String adminId = UUID.randomUUID().toString();
    private final AdminSessions.Principal proven = principal(Instant.now());
    private final AdminSessions.Principal notProven = principal(null);
    private final AdminSessions.Principal stale = principal(Instant.now().minus(Duration.ofMinutes(6)));

    private AdminSessions.Principal principal(Instant mfaAt) {
        return new AdminSessions.Principal(adminId, "owner", AdminSessions.Kind.FULL, mfaAt, "hash");
    }

    @BeforeEach
    void clearDisposableDatabase() {
        assertThat(jdbc.queryForObject("SELECT DATABASE()", String.class)).startsWith("clinics_test_");
        clean();
        plan = subscriptions.createPlan(new Subscriptions.PlanInput("شهري", 30, new BigDecimal("25"), Currency.USD, true)).id();
    }

    @AfterEach
    void cleanUp() {
        clean();
    }

    private void clean() {
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("sync_log", "login_throttle", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics", "accounts",
                "subscription_plan", "admin_audit")) {
            jdbc.update("DELETE FROM " + table);
        }
        jdbc.update("UPDATE admin_audit_head SET hash = ?", "0".repeat(64));
    }

    @Test
    void aRevokedClinicIsLiftedByNoRouteWithoutAFreshSecondFactor() {
        String clinic = clinic("revoked");
        adminClinics.changeLicense(proven, clinic, new LicenseService.Change(LicenseStatus.REVOKED, null, null, null, null, "abuse"));
        assertThat(status(clinic)).isEqualTo(LicenseStatus.REVOKED);

        var terms = new Subscriptions.Terms(plan, null, null, null);
        for (AdminSessions.Principal who : List.of(notProven, stale)) {
            assertStepUp(() -> billing.activate(who, clinic, terms));
            assertStepUp(() -> billing.issueCode(who, clinic, terms));
            assertStepUp(() -> adminClinics.changeLicense(who, clinic,
                    new LicenseService.Change(LicenseStatus.ACTIVE, null, null, null, null, "lifted")));
        }
        assertThat(status(clinic)).as("nothing changed").isEqualTo(LicenseStatus.REVOKED);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM subscription_payment", Long.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM activation_code", Long.class)).isZero();

        billing.issueCode(proven, clinic, terms);
        billing.activate(proven, clinic, terms);
        assertThat(status(clinic)).isEqualTo(LicenseStatus.ACTIVE);
    }

    @Test
    void aClinicThatIsOnlySuspendedOrOnTrialNeedsNoStepUp() {
        String clinic = clinic("suspended");
        var terms = new Subscriptions.Terms(plan, null, null, null);
        billing.issueCode(notProven, clinic, terms);
        adminClinics.changeLicense(notProven, clinic, new LicenseService.Change(LicenseStatus.SUSPENDED, null, null, null, null, "unpaid"));
        billing.activate(notProven, clinic, terms);
        assertThat(status(clinic)).isEqualTo(LicenseStatus.ACTIVE);
    }

    @Test
    void stoppingAClinicRecordsTheUnusedCodesItCancelledAndDoesNotInventARowWhenThereWereNone() {
        String clinic = clinic("codes");
        var terms = new Subscriptions.Terms(plan, null, null, null);
        billing.issueCode(proven, clinic, terms);
        billing.issueCode(proven, clinic, terms);

        adminClinics.changeLicense(proven, clinic, new LicenseService.Change(LicenseStatus.SUSPENDED, null, null, null, null, "unpaid"));
        List<String> rows = cancellations(clinic);
        assertThat(rows).hasSize(1);
        assertThat(rows.get(0)).contains("2 unused code").doesNotContainPattern("[A-Z2-9]{4}-[A-Z2-9]{4}");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM activation_code WHERE cancelled_at IS NOT NULL", Long.class)).isEqualTo(2);

        adminClinics.changeLicense(proven, clinic, new LicenseService.Change(LicenseStatus.EXPIRED, null, null, null, null, "again"));
        assertThat(cancellations(clinic)).as("no codes were left to cancel").hasSize(1);
    }

    @Test
    void theDoctorEnteringACodeIsAuditedInTheClinicsTrailWithThePaymentAndAWrongCodeIsNot() throws Exception {
        String clinic = clinic("redeem");
        licenses.apply(clinic, new LicenseService.Change(LicenseStatus.ACTIVE, null, null, Instant.now().minus(Duration.ofDays(40)), null, "ended"),
                "test");
        assertThat(licenses.effective(clinic).usable()).isFalse();
        String code = billing.issueCode(proven, clinic, new Subscriptions.Terms(plan, null, null, null)).code();
        MockHttpSession doctor = login("redeem@example.test");

        MvcResult wrong = activate(doctor, "ABCD-EFGH-JKLM");
        assertThat(wrong.getResponse().getStatus()).isEqualTo(400);
        assertThat(count("audit_events WHERE action = 'LICENSE_ACTIVATED'")).isZero();

        MvcResult right = activate(doctor, code.toLowerCase());
        assertThat(right.getResponse().getStatus()).isEqualTo(200);
        assertThat(json.readTree(right.getResponse().getContentAsString(StandardCharsets.UTF_8)).path("status").asString()).isEqualTo("ACTIVE");
        String payment = jdbc.queryForObject("SELECT id FROM subscription_payment WHERE clinic_id = ?", String.class, clinic);
        assertThat(jdbc.queryForList("SELECT target_id FROM audit_events WHERE action = 'LICENSE_ACTIVATED' AND clinic_id = ?",
                String.class, clinic)).containsExactly(payment);
        assertThat(jdbc.queryForObject("SELECT actor_account_id FROM audit_events WHERE action = 'LICENSE_ACTIVATED'", String.class))
                .isEqualTo(jdbc.queryForObject("SELECT doctor_id FROM clinics WHERE id = ?", String.class, clinic));

        assertThat(activate(doctor, code).getResponse().getStatus()).as("a code works once").isEqualTo(400);
        assertThat(count("audit_events WHERE action = 'LICENSE_ACTIVATED'")).isEqualTo(1);
    }

    // ---- helpers ----

    private int seed;

    private String clinic(String tag) {
        String email = tag + (seed++) + "@example.test";
        if (tag.equals("redeem")) email = "redeem@example.test";
        return registrations.register(new RegistrationService.Registration(email, PIN, "عيادة " + tag, "Asia/Damascus", "الدكتورة")).clinic().id();
    }

    private MockHttpSession login(String email) throws Exception {
        MvcResult result = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", email).param("password", PIN)).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(204);
        return (MockHttpSession) result.getRequest().getSession(false);
    }

    private MvcResult activate(MockHttpSession session, String code) throws Exception {
        return mvc.perform(post("/api/auth/license/activate").with(csrf()).session(session).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("code", code)))).andReturn();
    }

    private LicenseStatus status(String clinic) {
        return licenses.stored(clinic).orElseThrow().status();
    }

    private List<String> cancellations(String clinic) {
        return jdbc.queryForList("SELECT details FROM admin_audit WHERE action = 'ACTIVATION_CODE_CANCELLED' AND target_id = ? ORDER BY seq",
                String.class, clinic);
    }

    private long count(String tableAndFilter) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + tableAndFilter, Long.class);
    }

    private static void assertStepUp(org.assertj.core.api.ThrowableAssert.ThrowingCallable call) {
        assertThatThrownBy(call).isInstanceOf(ApiException.class).extracting(error -> ((ApiException) error).code())
                .isEqualTo("STEP_UP_REQUIRED");
    }
}
