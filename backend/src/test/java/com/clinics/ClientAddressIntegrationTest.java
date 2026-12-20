package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;

import java.net.CookieManager;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import tools.jackson.databind.ObjectMapper;

/**
 * Which address the per-address sign-in lock and registration limit count (L4 of the audit). The application runs with
 * {@code server.forward-headers-strategy=framework}, so {@code getRemoteAddr()} is whatever {@code X-Forwarded-For}
 * says, from whoever can reach the application. This records that behaviour as it is, so the deployment note in
 * backend/README.md ("only through the proxy, which must replace the header") rests on a test and not on memory.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
class ClientAddressIntegrationTest {
    @LocalServerPort int port;
    @Autowired JdbcTemplate jdbc;
    @Autowired ObjectMapper json;

    @BeforeEach
    void clear() {
        assertThat(jdbc.queryForObject("SELECT DATABASE()", String.class)).startsWith("clinics_test_");
        jdbc.update("DELETE FROM login_throttle");
    }

    @Test
    void theAddressTheLockCountsIsTheForwardedOneAndNotThePeer() throws Exception {
        failedSignIn("203.0.113.9");
        assertThat(ipKeys()).as("one failure counted against the forwarded address").containsExactly(digest("203.0.113.9"));
        assertThat(ipKeys()).as("not against the proxy's own address").doesNotContain(digest("127.0.0.1"));
    }

    @Test
    void withoutTheHeaderThePeerAddressIsCounted() throws Exception {
        failedSignIn(null);
        assertThat(ipKeys()).containsAnyOf(digest("127.0.0.1"), digest("0:0:0:0:0:0:0:1"));
    }

    @Test
    void whichElementOfAChainIsTaken() throws Exception {
        failedSignIn("198.51.100.7, 203.0.113.9");
        List<String> keys = ipKeys();
        // A proxy that appends the peer to what the client sent makes the left element the client's own choice; the
        // deployment note therefore requires a proxy that replaces the header (Caddy does so for an untrusted peer).
        assertThat(keys).hasSize(1);
        assertThat(keys.get(0)).isIn(digest("198.51.100.7"), digest("203.0.113.9"));
        System.out.println("FORWARDED-CHAIN-TAKES " + (keys.get(0).equals(digest("198.51.100.7")) ? "LEFT" : "RIGHT"));
    }

    private void failedSignIn(String forwardedFor) throws Exception {
        HttpClient client = HttpClient.newBuilder().cookieHandler(new CookieManager()).build();
        String base = "http://localhost:" + port;
        String token = json.readTree(client.send(HttpRequest.newBuilder(URI.create(base + "/api/auth/csrf")).build(),
                HttpResponse.BodyHandlers.ofString()).body()).path("token").asString();
        var request = HttpRequest.newBuilder(URI.create(base + "/api/auth/login")).header("X-CSRF-TOKEN", token)
                .header("Content-Type", "application/x-www-form-urlencoded");
        if (forwardedFor != null) request.header("X-Forwarded-For", forwardedFor);
        int status = client.send(request.POST(HttpRequest.BodyPublishers.ofString("identifier=nobody%40example.test&password=11223344"))
                .build(), HttpResponse.BodyHandlers.ofString()).statusCode();
        assertThat(status).isEqualTo(401);
    }

    private List<String> ipKeys() {
        return jdbc.queryForList("SELECT key_hash FROM login_throttle WHERE kind = 'IP'", String.class);
    }

    private static String digest(String value) throws Exception {
        return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8)));
    }
}
