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
 *
 * <p><b>The administrator is different.</b> The admin routes are public on the same host, and the administrator's
 * username is not a secret (the owner rejected relying on that). If failures were counted per username across all
 * addresses, anyone who guessed it could lock the real owner out. So for an identifier that starts with {@code admin:}
 * (see {@code AdminAuthController.identifier}) the EMAIL-kind key is a <em>pair</em> key, the digest of the identifier,
 * {@code '|'} and the client address: an outsider's failures lock only (administrator, outsider's address) and never the
 * owner at another address. The IP-kind per-address limit still applies to every address, and a clinic doctor's
 * keys are exactly what they always were. The table and its two kinds do not change.
 *
 * <p>Residual risk: a guesser spread over many addresses is slowed (each address has its own five tries per window and
 * the per-address limit), not stopped. What stops a guess from succeeding is the 12-character password policy and the
 * mandatory second factor; the owner should watch the administrator audit log for sign-in activity he did not do.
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
                .param("now", now).param("email", emailKey(identifier, address)).param("ip", digest(address))
                .query(LocalDateTime.class).list().stream().filter(java.util.Objects::nonNull).findFirst().orElse(null);
        if (until == null) return OptionalLong.empty();
        return OptionalLong.of(Math.max(1, (long) Math.ceil(Duration.between(now, until).toMillis() / 1000.0)));
    }

    /** Counts one failed sign-in (or one wrong current password) against the identifier and the address. */
    public void recordFailure(String identifier, String address) {
        own.executeWithoutResult(status -> {
            LocalDateTime now = now();
            bump("EMAIL", emailKey(identifier, address), properties.maxFailuresPerEmail(), now);
            bump("IP", digest(address), properties.maxFailuresPerIp(), now);
        });
        purge();
    }

    /** A successful sign-in forgives the identifier's earlier failures; the address keeps its own count. */
    public void clear(String identifier) {
        jdbc.sql("DELETE FROM login_throttle WHERE kind = 'EMAIL' AND key_hash = :key")
                .param("key", identifierKey(identifier)).update();
    }

    /**
     * Forgives the failures of this identifier at this address. For an administrator identifier that is the pair key,
     * so signing in from one address never erases an outsider's count at another; for any other identifier it is the
     * same key as {@link #clear(String)}.
     */
    public void clear(String identifier, String address) {
        jdbc.sql("DELETE FROM login_throttle WHERE kind = 'EMAIL' AND key_hash = :key")
                .param("key", emailKey(identifier, address)).update();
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

    /** Administrator identifiers are namespaced with this prefix by the admin controller; a clinic identifier never is. */
    private static final String ADMIN_PREFIX = "admin:";

    /**
     * The EMAIL-kind key: the identifier alone for everyone except the administrator, whose key also names the
     * client address (a text that merely looks like an administrator's, typed on a clinic route, gets the same
     * pair treatment, which can only make it harder to lock anyone).
     */
    private static String emailKey(String identifier, String address) {
        String key = SignInIdentifier.key(identifier);
        if (key.startsWith(ADMIN_PREFIX)) return digest(key + "|" + (address == null ? "" : address));
        return digest(key);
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
