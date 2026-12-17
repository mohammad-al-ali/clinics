package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import org.junit.jupiter.api.Test;

/** RFC 6238's own test vectors (SHA-1, secret "12345678901234567890"), then the one-time and window rules. */
class TotpTest {
    private static final byte[] RFC_SECRET = "12345678901234567890".getBytes(StandardCharsets.US_ASCII);

    @Test
    void producesTheRfcVectors() {
        long[][] vectors = {{59, 94287082}, {1111111109L, 7081804}, {1111111111L, 14050471}, {1234567890L, 89005924},
                {2000000000L, 69279037}, {20000000000L, 65353130}};
        for (long[] vector : vectors) {
            assertThat((long) Totp.code(RFC_SECRET, vector[0] / 30, 8)).as("time " + vector[0]).isEqualTo(vector[1]);
        }
    }

    @Test
    void acceptsTheCurrentAndNeighbouringStepsButNotFurther() {
        Instant now = Instant.ofEpochSecond(1_800_000_015L);
        long step = Totp.stepAt(now);
        for (long offset = -1; offset <= 1; offset++) {
            assertThat(Totp.match(RFC_SECRET, six(step + offset), now, -1)).as("offset " + offset).hasValue(step + offset);
        }
        assertThat(Totp.match(RFC_SECRET, six(step + 2), now, -1)).isEmpty();
        assertThat(Totp.match(RFC_SECRET, six(step - 2), now, -1)).isEmpty();
    }

    @Test
    void aCodeWorksOnlyOnceBecauseTheCallerPassesTheLastAcceptedStep() {
        Instant now = Instant.ofEpochSecond(1_800_000_015L);
        long step = Totp.stepAt(now);
        assertThat(Totp.match(RFC_SECRET, six(step), now, step - 1)).hasValue(step);
        assertThat(Totp.match(RFC_SECRET, six(step), now, step)).isEmpty();
    }

    @Test
    void rejectsAnythingThatIsNotSixDigits() {
        Instant now = Instant.ofEpochSecond(1_800_000_015L);
        long step = Totp.stepAt(now);
        assertThat(Totp.match(RFC_SECRET, null, now, -1)).isEmpty();
        assertThat(Totp.match(RFC_SECRET, "12345", now, -1)).isEmpty();
        assertThat(Totp.match(RFC_SECRET, "1234567", now, -1)).isEmpty();
        assertThat(Totp.match(RFC_SECRET, "12a456", now, -1)).isEmpty();
        // Spaces typed by the person are ignored.
        String code = six(step);
        assertThat(Totp.match(RFC_SECRET, code.substring(0, 3) + " " + code.substring(3), now, -1)).hasValue(step);
    }

    @Test
    void base32MatchesRfc4648() {
        assertThat(Totp.base32("foobar".getBytes(StandardCharsets.US_ASCII))).isEqualTo("MZXW6YTBOI");
        assertThat(Totp.base32("fooba".getBytes(StandardCharsets.US_ASCII))).isEqualTo("MZXW6YTB");
        assertThat(Totp.base32(new byte[0])).isEmpty();
    }

    private static String six(long step) {
        return String.format("%06d", Totp.code(RFC_SECRET, step, 6));
    }
}
