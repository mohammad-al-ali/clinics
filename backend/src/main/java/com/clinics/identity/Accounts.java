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

/** Creates the accounts people sign in with, for a new clinic's doctor and for staff alike. */
@Component
class Accounts {
    private final JdbcClient jdbc;
    private final PasswordEncoder passwords;

    Accounts(JdbcClient jdbc, PasswordEncoder passwords) {
        this.jdbc = jdbc;
        this.passwords = passwords;
    }

    record Created(String id, String email) {}

    /**
     * Stores a new account with a lowercase ASCII email and a hashed password of 12 characters to
     * 72 UTF-8 bytes. A duplicate email fails with a data conflict. Call it inside the transaction
     * that also stores the membership, so the two commit together.
     */
    Created create(String rawEmail, String password) {
        String email = rawEmail == null ? "" : rawEmail.strip().toLowerCase(Locale.ROOT);
        if (email.length() < 3 || email.length() > 254 || email.indexOf('@') < 1
                || !StandardCharsets.US_ASCII.newEncoder().canEncode(email)
                || password == null || password.length() < 12
                || password.getBytes(StandardCharsets.UTF_8).length > 72) {
            throw ApiException.invalid("Email must be ASCII and the password 12 characters to 72 UTF-8 bytes.");
        }
        String id = UUID.randomUUID().toString();
        jdbc.sql("INSERT INTO accounts (id, email, password_hash, created_at) VALUES (:id, :email, :hash, :now)")
                .param("id", id).param("email", email).param("hash", passwords.encode(password))
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        return new Created(id, email);
    }

    /**
     * Replaces the account's password with a hash of the new one, under the same policy as
     * {@link #create}. The old hash is gone, so the old password no longer signs in, and a session
     * opened with it stops on its next request (see {@link SessionStamp}).
     */
    void changePassword(String accountId, String password) {
        if (password == null || password.length() < 12 || password.getBytes(StandardCharsets.UTF_8).length > 72) {
            throw ApiException.invalid("The password must be 12 characters to 72 UTF-8 bytes.");
        }
        jdbc.sql("UPDATE accounts SET password_hash = :hash WHERE id = :id")
                .param("hash", passwords.encode(password)).param("id", accountId).update();
    }
}
