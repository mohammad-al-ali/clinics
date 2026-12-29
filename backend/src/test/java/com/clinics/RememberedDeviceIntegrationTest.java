package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import jakarta.servlet.http.Cookie;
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

/** D106 on real MySQL: a remembered device comes back without the code only while that is still allowed. */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class RememberedDeviceIntegrationTest {
    private static final String PIN = TestAccounts.DOCTOR_PIN;
    private static final String PHONE = "+963933456789";

    @Autowired MockMvc mvc;
    @Autowired JdbcTemplate jdbc;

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
    void theDeviceComesBackUntilItWasLeftTooLongOrTheCodeChangedOrItIsForgotten() throws Exception {
        expect(201, post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"phone\":\"" + PHONE + "\",\"password\":\"" + PIN + "\",\"name\":\"طبيب تجريبي\","
                        + "\"clinicName\":\"عيادة تجريبية\",\"timezone\":\"Asia/Damascus\"}"));
        Cookie device = remember(15);
        assertThat(device.isHttpOnly()).isTrue();
        assertThat(device.getPath()).isEqualTo("/api/auth");
        assertThat(jdbc.queryForObject("SELECT token_hash FROM remembered_logins", String.class))
                .as("only the digest is stored").isNotEqualTo(device.getValue());

        MvcResult resumed = expect(204, post("/api/auth/resume").with(csrf()).cookie(device));
        expect(200, get("/api/auth/me").session((MockHttpSession) resumed.getRequest().getSession(false)));

        // Left longer than chosen: refused, and the row is gone.
        jdbc.update("UPDATE remembered_logins SET last_used_at = last_used_at - INTERVAL 16 MINUTE");
        expect(401, post("/api/auth/resume").with(csrf()).cookie(device));
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM remembered_logins", Integer.class)).isZero();

        // Thirty days at most, however long it may be left.
        Cookie month = remember(43_200);
        jdbc.update("UPDATE remembered_logins SET expires_at = UTC_TIMESTAMP(6) - INTERVAL 1 SECOND");
        expect(401, post("/api/auth/resume").with(csrf()).cookie(month));

        // Another hash of the password, as a changed or reset code leaves, ends it.
        Cookie changed = remember(60);
        jdbc.update("UPDATE accounts SET password_hash = CONCAT(password_hash, ' ')");
        expect(401, post("/api/auth/resume").with(csrf()).cookie(changed));
        jdbc.update("UPDATE accounts SET password_hash = TRIM(password_hash)");

        Cookie forgotten = remember(60);
        expect(204, delete("/api/auth/remember").with(csrf()).cookie(forgotten));
        expect(401, post("/api/auth/resume").with(csrf()).cookie(forgotten));

        expect(401, post("/api/auth/resume").with(csrf()));
        expect(400, post("/api/auth/remember").session(signIn()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"idleMinutes\":525600}"));
    }

    private Cookie remember(int idleMinutes) throws Exception {
        return expect(204, post("/api/auth/remember").session(signIn()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"idleMinutes\":" + idleMinutes + "}")).getResponse().getCookie("clinics_remember");
    }

    private MockHttpSession signIn() throws Exception {
        return (MockHttpSession) expect(204, post("/api/auth/login").with(csrf()).param("identifier", PHONE)
                .param("password", PIN)).getRequest().getSession(false);
    }

    private MvcResult expect(int status, RequestBuilder request) throws Exception {
        MvcResult result = mvc.perform(request).andReturn();
        assertThat(result.getResponse().getStatus())
                .as(result.getRequest().getMethod() + " " + result.getRequest().getRequestURI()).isEqualTo(status);
        return result;
    }
}
