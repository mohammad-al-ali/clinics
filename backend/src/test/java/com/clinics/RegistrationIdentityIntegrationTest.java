package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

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
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.LicenseStatus;
import tools.jackson.databind.ObjectMapper;

/**
 * One person, one trial (L3): a registration whose phone or e-mail is, once canonical, already an account's is refused
 * with the answer the identical value already got, whatever licence the earlier clinic is in, and the stored address is
 * never changed by the comparison. Real MySQL, over HTTP.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true",
        "clinics.registration.max-per-address-per-day=500"})
@AutoConfigureMockMvc
class RegistrationIdentityIntegrationTest {
    private static final String PIN = TestAccounts.DOCTOR_PIN;

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired LicenseService licenses;

    @BeforeEach
    void clearDisposableDatabase() {
        assertThat(jdbc.queryForObject("SELECT DATABASE()", String.class)).startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("sync_log", "login_throttle", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics", "accounts")) {
            jdbc.update("DELETE FROM " + table);
        }
    }

    @Test
    void anotherSpellingOfAnEmailThatHasAnAccountIsRefusedExactlyLikeTheSameEmail() throws Exception {
        assertThat(register("Dr.Sam+trial@Gmail.com", null).getResponse().getStatus()).isEqualTo(201);
        MvcResult same = register("dr.sam+trial@gmail.com", null);
        assertThat(same.getResponse().getStatus()).isEqualTo(409);
        String expected = same.getResponse().getContentAsString(StandardCharsets.UTF_8);
        assertThat(json.readTree(expected).path("code").asString()).isEqualTo("DATA_CONFLICT");

        for (String alias : List.of("drsam@gmail.com", "d.r.s.a.m@gmail.com", "DrSam+another@gmail.com", "dr.sam@googlemail.com",
                "drsam+x@googlemail.com")) {
            MvcResult refused = register(alias, null);
            assertThat(refused.getResponse().getStatus()).as(alias).isEqualTo(409);
            assertThat(refused.getResponse().getContentAsString(StandardCharsets.UTF_8))
                    .as(alias + " gets the identical answer, so nothing more is revealed").isEqualTo(expected);
        }
        assertThat(count("accounts")).isEqualTo(1);
        assertThat(count("clinics")).isEqualTo(1);
        // The address is stored as typed (lower-cased), next to its canonical form.
        assertThat(jdbc.queryForMap("SELECT email, email_canonical FROM accounts")).containsEntry("email", "dr.sam+trial@gmail.com")
                .containsEntry("email_canonical", "drsam@gmail.com");
        // A different mailbox is still welcome.
        assertThat(register("drsam2@gmail.com", null).getResponse().getStatus()).isEqualTo(201);
    }

    @Test
    void theTagIsRemovedOnEveryDomainButDotsOnlyOnGmail() throws Exception {
        assertThat(register("owner+clinic@example.test", null).getResponse().getStatus()).isEqualTo(201);
        assertThat(register("owner@example.test", null).getResponse().getStatus()).as("the +tag is not a different person").isEqualTo(409);
        assertThat(register("OWNER+other@Example.Test", null).getResponse().getStatus()).isEqualTo(409);
        assertThat(register("own.er@example.test", null).getResponse().getStatus()).as("dots matter outside Gmail").isEqualTo(201);
        assertThat(register("owner+clinic@other.test", null).getResponse().getStatus()).as("another domain is another mailbox").isEqualTo(201);
    }

    @Test
    void aPhoneInAnySpellingThatHasAnAccountIsRefusedWithPhoneTaken() throws Exception {
        assertThat(register(null, "0944000101").getResponse().getStatus()).isEqualTo(201);
        for (String spelling : List.of("+963944000101", "00963 944 000 101", "944-000-101", "0944 000 101", "+٩٦٣٩٤٤٠٠٠١٠١", "٠٩٤٤٠٠٠١٠١",
                "+963 944.000.101")) {
            MvcResult refused = register("someone-" + Math.abs(spelling.hashCode()) + "@example.test", spelling);
            assertThat(refused.getResponse().getStatus()).as(spelling).isEqualTo(409);
            assertThat(json.readTree(refused.getResponse().getContentAsString(StandardCharsets.UTF_8)).path("code").asString())
                    .as(spelling).isEqualTo("PHONE_TAKEN");
        }
        assertThat(count("clinics")).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT phone FROM accounts", String.class)).isEqualTo("+963944000101");
    }

    @Test
    void aStoppedClinicsDoctorCannotStartAFreshTrialWithAnAliasOrTheSamePhoneInAnyLicenceState() throws Exception {
        for (LicenseStatus state : List.of(LicenseStatus.SUSPENDED, LicenseStatus.REVOKED, LicenseStatus.EXPIRED)) {
            String tag = state.name().toLowerCase();
            String email = "Stopped." + tag + "@gmail.com";
            String phone = TestAccounts.phone("stopped-" + tag);
            MvcResult first = register(email, phone);
            assertThat(first.getResponse().getStatus()).isEqualTo(201);
            String clinic = json.readTree(first.getResponse().getContentAsString(StandardCharsets.UTF_8)).path("clinic").path("id").asString();
            licenses.apply(clinic, new LicenseService.Change(state, null, null, Instant.now().minus(Duration.ofDays(400)), null, "stopped"),
                    "test");

            assertThat(register("stopped" + tag + "+again@gmail.com", TestAccounts.phone("another-" + tag)).getResponse().getStatus())
                    .as(state + ": the same mailbox under another spelling").isEqualTo(409);
            MvcResult samePhone = register("brand-new-" + tag + "@example.test", "+963" + phone.substring(1));
            assertThat(samePhone.getResponse().getStatus()).as(state + ": the same phone under another spelling").isEqualTo(409);
            assertThat(json.readTree(samePhone.getResponse().getContentAsString(StandardCharsets.UTF_8)).path("code").asString())
                    .isEqualTo("PHONE_TAKEN");
        }
        assertThat(count("clinics")).as("no second clinic, and so no second trial, was created").isEqualTo(3);
        assertThat(count("clinic_license WHERE status = 'TRIAL'")).isZero();
    }

    @Test
    void signingInStillUsesTheAddressAsTypedAndAnAliasNeverSignsIn() throws Exception {
        assertThat(register("Dr.Sam+trial@Gmail.com", null).getResponse().getStatus()).isEqualTo(201);
        assertThat(signIn("dr.sam+trial@gmail.com")).isEqualTo(204);
        assertThat(signIn("Dr.Sam+Trial@GMAIL.com")).as("case does not matter, as before").isEqualTo(204);
        assertThat(signIn("drsam@gmail.com")).as("the canonical form identifies, it does not authenticate").isEqualTo(401);
    }

    private int signIn(String identifier) throws Exception {
        return mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", identifier).param("password", PIN))
                .andReturn().getResponse().getStatus();
    }

    private MvcResult register(String email, String phone) throws Exception {
        var body = new LinkedHashMap<String, Object>();
        if (email != null) body.put("email", email);
        if (phone != null) body.put("phone", phone);
        body.put("name", "الدكتورة تجريبية");
        body.put("password", PIN);
        body.put("clinicName", "عيادة تجريبية");
        body.put("timezone", "Asia/Damascus");
        return mvc.perform(post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.copyOf(body)))).andReturn();
    }

    private long count(String tableAndFilter) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + tableAndFilter, Long.class);
    }
}
