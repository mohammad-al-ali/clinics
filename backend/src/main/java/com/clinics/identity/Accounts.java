package com.clinics.identity;

import java.nio.charset.StandardCharsets;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.Locale;
import java.util.UUID;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import com.clinics.shared.ApiException;

/**
 * Creates the accounts people sign in with: a clinic's doctor (by email, phone, or both) and staff (by
 * phone). Every clinic account has the same secret, a {@link PinPolicy} PIN (D60, D61), when it is created
 * and at every later change, whoever makes the change.
 */
@Component
class Accounts {
    static final int NAME_MAX = 80;

    private final JdbcClient jdbc;
    private final PasswordEncoder passwords;

    Accounts(JdbcClient jdbc, PasswordEncoder passwords) {
        this.jdbc = jdbc;
        this.passwords = passwords;
    }

    record Created(String id, String email, String phone) {}

    /**
     * Stores the account of a clinic's doctor. At least one of the email (lowercase ASCII) and the phone
     * (any spelling {@link PhoneNumbers} reads, else 400 INVALID_PHONE) is required; a blank one counts as
     * absent. {@code name} is required (D63), so no new doctor is listed by a phone or an email. A taken phone answers 409 PHONE_TAKEN; a duplicate email, or another
     * spelling of the same mailbox ({@link EmailAddresses}), fails with a data conflict (409 DATA_CONFLICT). Call it inside the transaction that also stores the membership, so the two
     * commit together.
     */
    Created createDoctor(String rawEmail, String rawPhone, String pin, String name) {
        String email = rawEmail == null || rawEmail.isBlank() ? null : rawEmail.strip().toLowerCase(Locale.ROOT);
        if (email != null && (email.length() < 3 || email.length() > 254 || email.indexOf('@') < 1
                || !StandardCharsets.US_ASCII.newEncoder().canEncode(email))) {
            throw ApiException.invalid("Email must be ASCII.");
        }
        String phone = rawPhone == null || rawPhone.isBlank() ? null : PhoneNumbers.normalise(rawPhone).orElseThrow(() ->
                new ApiException(HttpStatus.BAD_REQUEST, "INVALID_PHONE", "Enter a Syrian mobile number."));
        if (email == null && phone == null) throw ApiException.invalid("An email or a phone number is required.");
        String shown = displayName(name);
        try {
            return insert(email, phone, shown, pin);
        } catch (DuplicateKeyException taken) {
            if (phone != null && phoneExists(phone)) {
                throw ApiException.conflict("PHONE_TAKEN", "This phone number already has an account.");
            }
            throw taken;
        }
    }

    /**
     * Stores a new staff account: a name and a normalised phone (the sign-in name). A duplicate phone
     * fails with a data conflict. Same transaction rule as above.
     */
    Created createStaff(String name, String phone, String pin) {
        return insert(null, phone, displayName(name), pin);
    }

    /** The PIN must meet the {@link PinPolicy}; it is hashed as its Western digits and kept nowhere else. */
    private Created insert(String email, String phone, String name, String pin) {
        PinPolicy.require(pin, phone);
        String id = UUID.randomUUID().toString();
        // The canonical e-mail is unique too, so another spelling of a taken mailbox fails like the same one (a DATA_CONFLICT).
        jdbc.sql("INSERT INTO accounts (id, email, email_canonical, display_name, phone, password_hash, created_at) "
                + "VALUES (:id, :email, :canonical, :name, :phone, :hash, :now)")
                .param("id", id).param("email", email).param("canonical", email == null ? null : EmailAddresses.canonical(email))
                .param("name", name).param("phone", phone)
                .param("hash", passwords.encode(PinPolicy.normalise(pin))).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        return new Created(id, email, phone);
    }

    private boolean phoneExists(String phone) {
        return Boolean.TRUE.equals(jdbc.sql("SELECT EXISTS (SELECT 1 FROM accounts WHERE phone = :phone)")
                .param("phone", phone).query(Boolean.class).single());
    }

    /**
     * Replaces the account's password with a hash of the new one, which must be a PIN ({@link PinPolicy})
     * whatever the account's role and whatever its password was before. The old hash is gone, so the old
     * password no longer signs in, and a session opened with it stops on its next request (see
     * {@link SessionStamp}).
     */
    void changePassword(String accountId, String pin) {
        String phone = jdbc.sql("SELECT COALESCE(phone, '') FROM accounts WHERE id = :id").param("id", accountId)
                .query(String.class).optional().orElseThrow(ApiException::notFound);
        PinPolicy.require(pin, phone.isEmpty() ? null : phone);
        jdbc.sql("UPDATE accounts SET password_hash = :hash WHERE id = :id")
                .param("hash", passwords.encode(PinPolicy.normalise(pin))).param("id", accountId).update();
    }

    /** What the sign-in counters of this account are keyed by: its phone, or its email when it has none. */
    String signInName(String accountId) {
        return jdbc.sql("SELECT COALESCE(phone, email) FROM accounts WHERE id = :id").param("id", accountId)
                .query(String.class).optional().orElseThrow(ApiException::notFound);
    }

    /** A trimmed name of 1 to {@value #NAME_MAX} characters; null or blank answers 400 VALIDATION_FAILED. */
    static String displayName(String raw) {
        String name = raw == null ? "" : raw.strip();
        if (name.isEmpty()) throw ApiException.invalid("The name is required.");
        if (name.length() > NAME_MAX) throw ApiException.invalid("The name is too long.");
        return name;
    }
}
