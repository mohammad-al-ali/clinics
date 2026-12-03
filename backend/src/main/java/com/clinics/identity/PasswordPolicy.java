package com.clinics.identity;

import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import org.springframework.http.HttpStatus;
import com.clinics.shared.ApiException;

/**
 * Reserved for the super-admin accounts of increment 1.5: no clinic flow calls it since D61, because
 * every clinic account (doctor and staff) chooses an eight-digit PIN ({@link PinPolicy}). Only
 * {@link Reason} is shared with the PIN rule. The rules: at least 12 characters and at most 72 UTF-8
 * bytes (the limit of bcrypt), not the email or its local part, and not a common password.
 * A refusal says only that the password is weak and gives a generic {@link Reason}; it never
 * repeats the password or says which list matched.
 */
public final class PasswordPolicy {
    public static final int MIN_LENGTH = 12;
    public static final int MAX_BYTES = 72;

    /** The first three are for passwords, the last two for the PIN of a clinic account ({@link PinPolicy}). */
    public enum Reason { TOO_SHORT, TOO_COMMON, SAME_AS_EMAIL, PIN_FORMAT, PIN_OBVIOUS }

    /**
     * Passwords that attackers try first, lower-cased. Entries shorter than the minimum length are
     * already refused as too short, so the list holds the common ones that are long enough.
     */
    private static final Set<String> COMMON = Set.copyOf(List.of((
            "123456789012 1234567890123 12345678901234 123456789012345 1234567890123456 0123456789012 0123456789ab "
            + "111111111111 000000000000 222222222222 555555555555 666666666666 777777777777 888888888888 "
            + "999999999999 112233445566 121212121212 123123123123 123456123456 123456654321 654321654321 "
            + "987654321098 098765432109 147258369147 147258369000 159753159753 123654789123 12345678abcd "
            + "12345678qwer 1q2w3e4r5t6y 1q2w3e4r5t6y7u 1qaz2wsx3edc 1qaz2wsx3edc4rfv qazwsxedcrfv qazwsxedcrfvtgb "
            + "zaq12wsxcde3 qwertyuiop12 qwertyuiop123 qwertyuiop1234 qwertyuiopas qwertyuiopasdfghjkl "
            + "qwertyuiopasdfghjklzxcvbnm asdfghjkl123 asdfghjklzxc asdfghjklzxcvbnm zxcvbnm12345 qwertyqwerty "
            + "qwerty123456 qwerty1234567 qwerty@123456 1234qwer1234 1234qwerasdf qwer1234asdf abcdefghijkl "
            + "abcdefghijklmnop abcdefghijklmnopqrstuvwxyz abcd12345678 abc123456789 abcd@12345678 a1b2c3d4e5f6 "
            + "1a2b3c4d5e6f aaaaaaaaaaaa password1234 password12345 password123456 password1234567 passwordpassword "
            + "password!123 password@123 password#123 p@ssw0rd1234 p@ssword1234 passw0rd1234 passw0rd12345 "
            + "administrator administrator1 administrator123 admin1234567 admin123456 admin@123456 adminadmin123 "
            + "adminadminadmin welcome12345 welcome123456 welcome1234567 letmein123456 letmein12345 letmeinletmein "
            + "iloveyou1234 iloveyou12345 iloveyou123456 changeme1234 changeme12345 changeme123456 changemechangeme "
            + "trustno1trustno1 football1234 football12345 baseball1234 superman1234 monkey123456 dragon123456 "
            + "sunshine1234 princess1234 whatever1234 shadow123456 master123456 michael123456 jordan123456 "
            + "charlie123456 starwars1234 google123456 facebook1234 test12345678 testtest1234 test123456789 "
            + "user12345678 guest12345678 default12345 temp12345678 temporary1234 clinic123456 clinics123456 "
            + "dentist12345 doctor123456 secretary1234 mysql1234567 ١٢٣٤٥٦٧٨٩٠١٢ ١٢٣٤٥٦٧٨٩٠١٢٣ ٠٠٠٠٠٠٠٠٠٠٠٠ "
            + "١١١١١١١١١١١١ كلمةالمرور١٢٣٤ كلمةالسر١٢٣٤٥٦").split("\\s+")));

    private PasswordPolicy() {}

    /** The first rule the password breaks for this account email, if any. */
    public static Optional<Reason> violation(String email, String password) {
        if (password == null || password.strip().isEmpty() || password.length() < MIN_LENGTH) {
            return Optional.of(Reason.TOO_SHORT);
        }
        String lowered = password.strip().toLowerCase(Locale.ROOT);
        String address = email == null ? "" : email.strip().toLowerCase(Locale.ROOT);
        String local = address.contains("@") ? address.substring(0, address.indexOf('@')) : address;
        if (!address.isEmpty() && (lowered.equals(address) || lowered.equals(local))) {
            return Optional.of(Reason.SAME_AS_EMAIL);
        }
        if (COMMON.contains(lowered) || lowered.chars().distinct().count() == 1) return Optional.of(Reason.TOO_COMMON);
        return Optional.empty();
    }

    /**
     * Answers 400 WEAK_PASSWORD with a {@link Reason} when the password breaks a rule, and 400
     * VALIDATION_FAILED when it is longer than 72 UTF-8 bytes.
     */
    public static void require(String email, String password) {
        Optional<Reason> reason = violation(email, password);
        if (reason.isPresent()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "WEAK_PASSWORD", "Choose a stronger password.",
                    Map.of("reason", reason.get().name()), null);
        }
        if (password.getBytes(StandardCharsets.UTF_8).length > MAX_BYTES) {
            throw ApiException.invalid("The password must be 12 characters to 72 UTF-8 bytes.");
        }
    }
}
