package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import tools.jackson.databind.JsonNode;

/**
 * CI registers a release as STAGED with the release token (docs/RELEASES.md, "Registering a release from CI"), on real MySQL.
 * What matters: the token is the only way in and guessing is limited, a repeated run changes nothing, a release that exists
 * is never altered, the route works during maintenance and under a mandatory policy, CSRF stays on for everything else, and
 * the audit names the token as the actor.
 */
@TestPropertySource(properties = "clinics.updates.release-token-sha256=" + ReleaseTokenGateTest.HASH)
class ReleaseRegistrationIntegrationTest extends ReleaseTestBase {
    static final String TOKEN = ReleaseTokenGateTest.TOKEN;
    static final String APK = "https://github.com/example/clinics/releases/download/v60/clinics-60.apk";

    private Map<String, Object> release(int build, String sha) {
        Map<String, Object> body = new HashMap<>();
        body.put("app", "DOCTOR");
        body.put("build", build);
        body.put("versionName", "1.4." + build);
        body.put("apkUrl", APK);
        body.put("sha256", sha);
        body.put("sizeBytes", 21345678);
        body.put("notesAr", "تحسينات عامة");
        return body;
    }

    private MockHttpServletRequestBuilder ci(Object body, String token, RequestPostProcessor address) {
        MockHttpServletRequestBuilder request = post("/api/app/releases");
        if (token != null) request = request.header("X-Release-Token", token);
        return jsonBody(request, body).with(address);
    }

    private MvcResult send(Object body, String token) throws Exception {
        return mvc.perform(ci(body, token, from())).andReturn();
    }

    private long releases() {
        return jdbc.queryForObject("SELECT COUNT(*) FROM app_release", Long.class);
    }

    private long registrations() {
        return jdbc.queryForObject("SELECT COUNT(*) FROM admin_audit WHERE action = 'RELEASE_REGISTERED'", Long.class);
    }

    // ---- the token ----

    @Test
    void aMissingWrongOrMisplacedTokenIsRefusedWithNoDetailAndRegistersNothing() throws Exception {
        Map<String, Object> body = release(60, "cd".repeat(32));
        List<MvcResult> refused = List.of(
                send(body, null),
                send(body, ""),
                send(body, "wrong"),
                send(body, TOKEN + "x"),
                send(body, TOKEN.toUpperCase()),
                send(body, ReleaseTokenGateTest.HASH),
                mvc.perform(jsonBody(post("/api/app/releases").header("Authorization", "Bearer " + TOKEN), body).with(from())).andReturn(),
                mvc.perform(jsonBody(post("/api/app/releases").header("X-Release-Authorization", TOKEN), body).with(from())).andReturn(),
                mvc.perform(jsonBody(authed(post("/api/app/releases"), token), body).with(from())).andReturn(),
                mvc.perform(post("/api/app/releases").queryParam("token", TOKEN).contentType("application/json")
                        .content(json.writeValueAsBytes(body)).with(from())).andReturn());
        for (MvcResult result : refused) {
            assertThat(result.getResponse().getStatus()).isEqualTo(401);
            JsonNode problem = body(result);
            assertThat(problem.propertyNames()).as("no detail").containsExactlyInAnyOrder("type", "status", "code");
            assertThat(problem.path("code").asString()).isEqualTo("UNAUTHORIZED");
            assertThat(result.getResponse().getHeader("Set-Cookie")).isNull();
        }
        assertThat(releases()).isZero();
        assertThat(registrations()).isZero();
    }

    @Test
    void theTokenIsCheckedBeforeTheBodyIsRead() throws Exception {
        MvcResult result = mvc.perform(post("/api/app/releases").header("X-Release-Token", "wrong")
                .contentType("application/json").content("{ not json").with(from())).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(401);
        MvcResult large = mvc.perform(post("/api/app/releases").header("X-Release-Token", "wrong")
                .contentType("application/json").content("x".repeat(40_000)).with(from())).andReturn();
        assertThat(large.getResponse().getStatus()).isEqualTo(401);
    }

    @Test
    void tenWrongTokensInAMinuteLockThatAddressEvenForTheRightTokenAndNobodyElse() throws Exception {
        RequestPostProcessor guesser = request -> {
            request.setRemoteAddr("10.77.0.1");
            return request;
        };
        Map<String, Object> body = release(61, "ef".repeat(32));
        for (int i = 0; i < 10; i++) {
            assertThat(mvc.perform(ci(body, "guess-" + i, guesser)).andReturn().getResponse().getStatus()).as("guess %d", i).isEqualTo(401);
        }
        MvcResult locked = mvc.perform(ci(body, TOKEN, guesser)).andReturn();
        assertThat(locked.getResponse().getStatus()).isEqualTo(429);
        assertThat(codeOf(locked)).isEqualTo("RATE_LIMITED");
        assertThat(locked.getResponse().getHeader("Retry-After")).isEqualTo("60");
        assertThat(releases()).isZero();
        assertThat(send(body, TOKEN).getResponse().getStatus()).as("another address with the right token").isEqualTo(201);
    }

    // ---- registering ----

    @Test
    void theRightTokenRegistersAStagedReleaseThatTheAdminAppSeesAndNoAppIsOffered() throws Exception {
        seed(55, "PUBLISHED");
        MvcResult created = send(release(60, "AB".repeat(32)), TOKEN);
        assertThat(created.getResponse().getStatus()).isEqualTo(201);
        JsonNode answer = body(created);
        assertThat(answer.propertyNames()).containsExactlyInAnyOrder("app", "build", "status");
        assertThat(answer.path("app").asString()).isEqualTo("DOCTOR");
        assertThat(answer.path("build").asInt()).isEqualTo(60);
        assertThat(answer.path("status").asString()).isEqualTo("STAGED");
        assertThat(created.getResponse().getHeader("Set-Cookie")).as("no session").isNull();

        JsonNode listing = body(expect(200, authed(get("/admin/api/releases?app=DOCTOR"), token).with(from())));
        JsonNode row = null;
        for (JsonNode candidate : listing.path("releases")) if (candidate.path("build").asInt() == 60) row = candidate;
        assertThat(row).isNotNull();
        assertThat(row.path("status").asString()).isEqualTo("STAGED");
        assertThat(row.path("requirement").asString()).isEqualTo("OPTIONAL");
        assertThat(row.path("rolloutPercent").asInt()).isEqualTo(100);
        assertThat(row.path("versionName").asString()).isEqualTo("1.4.60");
        assertThat(row.path("apkUrl").asString()).isEqualTo(APK);
        assertThat(row.path("sha256").asString()).as("stored in lower case").isEqualTo("ab".repeat(32));
        assertThat(row.path("sizeBytes").asLong()).isEqualTo(21345678L);
        assertThat(row.path("notesAr").asString()).isEqualTo("تحسينات عامة");
        assertThat(row.path("publishedAt").isNull()).isTrue();

        JsonNode current = policy("app=DOCTOR&build=55");
        assertThat(current.path("state").asString()).as("a staged release is offered to nobody").isEqualTo("CURRENT");
        assertThat(current.path("latest").path("build").asInt()).as("latest is still the published one, not 60").isEqualTo(55);
    }

    @Test
    void theAppFieldPicksTheAppAndNotesAreOptional() throws Exception {
        Map<String, Object> body = release(7, "12".repeat(32));
        body.put("app", "ADMIN");
        body.remove("notesAr");
        MvcResult created = send(body, TOKEN);
        assertThat(created.getResponse().getStatus()).isEqualTo(201);
        assertThat(body(created).path("app").asString()).isEqualTo("ADMIN");
        assertThat(jdbc.queryForObject("SELECT notes_ar FROM app_release WHERE app = 'ADMIN' AND build = 7", String.class)).isNull();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM app_release WHERE app = 'DOCTOR'", Integer.class)).isZero();
    }

    @Test
    void aRepeatWithTheSameHashChangesNothingAndADifferentHashIsRefused() throws Exception {
        assertThat(send(release(60, "ab".repeat(32)), TOKEN).getResponse().getStatus()).isEqualTo(201);
        long registeredOnce = registrations();
        Map<String, Object> before = jdbc.queryForMap("SELECT * FROM app_release WHERE app = 'DOCTOR' AND build = 60");
        long chain = jdbc.queryForObject("SELECT COUNT(*) FROM admin_audit", Long.class);

        // The same hash in capitals and other text fields: it is the same release as far as CI is concerned.
        Map<String, Object> again = release(60, "AB".repeat(32));
        again.put("notesAr", "نص آخر");
        again.put("apkUrl", "https://github.com/example/clinics/releases/download/v60/other.apk");
        MvcResult repeated = send(again, TOKEN);
        assertThat(repeated.getResponse().getStatus()).isEqualTo(200);
        assertThat(body(repeated).path("status").asString()).isEqualTo("STAGED");
        assertThat(body(repeated).path("build").asInt()).isEqualTo(60);
        assertThat(jdbc.queryForMap("SELECT * FROM app_release WHERE app = 'DOCTOR' AND build = 60")).isEqualTo(before);

        MvcResult other = send(release(60, "cd".repeat(32)), TOKEN);
        assertThat(other.getResponse().getStatus()).isEqualTo(409);
        assertThat(codeOf(other)).isEqualTo("RELEASE_EXISTS");
        assertThat(jdbc.queryForMap("SELECT * FROM app_release WHERE app = 'DOCTOR' AND build = 60")).isEqualTo(before);

        assertThat(registrations()).isEqualTo(registeredOnce);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_audit", Long.class)).isEqualTo(chain);
        assertThat(releases()).isEqualTo(1);
    }

    @Test
    void itCanNeverAlterAReleaseThatIsNotStaged() throws Exception {
        seed("DOCTOR", 70, "PUBLISHED", "MANDATORY", java.time.Instant.now().plusSeconds(86_400), 40);
        seed(71, "PAUSED");
        seed(72, "REVOKED");
        for (int build : new int[] {70, 71, 72}) {
            String status = jdbc.queryForObject("SELECT status FROM app_release WHERE build = ?", String.class, build);
            Map<String, Object> before = jdbc.queryForMap("SELECT * FROM app_release WHERE build = ?", build);
            // seed() wrote this hash, so a repeat is the same release: returned as it is, with its real status.
            MvcResult same = send(release(build, "ab".repeat(32)), TOKEN);
            assertThat(same.getResponse().getStatus()).isEqualTo(200);
            assertThat(body(same).path("status").asString()).isEqualTo(status);
            MvcResult different = send(release(build, "ff".repeat(32)), TOKEN);
            assertThat(different.getResponse().getStatus()).isEqualTo(409);
            assertThat(codeOf(different)).isEqualTo("RELEASE_EXISTS");
            assertThat(jdbc.queryForMap("SELECT * FROM app_release WHERE build = ?", build)).as("build %d", build).isEqualTo(before);
        }
        assertThat(registrations()).isZero();
    }

    @Test
    void itWorksDuringMaintenanceAndWhileEveryOlderBuildMustUpdate() throws Exception {
        seed(50, "PUBLISHED");
        minBuild("DOCTOR", 50);
        jdbc.update("UPDATE app_policy SET maintenance_message = 'صيانة', maintenance_until = UTC_TIMESTAMP(6) + INTERVAL 1 HOUR WHERE app = 'DOCTOR'");
        changed();
        assertThat(mvc.perform(get("/api/patients").header("X-Clinics-Build", "3").with(from())).andReturn().getResponse().getStatus())
                .as("the filter is on for other routes").isEqualTo(503);

        MvcResult during = mvc.perform(ci(release(60, "ab".repeat(32)), TOKEN, from()).header("X-Clinics-Build", "3")).andReturn();
        assertThat(during.getResponse().getStatus()).as(during.getResponse().getContentAsString()).isEqualTo(201);

        jdbc.update("UPDATE app_policy SET maintenance_message = NULL, maintenance_until = NULL WHERE app = 'DOCTOR'");
        changed();
        assertThat(mvc.perform(get("/api/patients").header("X-Clinics-Build", "3").with(from())).andReturn().getResponse().getStatus())
                .as("build 3 is below the minimum").isEqualTo(426);
        MvcResult mandatory = mvc.perform(ci(release(61, "cd".repeat(32)), TOKEN, from()).header("X-Clinics-Build", "3")
                .header("X-Clinics-App", "DOCTOR").header("X-Clinics-Install", "7f1d1f6e-8d86-4a32-9d9c-5f4d3b9d4a11")).andReturn();
        assertThat(mandatory.getResponse().getStatus()).isEqualTo(201);
        assertThat(releases()).isEqualTo(3);
    }

    @Test
    void registeringAStagedReleaseDoesNotChangeWhatTheAppIsToldEvenThroughTheCachedPolicy() throws Exception {
        seed(50, "PUBLISHED");
        assertThat(policy("app=DOCTOR&build=40").path("latest").path("build").asInt()).isEqualTo(50);
        assertThat(send(release(99, "ab".repeat(32)), TOKEN).getResponse().getStatus()).isEqualTo(201);
        assertThat(policy("app=DOCTOR&build=40").path("latest").path("build").asInt()).isEqualTo(50);
        assertThat(policy("app=DOCTOR&build=99").path("state").asString()).isEqualTo("CURRENT");
    }

    // ---- CSRF and sessions ----

    @Test
    void csrfIsOffForThisRouteAndMethodOnlyAndOtherRoutesKeepIt() throws Exception {
        assertThat(send(release(60, "ab".repeat(32)), TOKEN).getResponse().getStatus()).as("no CSRF token needed").isEqualTo(201);

        // Another method on the same path is not exempt: PUT and DELETE meet the clinics' chain and its CSRF check.
        assertThat(mvc.perform(jsonBody(put("/api/app/releases").header("X-Release-Token", TOKEN), release(61, "ab".repeat(32))).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(403);
        // A path under it, or with a trailing slash, is not this route.
        assertThat(mvc.perform(jsonBody(post("/api/app/releases/").header("X-Release-Token", TOKEN), release(62, "ab".repeat(32))).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(403);
        assertThat(mvc.perform(jsonBody(post("/api/app/releases/DOCTOR").header("X-Release-Token", TOKEN), release(63, "ab".repeat(32))).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(403);
        // The usual protected writes still need the token and the session.
        assertThat(mvc.perform(jsonBody(post("/api/patients"), Map.of("name", "x")).with(from())).andReturn().getResponse().getStatus()).isEqualTo(403);
        assertThat(mvc.perform(post("/api/auth/logout").with(from())).andReturn().getResponse().getStatus()).isEqualTo(403);
        assertThat(mvc.perform(jsonBody(post("/api/auth/login"), Map.of("identifier", "x", "password", "y")).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(403);
        // The same writes with a CSRF token, and no session, are refused for the missing session instead.
        assertThat(mvc.perform(jsonBody(post("/api/patients"), Map.of("name", "x")).with(csrf()).with(from())).andReturn().getResponse().getStatus())
                .isEqualTo(401);
        assertThat(releases()).isEqualTo(1);
    }

    @Test
    void aClinicSessionCannotUseTheRouteAndTheTokenOpensNoClinicRoute() throws Exception {
        Clinic clinic = register();
        MvcResult asDoctor = mvc.perform(ci(release(60, "ab".repeat(32)), null, from()).session(clinic.doctor())).andReturn();
        assertThat(asDoctor.getResponse().getStatus()).as("a signed-in doctor is not the token").isEqualTo(401);
        MvcResult tokenOnClinicRoute = mvc.perform(get("/api/patients").header("X-Release-Token", TOKEN).with(from())).andReturn();
        assertThat(tokenOnClinicRoute.getResponse().getStatus()).isEqualTo(401);
        MvcResult tokenOnAdminRoute = mvc.perform(get("/admin/api/releases").header("X-Release-Token", TOKEN).with(from())).andReturn();
        assertThat(tokenOnAdminRoute.getResponse().getStatus()).isEqualTo(401);
        MvcResult tokenPublishes = mvc.perform(jsonBody(post("/admin/api/releases/DOCTOR/60/publish").header("X-Release-Token", TOKEN), Map.of()).with(from())).andReturn();
        assertThat(tokenPublishes.getResponse().getStatus()).isEqualTo(401);
        assertThat(releases()).isZero();
    }

    // ---- bodies ----

    @Test
    void invalidBodiesAreRefusedWithoutDetailsOfTheirValuesAndRegisterNothing() throws Exception {
        List<Map<String, Object>> bad = new java.util.ArrayList<>();
        Map<String, Object> m;
        m = release(60, "ab".repeat(32)); m.put("apkUrl", "http://github.com/example/clinics-60.apk"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("apkUrl", "ftp://github.com/clinics-60.apk"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("apkUrl", "https://user:pass@github.com/clinics-60.apk"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("apkUrl", "https://" + "a".repeat(500) + ".example/x.apk"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("apkUrl", "javascript:alert(1)"); bad.add(m);
        m = release(60, "ab".repeat(31)); bad.add(m);
        m = release(60, "g".repeat(64)); bad.add(m);
        m = release(60, "ab".repeat(33)); bad.add(m);
        m = release(60, ""); bad.add(m);
        m = release(0, "ab".repeat(32)); bad.add(m);
        m = release(-5, "ab".repeat(32)); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("build", "abc"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("build", 3_000_000_000L); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("build", null); bad.add(m);
        m = release(60, "ab".repeat(32)); m.remove("build"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("app", "WATCH"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.remove("app"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("versionName", "1.0 beta!"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("versionName", ""); bad.add(m);
        m = release(60, "ab".repeat(32)); m.remove("versionName"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("sizeBytes", 0); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("sizeBytes", 3_000_000_000L); bad.add(m);
        m = release(60, "ab".repeat(32)); m.remove("sizeBytes"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("notesAr", "ن".repeat(1001)); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("status", "PUBLISHED"); bad.add(m);
        m = release(60, "ab".repeat(32)); m.put("requirement", "MANDATORY"); bad.add(m);
        for (Map<String, Object> body : bad) {
            MvcResult result = send(body, TOKEN);
            assertThat(result.getResponse().getStatus()).as(body.toString()).isEqualTo(400);
            assertThat(codeOf(result)).isEqualTo("VALIDATION_FAILED");
            assertThat(result.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8)).doesNotContain("pass@");
        }
        for (String text : new String[] {"", "{", "[]", "null", "\"x\"", "not json"}) {
            MvcResult result = mvc.perform(post("/api/app/releases").header("X-Release-Token", TOKEN)
                    .contentType("application/json").content(text).with(from())).andReturn();
            assertThat(result.getResponse().getStatus()).as("body '%s'", text).isEqualTo(400);
        }
        assertThat(releases()).isZero();
        assertThat(registrations()).isZero();
    }

    @Test
    void aBodyOverSixteenKilobytesIsRefusedWhateverItClaims() throws Exception {
        Map<String, Object> big = release(60, "ab".repeat(32));
        big.put("notesAr", "a".repeat(20_000));
        MvcResult result = send(big, TOKEN);
        assertThat(result.getResponse().getStatus()).isEqualTo(413);
        assertThat(codeOf(result)).isEqualTo("PAYLOAD_TOO_LARGE");
        // No Content-Length (as a chunked upload): the server still stops reading.
        MockHttpServletRequestBuilder unknownLength = post("/api/app/releases").header("X-Release-Token", TOKEN)
                .contentType("application/json").content(json.writeValueAsBytes(big)).with(from()).with(request -> {
                    request.removeHeader("Content-Length");
                    return request;
                });
        assertThat(mvc.perform(unknownLength).andReturn().getResponse().getStatus()).isEqualTo(413);
        assertThat(releases()).isZero();
        Map<String, Object> fine = release(60, "ab".repeat(32));
        fine.put("notesAr", "ن".repeat(1000));
        assertThat(send(fine, TOKEN).getResponse().getStatus()).as("a full-length note is far below the limit").isEqualTo(201);
    }

    // ---- audit ----

    @Test
    void everyCreatedReleaseIsInTheChainedAuditAsTheReleaseTokenAndNeverTheToken() throws Exception {
        assertThat(send(release(60, "ab".repeat(32)), TOKEN).getResponse().getStatus()).isEqualTo(201);
        expect(201, admin(post("/admin/api/releases"), Map.of("app", "DOCTOR", "build", 61, "versionName", "1.4.61", "apkUrl", APK,
                "sha256", "cd".repeat(32), "sizeBytes", 100)).with(from()));
        assertThat(send(release(62, "ef".repeat(32)), TOKEN).getResponse().getStatus()).isEqualTo(201);
        send(release(60, "ab".repeat(32)), TOKEN);
        send(release(62, "00".repeat(32)), TOKEN);
        send(release(63, "00".repeat(32)), "wrong");

        List<Map<String, Object>> rows = jdbc.queryForList("SELECT admin_id, action, target_type, target_id, details FROM admin_audit "
                + "WHERE action = 'RELEASE_REGISTERED' ORDER BY seq");
        assertThat(rows).hasSize(3);
        assertThat(rows.get(0)).containsEntry("admin_id", "release-token").containsEntry("target_type", "release")
                .containsEntry("target_id", "DOCTOR:60");
        assertThat((String) rows.get(0).get("details")).contains("1.4.60", "STAGED", "21345678").doesNotContain(TOKEN)
                .doesNotContain(ReleaseTokenGateTest.HASH);
        assertThat(rows.get(1).get("admin_id")).as("the administrator's own registration names the administrator")
                .isNotEqualTo("release-token").isNotNull();
        assertThat(rows.get(2)).containsEntry("admin_id", "release-token").containsEntry("target_id", "DOCTOR:62");
        assertThat(audit.verify()).as("the hash chain is intact with a system actor in it").isTrue();
        List<AdminAuditLog.Entry> latest = audit.latest(5);
        assertThat(latest.stream().filter(entry -> "release-token".equals(entry.adminId())).count()).isEqualTo(2);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_audit WHERE details LIKE ? OR target_id LIKE ?", Integer.class,
                "%" + TOKEN + "%", "%" + TOKEN + "%")).isZero();
    }
}
