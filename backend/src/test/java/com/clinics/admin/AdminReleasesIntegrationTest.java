package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MvcResult;
import tools.jackson.databind.JsonNode;

/**
 * The owner's decisions about builds (docs/RELEASES.md, "Update policy"), on real MySQL: registering and publishing a build,
 * making it mandatory with the guards that stop a typo from locking doctors out, the second factor on the moves that force an
 * update, the dry run that says how many clinics a move would reach, a stale write, and the chained audit of every change.
 */
class AdminReleasesIntegrationTest extends ReleaseTestBase {
    private static final String SHA = "0123456789abcdef".repeat(4);

    private Map<String, Object> newRelease(int build) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("app", "DOCTOR");
        body.put("build", build);
        body.put("versionName", "1.0." + build);
        body.put("apkUrl", "https://releases.example.test/clinics-" + build + ".apk");
        body.put("sha256", SHA);
        body.put("sizeBytes", 21_345_678);
        body.put("notesAr", "تحسينات وإصلاحات");
        return body;
    }

    private static Map.Entry<String, Object> field(String name, Object value) {
        return new java.util.AbstractMap.SimpleEntry<>(name, value);
    }

    private JsonNode register(int build) throws Exception {
        return body(expect(201, admin(post("/admin/api/releases"), newRelease(build))));
    }

    private String path(int build, String action) {
        return "/admin/api/releases/DOCTOR/" + build + "/" + action;
    }

    private JsonNode publish(int build) throws Exception {
        register(build);
        return body(expect(200, admin(post(path(build, "publish")), Map.of()))).path("release");
    }

    private JsonNode release(int build) throws Exception {
        JsonNode listing = body(expect(200, authed(get("/admin/api/releases?app=DOCTOR"), token)));
        for (JsonNode row : listing.path("releases")) if (row.path("build").asInt() == build) return row;
        throw new AssertionError("build " + build + " is not listed");
    }

    private long auditRows() {
        return jdbc.queryForObject("SELECT COUNT(*) FROM admin_audit WHERE action LIKE 'RELEASE\\_%' OR action = 'APP_POLICY_CHANGED'", Long.class);
    }

    private String lastAuditDetails() {
        return jdbc.queryForObject("SELECT details FROM admin_audit ORDER BY seq DESC LIMIT 1", String.class);
    }

    private JsonNode requirement(int build, Object body, int status) throws Exception {
        return body(expect(status, admin(put(path(build, "requirement")), body)));
    }

    @Test
    void aBuildIsRegisteredStagedAndOptionalAndOnlyAWellFormedOneIsAccepted() throws Exception {
        JsonNode created = register(10);
        assertThat(created.path("status").asString()).isEqualTo("STAGED");
        assertThat(created.path("requirement").asString()).isEqualTo("OPTIONAL");
        assertThat(created.path("rolloutPercent").asInt()).isEqualTo(100);
        assertThat(created.path("version").asInt()).isZero();
        assertThat(created.path("clinics").asInt()).isZero();
        assertThat(created.path("publishedAt").isNull()).isTrue();
        assertThat(audit.verify()).isTrue();
        assertThat(lastAuditDetails()).contains("1.0.10", "STAGED");

        assertThat(codeOf(expect(409, admin(post("/admin/api/releases"), newRelease(10))))).as("a build is unique per app").isEqualTo("RELEASE_EXISTS");
        Map<String, Object> otherApp = newRelease(10);
        otherApp.put("app", "ADMIN");
        expect(201, admin(post("/admin/api/releases"), otherApp));

        long rows = auditRows();
        for (Map.Entry<String, Object> bad : List.of(field("apkUrl", "http://releases.example.test/a.apk"),
                field("apkUrl", "https://user:secret@releases.example.test/a.apk"), field("apkUrl", "javascript:alert(1)"),
                field("apkUrl", "https://releases.example.test/with space.apk"), field("apkUrl", "https:///no-host"),
                field("sha256", "abc"), field("sha256", "z".repeat(64)), field("app", "TABLET"), field("build", 0),
                field("build", -3), field("sizeBytes", 0), field("versionName", "bad name!"), field("versionName", ""))) {
            Map<String, Object> body = newRelease(11);
            body.put(bad.getKey(), bad.getValue());
            assertThat(codeOf(expect(400, admin(post("/admin/api/releases"), body)))).as(bad.toString()).isEqualTo("VALIDATION_FAILED");
        }
        Map<String, Object> extra = newRelease(11);
        extra.put("rolloutPercent", 5);
        expect(400, admin(post("/admin/api/releases"), extra));
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM app_release WHERE build = 11", Long.class)).as("nothing was kept").isZero();
        assertThat(auditRows()).as("a refused request writes no audit row").isEqualTo(rows);
    }

    @Test
    void aReleaseMovesThroughPublishPauseResumeAndRevokeAndNeverBackToStaged() throws Exception {
        register(10);
        expect(409, admin(post(path(10, "pause")), Map.of()));
        assertThat(codeOf(expect(409, admin(post(path(10, "resume")), Map.of())))).isEqualTo("INVALID_RELEASE_STATE");

        JsonNode published = body(expect(200, admin(post(path(10, "publish")), Map.of()))).path("release");
        assertThat(published.path("status").asString()).isEqualTo("PUBLISHED");
        assertThat(published.path("publishedAt").isNull()).isFalse();
        assertThat(published.path("version").asInt()).isEqualTo(1);
        assertThat(codeOf(expect(409, admin(post(path(10, "publish")), Map.of())))).as("published twice").isEqualTo("INVALID_RELEASE_STATE");

        assertThat(body(expect(200, admin(post(path(10, "pause")), Map.of()))).path("release").path("status").asString()).isEqualTo("PAUSED");
        assertThat(codeOf(expect(409, admin(post(path(10, "publish")), Map.of())))).as("no way back through publish").isEqualTo("INVALID_RELEASE_STATE");
        assertThat(body(expect(200, admin(post(path(10, "resume")), Map.of()))).path("release").path("status").asString()).isEqualTo("PUBLISHED");

        expect(400, admin(post(path(10, "revoke")), Map.of("reason", "  ")));
        expect(400, admin(post(path(10, "revoke")), Map.of()));
        JsonNode revoked = body(expect(200, admin(post(path(10, "revoke")), Map.of("reason", "يتعطل عند فتح الملف")))).path("release");
        assertThat(revoked.path("status").asString()).isEqualTo("REVOKED");
        assertThat(revoked.path("revokeReason").asString()).isEqualTo("يتعطل عند فتح الملف");
        for (String action : List.of("publish", "pause", "resume")) {
            assertThat(codeOf(expect(409, admin(post(path(10, action)), Map.of())))).as(action + " after revoking").isEqualTo("INVALID_RELEASE_STATE");
        }
        expect(409, admin(post(path(10, "revoke")), Map.of("reason", "again")));
        expect(409, admin(put(path(10, "requirement")), Map.of("requirement", "OPTIONAL", "version", revoked.path("version").asInt())));
        expect(404, admin(post(path(99, "publish")), Map.of()));
        expect(404, admin(post("/admin/api/releases/TABLET/10/publish"), Map.of()));
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void onlyAPublishedReleaseCanBeMandatoryAndTheStartTimeAndTheRolloutAreChecked() throws Exception {
        JsonNode staged = register(10);
        int version = staged.path("version").asInt();
        assertThat(codeOf(expect(409, admin(put(path(10, "requirement")), Map.of("requirement", "MANDATORY", "version", version)))))
                .as("a staged release").isEqualTo("INVALID_RELEASE_STATE");
        version = body(expect(200, admin(post(path(10, "publish")), Map.of()))).path("release").path("version").asInt();
        version = body(expect(200, admin(post(path(10, "pause")), Map.of()))).path("release").path("version").asInt();
        expect(409, admin(put(path(10, "requirement")), Map.of("requirement", "MANDATORY", "version", version)));
        version = body(expect(200, admin(post(path(10, "resume")), Map.of()))).path("release").path("version").asInt();

        Instant published = Instant.parse(release(10).path("publishedAt").asString());
        expect(400, admin(put(path(10, "requirement")), Map.of("requirement", "MANDATORY", "version", version,
                "mandatoryFrom", published.minus(Duration.ofDays(2)).toString())));
        expect(400, admin(put(path(10, "requirement")), Map.of("requirement", "OPTIONAL", "version", version, "mandatoryFrom", Instant.now().plusSeconds(60).toString())));
        expect(400, admin(put(path(10, "requirement")), Map.of("requirement", "MANDATORY", "version", version, "rolloutPercent", 101)));
        expect(400, admin(put(path(10, "requirement")), Map.of("requirement", "MANDATORY", "version", version, "rolloutPercent", -1)));
        expect(400, admin(put(path(10, "requirement")), Map.of("requirement", "SOMETIMES", "version", version)));
        expect(400, admin(put(path(10, "requirement")), Map.of("requirement", "MANDATORY")));
        assertThat(release(10).path("requirement").asString()).as("every refusal changed nothing").isEqualTo("OPTIONAL");

        Instant start = Instant.now().plus(Duration.ofDays(2));
        JsonNode set = requirement(10, Map.of("requirement", "MANDATORY", "version", version, "mandatoryFrom", start.toString(), "rolloutPercent", 40), 200).path("release");
        assertThat(set.path("requirement").asString()).isEqualTo("MANDATORY");
        assertThat(Instant.parse(set.path("mandatoryFrom").asString())).isEqualTo(start.truncatedTo(java.time.temporal.ChronoUnit.MICROS));
        assertThat(set.path("rolloutPercent").asInt()).isEqualTo(40);
        assertThat(set.path("mandatoryNow").asBoolean()).as("it starts in two days").isFalse();
        assertThat(lastAuditDetails()).contains("OPTIONAL > MANDATORY", "rollout 100% > 40%");

        // A start time up to a day before it was published is accepted; none means as soon as it is published.
        JsonNode now = requirement(10, Map.of("requirement", "MANDATORY", "version", set.path("version").asInt(),
                "mandatoryFrom", published.minus(Duration.ofHours(20)).toString()), 200).path("release");
        assertThat(now.path("mandatoryNow").asBoolean()).isTrue();
        assertThat(now.path("rolloutPercent").asInt()).as("a rollout left out is kept").isEqualTo(40);
        JsonNode immediate = requirement(10, Map.of("requirement", "MANDATORY", "version", now.path("version").asInt()), 200).path("release");
        assertThat(immediate.path("mandatoryFrom").isNull()).isTrue();
        assertThat(immediate.path("mandatoryNow").asBoolean()).isTrue();
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void theMinimumBuildCannotPassTheHighestPublishedBuildAndAMaintenanceWindowIsChecked() throws Exception {
        assertThat(body(expect(200, authed(get("/admin/api/policy/DOCTOR"), token))).path("minBuild").asInt()).isZero();
        register(10);
        publish(12);
        register(14);
        JsonNode current = body(expect(200, authed(get("/admin/api/policy/DOCTOR"), token)));
        int version = current.path("version").asInt();

        assertThat(codeOf(expect(409, admin(put("/admin/api/policy/DOCTOR"), Map.of("minBuild", 13, "version", version)))))
                .as("13 is above the highest published build, 12; 14 is only staged").isEqualTo("MIN_BUILD_ABOVE_PUBLISHED");
        expect(400, admin(put("/admin/api/policy/DOCTOR"), Map.of("minBuild", -1, "version", version)));
        expect(400, admin(put("/admin/api/policy/DOCTOR"), Map.of("minBuild", 5)));
        expect(404, admin(put("/admin/api/policy/TABLET"), Map.of("minBuild", 5, "version", version)));
        for (Map<String, Object> bad : List.of(
                Map.<String, Object>of("minBuild", 0, "version", version, "maintenanceUntil", Instant.now().plus(Duration.ofHours(1)).toString()),
                Map.<String, Object>of("minBuild", 0, "version", version, "maintenanceMessage", "x", "maintenanceUntil", Instant.now().minusSeconds(60).toString()),
                Map.<String, Object>of("minBuild", 0, "version", version, "maintenanceMessage", "x", "maintenanceUntil", Instant.now().plus(Duration.ofDays(8)).toString()))) {
            expect(400, admin(put("/admin/api/policy/DOCTOR"), bad));
        }
        assertThat(body(expect(200, authed(get("/admin/api/policy/DOCTOR"), token))).path("minBuild").asInt()).as("nothing changed").isZero();

        JsonNode saved = body(expect(200, admin(put("/admin/api/policy/DOCTOR"), Map.of("minBuild", 12, "version", version,
                "maintenanceMessage", "صيانة قصيرة", "maintenanceUntil", Instant.now().plus(Duration.ofHours(2)).toString())))).path("policy");
        assertThat(saved.path("minBuild").asInt()).isEqualTo(12);
        assertThat(saved.path("maintenanceActive").asBoolean()).isTrue();
        assertThat(saved.path("version").asInt()).isEqualTo(version + 1);
        assertThat(lastAuditDetails()).contains("min build 0 > 12", "maintenance none > until");

        // No end clears the window and its message; lowering the minimum back is allowed.
        JsonNode cleared = body(expect(200, admin(put("/admin/api/policy/DOCTOR"), Map.of("minBuild", 0, "version", saved.path("version").asInt(),
                "maintenanceMessage", "stale text")))).path("policy");
        assertThat(cleared.path("maintenanceActive").asBoolean()).isFalse();
        assertThat(cleared.path("maintenanceMessage").isNull()).isTrue();
        assertThat(cleared.path("minBuild").asInt()).isZero();
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void movesThatForceAnUpdateNeedTheSecondFactorAndOthersDoNot() throws Exception {
        publish(10);
        publish(12);
        publish(16);
        // A mandatory release that is then paused: resuming it would force an update again.
        requirement(16, Map.of("requirement", "MANDATORY", "version", release(16).path("version").asInt()), 200);
        expect(200, admin(post(path(16, "pause")), Map.of()));
        secondFactorStale();

        // Free moves: a rollout change on an optional release, and registering, publishing and pausing.
        JsonNode optional = requirement(12, Map.of("requirement", "OPTIONAL", "version", release(12).path("version").asInt(), "rolloutPercent", 50), 200)
                .path("release");
        publish(14);
        expect(200, admin(post(path(14, "pause")), Map.of()));

        // Forcing moves: each is refused with STEP_UP_REQUIRED and changes nothing.
        long rows = auditRows();
        int policyVersion = body(expect(200, authed(get("/admin/api/policy/DOCTOR"), token))).path("version").asInt();
        List<MvcResult> refused = List.of(
                expect(401, admin(put(path(12, "requirement")), Map.of("requirement", "MANDATORY", "version", optional.path("version").asInt()))),
                expect(401, admin(post(path(12, "revoke")), Map.of("reason", "bad"))),
                expect(401, admin(post(path(16, "resume")), Map.of())),
                expect(401, admin(put("/admin/api/policy/DOCTOR"), Map.of("minBuild", 10, "version", policyVersion))),
                expect(401, admin(put("/admin/api/policy/DOCTOR"), Map.of("minBuild", 0, "version", policyVersion,
                        "maintenanceMessage", "صيانة", "maintenanceUntil", Instant.now().plus(Duration.ofHours(1)).toString()))));
        for (MvcResult result : refused) assertThat(codeOf(result)).isEqualTo("STEP_UP_REQUIRED");
        assertThat(auditRows()).as("a refused move writes nothing").isEqualTo(rows);
        assertThat(release(12).path("requirement").asString()).isEqualTo("OPTIONAL");
        assertThat(release(12).path("status").asString()).isEqualTo("PUBLISHED");
        assertThat(release(16).path("status").asString()).isEqualTo("PAUSED");
        assertThat(body(expect(200, authed(get("/admin/api/policy/DOCTOR"), token))).path("minBuild").asInt()).isZero();

        // The same moves work once the second factor is fresh.
        secondFactorFresh();
        expect(200, admin(post(path(16, "resume")), Map.of()));
        expect(200, admin(put(path(12, "requirement")), Map.of("requirement", "MANDATORY", "version", release(12).path("version").asInt())));
        secondFactorStale();
        assertThat(codeOf(expect(401, admin(put(path(12, "requirement")), Map.of("requirement", "OPTIONAL", "version", release(12).path("version").asInt())))))
                .as("lifting a mandatory release is as sensitive as setting it").isEqualTo("STEP_UP_REQUIRED");
        assertThat(codeOf(expect(401, admin(put(path(12, "requirement")), Map.of("requirement", "MANDATORY", "version", release(12).path("version").asInt(), "rolloutPercent", 90)))))
                .as("widening a mandatory rollout").isEqualTo("STEP_UP_REQUIRED");
    }

    @Test
    void aDryRunSaysHowManyClinicsAMoveWouldReachAndChangesNothing() throws Exception {
        Clinic a = register();
        Clinic b = register();
        Clinic c = register();
        Clinic never = register();
        jdbc.update("UPDATE clinics SET last_build = 5 WHERE id IN (?, ?)", a.id(), b.id());
        jdbc.update("UPDATE clinics SET last_build = 8 WHERE id = ?", c.id());
        publish(5);
        publish(8);
        publish(10);
        int version = release(10).path("version").asInt();
        secondFactorStale();
        long rows = auditRows();

        JsonNode mandatory = body(expect(200, admin(put(path(10, "requirement") + "?dryRun=true"),
                Map.of("requirement", "MANDATORY", "version", version))));
        assertThat(mandatory.path("dryRun").asBoolean()).isTrue();
        assertThat(mandatory.path("impact").path("affectedClinics").asInt()).as("the three on a build below 10").isEqualTo(3);
        assertThat(mandatory.path("impact").path("unknownClinics").asInt()).as("the clinic that never reported").isEqualTo(1);
        assertThat(mandatory.path("release").path("requirement").asString()).as("shown as it is now").isEqualTo("OPTIONAL");
        assertThat(release(10).path("version").asInt()).isEqualTo(version);

        JsonNode revoke = body(expect(200, admin(post(path(5, "revoke") + "?dryRun=true"), Map.of("reason", "bad"))));
        assertThat(revoke.path("impact").path("affectedClinics").asInt()).as("only those on build 5").isEqualTo(2);
        assertThat(release(5).path("status").asString()).isEqualTo("PUBLISHED");

        JsonNode minimum = body(expect(200, admin(put("/admin/api/policy/DOCTOR?dryRun=true"),
                Map.of("minBuild", 8, "version", 0))));
        assertThat(minimum.path("impact").path("affectedClinics").asInt()).as("the two on build 5").isEqualTo(2);
        assertThat(minimum.path("policy").path("minBuild").asInt()).as("what it would be").isEqualTo(8);
        assertThat(body(expect(200, authed(get("/admin/api/policy/DOCTOR"), token))).path("minBuild").asInt()).as("not saved").isZero();

        // A dry run still refuses what the real move would refuse.
        assertThat(codeOf(expect(409, admin(put("/admin/api/policy/DOCTOR?dryRun=true"), Map.of("minBuild", 11, "version", 0)))))
                .as("a minimum above the highest published build").isEqualTo("MIN_BUILD_ABOVE_PUBLISHED");
        expect(400, admin(post(path(5, "revoke") + "?dryRun=true"), Map.of("reason", " ")));
        assertThat(auditRows()).as("a dry run writes no audit row").isEqualTo(rows);

        // The real move reports the same impact in its answer.
        secondFactorFresh();
        JsonNode real = body(expect(200, admin(put(path(10, "requirement")), Map.of("requirement", "MANDATORY", "version", version))));
        assertThat(real.path("dryRun").asBoolean()).isFalse();
        assertThat(real.path("impact").path("affectedClinics").asInt()).isEqualTo(3);
        assertThat(lastAuditDetails()).contains("forces 3 clinics");
    }

    @Test
    void adoptionIsCountedPerBuildAndAStaleWriteIsRefused() throws Exception {
        Clinic a = register();
        Clinic b = register();
        Clinic c = register();
        register();
        jdbc.update("UPDATE clinics SET last_build = 10 WHERE id IN (?, ?)", a.id(), b.id());
        jdbc.update("UPDATE clinics SET last_build = 9 WHERE id = ?", c.id());
        register(9);
        publish(10);
        publish(11);

        JsonNode listing = body(expect(200, authed(get("/admin/api/releases?app=DOCTOR"), token)));
        assertThat(listing.path("totalClinics").asInt()).isEqualTo(4);
        assertThat(listing.path("unknownClinics").asInt()).isEqualTo(1);
        assertThat(listing.path("releases").get(0).path("build").asInt()).isEqualTo(11);
        assertThat(release(10).path("clinics").asInt()).isEqualTo(2);
        assertThat(release(9).path("clinics").asInt()).isEqualTo(1);
        assertThat(release(11).path("clinics").asInt()).isZero();
        assertThat(body(expect(200, authed(get("/admin/api/releases?app=ADMIN"), token))).path("releases")).isEmpty();
        expect(400, authed(get("/admin/api/releases?app=TABLET"), token));

        int version = release(10).path("version").asInt();
        requirement(10, Map.of("requirement", "OPTIONAL", "version", version, "rolloutPercent", 30), 200);
        assertThat(codeOf(expect(409, admin(put(path(10, "requirement")), Map.of("requirement", "OPTIONAL", "version", version, "rolloutPercent", 60)))))
                .isEqualTo("STALE_VERSION");
        assertThat(release(10).path("rolloutPercent").asInt()).as("the stale write changed nothing").isEqualTo(30);
        assertThat(codeOf(expect(409, admin(post(path(10, "pause")), Map.of("version", version))))).isEqualTo("STALE_VERSION");
        assertThat(codeOf(expect(409, admin(post(path(10, "revoke")), Map.of("reason", "x", "version", version))))).isEqualTo("STALE_VERSION");
        int now = release(10).path("version").asInt();
        expect(200, admin(post(path(10, "pause")), Map.of("version", now)));

        int policyVersion = body(expect(200, authed(get("/admin/api/policy/DOCTOR"), token))).path("version").asInt();
        expect(200, admin(put("/admin/api/policy/DOCTOR"), Map.of("minBuild", 9, "version", policyVersion)));
        assertThat(codeOf(expect(409, admin(put("/admin/api/policy/DOCTOR"), Map.of("minBuild", 0, "version", policyVersion))))).isEqualTo("STALE_VERSION");
    }

    @Test
    void everyChangeIsAChainedAuditRowWithBeforeAndAfterAndTheRoutesNeedAnAdministrator() throws Exception {
        register(10);
        expect(200, admin(post(path(10, "publish")), Map.of()));
        requirement(10, Map.of("requirement", "MANDATORY", "version", release(10).path("version").asInt(), "rolloutPercent", 25), 200);
        expect(200, admin(post(path(10, "pause")), Map.of()));
        expect(200, admin(post(path(10, "resume")), Map.of()));
        expect(200, admin(post(path(10, "revoke")), Map.of("reason", "bad build")));
        List<Map<String, Object>> rows = jdbc.queryForList("SELECT action, target_type, target_id, details FROM admin_audit "
                + "WHERE action LIKE 'RELEASE\\_%' ORDER BY seq");
        assertThat(rows).extracting(row -> row.get("action")).containsExactly("RELEASE_REGISTERED", "RELEASE_PUBLISHED",
                "RELEASE_REQUIREMENT_SET", "RELEASE_PAUSED", "RELEASE_RESUMED", "RELEASE_REVOKED");
        assertThat(rows).allSatisfy(row -> {
            assertThat(row.get("target_type")).isEqualTo("release");
            assertThat(row.get("target_id")).isEqualTo("DOCTOR:10");
        });
        assertThat(rows.get(1).get("details").toString()).contains("STAGED > PUBLISHED");
        assertThat(rows.get(2).get("details").toString()).contains("OPTIONAL > MANDATORY", "100% > 25%");
        assertThat(rows.get(5).get("details").toString()).contains("PUBLISHED > REVOKED", "bad build");
        assertThat(audit.verify()).isTrue();
        // The owner can read them in the audit list.
        assertThat(body(expect(200, authed(get("/admin/api/audit"), token))).findValuesAsString("action")).contains("RELEASE_REVOKED");

        // No token, no access; a clinic's session is not an administrator's.
        expect(401, get("/admin/api/releases"));
        expect(401, post("/admin/api/releases").contentType("application/json").content("{}"));
        expect(401, get("/admin/api/policy/DOCTOR"));
        Clinic clinic = register();
        expect(401, get("/admin/api/releases").session(clinic.doctor()));
    }
}
