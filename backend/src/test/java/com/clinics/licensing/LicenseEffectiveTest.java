package com.clinics.licensing;

import static org.assertj.core.api.Assertions.assertThat;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.Test;

/** What applies "now" for a stored licence, with no database: the date arithmetic and the defaults. */
class LicenseEffectiveTest {
    private static final Instant NOW = Instant.parse("2026-12-17T12:00:00Z");

    private static LicenseService.Effective effective(LicenseStatus status, Instant trialEnd, Instant validUntil, Enforcement override) {
        return LicenseService.effective(Optional.of(new LicenseService.Row(status, trialEnd, validUntil, override)), NOW);
    }

    @Test
    void aTrialEndsAtItsDateExactlyAndNotAfter() {
        assertThat(effective(LicenseStatus.TRIAL, NOW.plusSeconds(1), null, null).usable()).isTrue();
        var ended = effective(LicenseStatus.TRIAL, NOW, null, null);
        assertThat(ended.status()).isEqualTo(LicenseStatus.EXPIRED);
        assertThat(ended.enforcement()).isEqualTo(Enforcement.READ_ONLY);
        assertThat(ended.endsAt()).isEqualTo(NOW);
    }

    @Test
    void anActiveLicenceWithoutADateNeverEnds() {
        assertThat(effective(LicenseStatus.ACTIVE, null, null, null).usable()).isTrue();
        assertThat(effective(LicenseStatus.ACTIVE, null, NOW.minusSeconds(1), null).status()).isEqualTo(LicenseStatus.EXPIRED);
    }

    @Test
    void defaultsAreReadOnlyWhenExpiredBlockedWhenSuspendedAndAlwaysBlockedWhenRevoked() {
        assertThat(effective(LicenseStatus.EXPIRED, null, null, null).enforcement()).isEqualTo(Enforcement.READ_ONLY);
        assertThat(effective(LicenseStatus.SUSPENDED, null, null, null).enforcement()).isEqualTo(Enforcement.BLOCK);
        assertThat(effective(LicenseStatus.SUSPENDED, null, null, Enforcement.READ_ONLY).enforcement()).isEqualTo(Enforcement.READ_ONLY);
        assertThat(effective(LicenseStatus.REVOKED, null, null, Enforcement.READ_ONLY).enforcement()).isEqualTo(Enforcement.BLOCK);
    }

    @Test
    void aMissingLicenceIsRevoked() {
        var missing = LicenseService.effective(Optional.empty(), NOW);
        assertThat(missing.status()).isEqualTo(LicenseStatus.REVOKED);
        assertThat(missing.usable()).isFalse();
    }
}
