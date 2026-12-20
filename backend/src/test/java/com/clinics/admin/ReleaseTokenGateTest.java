package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;
import org.junit.jupiter.api.Test;

/** The token check and its per-address counts, with no server and no database. */
class ReleaseTokenGateTest {
    static final String TOKEN = "test-release-token-not-a-secret-0123456789";
    static final String HASH = "a04804c1f622e5ebe8a89b16fd3946ac2469cefb59c021d1d3dc7fd48e16da03";

    @Test
    void theHashFixtureIsTheHashOfTheTokenFixture() throws Exception {
        assertThat(HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(TOKEN.getBytes(StandardCharsets.UTF_8))))
                .isEqualTo(HASH);
    }

    @Test
    void aBlankOrMalformedSettingMeansThereIsNoRoute() {
        assertThat(new ReleaseTokenGate("", 10, () -> 0).enabled()).isFalse();
        assertThat(new ReleaseTokenGate("   ", 10, () -> 0).enabled()).isFalse();
        assertThat(new ReleaseTokenGate(null, 10, () -> 0).enabled()).isFalse();
        assertThat(new ReleaseTokenGate("abc", 10, () -> 0).enabled()).isFalse();
        assertThat(new ReleaseTokenGate("z".repeat(64), 10, () -> 0).enabled()).isFalse();
        ReleaseTokenGate off = new ReleaseTokenGate("", 10, () -> 0);
        assertThat(off.matches(TOKEN)).as("nothing matches when there is no setting").isFalse();
        assertThat(off.matches("")).isFalse();
    }

    @Test
    void onlyTheTokenWhoseHashIsConfiguredMatches() {
        ReleaseTokenGate gate = new ReleaseTokenGate(HASH, 10, () -> 0);
        assertThat(gate.enabled()).isTrue();
        assertThat(gate.matches(TOKEN)).isTrue();
        assertThat(new ReleaseTokenGate(HASH.toUpperCase(), 10, () -> 0).matches(TOKEN)).as("the hash may be typed in capitals").isTrue();
        assertThat(gate.matches(TOKEN + " ")).isFalse();
        assertThat(gate.matches(TOKEN.toUpperCase())).isFalse();
        assertThat(gate.matches(HASH)).as("the hash is not the token").isFalse();
        assertThat(gate.matches("")).isFalse();
        assertThat(gate.matches(null)).isFalse();
        assertThat(gate.matches("x".repeat(100_000))).isFalse();
    }

    @Test
    void wrongTokensLockAnAddressForTheRestOfTheMinuteAndOnlyThatAddress() {
        long[] now = {120_000};
        ReleaseTokenGate gate = new ReleaseTokenGate(HASH, 3, () -> now[0]);
        for (int i = 0; i < 3; i++) {
            assertThat(gate.locked("10.0.0.1")).as("failure %d", i).isFalse();
            gate.failed("10.0.0.1");
        }
        assertThat(gate.locked("10.0.0.1")).isTrue();
        assertThat(gate.locked("10.0.0.2")).isFalse();
        now[0] += 59_000;
        assertThat(gate.locked("10.0.0.1")).as("still the same minute").isTrue();
        now[0] += 2_000;
        assertThat(gate.locked("10.0.0.1")).as("a new minute forgets").isFalse();
    }

    @Test
    void anAddressMayCallAtMostThirtyTimesAMinute() {
        long[] now = {0};
        ReleaseTokenGate gate = new ReleaseTokenGate(HASH, 10, () -> now[0]);
        for (int i = 0; i < ReleaseTokenGate.REQUESTS_PER_MINUTE; i++) assertThat(gate.allow("a")).isTrue();
        assertThat(gate.allow("a")).isFalse();
        assertThat(gate.allow("b")).isTrue();
        now[0] += 60_000;
        assertThat(gate.allow("a")).isTrue();
    }
}
