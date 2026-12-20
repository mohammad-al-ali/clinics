package com.clinics.licensing;

import static org.assertj.core.api.Assertions.assertThat;
import java.time.Duration;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.Test;

/** What applies "now" for a stored licence, with no database: the date arithmetic and the defaults. */
class LicenseEffectiveTest {
    private static final Instant NOW = Instant.parse("2026-12-17T12:00:00Z");
    private static final int GRACE = 30;

    private static LicenseService.Effective effective(LicenseStatus status, Instant trialEnd, Instant validUntil, Enforcement override) {
        return effective(status, trialEnd, validUntil, override, NOW.minus(Duration.ofDays(400)), GRACE);
    }

    private static LicenseService.Effective effective(LicenseStatus status, Instant trialEnd, Instant validUntil, Enforcement override,
                                                      Instant updatedAt, int graceDays) {
        return LicenseService.effective(Optional.of(new LicenseService.Row(status, trialEnd, validUntil, override, updatedAt)), NOW,
                () -> graceDays);
    }

    @Test
    void aTrialEndsAtItsDateExactlyAndNotAfter() {
        assertThat(effective(LicenseStatus.TRIAL, NOW.plusSeconds(1), null, null).usable()).isTrue();
        var ended = effective(LicenseStatus.TRIAL, NOW, null, null);
        assertThat(ended.status()).isEqualTo(LicenseStatus.EXPIRED);
        assertThat(ended.enforcement()).isEqualTo(Enforcement.READ_ONLY);
        assertThat(ended.endsAt()).isEqualTo(NOW);
        assertThat(ended.blocksAt()).as("read-only for the owner's days, then blocked").isEqualTo(NOW.plus(Duration.ofDays(GRACE)));
    }

    @Test
    void anActiveLicenceWithoutADateNeverEnds() {
        assertThat(effective(LicenseStatus.ACTIVE, null, null, null).usable()).isTrue();
        assertThat(effective(LicenseStatus.ACTIVE, null, NOW.minusSeconds(1), null).status()).isEqualTo(LicenseStatus.EXPIRED);
    }

    @Test
    void defaultsAreReadOnlyWhenExpiredBlockedWhenSuspendedAndAlwaysBlockedWhenRevoked() {
        assertThat(effective(LicenseStatus.EXPIRED, null, null, null, NOW, GRACE).enforcement()).isEqualTo(Enforcement.READ_ONLY);
        assertThat(effective(LicenseStatus.SUSPENDED, null, null, null).enforcement()).isEqualTo(Enforcement.BLOCK);
        assertThat(effective(LicenseStatus.SUSPENDED, null, null, Enforcement.READ_ONLY).enforcement()).isEqualTo(Enforcement.READ_ONLY);
        assertThat(effective(LicenseStatus.REVOKED, null, null, Enforcement.READ_ONLY).enforcement()).isEqualTo(Enforcement.BLOCK);
    }

    @Test
    void anExpiredLicenceIsReadOnlyUntilTheGraceEndsAndBlockedFromThatSecond() {
        Instant ended = NOW.minus(Duration.ofDays(GRACE)).plusSeconds(1);
        var inside = effective(LicenseStatus.ACTIVE, null, ended, null);
        assertThat(inside.enforcement()).isEqualTo(Enforcement.READ_ONLY);
        assertThat(inside.blocksAt()).isEqualTo(NOW.plusSeconds(1));

        var exactly = effective(LicenseStatus.ACTIVE, null, NOW.minus(Duration.ofDays(GRACE)), null);
        assertThat(exactly.enforcement()).as("the last second of the grace is over").isEqualTo(Enforcement.BLOCK);
        assertThat(exactly.status()).isEqualTo(LicenseStatus.EXPIRED);
        assertThat(exactly.blocksAt()).isNull();
        assertThat(effective(LicenseStatus.TRIAL, NOW.minus(Duration.ofDays(400)), null, null).enforcement()).isEqualTo(Enforcement.BLOCK);
    }

    @Test
    void zeroGraceDaysBlocksAtOnce() {
        var expired = effective(LicenseStatus.TRIAL, NOW, null, null, NOW, 0);
        assertThat(expired.enforcement()).isEqualTo(Enforcement.BLOCK);
        assertThat(expired.usable()).isFalse();
    }

    @Test
    void anExpiryTheOwnerSetByHandCountsFromItsDateOrElseFromWhenHeSetIt() {
        Instant setThreeDaysAgo = NOW.minus(Duration.ofDays(3));
        assertThat(effective(LicenseStatus.EXPIRED, null, null, null, setThreeDaysAgo, GRACE).blocksAt())
                .isEqualTo(setThreeDaysAgo.plus(Duration.ofDays(GRACE)));
        assertThat(effective(LicenseStatus.EXPIRED, null, null, null, NOW.minus(Duration.ofDays(31)), GRACE).enforcement())
                .isEqualTo(Enforcement.BLOCK);
        // A date on the row wins over the time of the last edit.
        assertThat(effective(LicenseStatus.EXPIRED, null, NOW.minus(Duration.ofDays(40)), null, NOW, GRACE).enforcement())
                .isEqualTo(Enforcement.BLOCK);
    }

    @Test
    void anEnforcementTheOwnerChoseForTheClinicNeverChangesWithTime() {
        var readOnly = effective(LicenseStatus.ACTIVE, null, NOW.minus(Duration.ofDays(900)), Enforcement.READ_ONLY);
        assertThat(readOnly.enforcement()).as("an explicit READ_ONLY stays read-only after any number of days").isEqualTo(Enforcement.READ_ONLY);
        assertThat(readOnly.blocksAt()).isNull();
        assertThat(effective(LicenseStatus.TRIAL, NOW.minusSeconds(5), null, Enforcement.BLOCK).enforcement()).isEqualTo(Enforcement.BLOCK);
    }

    @Test
    void theGraceNeverTouchesASuspendedOrRevokedClinic() {
        assertThat(effective(LicenseStatus.SUSPENDED, null, null, null, NOW, 365).enforcement()).isEqualTo(Enforcement.BLOCK);
        assertThat(effective(LicenseStatus.REVOKED, null, null, null, NOW, 365).enforcement()).isEqualTo(Enforcement.BLOCK);
    }

    @Test
    void aMissingLicenceIsRevoked() {
        var missing = LicenseService.effective(Optional.empty(), NOW, () -> GRACE);
        assertThat(missing.status()).isEqualTo(LicenseStatus.REVOKED);
        assertThat(missing.usable()).isFalse();
    }
}
