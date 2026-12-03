package com.clinics;

import java.util.List;
import java.util.Locale;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import com.clinics.identity.Actor;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.PhoneNumbers;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;

/**
 * Test helpers for the accounts of D60 and D61. Every clinic account has an eight-digit PIN: a secretary
 * signs in by phone, a doctor by email or phone. A session names the account id, so a test that knows
 * only the email or phone it created finds the caller here.
 */
public final class TestAccounts {
    /** An acceptable PIN: eight digits, no run, not the end of any phone built by {@link #phone}. */
    public static final String PIN = "73918264";
    /**
     * An acceptable PIN for a clinic's doctor (D61). It differs from {@link #PIN} so that a test can tell
     * a doctor's secret from a secretary's.
     */
    public static final String DOCTOR_PIN = "60482715";

    private TestAccounts() {}

    /** A Syrian mobile number, in the 09xxxxxxxx spelling, derived from the seed so that each seed has its own. */
    public static String phone(String seed) {
        return "09" + String.format(Locale.ROOT, "%08d", Math.floorMod(seed.hashCode(), 100_000_000));
    }

    /** A secretary on the preset whose phone is {@link #phone}(seed) and whose PIN is {@link #PIN}. */
    public static StaffService.NewMember secretary(String seed) {
        return new StaffService.NewMember("سكرتيرة تجريبية", phone(seed), PIN, Role.SECRETARY, "سكرتيرة", false);
    }

    /** The caller of the account that signs in with this email or phone, as the server resolves it. */
    public static Optional<Actor> find(ClinicContext clinics, JdbcTemplate jdbc, String emailOrPhone) {
        List<String> ids = jdbc.queryForList("SELECT id FROM accounts WHERE email = ? OR phone = ?", String.class,
                emailOrPhone.strip().toLowerCase(Locale.ROOT), PhoneNumbers.normalise(emailOrPhone).orElse(""));
        return ids.isEmpty() ? Optional.empty() : clinics.find(ids.get(0));
    }
}
