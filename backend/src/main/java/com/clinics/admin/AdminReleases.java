package com.clinics.admin;

import java.net.URI;
import java.net.URISyntaxException;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.regex.Pattern;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.shared.ApiException;
import com.clinics.updates.AppId;
import com.clinics.updates.BuildReports;
import com.clinics.updates.ReleaseRequirement;
import com.clinics.updates.ReleaseStatus;
import com.clinics.updates.UpdatePolicies;
import com.clinics.updates.UpdatePolicy;

/**
 * What the owner decides about builds of the apps (docs/RELEASES.md, "Update policy"): registers a build, publishes,
 * pauses, resumes or revokes it, makes it optional or mandatory with a start time and a rollout share, and sets the
 * minimum build and a maintenance window. Every change is checked against guards that stop a typo from locking doctors out,
 * is written to the chained audit in the same transaction (before and after), and drops the server's cached policy when it
 * commits. A change that could force doctors to update (a mandatory release, a revocation, a minimum build, maintenance)
 * needs the second factor proven in the last five minutes, and the same routes answer {@code dryRun} with how many clinics
 * it would reach and write nothing. A stale {@code version} is 409 STALE_VERSION.
 */
@Service
public class AdminReleases {
    private static final Pattern VERSION_NAME = Pattern.compile("[A-Za-z0-9][A-Za-z0-9._+-]{0,39}");
    private static final Pattern SHA256 = Pattern.compile("[0-9a-fA-F]{64}");
    /** A mandatory-from date may be this far before the release was published: a clock a little off must not matter. */
    private static final Duration BACKDATE = Duration.ofDays(1);
    /** A maintenance window longer than this is probably a typo in the year or the day. */
    static final Duration MAX_MAINTENANCE = Duration.ofDays(7);

    public record NewRelease(String app, int build, String versionName, String apkUrl, String sha256, long sizeBytes, String notesAr) {}

    /**
     * {@code clinics} is how many clinics last reported this build (the doctors' app only); {@code mandatoryNow} is true when
     * the release is PUBLISHED and MANDATORY and its start time has come.
     */
    public record ReleaseView(AppId app, int build, String versionName, String apkUrl, String sha256, long sizeBytes, String notesAr,
                              ReleaseStatus status, ReleaseRequirement requirement, Instant mandatoryFrom, int rolloutPercent,
                              String revokeReason, Instant createdAt, Instant publishedAt, Instant updatedAt, int version,
                              boolean mandatoryNow, long clinics) {}

    public record Listing(AppId app, long totalClinics, long unknownClinics, List<ReleaseView> releases) {}

    /**
     * Clinics whose last reported build would be told to update by force under the change (an upper bound when the rollout is
     * below 100, since the server does not know a clinic's install), and clinics that never reported a build at all.
     */
    public record Impact(long affectedClinics, long unknownClinics) {}

    public record ReleaseResult(ReleaseView release, Impact impact, boolean dryRun) {}

    public record PolicyView(AppId app, int minBuild, String maintenanceMessage, Instant maintenanceUntil, boolean maintenanceActive,
                             int version, Instant updatedAt) {}

    public record PolicyResult(PolicyView policy, Impact impact, boolean dryRun) {}

    public record RequirementChange(ReleaseRequirement requirement, Instant mandatoryFrom, Integer rolloutPercent, Integer version) {}

    public record PolicyChange(Integer minBuild, String maintenanceMessage, Instant maintenanceUntil, Integer version) {}

    private final JdbcClient jdbc;
    private final AdminAuditLog audit;
    private final UpdatePolicies policies;
    private final BuildReports reports;

    public AdminReleases(JdbcClient jdbc, AdminAuditLog audit, UpdatePolicies policies, BuildReports reports) {
        this.jdbc = jdbc;
        this.audit = audit;
        this.policies = policies;
        this.reports = reports;
    }

    // ---- reading ----

    @Transactional(readOnly = true)
    public Listing list(AppId app) {
        BuildReports.Adoption adoption = adoption(app);
        Instant now = Instant.now();
        List<ReleaseView> rows = new ArrayList<>(jdbc.sql(SELECT + "WHERE app = :app ORDER BY build DESC").param("app", app.name())
                .query((rs, n) -> view(rs, now, adoption)).list());
        return new Listing(app, adoption.total(), adoption.unknown(), rows);
    }

    @Transactional(readOnly = true)
    public PolicyView policy(AppId app) {
        return policyView(app, readPolicy(app, false), Instant.now());
    }

    // ---- releases ----

    @Transactional
    public ReleaseView register(AdminSessions.Principal admin, NewRelease request) {
        Checked release = check(request);
        Instant now = now();
        if (!insertStaged(release, now)) throw ApiException.conflict("RELEASE_EXISTS", "This build is already registered.");
        audit.record(admin.adminId(), AdminAuditLog.Action.RELEASE_REGISTERED, "release", key(release.app, release.build),
                release.versionName + "; " + release.sizeBytes + " bytes; STAGED");
        policies.invalidateAfterCommit();
        return one(release.app, release.build);
    }

    /** What the CI route answers: the build and what it is now. {@code created} is false when it was already registered. */
    public record CiOutcome(boolean created, AppId app, int build, ReleaseStatus status) {}

    /** The actor written to the audit for a release that CI registered: the release token, not an administrator. */
    public static final String RELEASE_TOKEN_ACTOR = "release-token";

    /**
     * Registers a build as STAGED for CI (docs/RELEASES.md, "Registering a release from CI"). The same build with the same
     * SHA-256 is the answer to a re-run: the existing row is returned and nothing is written, whatever its status. The same
     * build with another SHA-256 is 409 RELEASE_EXISTS and nothing changes. A release that exists is never modified here.
     */
    @Transactional
    public CiOutcome registerFromCi(NewRelease request) {
        Checked release = check(request);
        if (insertStaged(release, now())) {
            audit.record(RELEASE_TOKEN_ACTOR, AdminAuditLog.Action.RELEASE_REGISTERED, "release", key(release.app, release.build),
                    release.versionName + "; " + release.sizeBytes + " bytes; STAGED; by the release token");
            policies.invalidateAfterCommit();
            return new CiOutcome(true, release.app, release.build, ReleaseStatus.STAGED);
        }
        // A locking read sees the row that won a race with another run; a plain one would read the older snapshot.
        var existing = jdbc.sql("SELECT sha256, status FROM app_release WHERE app = :app AND build = :build FOR SHARE")
                .param("app", release.app.name()).param("build", release.build)
                .query((rs, n) -> new String[] {rs.getString("sha256"), rs.getString("status")}).optional()
                .orElseThrow(() -> ApiException.conflict("RELEASE_EXISTS", "This build is already registered."));
        if (!existing[0].equalsIgnoreCase(release.sha256)) {
            throw ApiException.conflict("RELEASE_EXISTS", "This build is already registered with another SHA-256.");
        }
        return new CiOutcome(false, release.app, release.build, ReleaseStatus.valueOf(existing[1]));
    }

    private record Checked(AppId app, int build, String versionName, String apkUrl, String sha256, long sizeBytes, String notes) {}

    /** The one validation of a new release, for the administrator's route and CI's. */
    private static Checked check(NewRelease request) {
        AppId app = AppId.parse(request.app()).orElseThrow(() -> ApiException.invalid("The app is DOCTOR or ADMIN."));
        if (request.build() < 1) throw ApiException.invalid("A build is a whole number from 1.");
        String versionName = request.versionName() == null ? "" : request.versionName().strip();
        if (!VERSION_NAME.matcher(versionName).matches()) throw ApiException.invalid("A version name is up to 40 letters, digits, dots, plus signs or dashes.");
        String url = request.apkUrl() == null ? "" : request.apkUrl().strip();
        if (!isHttpsUrl(url)) throw ApiException.invalid("The APK address must be an https address of at most 500 characters.");
        String hash = request.sha256() == null ? "" : request.sha256().strip();
        if (!SHA256.matcher(hash).matches()) throw ApiException.invalid("The SHA-256 is 64 hexadecimal characters.");
        if (request.sizeBytes() < 1 || request.sizeBytes() > 2_147_483_648L) throw ApiException.invalid("The size is 1 byte to 2 GiB.");
        String notes = request.notesAr() == null || request.notesAr().isBlank() ? null : request.notesAr().strip();
        if (notes != null && notes.length() > 1000) throw ApiException.invalid("The notes are at most 1000 characters.");
        return new Checked(app, request.build(), versionName, url, hash.toLowerCase(Locale.ROOT), request.sizeBytes(), notes);
    }

    /** False when the build is already registered. */
    private boolean insertStaged(Checked release, Instant now) {
        try {
            jdbc.sql("""
                    INSERT INTO app_release (app, build, version_name, apk_url, sha256, size_bytes, notes_ar, status, requirement,
                                             rollout_percent, created_at, updated_at, version)
                    VALUES (:app, :build, :name, :url, :sha, :size, :notes, 'STAGED', 'OPTIONAL', 100, :now, :now, 0)
                    """).param("app", release.app.name()).param("build", release.build).param("name", release.versionName)
                    .param("url", release.apkUrl).param("sha", release.sha256).param("size", release.sizeBytes)
                    .param("notes", release.notes).param("now", utc(now)).update();
            return true;
        } catch (DuplicateKeyException exists) {
            return false;
        }
    }

    @Transactional
    public ReleaseResult publish(AdminSessions.Principal admin, AppId app, int build, Integer version) {
        Row row = lock(app, build, version);
        if (row.status != ReleaseStatus.STAGED) throw wrongState("Only a staged release is published.");
        update(row, "status = 'PUBLISHED', published_at = :now", now());
        audit.record(admin.adminId(), AdminAuditLog.Action.RELEASE_PUBLISHED, "release", key(app, build),
                "STAGED > PUBLISHED; rollout " + row.rollout + "%; " + row.requirement);
        return result(app, build, false);
    }

    /** A paused release is no longer offered; the builds installed from it keep working. */
    @Transactional
    public ReleaseResult pause(AdminSessions.Principal admin, AppId app, int build, Integer version) {
        Row row = lock(app, build, version);
        if (row.status != ReleaseStatus.PUBLISHED) throw wrongState("Only a published release is paused.");
        update(row, "status = 'PAUSED'", now());
        audit.record(admin.adminId(), AdminAuditLog.Action.RELEASE_PAUSED, "release", key(app, build), "PUBLISHED > PAUSED");
        return result(app, build, false);
    }

    /** Offers a paused release again. When it is MANDATORY that forces doctors to update, so it needs the second factor. */
    @Transactional
    public ReleaseResult resume(AdminSessions.Principal admin, AppId app, int build, Integer version, boolean dryRun) {
        Row row = lock(app, build, version);
        if (row.status != ReleaseStatus.PAUSED) throw wrongState("Only a paused release is resumed.");
        UpdatePolicy.Release proposed = row.asPolicy(ReleaseStatus.PUBLISHED, row.requirement, row.mandatoryFrom, row.rollout);
        Impact impact = impact(app, withRelease(policies.load(app), proposed));
        if (dryRun) return new ReleaseResult(one(app, build), impact, true);
        if (row.requirement == ReleaseRequirement.MANDATORY) AdminSessions.requireRecentSecondFactor(admin);
        update(row, "status = 'PUBLISHED'", now());
        audit.record(admin.adminId(), AdminAuditLog.Action.RELEASE_RESUMED, "release", key(app, build),
                "PAUSED > PUBLISHED; " + row.requirement + "; rollout " + row.rollout + "%; reaches " + impact.affectedClinics() + " clinics by force");
        return new ReleaseResult(one(app, build), impact, false);
    }

    /** A bad build. It stays installed, but whoever has it is told to move to a newer release when there is one. */
    @Transactional
    public ReleaseResult revoke(AdminSessions.Principal admin, AppId app, int build, Integer version, String reason, boolean dryRun) {
        Row row = lock(app, build, version);
        String why = reason == null ? "" : reason.strip();
        if (why.isEmpty() || why.length() > 200) throw ApiException.invalid("A revocation needs a reason of at most 200 characters.");
        if (row.status == ReleaseStatus.REVOKED) throw wrongState("This release is already revoked.");
        UpdatePolicy.Release proposed = row.asPolicy(ReleaseStatus.REVOKED, row.requirement, row.mandatoryFrom, row.rollout);
        Impact impact = impact(app, withRelease(policies.load(app), proposed));
        if (dryRun) return new ReleaseResult(one(app, build), impact, true);
        AdminSessions.requireRecentSecondFactor(admin);
        update(row, "status = 'REVOKED', revoke_reason = :reason", now(), java.util.Map.of("reason", why));
        audit.record(admin.adminId(), AdminAuditLog.Action.RELEASE_REVOKED, "release", key(app, build),
                row.status + " > REVOKED; " + why + "; forces " + impact.affectedClinics() + " clinics");
        return new ReleaseResult(one(app, build), impact, false);
    }

    /**
     * Sets whether the release is optional or mandatory, from when, and how much of the installs it reaches. Only a PUBLISHED
     * release can be made MANDATORY, and a mandatory-from time may not be before the release was published (less a day).
     * Touching a release that is or becomes MANDATORY needs the second factor.
     */
    @Transactional
    public ReleaseResult setRequirement(AdminSessions.Principal admin, AppId app, int build, RequirementChange change, boolean dryRun) {
        Row row = lock(app, build, change.version());
        if (change.requirement() == null) throw ApiException.invalid("The requirement is OPTIONAL or MANDATORY.");
        if (row.status == ReleaseStatus.REVOKED) throw wrongState("A revoked release cannot be changed.");
        int rollout = row.rollout;
        if (change.rolloutPercent() != null) {
            if (change.rolloutPercent() < 0 || change.rolloutPercent() > 100) throw ApiException.invalid("A rollout is 0 to 100 percent.");
            rollout = change.rolloutPercent();
        }
        Instant from = null;
        if (change.requirement() == ReleaseRequirement.MANDATORY) {
            if (row.status != ReleaseStatus.PUBLISHED) throw wrongState("Only a published release can be made mandatory.");
            from = change.mandatoryFrom();
            if (from != null && from.isBefore(row.publishedAt.minus(BACKDATE))) {
                throw ApiException.invalid("A mandatory-from time cannot be before the release was published.");
            }
        } else if (change.mandatoryFrom() != null) {
            throw ApiException.invalid("A mandatory-from time only goes with MANDATORY.");
        }
        UpdatePolicy.Release proposed = row.asPolicy(row.status, change.requirement(), from, rollout);
        Impact impact = impact(app, withRelease(policies.load(app), proposed));
        if (dryRun) return new ReleaseResult(one(app, build), impact, true);
        if (row.requirement == ReleaseRequirement.MANDATORY || change.requirement() == ReleaseRequirement.MANDATORY) {
            AdminSessions.requireRecentSecondFactor(admin);
        }
        int updated = jdbc.sql("UPDATE app_release SET requirement = :req, mandatory_from = :from, rollout_percent = :rollout, "
                        + "version = version + 1, updated_at = :now WHERE app = :app AND build = :build AND version = :version")
                .param("req", change.requirement().name()).param("from", from == null ? null : utc(from)).param("rollout", rollout)
                .param("now", utc(now())).param("app", app.name()).param("build", build).param("version", row.version).update();
        if (updated != 1) throw stale();
        audit.record(admin.adminId(), AdminAuditLog.Action.RELEASE_REQUIREMENT_SET, "release", key(app, build),
                "requirement " + row.requirement + " > " + change.requirement() + "; from "
                        + (row.mandatoryFrom == null ? "-" : row.mandatoryFrom) + " > " + (from == null ? "-" : from)
                        + "; rollout " + row.rollout + "% > " + rollout + "%; forces " + impact.affectedClinics() + " clinics");
        policies.invalidateAfterCommit();
        return new ReleaseResult(one(app, build), impact, false);
    }

    // ---- minimum build and maintenance ----

    /**
     * Sets the lowest build that may still work and the maintenance window. The minimum cannot be above the highest PUBLISHED
     * build (a typo would force everyone to a build that does not exist). A window needs a message and an end that is ahead
     * and within a week; no end clears it. Any change needs the second factor.
     */
    @Transactional
    public PolicyResult setPolicy(AdminSessions.Principal admin, AppId app, PolicyChange change, boolean dryRun) {
        PolicyRow row = readPolicy(app, true);
        if (change.version() == null || change.version() != row.version) throw stale();
        if (change.minBuild() == null || change.minBuild() < 0) throw ApiException.invalid("The minimum build is a whole number from 0.");
        int highest = jdbc.sql("SELECT COALESCE(MAX(build), 0) FROM app_release WHERE app = :app AND status = 'PUBLISHED'")
                .param("app", app.name()).query(Integer.class).single();
        if (change.minBuild() > highest && change.minBuild() != row.minBuild) {
            throw ApiException.conflict("MIN_BUILD_ABOVE_PUBLISHED", "The minimum build cannot be above the highest published build (" + highest + ").");
        }
        Instant until = change.maintenanceUntil();
        String message = change.maintenanceMessage() == null || change.maintenanceMessage().isBlank() ? null : change.maintenanceMessage().strip();
        if (until == null) {
            message = null;
        } else {
            if (message == null || message.length() > 300) throw ApiException.invalid("A maintenance window needs a message of at most 300 characters.");
            Instant now = Instant.now();
            boolean unchanged = until.equals(row.maintenanceUntil);
            if (!unchanged && (!until.isAfter(now) || until.isAfter(now.plus(MAX_MAINTENANCE)))) {
                throw ApiException.invalid("A maintenance window ends in the future, within seven days.");
            }
        }
        boolean changed = change.minBuild() != row.minBuild || !java.util.Objects.equals(until, row.maintenanceUntil)
                || !java.util.Objects.equals(message, row.maintenanceMessage);
        UpdatePolicy.AppState current = policies.load(app);
        UpdatePolicy.AppState proposed = new UpdatePolicy.AppState(change.minBuild(), until == null ? null : new UpdatePolicy.Window(message, until),
                current.releases());
        Impact impact = impact(app, proposed);
        Instant now = now();
        if (dryRun || !changed) {
            PolicyRow shown = new PolicyRow(change.minBuild(), message, until, row.version, row.updatedAt);
            return new PolicyResult(policyView(app, dryRun ? shown : row, now), impact, dryRun);
        }
        AdminSessions.requireRecentSecondFactor(admin);
        int updated = jdbc.sql("UPDATE app_policy SET min_build = :min, maintenance_message = :message, maintenance_until = :until, "
                        + "version = version + 1, updated_at = :now WHERE app = :app AND version = :version")
                .param("min", change.minBuild()).param("message", message).param("until", until == null ? null : utc(until))
                .param("now", utc(now)).param("app", app.name()).param("version", row.version).update();
        if (updated != 1) throw stale();
        audit.record(admin.adminId(), AdminAuditLog.Action.APP_POLICY_CHANGED, "app_policy", app.name(),
                "min build " + row.minBuild + " > " + change.minBuild() + "; maintenance "
                        + (row.maintenanceUntil == null ? "none" : "until " + row.maintenanceUntil) + " > "
                        + (until == null ? "none" : "until " + until) + "; forces " + impact.affectedClinics() + " clinics");
        policies.invalidateAfterCommit();
        return new PolicyResult(policyView(app, readPolicy(app, false), now), impact, false);
    }

    // ---- internals ----

    private static final String SELECT = "SELECT app, build, version_name, apk_url, sha256, size_bytes, notes_ar, status, requirement, "
            + "mandatory_from, rollout_percent, revoke_reason, created_at, published_at, updated_at, version FROM app_release ";

    /** The row as read under a lock, with its version. */
    private record Row(AppId app, int build, ReleaseStatus status, ReleaseRequirement requirement, Instant mandatoryFrom, int rollout,
                       Instant publishedAt, int version, String versionName, String apkUrl, String sha256, long sizeBytes, String notes) {
        UpdatePolicy.Release asPolicy(ReleaseStatus newStatus, ReleaseRequirement newRequirement, Instant newFrom, int newRollout) {
            return new UpdatePolicy.Release(build, versionName, apkUrl, sha256, sizeBytes, notes, newStatus, newRequirement, newFrom, newRollout);
        }
    }

    private record PolicyRow(int minBuild, String maintenanceMessage, Instant maintenanceUntil, int version, Instant updatedAt) {}

    private Row lock(AppId app, int build, Integer version) {
        Row row = jdbc.sql(SELECT + "WHERE app = :app AND build = :build FOR UPDATE").param("app", app.name()).param("build", build)
                .query((rs, n) -> new Row(AppId.valueOf(rs.getString("app")), rs.getInt("build"), ReleaseStatus.valueOf(rs.getString("status")),
                        ReleaseRequirement.valueOf(rs.getString("requirement")), instant(rs, "mandatory_from"), rs.getInt("rollout_percent"),
                        instant(rs, "published_at"), rs.getInt("version"), rs.getString("version_name"), rs.getString("apk_url"),
                        rs.getString("sha256"), rs.getLong("size_bytes"), rs.getString("notes_ar")))
                .optional().orElseThrow(ApiException::notFound);
        if (version != null && version != row.version) throw stale();
        return row;
    }

    /** One guarded write of the row's state: it applies only to the version that was read, and bumps it. */
    private void update(Row row, String assignments, Instant now) {
        update(row, assignments, now, java.util.Map.of());
    }

    private void update(Row row, String assignments, Instant now, java.util.Map<String, Object> extra) {
        var statement = jdbc.sql("UPDATE app_release SET " + assignments + ", version = version + 1, updated_at = :now "
                        + "WHERE app = :app AND build = :build AND version = :version")
                .param("now", utc(now)).param("app", row.app.name()).param("build", row.build).param("version", row.version);
        for (var entry : extra.entrySet()) statement = statement.param(entry.getKey(), entry.getValue());
        if (statement.update() != 1) throw stale();
        policies.invalidateAfterCommit();
    }

    private ReleaseResult result(AppId app, int build, boolean dryRun) {
        return new ReleaseResult(one(app, build), impact(app, policies.load(app)), dryRun);
    }

    private ReleaseView one(AppId app, int build) {
        BuildReports.Adoption adoption = adoption(app);
        Instant now = Instant.now();
        return jdbc.sql(SELECT + "WHERE app = :app AND build = :build").param("app", app.name()).param("build", build)
                .query((rs, n) -> view(rs, now, adoption)).optional().orElseThrow(ApiException::notFound);
    }

    private static ReleaseView view(java.sql.ResultSet rs, Instant now, BuildReports.Adoption adoption) throws java.sql.SQLException {
        ReleaseStatus status = ReleaseStatus.valueOf(rs.getString("status"));
        ReleaseRequirement requirement = ReleaseRequirement.valueOf(rs.getString("requirement"));
        Instant from = instant(rs, "mandatory_from");
        int build = rs.getInt("build");
        return new ReleaseView(AppId.valueOf(rs.getString("app")), build, rs.getString("version_name"), rs.getString("apk_url"),
                rs.getString("sha256"), rs.getLong("size_bytes"), rs.getString("notes_ar"), status, requirement, from,
                rs.getInt("rollout_percent"), rs.getString("revoke_reason"), instant(rs, "created_at"), instant(rs, "published_at"),
                instant(rs, "updated_at"), rs.getInt("version"),
                status == ReleaseStatus.PUBLISHED && requirement == ReleaseRequirement.MANDATORY && (from == null || !from.isAfter(now)),
                adoption.byBuild().getOrDefault(build, 0L));
    }

    private PolicyRow readPolicy(AppId app, boolean lock) {
        return jdbc.sql("SELECT min_build, maintenance_message, maintenance_until, version, updated_at FROM app_policy WHERE app = :app"
                        + (lock ? " FOR UPDATE" : "")).param("app", app.name())
                .query((rs, n) -> new PolicyRow(rs.getInt("min_build"), rs.getString("maintenance_message"), instant(rs, "maintenance_until"),
                        rs.getInt("version"), instant(rs, "updated_at"))).optional().orElseThrow(ApiException::notFound);
    }

    private static PolicyView policyView(AppId app, PolicyRow row, Instant now) {
        return new PolicyView(app, row.minBuild, row.maintenanceMessage, row.maintenanceUntil,
                row.maintenanceUntil != null && row.maintenanceUntil.isAfter(now), row.version, row.updatedAt);
    }

    private BuildReports.Adoption adoption(AppId app) {
        // Only the doctors' app reports its build to the server.
        return app == AppId.DOCTOR ? reports.adoption() : new BuildReports.Adoption(java.util.Map.of(), 0, 0);
    }

    private Impact impact(AppId app, UpdatePolicy.AppState proposed) {
        BuildReports.Adoption adoption = adoption(app);
        Instant now = Instant.now();
        long affected = adoption.byBuild().entrySet().stream()
                .filter(entry -> UpdatePolicy.decide(proposed, entry.getKey(), UpdatePolicy.EVERY_ROLLOUT, now).state() == UpdatePolicy.State.MANDATORY)
                .mapToLong(java.util.Map.Entry::getValue).sum();
        return new Impact(affected, adoption.unknown());
    }

    private static UpdatePolicy.AppState withRelease(UpdatePolicy.AppState state, UpdatePolicy.Release replacement) {
        List<UpdatePolicy.Release> releases = new ArrayList<>();
        for (UpdatePolicy.Release release : state.releases()) releases.add(release.build() == replacement.build() ? replacement : release);
        return new UpdatePolicy.AppState(state.minBuild(), state.maintenance(), releases);
    }

    private static boolean isHttpsUrl(String url) {
        if (url.isEmpty() || url.length() > 500 || !url.chars().allMatch(c -> c > 32 && c < 127)) return false;
        try {
            URI uri = new URI(url);
            return "https".equalsIgnoreCase(uri.getScheme()) && uri.getHost() != null && uri.getUserInfo() == null;
        } catch (URISyntaxException malformed) {
            return false;
        }
    }

    private static ApiException wrongState(String message) {
        return ApiException.conflict("INVALID_RELEASE_STATE", message);
    }

    private static ApiException stale() {
        return ApiException.conflict("STALE_VERSION", "Reload the release before changing it.");
    }

    private static String key(AppId app, int build) {
        return app.name() + ":" + build;
    }

    private static Instant now() {
        return Instant.now().truncatedTo(ChronoUnit.MICROS);
    }

    private static LocalDateTime utc(Instant instant) {
        return LocalDateTime.ofInstant(instant.truncatedTo(ChronoUnit.MICROS), ZoneOffset.UTC);
    }

    private static Instant instant(java.sql.ResultSet rs, String column) throws java.sql.SQLException {
        LocalDateTime value = rs.getObject(column, LocalDateTime.class);
        return value == null ? null : value.toInstant(ZoneOffset.UTC);
    }
}
