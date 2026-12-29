package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.nio.charset.StandardCharsets;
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
import com.clinics.identity.RegistrationService;
import tools.jackson.databind.ObjectMapper;

/**
 * Public registration switched off by the one setting that closes it (it is open by default since D81).
 * The Content-Security-Policy is relaxed by property to show that it needs no rebuild.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=false",
        "clinics.security.content-security-policy=default-src 'none'"})
@AutoConfigureMockMvc
class ClosedRegistrationIntegrationTest {
    private static final String PASSWORD = TestAccounts.DOCTOR_PIN;

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;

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
    void registrationAnswers403RegistrationClosedBeforeAnyWorkAndCreatesNothing() throws Exception {
        byte[] valid = json.writeValueAsBytes(Map.of("name", "الدكتورة تجريبية", "email", "closed@example.test", "password", PASSWORD,
                "clinicName", "عيادة", "timezone", "Asia/Damascus"));
        var requests = List.of(
                // With a token, without one, with a body that would fail validation, and with no body at all.
                post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON).content(valid),
                post("/api/auth/register").contentType(MediaType.APPLICATION_JSON).content(valid),
                post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON).content("{\"email\":1}"),
                post("/api/auth/register").with(csrf()));
        for (var request : requests) {
            MvcResult result = mvc.perform(request).andReturn();
            assertThat(result.getResponse().getStatus()).isEqualTo(403);
            assertThat(result.getResponse().getContentType()).contains("application/problem+json");
            assertThat(json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8)).path("code").asString())
                    .isEqualTo("REGISTRATION_CLOSED");
            assertThat(json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8))
                    .path("supportWhatsapp").asString()).startsWith("+");
        }
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM accounts", Long.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM clinics", Long.class)).isZero();
    }

    @Test
    void theCsrfEndpointAndSigningInStayOpenAndTheServiceStillCreatesClinics() throws Exception {
        assertThat(mvc.perform(get("/api/auth/csrf")).andReturn().getResponse().getStatus()).isEqualTo(200);
        // What the super admin will call: the service is not behind the public route.
        registrations.register(new RegistrationService.Registration("created@example.test", PASSWORD, "عيادة", "Asia/Damascus",
                "الدكتورة تجريبية"));
        MvcResult login = mvc.perform(post("/api/auth/login").with(csrf()).param("email", "created@example.test")
                .param("password", PASSWORD)).andReturn();
        assertThat(login.getResponse().getStatus()).isEqualTo(204);
        assertThat(mvc.perform(get("/api/auth/me").session((org.springframework.mock.web.MockHttpSession)
                login.getRequest().getSession(false))).andReturn().getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void theContentSecurityPolicyComesFromTheProperty() throws Exception {
        for (var request : List.of(get("/api/auth/csrf"), get("/api/health"),
                post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON).content("{}"))) {
            assertThat(mvc.perform(request).andReturn().getResponse().getHeader("Content-Security-Policy"))
                    .isEqualTo("default-src 'none'");
        }
    }
}
