package com.clinics.identity;

import java.util.Map;
import java.util.Optional;
import java.util.regex.Pattern;
import org.springframework.http.HttpStatus;
import com.clinics.identity.PasswordPolicy.Reason;
import com.clinics.shared.ApiException;

/**
 * The password rule for every clinic account, the doctor's and the staff's alike (D60, D61): a
 * permanent PIN of exactly eight digits. The owner accepted that this is weaker than a long password;
 * what makes it acceptable online is the sign-in lock ({@link LoginThrottle}). Arabic-Indic and Persian digits are
 * read as Western digits. Obvious PINs are refused: one digit repeated, a plain ascending or
 * descending run (12345678, 87654321, 23456789; a run may wrap from 9 to 0), and the last eight
 * digits of the person's own phone number. A refusal gives only a generic {@link Reason}, never the PIN.
 */
public final class PinPolicy {
    public static final int LENGTH = 8;
    private static final Pattern FORMAT = Pattern.compile("[0-9]{" + LENGTH + "}");

    private PinPolicy() {}

    /** The PIN with Western digits, which is the text that is hashed and later compared. */
    public static String normalise(String pin) {
        return Digits.western(pin);
    }

    /**
     * @param phone the person's normalised phone number, or null when the account has none
     * @return the first rule the PIN breaks, if any
     */
    public static Optional<Reason> violation(String pin, String phone) {
        String digits = normalise(pin);
        if (!FORMAT.matcher(digits).matches()) return Optional.of(Reason.PIN_FORMAT);
        if (obvious(digits) || (phone != null && ownNumber(digits, phone))) return Optional.of(Reason.PIN_OBVIOUS);
        return Optional.empty();
    }

    /** Answers 400 WEAK_PASSWORD with a {@link Reason} when the PIN breaks a rule. */
    public static void require(String pin, String phone) {
        Optional<Reason> reason = violation(pin, phone);
        if (reason.isPresent()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "WEAK_PASSWORD", "Choose a different PIN.",
                    Map.of("reason", reason.get().name()), null);
        }
    }

    private static boolean obvious(String digits) {
        boolean same = true;
        boolean up = true;
        boolean down = true;
        for (int i = 1; i < digits.length(); i++) {
            int step = Math.floorMod(digits.charAt(i) - digits.charAt(i - 1), 10);
            same &= step == 0;
            up &= step == 1;
            down &= step == 9;
        }
        return same || up || down;
    }

    /** The last eight digits of the phone number (the mobile part without its leading 9). */
    private static boolean ownNumber(String digits, String phone) {
        String own = phone.replaceAll("[^0-9]", "");
        return own.length() >= LENGTH && own.substring(own.length() - LENGTH).equals(digits);
    }
}
