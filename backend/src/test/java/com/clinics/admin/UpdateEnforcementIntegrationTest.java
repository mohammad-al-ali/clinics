package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import com.clinics.TestAccounts;
import tools.jackson.databind.JsonNode;

/**
 * What the owner's update policy does to real requests, on real MySQL: the public route tells an app what to do, and the
 * server itself refuses a build that must update (426) and every caller during maintenance (503), whatever the app does.
 * The administrator's own routes are never touched, and a request that does not name its build cannot be refused for it.
 */
class UpdateEnforcementIntegrationTest extends ReleaseTestBase {
    private static MockHttpServletRequestBuilder asBuild(MockHttpServletRequestBuilder request, Object build) {
        return request.header("X-Clinics-Build", build);
    }

    private MvcResult protectedRoute(Object build) throws Exception {
        MockHttpServletRequestBuilder request = get("/api/patients").with(from());
        return mvc.perform(build == null ? request : asBuild(request, build)).andReturn();
    }

    private int status(Object build) throws Exception {
        return protectedRoute(build).getResponse().getStatus();
    }

    // ---- the public route ----

    @Test
    void withNoReleasesTheAnswerIsCurrentAndItCarriesNoClinicData() throws Exception {
        Clinic clinic = register();
        jdbc.update("UPDATE clinics SET name = ? WHERE id = ?", "عيادة سرية جداً", clinic.id());
        MvcResult result = expect(200, get("/api/app/policy?app=doctor&build=7").with(from()));
        JsonNode body = body(result);
        assertThat(body.path("state").asString()).isEqualTo("CURRENT");
        assertThat(body.path("reason").isNull()).isTrue();
        assertThat(body.path("latest").isNull()).isTrue();
        assertThat(body.path("maintenance").isNull()).isTrue();
        assertThat(body.path("mandatoryFrom").isNull()).isTrue();
        assertThat(body.path("minBuild").asInt()).isZero();
        assertThat(Instant.parse(body.path("serverTime").asString())).isCloseTo(Instant.now(), org.assertj.core.api.Assertions.within(1, java.time.temporal.ChronoUnit.MINUTES));
        assertThat(body.propertyNames()).containsExactlyInAnyOrder("serverTime", "state", "reason", "minBuild", "mandatoryFrom", "latest", "maintenance");
        String text = result.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        assertThat(text).doesNotContain("عيادة").doesNotContain(clinic.phone()).doesNotContain(clinic.id());
        assertThat(result.getResponse().getHeader("Cache-Control")).contains("no-store");
        assertThat(result.getResponse().getHeader("Set-Cookie")).as("no session is started").isNull();
    }

    @Test
    void theRouteAnswersWhatABuildMustDoFromTheOwnersReleases() throws Exception {
        seed(8, "PUBLISHED");
        seed(10, "PUBLISHED");
        seed(11, "PAUSED");
        seed(12, "STAGED");
        JsonNode optional = policy("app=DOCTOR&build=8");
        assertThat(optional.path("state").asString()).isEqualTo("OPTIONAL");
        JsonNode latest = optional.path("latest");
        assertThat(latest.path("build").asInt()).as("not the paused or the staged one").isEqualTo(10);
        assertThat(latest.propertyNames()).containsExactlyInAnyOrder("build", "versionName", "notesAr", "apkUrl", "sha256", "sizeBytes");
        assertThat(latest.path("apkUrl").asString()).isEqualTo("https://example.test/clinics-10.apk");
        assertThat(latest.path("sha256").asString()).hasSize(64);
        assertThat(latest.path("notesAr").asString()).isEqualTo("ملاحظات الإصدار 10");
        assertThat(policy("app=doctor&build=10").path("state").asString()).isEqualTo("CURRENT");
        assertThat(policy("app=DOCTOR&build=11").path("state").asString()).as("a paused build keeps working").isEqualTo("CURRENT");

        minBuild("DOCTOR", 10);
        JsonNode forced = policy("app=DOCTOR&build=8");
        assertThat(forced.path("state").asString()).isEqualTo("MANDATORY");
        assertThat(forced.path("reason").asString()).isEqualTo("BELOW_MINIMUM");
        assertThat(forced.path("minBuild").asInt()).isEqualTo(10);

        seed("DOCTOR", 20, "PUBLISHED", "MANDATORY", Instant.now().plus(Duration.ofDays(1)), 100);
        minBuild("DOCTOR", 0);
        JsonNode announced = policy("app=DOCTOR&build=10");
        assertThat(announced.path("state").asString()).isEqualTo("OPTIONAL");
        assertThat(announced.path("mandatoryFrom").isNull()).isFalse();
        jdbc.update("UPDATE app_release SET mandatory_from = UTC_TIMESTAMP(6) - INTERVAL 1 MINUTE WHERE build = 20");
        changed();
        JsonNode binding = policy("app=DOCTOR&build=10");
        assertThat(binding.path("state").asString()).isEqualTo("MANDATORY");
        assertThat(binding.path("reason").asString()).isEqualTo("MANDATORY_RELEASE");
        assertThat(policy("app=ADMIN&build=1").path("state").asString()).as("the other app has no releases").isEqualTo("CURRENT");
    }

    @Test
    void aRevokedBuildIsToldToMoveOnOnlyWhenThereIsAReleaseToMoveTo() throws Exception {
        seed(5, "REVOKED");
        JsonNode alone = policy("app=DOCTOR&build=5");
        assertThat(alone.path("state").asString()).as("nowhere to go: not locked out").isEqualTo("CURRENT");
        assertThat(alone.path("reason").asString()).isEqualTo("BUILD_REVOKED");
        seed(6, "PUBLISHED");
        JsonNode moves = policy("app=DOCTOR&build=5");
        assertThat(moves.path("state").asString()).isEqualTo("MANDATORY");
        assertThat(moves.path("reason").asString()).isEqualTo("BUILD_REVOKED");
        assertThat(moves.path("latest").path("build").asInt()).isEqualTo(6);
    }

    @Test
    void aStagedRolloutIsStableForAnInstallAndRaisingItOnlyAddsInstalls() throws Exception {
        seed(5, "PUBLISHED");
        seed("DOCTOR", 9, "PUBLISHED", "OPTIONAL", null, 50);
        List<String> installs = new ArrayList<>();
        for (int n = 0; n < 120; n++) installs.add(UUID.randomUUID().toString());

        List<String> offered = new ArrayList<>();
        for (String install : installs) {
            int build = policy("app=DOCTOR&build=5&installId=" + install).path("latest").path("build").asInt();
            if (build == 9) offered.add(install);
            else assertThat(build).isEqualTo(5);
        }
        assertThat(offered.size()).as("about half of the installs").isBetween(30, 90);
        for (String install : installs.subList(0, 10)) {
            int again = policy("app=DOCTOR&build=5&installId=" + install.toUpperCase()).path("latest").path("build").asInt();
            assertThat(again == 9).as("the same install, in capitals").isEqualTo(offered.contains(install));
        }
        assertThat(policy("app=DOCTOR&build=5").path("latest").path("build").asInt()).as("no install id").isEqualTo(5);
        assertThat(policy("app=DOCTOR&build=5&installId=not-a-uuid").path("latest").path("build").asInt()).as("an invalid one").isEqualTo(5);

        jdbc.update("UPDATE app_release SET rollout_percent = 80 WHERE build = 9");
        changed();
        for (String install : offered) {
            assertThat(policy("app=DOCTOR&build=5&installId=" + install).path("latest").path("build").asInt())
                    .as("an install that had it still has it").isEqualTo(9);
        }
        jdbc.update("UPDATE app_release SET rollout_percent = 0 WHERE build = 9");
        changed();
        for (String install : installs.subList(0, 40)) {
            assertThat(policy("app=DOCTOR&build=5&installId=" + install).path("latest").path("build").asInt()).as("0 percent reaches nobody").isEqualTo(5);
        }
        jdbc.update("UPDATE app_release SET rollout_percent = 100 WHERE build = 9");
        changed();
        assertThat(policy("app=DOCTOR&build=5").path("latest").path("build").asInt()).as("100 percent reaches an install without an id").isEqualTo(9);
    }

    @Test
    void badInputIsRefusedAndTheRouteIsLimitedPerAddress() throws Exception {
        for (String query : List.of("build=5", "app=doctor", "app=TABLET&build=5", "app=DOCTOR&build=abc", "app=DOCTOR&build=-1",
                "app=DOCTOR&build=1.5", "app=DOCTOR&build=99999999999", "app=&build=5")) {
            assertThat(codeOf(expect(400, get("/api/app/policy?" + query).with(from())))).as(query).isEqualTo("VALIDATION_FAILED");
        }
        // The sixty-first call in a minute from one address is refused (a call that falls in the next minute starts a new
        // count, so allow for one rollover); another address is not affected.
        String ip = "203.0.113.77";
        int refusedAt = -1;
        for (int n = 0; n < 125 && refusedAt < 0; n++) {
            MvcResult result = mvc.perform(get("/api/app/policy?app=DOCTOR&build=1").with(request -> {
                request.setRemoteAddr(ip);
                return request;
            })).andReturn();
            if (result.getResponse().getStatus() == 429) {
                refusedAt = n;
                assertThat(codeOf(result)).isEqualTo("RATE_LIMITED");
                assertThat(result.getResponse().getHeader("Retry-After")).isNotNull();
            } else {
                assertThat(result.getResponse().getStatus()).isEqualTo(200);
            }
        }
        assertThat(refusedAt).as("refused after at least sixty answers").isGreaterThanOrEqualTo(60);
        expect(200, get("/api/app/policy?app=DOCTOR&build=1").with(from()));
    }

    @Test
    void theRouteStaysOpenToAClinicWhoseLicenceIsBlocked() throws Exception {
        Clinic clinic = register();
        jdbc.update("UPDATE clinic_license SET status = 'REVOKED' WHERE clinic_id = ?", clinic.id());
        expect(403, get("/api/patients").session(clinic.doctor()));
        expect(200, get("/api/app/policy?app=DOCTOR&build=1").session(clinic.doctor()).with(from()));
    }

    // ---- the refusal ----

    @Test
    void aBuildBelowTheMinimumIsRefusedWithTheUpgradeRequiredBodyBeforeAnythingElse() throws Exception {
        seed(8, "PUBLISHED");
        seed(10, "PUBLISHED");
        minBuild("DOCTOR", 10);

        MvcResult refused = protectedRoute(5);
        assertThat(refused.getResponse().getStatus()).as("before the sign-in check, which would say 401").isEqualTo(426);
        assertThat(refused.getResponse().getContentType()).startsWith("application/problem+json");
        JsonNode body = body(refused);
        assertThat(body.path("code").asString()).isEqualTo("UPGRADE_REQUIRED");
        assertThat(body.path("status").asInt()).isEqualTo(426);
        assertThat(body.path("policy").path("state").asString()).isEqualTo("MANDATORY");
        assertThat(body.path("policy").path("reason").asString()).isEqualTo("BELOW_MINIMUM");
        assertThat(body.path("policy").path("latest").path("build").asInt()).isEqualTo(10);
        assertThat(body.path("policy").path("latest").path("apkUrl").asString()).startsWith("https://");
        assertThat(refused.getResponse().getHeader("Cache-Control")).contains("no-store");

        // The write routes, the sign-in, and the account routes are refused too, with a clinic session or without one.
        Clinic clinic = register();
        expect(426, asBuild(get("/api/auth/me").session(clinic.doctor()), 5));
        expect(426, asBuild(get("/api/auth/csrf"), 5));
        expect(426, asBuild(post("/api/auth/login").with(csrf()).param("identifier", clinic.phone()).param("password", TestAccounts.DOCTOR_PIN), 5));
        expect(426, asBuild(post("/api/patients").session(clinic.doctor()).with(csrf()).contentType("application/json").content("{}"), 5));
        expect(426, asBuild(get("/api/patients").session(clinic.doctor()), "5"));

        // A build that is not below the minimum, or says nothing, is not refused for its build.
        assertThat(status(10)).as("the minimum itself").isEqualTo(401);
        assertThat(status(11)).isEqualTo(401);
        expect(200, asBuild(get("/api/auth/me").session(clinic.doctor()), 10));
    }

    @Test
    void theOnlyRoutesLeftOpenToAnOldBuildAreThePolicyAndTheHealthCheck() throws Exception {
        seed(10, "PUBLISHED");
        minBuild("DOCTOR", 10);
        expect(200, asBuild(get("/api/app/policy?app=DOCTOR&build=5").with(from()), 5));
        expect(200, asBuild(get("/api/health"), 5));
        for (String path : List.of("/api/auth/me", "/api/auth/csrf", "/api/patients", "/api/appointments", "/api/auth/license/activate")) {
            assertThat(mvc.perform(asBuild(get(path), 5)).andReturn().getResponse().getStatus()).as(path).isEqualTo(426);
        }
    }

    @Test
    void aRequestThatDoesNotNameItsBuildCannotBeRefusedForIt() throws Exception {
        seed(10, "PUBLISHED");
        minBuild("DOCTOR", 10);
        assertThat(status(null)).as("no header: web client, old builds, tools").isEqualTo(401);
        for (Object header : List.of("abc", "", " ", "-3", "1.5", "5; 6", "99999999999999", "0x10")) {
            assertThat(status(header)).as("header: [" + header + "]").isEqualTo(401);
        }
        assertThat(status(0)).as("build 0 is a number like any other").isEqualTo(426);
        // A made-up app name falls back to the doctors' app rather than escaping the rule; the other app has its own.
        assertThat(mvc.perform(asBuild(get("/api/patients").with(from()), 5).header("X-Clinics-App", "ADMIN")).andReturn().getResponse().getStatus())
                .as("the admin app's policy has no minimum").isEqualTo(401);
        assertThat(mvc.perform(asBuild(get("/api/patients").with(from()), 5).header("X-Clinics-App", "nonsense")).andReturn().getResponse().getStatus())
                .isEqualTo(426);
    }

    @Test
    void aRevokedBuildIsRefusedOnlyWhenThereIsANewerOneToMoveTo() throws Exception {
        seed(5, "REVOKED");
        assertThat(status(5)).as("nowhere to go").isEqualTo(401);
        seed(6, "PUBLISHED");
        MvcResult refused = protectedRoute(5);
        assertThat(refused.getResponse().getStatus()).isEqualTo(426);
        assertThat(body(refused).path("policy").path("reason").asString()).isEqualTo("BUILD_REVOKED");
        assertThat(status(6)).isEqualTo(401);
        jdbc.update("UPDATE app_release SET status = 'PAUSED' WHERE build = 6");
        changed();
        assertThat(status(5)).as("the newer build was paused: nothing to move to").isEqualTo(401);
    }

    @Test
    void aMandatoryReleaseRefusesOldBuildsOnlyFromItsStartAndOnlyInsideItsRollout() throws Exception {
        seed(5, "PUBLISHED");
        seed("DOCTOR", 9, "PUBLISHED", "MANDATORY", Instant.now().plus(Duration.ofHours(6)), 100);
        assertThat(status(5)).as("announced, not yet binding").isEqualTo(401);
        jdbc.update("UPDATE app_release SET mandatory_from = UTC_TIMESTAMP(6) - INTERVAL 1 SECOND WHERE build = 9");
        changed();
        assertThat(status(5)).isEqualTo(426);
        assertThat(status(9)).isEqualTo(401);

        // In a staged rollout the install header places the install; with none, only a 100 percent release counts.
        jdbc.update("UPDATE app_release SET rollout_percent = 50 WHERE build = 9");
        changed();
        assertThat(status(5)).as("no install header").isEqualTo(401);
        int inside = 0;
        int outside = 0;
        for (int n = 0; n < 60; n++) {
            String install = UUID.randomUUID().toString();
            boolean told = "MANDATORY".equals(policy("app=DOCTOR&build=5&installId=" + install).path("state").asString());
            int enforced = mvc.perform(asBuild(get("/api/patients").with(from()), 5).header("X-Clinics-Install", install)).andReturn().getResponse().getStatus();
            assertThat(enforced).as("the server enforces what the route says").isEqualTo(told ? 426 : 401);
            if (told) inside++; else outside++;
        }
        assertThat(inside).isPositive();
        assertThat(outside).isPositive();
    }

    @Test
    void aChangeByTheAdministratorReachesTheServerAtOnceWhileOneMadeBehindItsBackWaitsForTheCache() throws Exception {
        register();
        int ten = 10;
        expect(201, admin(post("/admin/api/releases"), Map.of("app", "DOCTOR", "build", ten, "versionName", "1.0.10",
                "apkUrl", "https://releases.example.test/clinics-10.apk", "sha256", "ab".repeat(32), "sizeBytes", 1234)));
        expect(200, admin(post("/admin/api/releases/DOCTOR/10/publish"), Map.of()));
        assertThat(status(5)).as("published, optional: not refused, and the server now holds a copy").isEqualTo(401);

        jdbc.update("UPDATE app_policy SET min_build = 10 WHERE app = 'DOCTOR'");
        assertThat(status(5)).as("a change behind the application's back is not seen until the copy expires").isEqualTo(401);

        int version = body(expect(200, authed(get("/admin/api/releases?app=DOCTOR"), token))).path("releases").get(0).path("version").asInt();
        expect(200, admin(put("/admin/api/releases/DOCTOR/10/requirement"), Map.of("requirement", "MANDATORY", "version", version)));
        assertThat(status(5)).as("the administrator's change drops the copy at once").isEqualTo(426);

        expect(200, admin(post("/admin/api/releases/DOCTOR/10/revoke"), Map.of("reason", "test")));
        assertThat(status(5)).as("revoking the only newer release leaves nothing to move to").isEqualTo(401);
        assertThat(status(10)).as("and a revoked build with nothing newer is not locked out").isEqualTo(401);
    }

    @Test
    void maintenanceAnswers503ToEveryoneExceptThePolicyTheHealthCheckAndTheAdministrator() throws Exception {
        Clinic clinic = register();
        expect(200, get("/api/auth/me").session(clinic.doctor()));
        int version = body(expect(200, authed(get("/admin/api/policy/DOCTOR"), token))).path("version").asInt();
        expect(200, admin(put("/admin/api/policy/DOCTOR"), Map.of("minBuild", 0, "version", version, "maintenanceMessage", "صيانة قصيرة",
                "maintenanceUntil", Instant.now().plus(Duration.ofMinutes(30)).toString())));

        for (MvcResult result : List.of(protectedRoute(null), protectedRoute(30), mvc.perform(get("/api/auth/me").session(clinic.doctor())).andReturn(),
                mvc.perform(get("/api/auth/csrf")).andReturn())) {
            assertThat(result.getResponse().getStatus()).isEqualTo(503);
            JsonNode body = body(result);
            assertThat(body.path("code").asString()).isEqualTo("MAINTENANCE");
            assertThat(body.path("maintenance").path("message").asString()).isEqualTo("صيانة قصيرة");
            assertThat(Instant.parse(body.path("maintenance").path("until").asString())).isAfter(Instant.now());
            assertThat(Long.parseLong(result.getResponse().getHeader("Retry-After"))).isBetween(1L, 3600L);
        }
        assertThat(body(expect(200, get("/api/app/policy?app=DOCTOR&build=30").with(from()))).path("maintenance").path("message").asString())
                .isEqualTo("صيانة قصيرة");
        expect(200, get("/api/health"));
        expect(200, authed(get("/admin/api/releases"), token));
        expect(200, authed(get("/admin/api/clinics"), token));

        // Clearing it restores the service at once.
        int next = body(expect(200, authed(get("/admin/api/policy/DOCTOR"), token))).path("version").asInt();
        expect(200, admin(put("/admin/api/policy/DOCTOR"), Map.of("minBuild", 0, "version", next)));
        expect(200, get("/api/auth/me").session(clinic.doctor()));
        assertThat(status(null)).isEqualTo(401);
        assertThat(body(expect(200, get("/api/app/policy?app=DOCTOR&build=30").with(from()))).path("maintenance").isNull()).isTrue();

        // A window that already ended does nothing, and the other app's window does not stop the doctors' app.
        jdbc.update("UPDATE app_policy SET maintenance_message = 'قديمة', maintenance_until = UTC_TIMESTAMP(6) - INTERVAL 1 MINUTE WHERE app = 'DOCTOR'");
        jdbc.update("UPDATE app_policy SET maintenance_message = 'الإدارة', maintenance_until = UTC_TIMESTAMP(6) + INTERVAL 1 HOUR WHERE app = 'ADMIN'");
        changed();
        assertThat(status(null)).isEqualTo(401);
    }

    @Test
    void theAdministratorsOwnRoutesAreNeverRefusedForABuildOrDuringMaintenance() throws Exception {
        seed(10, "PUBLISHED");
        minBuild("DOCTOR", 10);
        jdbc.update("UPDATE app_policy SET maintenance_message = 'صيانة', maintenance_until = UTC_TIMESTAMP(6) + INTERVAL 1 HOUR WHERE app = 'DOCTOR'");
        changed();
        assertThat(status(5)).isEqualTo(503);
        expect(200, asBuild(authed(get("/admin/api/releases"), token), 1));
        expect(200, asBuild(authed(get("/admin/api/dashboard"), token), 1));
        expect(200, asBuild(authed(get("/admin/api/policy/DOCTOR"), token), 1));
        assertThat(login().path("token").asString()).as("an administrator can still sign in").isNotBlank();
    }

    // ---- what the apps report ----

    @Test
    void aSignedInRequestRecordsTheBuildItNamesAndOnlyThat() throws Exception {
        Clinic clinic = register();
        Clinic other = register();
        assertThat(lastBuild(clinic)).isNull();

        expect(200, asBuild(get("/api/auth/me").session(clinic.doctor()), 7));
        assertThat(lastBuild(clinic)).isEqualTo(7);
        assertThat(lastBuild(other)).as("another clinic is not touched").isNull();
        assertThat(jdbc.queryForObject("SELECT last_build_at IS NOT NULL FROM clinics WHERE id = ?", Boolean.class, clinic.id())).isTrue();

        expect(200, asBuild(get("/api/auth/me").session(clinic.doctor()), 8));
        assertThat(lastBuild(clinic)).as("a new build replaces it").isEqualTo(8);

        // Nothing is recorded for a request that names no usable build, another app, or nobody signed in.
        expect(200, get("/api/auth/me").session(clinic.doctor()));
        expect(200, asBuild(get("/api/auth/me").session(clinic.doctor()), "abc"));
        expect(200, asBuild(get("/api/auth/me").session(clinic.doctor()), 99).header("X-Clinics-App", "ADMIN"));
        mvc.perform(asBuild(get("/api/patients"), 55)).andReturn();
        assertThat(lastBuild(clinic)).isEqualTo(8);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM clinics WHERE last_build = 55", Long.class)).isZero();
    }

    @Test
    void theSameBuildIsNotWrittenAgainWithinTheHour() throws Exception {
        Clinic clinic = register();
        expect(200, asBuild(get("/api/auth/me").session(clinic.doctor()), 7));
        jdbc.update("UPDATE clinics SET last_build_at = UTC_TIMESTAMP(6) - INTERVAL 30 MINUTE WHERE id = ?", clinic.id());
        Object before = jdbc.queryForObject("SELECT last_build_at FROM clinics WHERE id = ?", Object.class, clinic.id());
        expect(200, asBuild(get("/api/auth/me").session(clinic.doctor()), 7));
        expect(200, asBuild(get("/api/auth/me").session(clinic.doctor()), 7));
        assertThat(jdbc.queryForObject("SELECT last_build_at FROM clinics WHERE id = ?", Object.class, clinic.id()))
                .as("the same build, asked again: no write").isEqualTo(before);
    }

    @Test
    void whatClinicsReportShowsInTheOwnersAdoptionCounts() throws Exception {
        seed(7, "PUBLISHED");
        seed(8, "PUBLISHED");
        Clinic a = register();
        Clinic b = register();
        Clinic c = register();
        register();
        expect(200, asBuild(get("/api/auth/me").session(a.doctor()), 7));
        expect(200, asBuild(get("/api/auth/me").session(b.doctor()), 7));
        expect(200, asBuild(get("/api/auth/me").session(c.doctor()), 8));
        JsonNode listing = body(expect(200, authed(get("/admin/api/releases?app=DOCTOR"), token)));
        assertThat(listing.path("totalClinics").asInt()).isEqualTo(4);
        assertThat(listing.path("unknownClinics").asInt()).isEqualTo(1);
        for (JsonNode row : listing.path("releases")) {
            assertThat(row.path("clinics").asInt()).as("build " + row.path("build").asInt()).isEqualTo(row.path("build").asInt() == 7 ? 2 : 1);
        }
    }

    private Integer lastBuild(Clinic clinic) {
        return jdbc.queryForObject("SELECT last_build FROM clinics WHERE id = ?", Integer.class, clinic.id());
    }
}
