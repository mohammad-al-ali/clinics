package com.clinics.updates;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Instant;
import java.util.Comparator;
import java.util.List;
import java.util.regex.Pattern;

/**
 * What an installed build of an app must do, decided from the owner's releases and minimum build (docs/RELEASES.md,
 * "Update policy"). Pure: the same function answers the public policy route and the server-side refusal, so what the
 * app was told and what the server enforces cannot differ.
 *
 * <p>Rules. A release is <i>eligible</i> for an install when it is PUBLISHED and the install falls inside its rollout
 * (a stable bucket of 0 to 99 from the install id is below {@code rolloutPercent}; an absent or invalid install id is
 * only eligible for a release at 100 percent). {@code latest} is the highest eligible build. The state is MANDATORY when
 * the build is below the minimum and an eligible release at or above the minimum exists (BELOW_MINIMUM); or the build's
 * own release is REVOKED and a newer eligible release exists (BUILD_REVOKED); or an eligible newer release is MANDATORY
 * and its {@code mandatoryFrom} is unset or has passed (MANDATORY_RELEASE). Otherwise it is OPTIONAL when a newer eligible
 * release exists and CURRENT when not. MANDATORY is never returned when there is nowhere to move to: the reason is still
 * reported (BELOW_MINIMUM, BUILD_REVOKED) so the owner and the app can see the build is flagged, but nobody is locked out.
 * A PAUSED or STAGED release is never offered, and a build that is PAUSED keeps working.
 */
public final class UpdatePolicy {
    private UpdatePolicy() {}

    public enum State { CURRENT, OPTIONAL, MANDATORY }

    public enum Reason { BELOW_MINIMUM, BUILD_REVOKED, MANDATORY_RELEASE }

    public record Release(int build, String versionName, String apkUrl, String sha256, long sizeBytes, String notesAr,
                          ReleaseStatus status, ReleaseRequirement requirement, Instant mandatoryFrom, int rolloutPercent) {}

    /** The window as stored; {@link #maintenance} says whether it is running. */
    public record Window(String message, Instant until) {}

    public record AppState(int minBuild, Window maintenance, List<Release> releases) {
        public static final AppState EMPTY = new AppState(0, null, List.of());
    }

    public record Latest(int build, String versionName, String notesAr, String apkUrl, String sha256, long sizeBytes) {}

    public record Maintenance(String message, Instant until) {}

    /** The public document. {@code reason} and {@code mandatoryFrom} are null when they do not apply. */
    public record Decision(Instant serverTime, State state, Reason reason, int minBuild, Instant mandatoryFrom, Latest latest,
                           Maintenance maintenance) {}

    private static final Pattern UUID_TEXT = Pattern.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");

    /** Used where no install id is known and every release should count as reaching the install. */
    public static final int EVERY_ROLLOUT = 0;

    /**
     * A number from 0 to 99 that depends only on the install id (the first four bytes of the SHA-256 of its lower-case
     * text, modulo 100), so the same install is always in or out of a rollout and raising the percentage only adds
     * installs. -1 for an absent or malformed id.
     */
    public static int bucket(String installId) {
        if (installId == null || !UUID_TEXT.matcher(installId).matches()) return -1;
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(installId.toLowerCase(java.util.Locale.ROOT).getBytes(StandardCharsets.US_ASCII));
            long value = ((digest[0] & 0xFFL) << 24) | ((digest[1] & 0xFFL) << 16) | ((digest[2] & 0xFFL) << 8) | (digest[3] & 0xFFL);
            return (int) (value % 100);
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }

    /** The maintenance window when it is still running, else null. */
    public static Maintenance maintenance(AppState state, Instant now) {
        Window window = state.maintenance();
        return window == null || window.until() == null || !window.until().isAfter(now) ? null
                : new Maintenance(window.message(), window.until());
    }

    /** {@code bucket} is {@link #bucket}'s answer, or {@link #EVERY_ROLLOUT} to ask what the owner's change would reach. */
    public static Decision decide(AppState state, int build, int bucket, Instant now) {
        List<Release> eligible = state.releases().stream()
                .filter(release -> release.status() == ReleaseStatus.PUBLISHED && inRollout(release, bucket)).toList();
        Release latest = eligible.stream().max(Comparator.comparingInt(Release::build)).orElse(null);
        List<Release> newer = eligible.stream().filter(release -> release.build() > build).toList();
        Release own = state.releases().stream().filter(release -> release.build() == build).findFirst().orElse(null);

        boolean belowMinimum = build < state.minBuild();
        boolean minimumReachable = newer.stream().anyMatch(release -> release.build() >= state.minBuild());
        boolean revoked = own != null && own.status() == ReleaseStatus.REVOKED;
        List<Release> due = newer.stream().filter(release -> release.requirement() == ReleaseRequirement.MANDATORY
                && (release.mandatoryFrom() == null || !release.mandatoryFrom().isAfter(now))).toList();

        Reason forcing = belowMinimum && minimumReachable ? Reason.BELOW_MINIMUM
                : revoked && !newer.isEmpty() ? Reason.BUILD_REVOKED
                : !due.isEmpty() ? Reason.MANDATORY_RELEASE : null;
        State result = forcing != null ? State.MANDATORY : newer.isEmpty() ? State.CURRENT : State.OPTIONAL;
        Reason reason = forcing != null ? forcing : belowMinimum ? Reason.BELOW_MINIMUM : revoked ? Reason.BUILD_REVOKED : null;

        Instant mandatoryFrom = null;
        if (forcing == Reason.MANDATORY_RELEASE) {
            // The moment the update became mandatory: absent when one of the due releases had no date.
            mandatoryFrom = due.stream().anyMatch(release -> release.mandatoryFrom() == null) ? null
                    : due.stream().map(Release::mandatoryFrom).min(Comparator.naturalOrder()).orElse(null);
        } else if (result == State.OPTIONAL) {
            // The soonest moment an announced mandatory release starts to bind this build.
            mandatoryFrom = newer.stream().filter(release -> release.requirement() == ReleaseRequirement.MANDATORY)
                    .map(Release::mandatoryFrom).filter(from -> from != null && from.isAfter(now)).min(Comparator.naturalOrder()).orElse(null);
        }
        Latest offer = latest == null ? null : new Latest(latest.build(), latest.versionName(), latest.notesAr(), latest.apkUrl(),
                latest.sha256(), latest.sizeBytes());
        return new Decision(now, result, reason, state.minBuild(), mandatoryFrom, offer, maintenance(state, now));
    }

    private static boolean inRollout(Release release, int bucket) {
        return release.rolloutPercent() >= 100 || (bucket >= 0 && bucket < release.rolloutPercent());
    }
}
