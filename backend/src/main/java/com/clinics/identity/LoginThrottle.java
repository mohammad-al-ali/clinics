package com.clinics.identity;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.HexFormat;
import java.util.OptionalLong;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Durable counters of failed sign-ins (table {@code login_throttle}). Every failure counts against
 * two keys: the SHA-256 of the normalised sign-in identifier (the lower-cased email, or the phone as
 * {@code +9639XXXXXXXX}; see {@link SignInIdentifier}), whether or not an account has it, and the client
 * address. A key that reaches its limit inside the window is locked, and a locked key answers
 * 429 before any password is checked. An unknown identifier is counted and locked exactly like a known
 * one, so the 429 itself is the only difference an attacker sees. A successful sign-in clears the
 * identifier key. The table still calls that kind EMAIL, as it did before phones existed. Writes use their own transactions, so a failure is kept even when the request that
 * caused it is rolled back.
 */
@Component
public class LoginThrottle {
    private final JdbcClient jdbc;
    private final SecurityProperties properties;
    private final TransactionTemplate own;

    public LoginThrottle(JdbcClient jdbc, SecurityProperties properties, PlatformTransactionManager transactions) {
        this.jdbc = jdbc;
        this.properties = properties;
        this.own = new TransactionTemplate(transactions);
        this.own.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    private record Row(int failures, LocalDateTime windowStartedAt, LocalDateTime lockedUntil) {}

    /** Seconds the caller must wait when the identifier or the address is locked now, else empty. Checks no password. */
    public OptionalLong lockedFor(String identifier, String address) {
        LocalDateTime now = now();
        // MAX over no rows is one row holding NULL.
        LocalDateTime until = jdbc.sql("""
                SELECT MAX(locked_until) FROM login_throttle
                WHERE locked_until > :now AND ((kind = 'EMAIL' AND key_hash = :email) OR (kind = 'IP' AND key_hash = :ip))
                """)
                .param("now", now).param("email", identifierKey(identifier)).param("ip", digest(address))
                .query(LocalDateTime.class).list().stream().filter(java.util.Objects::nonNull).findFirst().orElse(null);
        if (until == null) return OptionalLong.empty();
        return OptionalLong.of(Math.max(1, (long) Math.ceil(Duration.between(now, until).toMillis() / 1000.0)));
    }

    /** Counts one failed sign-in (or one wrong current password) against the identifier and the address. */
    public void recordFailure(String identifier, String address) {
        own.executeWithoutResult(status -> {
            LocalDateTime now = now();
            bump("EMAIL", identifierKey(identifier), properties.maxFailuresPerEmail(), now);
            bump("IP", digest(address), properties.maxFailuresPerIp(), now);
        });
        purge();
    }

    /** A successful sign-in forgives the identifier's earlier failures; the address keeps its own count. */
    public void clear(String identifier) {
        jdbc.sql("DELETE FROM login_throttle WHERE kind = 'EMAIL' AND key_hash = :key")
                .param("key", identifierKey(identifier)).update();
    }

    private void bump(String kind, String key, int limit, LocalDateTime now) {
        jdbc.sql("INSERT IGNORE INTO login_throttle (kind, key_hash, failures, window_started_at) VALUES (:kind, :key, 0, :now)")
                .param("kind", kind).param("key", key).param("now", now).update();
        Row row = jdbc.sql("""
                SELECT failures, window_started_at, locked_until FROM login_throttle
                WHERE kind = :kind AND key_hash = :key FOR UPDATE
                """)
                .param("kind", kind).param("key", key).query(Row.class).single();
        if (row.lockedUntil() != null && row.lockedUntil().isAfter(now)) return; // Already locked: nothing more to add.
        boolean fresh = row.lockedUntil() != null
                || !row.windowStartedAt().isAfter(now.minus(properties.failureWindow()));
        int failures = fresh ? 1 : row.failures() + 1;
        jdbc.sql("""
                UPDATE login_throttle SET failures = :failures, window_started_at = :started, locked_until = :until
                WHERE kind = :kind AND key_hash = :key
                """)
                .param("failures", failures).param("started", fresh ? now : row.windowStartedAt())
                .param("until", failures >= limit ? now.plus(properties.lockDuration()) : null)
                .param("kind", kind).param("key", key).update();
    }

    /** Housekeeping only: a failure to purge must never fail a sign-in. */
    private void purge() {
        try {
            own.executeWithoutResult(status -> {
                LocalDateTime now = now();
                jdbc.sql("""
                        DELETE FROM login_throttle WHERE window_started_at < :cutoff
                          AND (locked_until IS NULL OR locked_until < :now) LIMIT 50
                        """)
                        .param("cutoff", now.minus(properties.failureWindow()).minus(1, ChronoUnit.MINUTES))
                        .param("now", now).update();
            });
        } catch (DataAccessException ignored) {
            // The next failure purges again.
        }
    }

    private static LocalDateTime now() {
        return LocalDateTime.now(ZoneOffset.UTC);
    }

    private static String identifierKey(String identifier) {
        return digest(SignInIdentifier.key(identifier));
    }

    private static String digest(String value) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                    .digest((value == null ? "" : value).getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }
}
