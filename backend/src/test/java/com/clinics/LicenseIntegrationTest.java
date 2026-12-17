package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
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
import org.springframework.test.web.servlet.RequestBuilder;
import com.clinics.identity.RegistrationService;
import com.clinics.licensing.Enforcement;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.LicenseStatus;
import com.clinics.shared.ApiException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * The clinic licence (docs/PLATFORM_READINESS.md, P2) on real MySQL: a trial or licence that reached its date
 * stops by itself, an expired clinic can read and not write (D48), a suspended or revoked one is blocked, the
 * owner can restore it at once for a session that is already open, one clinic's state never touches another's,
 * and no change deletes data.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class LicenseIntegrationTest {
    private static final String PIN = TestAccounts.DOCTOR_PIN;

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired LicenseService licenses;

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

    @Test
    void aNewClinicIsActiveAndTheAccountRouteSaysSoWithoutEnforcement() throws Exception {
        Clinic clinic = clinic("new");
        JsonNode license = me(clinic.session).path("license");
        assertThat(license.path("status").asString()).isEqualTo("ACTIVE");
        assertThat(license.has("enforcement")).isFalse();
        assertThat(license.has("endsAt")).isFalse();
        assertThat(history(clinic.id)).containsExactly("null>ACTIVE");
    }

    @Test
    void anExpiredTrialReadsButCannotWriteAndNothingIsDeleted() throws Exception {
        Clinic clinic = clinic("trial");
        assertThat(status(createPatient(clinic, "فلان"))).isEqualTo(201);
        licenses.apply(clinic.id, new LicenseService.Change(LicenseStatus.TRIAL, null, Instant.now().plus(Duration.ofDays(30)), null,
                null, "trial"), "test");
        assertThat(status(createPatient(clinic, "فلانة"))).as("a running trial works").isEqualTo(201);

        // The same row, a minute past its date: nobody changed it, the clock did.
        jdbc.update("UPDATE clinic_license SET trial_ends_at = UTC_TIMESTAMP(6) - INTERVAL 1 MINUTE WHERE clinic_id = ?", clinic.id);
        assertThat(status(get("/api/patients").session(clinic.session))).as("reads stay").isEqualTo(200);
        MvcResult refused = mvc.perform(createPatient(clinic, "ثالث")).andReturn();
        assertThat(refused.getResponse().getStatus()).isEqualTo(403);
        assertThat(code(refused)).isEqualTo("LICENSE_READ_ONLY");
        assertThat(count("patients", clinic.id)).as("the refused write created nothing, and the others are all still there").isEqualTo(2);

        JsonNode license = me(clinic.session).path("license");
        assertThat(license.path("status").asString()).isEqualTo("EXPIRED");
        assertThat(license.path("enforcement").asString()).isEqualTo("READ_ONLY");
        assertThat(license.has("endsAt")).isTrue();
        assertThat(status(post("/api/auth/logout").with(csrf()).session(clinic.session))).as("signing out is always possible").isEqualTo(204);
    }

    @Test
    void anOpenSessionIsBlockedOnItsNextRequestAndRestoredTheMomentTheOwnerExtends() throws Exception {
        Clinic clinic = clinic("extend");
        assertThat(status(get("/api/patients").session(clinic.session))).isEqualTo(200);

        licenses.apply(clinic.id, new LicenseService.Change(LicenseStatus.SUSPENDED, null, null, null, null, "unpaid"), "test");
        MvcResult blocked = mvc.perform(get("/api/patients").session(clinic.session)).andReturn();
        assertThat(blocked.getResponse().getStatus()).isEqualTo(403);
        assertThat(code(blocked)).isEqualTo("LICENSE_BLOCKED");
        assertThat(status(get("/api/appointments").session(clinic.session))).as("every record route").isEqualTo(403);
        assertThat(me(clinic.session).path("license").path("enforcement").asString()).as("the account route still answers").isEqualTo("BLOCK");

        licenses.apply(clinic.id, new LicenseService.Change(LicenseStatus.ACTIVE, "standard", null, Instant.now().plus(Duration.ofDays(365)),
                null, "paid"), "test");
        assertThat(status(get("/api/patients").session(clinic.session))).isEqualTo(200);
        assertThat(status(createPatient(clinic, "بعد التمديد"))).isEqualTo(201);
        assertThat(history(clinic.id)).containsExactly("null>ACTIVE", "ACTIVE>SUSPENDED", "SUSPENDED>ACTIVE");
    }

    @Test
    void anActiveLicenceThatReachedItsDateIsExpiredAndTheOwnerCanOverrideWhatThatMeans() throws Exception {
        Clinic clinic = clinic("dated");
        licenses.apply(clinic.id, new LicenseService.Change(LicenseStatus.ACTIVE, null, null, Instant.now().minusSeconds(60), null, "ended"),
                "test");
        assertThat(licenses.effective(clinic.id).status()).isEqualTo(LicenseStatus.EXPIRED);
        assertThat(status(get("/api/patients").session(clinic.session))).isEqualTo(200);
        assertThat(status(createPatient(clinic, "x"))).isEqualTo(403);

        // The owner decides an expired clinic is shut out entirely.
        licenses.apply(clinic.id, new LicenseService.Change(LicenseStatus.EXPIRED, null, null, null, Enforcement.BLOCK, "stricter"), "test");
        assertThat(status(get("/api/patients").session(clinic.session))).isEqualTo(403);

        // A suspended clinic may be allowed to read.
        licenses.apply(clinic.id, new LicenseService.Change(LicenseStatus.SUSPENDED, null, null, null, Enforcement.READ_ONLY, "grace"), "test");
        assertThat(status(get("/api/patients").session(clinic.session))).isEqualTo(200);
        assertThat(status(createPatient(clinic, "y"))).isEqualTo(403);
    }

    @Test
    void aRevokedClinicIsAlwaysBlockedWhateverTheOverrideSays() throws Exception {
        Clinic clinic = clinic("revoked");
        licenses.apply(clinic.id, new LicenseService.Change(LicenseStatus.REVOKED, null, null, null, Enforcement.READ_ONLY, "revoked"), "test");
        assertThat(licenses.effective(clinic.id).enforcement()).isEqualTo(Enforcement.BLOCK);
        assertThat(status(get("/api/patients").session(clinic.session))).isEqualTo(403);
    }

    @Test
    void oneClinicsLicenceNeverTouchesAnotherClinic() throws Exception {
        Clinic first = clinic("first");
        Clinic second = clinic("second");
        licenses.apply(first.id, new LicenseService.Change(LicenseStatus.REVOKED, null, null, null, null, "revoked"), "test");
        assertThat(status(get("/api/patients").session(first.session))).isEqualTo(403);
        assertThat(status(createPatient(second, "في العيادة الثانية"))).isEqualTo(201);
        assertThat(me(second.session).path("license").path("status").asString()).isEqualTo("ACTIVE");
    }

    @Test
    void aClinicWithoutALicenceRowIsBlockedRatherThanGrantedUse() throws Exception {
        Clinic clinic = clinic("missing");
        jdbc.update("DELETE FROM clinic_license WHERE clinic_id = ?", clinic.id);
        assertThat(licenses.effective(clinic.id).status()).isEqualTo(LicenseStatus.REVOKED);
        assertThat(status(get("/api/patients").session(clinic.session))).isEqualTo(403);
    }

    @Test
    void aTrialNeedsAnEndDate() {
        Clinic clinic = clinic("nodate");
        assertThatThrownBy(() -> licenses.apply(clinic.id, new LicenseService.Change(LicenseStatus.TRIAL, null, null, null, null, "x"), "test"))
                .isInstanceOf(ApiException.class);
        assertThat(licenses.effective(clinic.id).status()).as("nothing changed").isEqualTo(LicenseStatus.ACTIVE);
        assertThat(history(clinic.id)).containsExactly("null>ACTIVE");
    }

    // ---- helpers ----

    private record Clinic(String id, MockHttpSession session) {}

    private int seed;

    private Clinic clinic(String name) {
        String email = name + (seed++) + "@example.test";
        var registered = registrations.register(new RegistrationService.Registration(email, PIN, "عيادة " + name, "Asia/Damascus", "الدكتورة تجريبية"));
        try {
            MvcResult login = mvc.perform(post("/api/auth/login").with(csrf()).param("email", email).param("password", PIN)).andReturn();
            assertThat(login.getResponse().getStatus()).isEqualTo(204);
            return new Clinic(registered.clinic().id(), (MockHttpSession) login.getRequest().getSession(false));
        } catch (Exception failure) {
            throw new IllegalStateException(failure);
        }
    }

    private RequestBuilder createPatient(Clinic clinic, String patientName) {
        return post("/api/patients").with(csrf()).session(clinic.session).contentType(MediaType.APPLICATION_JSON)
                .content(writeJson(Map.of("name", patientName, "phone", "0933456789", "sex", "FEMALE", "birthDate", "1990-01-15")));
    }

    private byte[] writeJson(Object value) {
        return json.writeValueAsBytes(value);
    }

    private int status(RequestBuilder request) throws Exception {
        return mvc.perform(request).andReturn().getResponse().getStatus();
    }

    private String code(MvcResult result) throws Exception {
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8)).path("code").asString();
    }

    private JsonNode me(MockHttpSession session) throws Exception {
        MvcResult result = mvc.perform(get("/api/auth/me").session(session)).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }

    private long count(String table, String clinicId) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + table + " WHERE clinic_id = ?", Long.class, clinicId);
    }

    /** "from>to" of every change, oldest first. */
    private List<String> history(String clinicId) {
        return jdbc.query("SELECT from_status, to_status FROM license_event WHERE clinic_id = ? ORDER BY occurred_at, id",
                (rs, row) -> rs.getString("from_status") + ">" + rs.getString("to_status"), clinicId);
    }
}
