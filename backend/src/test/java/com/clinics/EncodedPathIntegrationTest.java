package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;

import java.net.CookieManager;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import com.clinics.identity.RegistrationService;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.LicenseStatus;
import tools.jackson.databind.ObjectMapper;

/**
 * Over a real HTTP connection, because only a real servlet container decodes the path the way an attacker's request
 * is decoded: {@code /%61pi/patients} is {@code /api/patients} to the container and to Spring MVC, but its raw text does
 * not start with {@code /api/}. The licence, membership, sign-in-throttle and registration filters once decided on the
 * raw text, so the encoded spelling skipped all four. MockMvc does not decode the path, so it cannot show this.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
class EncodedPathIntegrationTest {
    private static final String PIN = TestAccounts.DOCTOR_PIN;

    @LocalServerPort int port;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired LicenseService licenses;
    @Autowired ObjectMapper json;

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
    void aStoppedClinicGetsNoDataWhateverWayThePathIsSpelled() throws Exception {
        String email = "stopped@example.test";
        var clinic = registrations.register(new RegistrationService.Registration(email, PIN, "عيادة", "Asia/Damascus", "الدكتورة"));
        licenses.apply(clinic.clinic().id(), new LicenseService.Change(LicenseStatus.SUSPENDED, null, null, null, null, "stopped"), "test");
        Browser browser = new Browser();
        assertThat(browser.signIn("/api/auth/login", email, PIN)).as("sign-in stays open for a stopped clinic").isEqualTo(204);

        assertThat(browser.get("/api/patients").statusCode()).as("the plain spelling is refused by the licence").isEqualTo(403);
        for (String spelling : List.of("/%61pi/patients", "/a%70i/patients", "/api/%70atients", "/%61pi/sync/snapshot",
                "/%41pi/patients")) {
            HttpResponse<String> answer = browser.get(spelling);
            assertThat(answer.statusCode()).as(spelling).isNotEqualTo(200);
            assertThat(answer.body()).as(spelling).doesNotContain("\"items\"");
        }
        assertThat(browser.get("/%61pi/patients").statusCode()).as("an encoded API path is refused outright").isEqualTo(400);
    }

    @Test
    void anEncodedSignInPathDoesNotEscapeTheLockAfterFiveFailures() throws Exception {
        String email = "locked@example.test";
        registrations.register(new RegistrationService.Registration(email, PIN, "عيادة", "Asia/Damascus", "الدكتورة"));
        for (int attempt = 0; attempt < 5; attempt++) {
            assertThat(new Browser().signIn("/api/auth/login", email, "11223344")).isEqualTo(401);
        }
        assertThat(new Browser().signIn("/api/auth/login", email, PIN)).as("locked: the right PIN is not even tried").isEqualTo(429);
        assertThat(new Browser().signIn("/%61pi/auth/login", email, PIN)).as("the encoded spelling must not skip the lock")
                .isNotEqualTo(204);
    }

    @Test
    void anEncodedRegistrationPathNeverReachesTheRegistrationRoute() throws Exception {
        Browser browser = new Browser();
        HttpResponse<String> answer = browser.postJson("/%61pi/auth/register", "{}");
        assertThat(answer.statusCode()).isEqualTo(400);
    }

    @Test
    void anOrdinaryPathStillWorksAndAQueryMayStillBeEncoded() throws Exception {
        String email = "plain@example.test";
        registrations.register(new RegistrationService.Registration(email, PIN, "عيادة", "Asia/Damascus", "الدكتورة"));
        Browser browser = new Browser();
        assertThat(browser.signIn("/api/auth/login", email, PIN)).isEqualTo(204);
        assertThat(browser.get("/api/patients?q=" + URLEncoder.encode("فلان", StandardCharsets.UTF_8)).statusCode()).isEqualTo(200);
        assertThat(browser.get("/api/auth/me").statusCode()).isEqualTo(200);
    }

    /** One cookie jar and the CSRF header of a browser. */
    private final class Browser {
        private final HttpClient client = HttpClient.newBuilder().cookieHandler(new CookieManager()).build();

        HttpResponse<String> get(String path) throws Exception {
            return client.send(HttpRequest.newBuilder(URI.create("http://localhost:" + port + path)).GET().build(),
                    HttpResponse.BodyHandlers.ofString());
        }

        private String csrf() throws Exception {
            return json.readTree(get("/api/auth/csrf").body()).path("token").asString();
        }

        HttpResponse<String> postJson(String path, String body) throws Exception {
            return client.send(HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                    .header("X-CSRF-TOKEN", csrf()).header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(body)).build(), HttpResponse.BodyHandlers.ofString());
        }

        int signIn(String path, String identifier, String password) throws Exception {
            String form = "identifier=" + URLEncoder.encode(identifier, StandardCharsets.UTF_8) + "&password="
                    + URLEncoder.encode(password, StandardCharsets.UTF_8);
            return client.send(HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                    .header("X-CSRF-TOKEN", csrf()).header("Content-Type", "application/x-www-form-urlencoded")
                    .POST(HttpRequest.BodyPublishers.ofString(form)).build(), HttpResponse.BodyHandlers.ofString()).statusCode();
        }
    }
}
