package com.clinics.updates;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.IntStream;
import org.junit.jupiter.api.Test;
import com.clinics.updates.UpdatePolicy.AppState;
import com.clinics.updates.UpdatePolicy.Decision;
import com.clinics.updates.UpdatePolicy.Reason;
import com.clinics.updates.UpdatePolicy.Release;
import com.clinics.updates.UpdatePolicy.State;

/**
 * The decision matrix of the update policy: what each build must do, from the owner's releases. This is the one function
 * both the public route and the server's refusal use, so what is checked here is what the app is told and what is enforced.
 */
class UpdatePolicyTest {
    private static final Instant NOW = Instant.parse("2026-12-20T12:00:00Z");

    private static Release release(int build, ReleaseStatus status, ReleaseRequirement requirement, Instant from, int rollout) {
        return new Release(build, "1." + build, "https://example.test/clinics-" + build + ".apk", "a".repeat(64), 1000L * build, "ملاحظات",
                status, requirement, from, rollout);
    }

    private static Release published(int build) {
        return release(build, ReleaseStatus.PUBLISHED, ReleaseRequirement.OPTIONAL, null, 100);
    }

    private static Release mandatory(int build, Instant from) {
        return release(build, ReleaseStatus.PUBLISHED, ReleaseRequirement.MANDATORY, from, 100);
    }

    private static AppState state(int min, Release... releases) {
        return new AppState(min, null, List.of(releases));
    }

    private static Decision decide(AppState state, int build) {
        return UpdatePolicy.decide(state, build, -1, NOW);
    }

    @Test
    void noReleasesAtAllMeansCurrentAndNothingToOffer() {
        Decision decision = decide(AppState.EMPTY, 5);
        assertThat(decision.state()).isEqualTo(State.CURRENT);
        assertThat(decision.reason()).isNull();
        assertThat(decision.latest()).isNull();
        assertThat(decision.mandatoryFrom()).isNull();
        assertThat(decision.serverTime()).isEqualTo(NOW);
    }

    @Test
    void aNewerPublishedReleaseIsOptionalAndOffersTheHighestBuild() {
        Decision decision = decide(state(0, published(7), published(9), published(8)), 7);
        assertThat(decision.state()).isEqualTo(State.OPTIONAL);
        assertThat(decision.reason()).isNull();
        assertThat(decision.latest().build()).isEqualTo(9);
        assertThat(decision.latest().apkUrl()).endsWith("clinics-9.apk");
        assertThat(decide(state(0, published(7), published(9)), 9).state()).as("the newest build is current").isEqualTo(State.CURRENT);
        assertThat(decide(state(0, published(7), published(9)), 12).state()).as("a build ahead of every release is current")
                .isEqualTo(State.CURRENT);
    }

    @Test
    void aBuildBelowTheMinimumMustUpdateWhenAReleaseAtOrAboveTheMinimumIsOffered() {
        Decision decision = decide(state(8, published(7), published(9)), 5);
        assertThat(decision.state()).isEqualTo(State.MANDATORY);
        assertThat(decision.reason()).isEqualTo(Reason.BELOW_MINIMUM);
        assertThat(decision.minBuild()).isEqualTo(8);
        Decision atMinimum = decide(state(8, published(7), published(9)), 8);
        assertThat(atMinimum.state()).as("the minimum itself is allowed, with a newer one on offer").isEqualTo(State.OPTIONAL);
        assertThat(atMinimum.reason()).isNull();
    }

    @Test
    void aBelowMinimumBuildIsNeverLockedOutWhenThereIsNowhereToMoveTo() {
        // The only offered release is under the minimum: moving to it would still be below the minimum.
        Decision stuck = decide(state(50, published(45)), 40);
        assertThat(stuck.state()).isEqualTo(State.OPTIONAL);
        assertThat(stuck.reason()).as("still flagged").isEqualTo(Reason.BELOW_MINIMUM);
        // Nothing is published at all.
        Decision none = decide(state(50), 40);
        assertThat(none.state()).isEqualTo(State.CURRENT);
        assertThat(none.reason()).isEqualTo(Reason.BELOW_MINIMUM);
        // The release that satisfies the minimum is paused, staged, or revoked.
        for (ReleaseStatus status : List.of(ReleaseStatus.PAUSED, ReleaseStatus.STAGED, ReleaseStatus.REVOKED)) {
            assertThat(decide(state(50, release(50, status, ReleaseRequirement.OPTIONAL, null, 100)), 40).state()).as(status.name())
                    .isEqualTo(State.CURRENT);
        }
    }

    @Test
    void aRevokedBuildMustMoveOnOnlyWhenThereIsANewerOfferedRelease() {
        Release bad = release(5, ReleaseStatus.REVOKED, ReleaseRequirement.OPTIONAL, null, 100);
        Decision moves = decide(state(0, bad, published(6)), 5);
        assertThat(moves.state()).isEqualTo(State.MANDATORY);
        assertThat(moves.reason()).isEqualTo(Reason.BUILD_REVOKED);
        assertThat(moves.latest().build()).isEqualTo(6);

        Decision alone = decide(state(0, bad), 5);
        assertThat(alone.state()).as("nobody is locked out with nowhere to go").isEqualTo(State.CURRENT);
        assertThat(alone.reason()).isEqualTo(Reason.BUILD_REVOKED);

        // The only newer build is paused or staged, so there is nothing to offer.
        assertThat(decide(state(0, bad, release(6, ReleaseStatus.PAUSED, ReleaseRequirement.OPTIONAL, null, 100)), 5).state())
                .isEqualTo(State.CURRENT);
        assertThat(decide(state(0, bad, release(6, ReleaseStatus.STAGED, ReleaseRequirement.OPTIONAL, null, 100)), 5).state())
                .isEqualTo(State.CURRENT);
        // Another build is not affected by the revocation of this one, and an older revoked build does not touch a newer one.
        assertThat(decide(state(0, bad, published(6)), 6).state()).isEqualTo(State.CURRENT);
        assertThat(decide(state(0, bad, published(6), published(7)), 6).state()).isEqualTo(State.OPTIONAL);
    }

    @Test
    void aMandatoryReleaseBindsOlderBuildsOnlyFromItsStartTime() {
        Instant later = NOW.plus(Duration.ofDays(3));
        Decision announced = decide(state(0, published(5), mandatory(8, later)), 5);
        assertThat(announced.state()).as("announced, not yet binding").isEqualTo(State.OPTIONAL);
        assertThat(announced.mandatoryFrom()).isEqualTo(later);
        assertThat(announced.reason()).isNull();

        Decision binding = decide(state(0, published(5), mandatory(8, NOW.minus(Duration.ofMinutes(1)))), 5);
        assertThat(binding.state()).isEqualTo(State.MANDATORY);
        assertThat(binding.reason()).isEqualTo(Reason.MANDATORY_RELEASE);
        assertThat(binding.mandatoryFrom()).isEqualTo(NOW.minus(Duration.ofMinutes(1)));

        Decision immediate = decide(state(0, mandatory(8, null)), 5);
        assertThat(immediate.state()).isEqualTo(State.MANDATORY);
        assertThat(immediate.mandatoryFrom()).as("no start time: binding since it was published").isNull();

        // The release itself, and anything newer than it, are not bound by it.
        assertThat(decide(state(0, mandatory(8, null)), 8).state()).isEqualTo(State.CURRENT);
        assertThat(decide(state(0, mandatory(8, null), published(9)), 8).state()).isEqualTo(State.OPTIONAL);
        // A build moves to the newest, not only to the mandatory one.
        assertThat(decide(state(0, mandatory(8, null), published(9)), 5).latest().build()).isEqualTo(9);
    }

    @Test
    void aMandatoryReleaseThatIsPausedStagedOrRevokedBindsNobody() {
        for (ReleaseStatus status : List.of(ReleaseStatus.PAUSED, ReleaseStatus.STAGED, ReleaseStatus.REVOKED)) {
            Decision decision = decide(state(0, published(5), release(8, status, ReleaseRequirement.MANDATORY, null, 100)), 5);
            assertThat(decision.state()).as(status.name()).isEqualTo(State.CURRENT);
            assertThat(decision.latest().build()).as("offered: " + status).isEqualTo(5);
        }
    }

    @Test
    void aPausedBuildAlreadyInstalledKeepsWorkingAndIsNotOfferedToOthers() {
        AppState paused = state(0, published(5), release(6, ReleaseStatus.PAUSED, ReleaseRequirement.OPTIONAL, null, 100));
        Decision installed = decide(paused, 6);
        assertThat(installed.state()).isEqualTo(State.CURRENT);
        assertThat(installed.reason()).isNull();
        assertThat(installed.latest().build()).as("the paused build is no longer the one offered").isEqualTo(5);
        assertThat(decide(paused, 4).latest().build()).isEqualTo(5);
    }

    @Test
    void theMinimumWinsTheReasonWhenSeveralRulesApply() {
        Release bad = release(3, ReleaseStatus.REVOKED, ReleaseRequirement.OPTIONAL, null, 100);
        assertThat(decide(state(5, bad, mandatory(8, null)), 3).reason()).isEqualTo(Reason.BELOW_MINIMUM);
        assertThat(decide(state(0, bad, mandatory(8, null)), 3).reason()).isEqualTo(Reason.BUILD_REVOKED);
    }

    @Test
    void aReleaseAtZeroPercentIsNeverOfferedAndOneAtAHundredReachesEveryone() {
        AppState zero = state(0, published(5), release(9, ReleaseStatus.PUBLISHED, ReleaseRequirement.OPTIONAL, null, 0));
        AppState everyone = state(0, published(5), release(9, ReleaseStatus.PUBLISHED, ReleaseRequirement.OPTIONAL, null, 100));
        for (int bucket = -1; bucket < 100; bucket++) {
            assertThat(UpdatePolicy.decide(zero, 5, bucket, NOW).latest().build()).as("0 percent, bucket " + bucket).isEqualTo(5);
            assertThat(UpdatePolicy.decide(everyone, 5, bucket, NOW).latest().build()).as("100 percent, bucket " + bucket).isEqualTo(9);
        }
        assertThat(UpdatePolicy.decide(zero, 5, UpdatePolicy.EVERY_ROLLOUT, NOW).latest().build())
                .as("asking who a change would reach still excludes a release nobody gets").isEqualTo(5);
    }

    @Test
    void aStagedRolloutReachesOnlyTheInstallsBelowThePercentAndNotAnInstallWithoutAnId() {
        AppState half = state(0, published(5), release(9, ReleaseStatus.PUBLISHED, ReleaseRequirement.OPTIONAL, null, 50));
        for (int bucket = 0; bucket < 100; bucket++) {
            assertThat(UpdatePolicy.decide(half, 5, bucket, NOW).latest().build()).as("bucket " + bucket).isEqualTo(bucket < 50 ? 9 : 5);
        }
        assertThat(UpdatePolicy.decide(half, 5, -1, NOW).latest().build()).as("no usable install id").isEqualTo(5);
    }

    @Test
    void aMandatoryReleaseInAStagedRolloutBindsOnlyTheInstallsInsideIt() {
        AppState state = state(0, published(5), release(9, ReleaseStatus.PUBLISHED, ReleaseRequirement.MANDATORY, null, 20));
        assertThat(UpdatePolicy.decide(state, 5, 10, NOW).state()).isEqualTo(State.MANDATORY);
        assertThat(UpdatePolicy.decide(state, 5, 25, NOW).state()).as("outside the rollout").isEqualTo(State.CURRENT);
        assertThat(UpdatePolicy.decide(state, 5, -1, NOW).state()).isEqualTo(State.CURRENT);
    }

    @Test
    void theBucketOfAnInstallNeverChangesAndIgnoresCase() {
        // Pinned values: changing the way the bucket is made would move every install in and out of rollouts under way.
        assertThat(UpdatePolicy.bucket("00000000-0000-0000-0000-000000000000")).isEqualTo(52);
        assertThat(UpdatePolicy.bucket("123e4567-e89b-12d3-a456-426614174000")).isEqualTo(49);
        assertThat(UpdatePolicy.bucket("123E4567-E89B-12D3-A456-426614174000")).isEqualTo(49);
        List<String> notIds = new ArrayList<>(List.of("", " ", "abc", "1-1-1-1-1", "123e4567e89b12d3a456426614174000",
                "123e4567-e89b-12d3-a456-42661417400g", "123e4567-e89b-12d3-a456-4266141740000"));
        notIds.add(null);
        notIds.forEach(text -> assertThat(UpdatePolicy.bucket(text)).as(String.valueOf(text)).isEqualTo(-1));
        long inside = IntStream.range(0, 2000).filter(n -> UpdatePolicy.bucket(new java.util.UUID(n, n * 31L).toString()) < 50).count();
        assertThat(inside).as("about half of random installs fall under 50").isBetween(850L, 1150L);
    }

    @Test
    void maintenanceIsReportedOnlyWhileItsWindowIsRunning() {
        Instant until = NOW.plus(Duration.ofHours(2));
        AppState running = new AppState(0, new UpdatePolicy.Window("صيانة", until), List.of());
        assertThat(decide(running, 5).maintenance()).isEqualTo(new UpdatePolicy.Maintenance("صيانة", until));
        AppState over = new AppState(0, new UpdatePolicy.Window("صيانة", NOW.minusSeconds(1)), List.of());
        assertThat(decide(over, 5).maintenance()).isNull();
        assertThat(decide(new AppState(0, new UpdatePolicy.Window("x", NOW), List.of()), 5).maintenance()).as("ends at the instant").isNull();
    }
}
