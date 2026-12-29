package com.clinics.identity;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.HexFormat;
import java.util.Optional;
import java.util.Set;

/**
 * The devices that may open a session without the code (D106). The device keeps a random token in a cookie that only
 * {@code /api/auth} reads; the table keeps its digest. Each use checks how long it was left unused against what the
 * person chose, the thirty days it lives at most, and that the password is still the one it was made under, so a
 * changed or reset code ends every remembered device. That the membership is still active is the caller's check.
 */
@Component
final class RememberedLogins {
    static final String COOKIE = "clinics_remember";
    static final Duration LIFETIME = Duration.ofDays(30);
    /** After 15 minutes unused, after an hour, or only when the thirty days end. */
    static final Set<Integer> IDLE_MINUTES = Set.of(15, 60, 43_200);

    private final JdbcClient jdbc;
    private final SecureRandom random = new SecureRandom();

    RememberedLogins(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    /** The new token, to be given to the device and kept nowhere else. */
    String issue(String accountId, int idleMinutes) {
        byte[] bytes = new byte[32];
        random.nextBytes(bytes);
        String token = HexFormat.of().formatHex(bytes);
        LocalDateTime now = now();
        jdbc.sql("DELETE FROM remembered_logins WHERE account_id = :account AND expires_at < :now")
                .param("account", accountId).param("now", now).update();
        String hash = jdbc.sql("SELECT password_hash FROM accounts WHERE id = :id").param("id", accountId)
                .query(String.class).single();
        jdbc.sql("""
                INSERT INTO remembered_logins (token_hash, account_id, password_stamp, idle_minutes, last_used_at, expires_at)
                VALUES (:token, :account, :stamp, :idle, :now, :expires)
                """).param("token", digest(token)).param("account", accountId).param("stamp", digest(hash))
                .param("idle", idleMinutes).param("now", now).param("expires", now.plus(LIFETIME)).update();
        return token;
    }

    /** The account the token still signs in, marking it used; empty for any token that no longer does. */
    Optional<String> use(String token) {
        if (token == null) return Optional.empty();
        LocalDateTime now = now();
        record Row(String account, String stamp, int idle, LocalDateTime used, LocalDateTime expires, String password) {}
        Optional<Row> row = jdbc.sql("""
                SELECT r.account_id, r.password_stamp, r.idle_minutes, r.last_used_at, r.expires_at, a.password_hash
                FROM remembered_logins r JOIN accounts a ON a.id = r.account_id WHERE r.token_hash = :token
                """).param("token", digest(token))
                .query((rs, n) -> new Row(rs.getString(1), rs.getString(2), rs.getInt(3),
                        rs.getObject(4, LocalDateTime.class), rs.getObject(5, LocalDateTime.class), rs.getString(6)))
                .optional();
        boolean valid = row.filter(r -> now.isBefore(r.expires()) && now.isBefore(r.used().plusMinutes(r.idle()))
                && r.stamp().equals(digest(r.password()))).isPresent();
        if (!valid) {
            forget(token);
            return Optional.empty();
        }
        touch(digest(token));
        return Optional.of(row.get().account());
    }

    /** The device is in use: its idle time starts again. */
    void touch(String tokenHash) {
        jdbc.sql("UPDATE remembered_logins SET last_used_at = :now WHERE token_hash = :token")
                .param("now", now()).param("token", tokenHash).update();
    }

    void forget(String token) {
        if (token != null) {
            jdbc.sql("DELETE FROM remembered_logins WHERE token_hash = :token").param("token", digest(token)).update();
        }
    }

    private static LocalDateTime now() {
        return LocalDateTime.now(ZoneOffset.UTC);
    }

    static String digest(String text) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(text.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }
}
