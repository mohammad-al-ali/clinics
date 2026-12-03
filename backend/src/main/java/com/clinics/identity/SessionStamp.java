package com.clinics.identity;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import jakarta.servlet.http.HttpSession;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;

/**
 * Ties a session to the password it was opened with. Signing in stores a SHA-256 digest of the
 * account's stored password hash in the session; {@link ActiveMembershipFilter} compares it with the
 * stored hash on every request. A password changed by the doctor (docs/STAFF_ACCESS.md) or by the
 * person produces a new salted hash, so every older session stops on its next request; the person's
 * own session calls {@link #remember} again and keeps working. The password itself is never kept;
 * the session holds only a digest of the hash, on the server.
 */
@Component
final class SessionStamp {
    private static final String ATTRIBUTE = SessionStamp.class.getName();

    private final JdbcClient jdbc;

    SessionStamp(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    /** Called when the person has just signed in with the current password. */
    void remember(HttpSession session, String accountId) {
        String stamp = current(accountId);
        if (stamp != null) session.setAttribute(ATTRIBUTE, stamp);
    }

    /** Whether the session was opened with the account's current password. A session without a stamp is not. */
    boolean matches(HttpSession session, String accountId) {
        if (session == null) return false;
        Object remembered = session.getAttribute(ATTRIBUTE);
        String current = current(accountId);
        return current != null && current.equals(remembered);
    }

    private String current(String accountId) {
        return jdbc.sql("SELECT password_hash FROM accounts WHERE id = :id").param("id", accountId)
                .query(String.class).optional().map(SessionStamp::digest).orElse(null);
    }

    private static String digest(String hash) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(hash.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }
}
