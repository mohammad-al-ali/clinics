package com.clinics.admin;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.Base64;
import java.util.HexFormat;
import java.util.Optional;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import com.clinics.shared.ApiException;

/**
 * Administrator tokens. A token is 32 random bytes; the database keeps only its SHA-256, so a copy of the database
 * cannot be used to sign in. A FULL token expires after 15 minutes without use and 12 hours after it was issued;
 * a token that only proves the password or enrols the authenticator is short-lived and can do nothing else.
 */
@Service
public class AdminSessions {
    /** PASSWORD_CHANGE may only replace a temporary password (a new administrator's first step). */
    public enum Kind { PENDING_MFA, ENROLLING, FULL, PASSWORD_CHANGE }

    /** Who the token belongs to and what it may do. {@code mfaAt} is when the second factor was last proven. */
    public record Principal(String adminId, String username, Kind kind, Instant mfaAt, String tokenHash) {}

    static final Duration IDLE = Duration.ofMinutes(15);
    static final Duration ABSOLUTE = Duration.ofHours(12);
    static final Duration CHALLENGE = Duration.ofMinutes(5);
    static final Duration ENROLMENT = Duration.ofMinutes(15);
    /** How long after proving the second factor a sensitive action is allowed without asking again. */
    static final Duration STEP_UP_WINDOW = Duration.ofMinutes(5);
    static final int MAX_CODE_ATTEMPTS = 5;
    private static final SecureRandom RANDOM = new SecureRandom();

    private final JdbcClient jdbc;

    public AdminSessions(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    /** Issues a token and returns its raw value, which is shown once and never stored. */
    public String issue(String adminId, Kind kind, boolean secondFactorProvenNow) {
        byte[] raw = new byte[32];
        RANDOM.nextBytes(raw);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(raw);
        LocalDateTime now = now();
        Duration life = switch (kind) { case PENDING_MFA -> CHALLENGE; case ENROLLING, PASSWORD_CHANGE -> ENROLMENT; case FULL -> IDLE; };
        jdbc.sql("DELETE FROM admin_session WHERE expires_at < :now").param("now", now).update();
        jdbc.sql("""
                INSERT INTO admin_session (token_hash, admin_id, kind, attempts, created_at, last_seen_at, expires_at, mfa_at)
                VALUES (:hash, :admin, :kind, 0, :now, :now, :expires, :mfa)
                """).param("hash", hash(token)).param("admin", adminId).param("kind", kind.name()).param("now", now)
                .param("expires", now.plus(life)).param("mfa", secondFactorProvenNow ? now : null).update();
        return token;
    }

    /** The token's owner, or empty when it is unknown, expired, or its administrator is disabled. A FULL token's idle time restarts. */
    public Optional<Principal> authenticate(String token) {
        if (token == null || token.isBlank() || token.length() > 100) return Optional.empty();
        LocalDateTime now = now();
        record Row(String adminId, String username, String kind, LocalDateTime created, LocalDateTime mfaAt) {}
        Optional<Row> row = jdbc.sql("""
                SELECT s.admin_id, u.username, s.kind, s.created_at, s.mfa_at FROM admin_session s
                JOIN admin_user u ON u.id = s.admin_id AND u.status = 'ACTIVE'
                WHERE s.token_hash = :hash AND s.expires_at > :now
                """).param("hash", hash(token)).param("now", now)
                .query((rs, n) -> new Row(rs.getString(1), rs.getString(2), rs.getString(3),
                        rs.getObject(4, LocalDateTime.class), rs.getObject(5, LocalDateTime.class))).optional();
        if (row.isEmpty()) return Optional.empty();
        Kind kind = Kind.valueOf(row.get().kind());
        if (kind == Kind.FULL) {
            LocalDateTime end = row.get().created().plus(ABSOLUTE);
            if (!end.isAfter(now)) return Optional.empty();
            LocalDateTime next = now.plus(IDLE).isBefore(end) ? now.plus(IDLE) : end;
            jdbc.sql("UPDATE admin_session SET last_seen_at = :now, expires_at = :next WHERE token_hash = :hash")
                    .param("now", now).param("next", next).param("hash", hash(token)).update();
        }
        return Optional.of(new Principal(row.get().adminId(), row.get().username(), kind,
                row.get().mfaAt() == null ? null : row.get().mfaAt().toInstant(ZoneOffset.UTC), hash(token)));
    }

    public void revoke(Principal principal) {
        jdbc.sql("DELETE FROM admin_session WHERE token_hash = :hash").param("hash", principal.tokenHash()).update();
    }

    public void revokeAll(String adminId) {
        jdbc.sql("DELETE FROM admin_session WHERE admin_id = :admin").param("admin", adminId).update();
    }

    /** Counts a wrong code on this token; after {@value #MAX_CODE_ATTEMPTS} the token is deleted and the password must be sent again. */
    public void wrongCode(Principal principal) {
        jdbc.sql("UPDATE admin_session SET attempts = attempts + 1 WHERE token_hash = :hash").param("hash", principal.tokenHash()).update();
        jdbc.sql("DELETE FROM admin_session WHERE token_hash = :hash AND attempts >= :max")
                .param("hash", principal.tokenHash()).param("max", MAX_CODE_ATTEMPTS).update();
    }

    public void markSecondFactor(Principal principal) {
        jdbc.sql("UPDATE admin_session SET mfa_at = :now WHERE token_hash = :hash").param("now", now()).param("hash", principal.tokenHash()).update();
    }

    /** Answers 401 STEP_UP_REQUIRED unless the second factor was proven in the last five minutes. */
    public static void requireRecentSecondFactor(Principal principal) {
        if (principal.mfaAt() == null || principal.mfaAt().plus(STEP_UP_WINDOW).isBefore(Instant.now())) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, "STEP_UP_REQUIRED", "Enter an authenticator code or confirm with the fingerprint to continue.");
        }
    }

    static String hash(String token) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(token.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }

    private static LocalDateTime now() {
        return LocalDateTime.now(ZoneOffset.UTC);
    }
}
