package com.clinics.identity;

import java.nio.charset.StandardCharsets;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.Locale;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import com.clinics.shared.ApiException;

/**
 * Creates the accounts people sign in with: a clinic's doctor (by email, with the strong
 * {@link PasswordPolicy}) and staff (by phone, with a {@link PinPolicy} PIN). The policy that applies
 * to a later change follows the account's role, not the caller.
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

    private record Identity(String email, String phone) {}

    /**
     * Stores a new account with a lowercase ASCII email and a hashed password that meets the
     * {@link PasswordPolicy}; {@code name} is optional. A duplicate email fails with a data conflict.
     * Call it inside the transaction that also stores the membership, so the two commit together.
     */
    Created createWithEmail(String rawEmail, String password, String name) {
        String email = rawEmail == null ? "" : rawEmail.strip().toLowerCase(Locale.ROOT);
        if (email.length() < 3 || email.length() > 254 || email.indexOf('@') < 1
                || !StandardCharsets.US_ASCII.newEncoder().canEncode(email)) {
            throw ApiException.invalid("Email must be ASCII.");
        }
        PasswordPolicy.require(email, password);
        String id = UUID.randomUUID().toString();
        jdbc.sql("INSERT INTO accounts (id, email, display_name, password_hash, created_at) "
                + "VALUES (:id, :email, :name, :hash, :now)")
                .param("id", id).param("email", email).param("name", displayName(name, false))
                .param("hash", passwords.encode(password)).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        return new Created(id, email, null);
    }

    /**
     * Stores a new staff account: a name, a normalised phone (the sign-in name), and a PIN that meets
     * the {@link PinPolicy}. A duplicate phone fails with a data conflict. Same transaction rule as above.
     */
    Created createStaff(String name, String phone, String pin) {
        String shown = displayName(name, true);
        PinPolicy.require(pin, phone);
        String id = UUID.randomUUID().toString();
        jdbc.sql("INSERT INTO accounts (id, display_name, phone, password_hash, created_at) "
                + "VALUES (:id, :name, :phone, :hash, :now)")
                .param("id", id).param("name", shown).param("phone", phone)
                .param("hash", passwords.encode(PinPolicy.normalise(pin))).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        return new Created(id, null, phone);
    }

    /**
     * Replaces the account's password with a hash of the new one. A secretary's must be a PIN
     * ({@link PinPolicy}); anyone else's meets the {@link PasswordPolicy}. The old hash is gone, so
     * the old password no longer signs in, and a session opened with it stops on its next request
     * (see {@link SessionStamp}).
     */
    void changePassword(String accountId, String password) {
        Identity identity = jdbc.sql("SELECT email, phone FROM accounts WHERE id = :id").param("id", accountId)
                .query(Identity.class).optional().orElseThrow(ApiException::notFound);
        String stored;
        if (usesPin(accountId)) {
            PinPolicy.require(password, identity.phone());
            stored = PinPolicy.normalise(password);
        } else {
            PasswordPolicy.require(identity.email(), password);
            stored = password;
        }
        jdbc.sql("UPDATE accounts SET password_hash = :hash WHERE id = :id")
                .param("hash", passwords.encode(stored)).param("id", accountId).update();
    }

    /** True when the account's password is a PIN: it belongs to a secretary and to no doctor. */
    boolean usesPin(String accountId) {
        return Boolean.TRUE.equals(jdbc.sql("""
                SELECT EXISTS (SELECT 1 FROM clinic_memberships m WHERE m.account_id = :id AND m.role = 'SECRETARY')
                       AND NOT EXISTS (SELECT 1 FROM clinic_memberships m WHERE m.account_id = :id AND m.role = 'DOCTOR')
                """).param("id", accountId).query(Boolean.class).single());
    }

    /** What the sign-in counters of this account are keyed by: its phone, or its email when it has none. */
    String signInName(String accountId) {
        return jdbc.sql("SELECT COALESCE(phone, email) FROM accounts WHERE id = :id").param("id", accountId)
                .query(String.class).optional().orElseThrow(ApiException::notFound);
    }

    /** A trimmed name of 1 to {@value #NAME_MAX} characters; when optional, blank or null is no name. */
    static String displayName(String raw, boolean required) {
        String name = raw == null ? "" : raw.strip();
        if (name.isEmpty()) {
            if (required) throw ApiException.invalid("The name is required.");
            return null;
        }
        if (name.length() > NAME_MAX) throw ApiException.invalid("The name is too long.");
        return name;
    }
}
