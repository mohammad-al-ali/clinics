package com.clinics.admin;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.HexFormat;
import java.util.List;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * What the administrator did, append-only and chained: every row stores the hash of the row before it, so a deleted
 * or edited row is found by {@link #verify}. Appends are serialised on the one row of {@code admin_audit_head}.
 * Details are short metadata (an old and a new status, a reason), never a password, a code, or patient data.
 */
@Service
public class AdminAuditLog {
    public enum Action { ADMIN_CREATED, ADMIN_LOGIN, ADMIN_LOGOUT, ADMIN_MFA_ENROLLED, ADMIN_STEP_UP, ADMIN_RECOVERY_CODE_USED,
        CLINIC_CREATED, LICENSE_CHANGED,
        SETTINGS_CHANGED, PLAN_CREATED, PLAN_UPDATED, CLINIC_ACTIVATED, ACTIVATION_CODE_CREATED,
        PAYMENT_VOIDED, ACTIVATION_CODE_CANCELLED, DOCTOR_PIN_RESET, ADMIN_PASSWORD_CHANGED, ADMIN_RECOVERY_CODES_RENEWED,
        RELEASE_REGISTERED, RELEASE_PUBLISHED, RELEASE_PAUSED, RELEASE_RESUMED, RELEASE_REVOKED, RELEASE_REQUIREMENT_SET,
        APP_POLICY_CHANGED, ADMIN_DISABLED, ADMIN_ENABLED, ADMIN_DEVICE_ENROLLED, ADMIN_DEVICE_REVOKED, ADMIN_DEVICE_LOGIN,
        ADMIN_DEVICE_STEP_UP, LEGAL_PUBLISHED }

    public record Entry(long seq, String adminId, Action action, String targetType, String targetId, String details,
                        Instant occurredAt) {}

    private static final String ZERO = "0".repeat(64);
    private final JdbcClient jdbc;

    public AdminAuditLog(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    @Transactional
    public void record(String adminId, Action action, String targetType, String targetId, String details) {
        String previous = jdbc.sql("SELECT hash FROM admin_audit_head WHERE id = 1 FOR UPDATE").query(String.class).single();
        // MySQL keeps six fractional digits; hashing more would make the stored row disagree with its own hash.
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC).truncatedTo(java.time.temporal.ChronoUnit.MICROS);
        String hash = hash(previous, adminId, action.name(), targetType, targetId, details, now);
        jdbc.sql("""
                INSERT INTO admin_audit (admin_id, action, target_type, target_id, details, occurred_at, prev_hash, hash)
                VALUES (:admin, :action, :type, :target, :details, :at, :prev, :hash)
                """).param("admin", adminId).param("action", action.name()).param("type", targetType).param("target", targetId)
                .param("details", details).param("at", now).param("prev", previous).param("hash", hash).update();
        jdbc.sql("UPDATE admin_audit_head SET hash = :hash WHERE id = 1").param("hash", hash).update();
    }

    /** Newest first. */
    public List<Entry> latest(int limit) {
        return jdbc.sql("SELECT seq, admin_id, action, target_type, target_id, details, occurred_at FROM admin_audit "
                        + "ORDER BY seq DESC LIMIT :limit").param("limit", Math.max(1, Math.min(limit, 200)))
                .query((rs, row) -> new Entry(rs.getLong("seq"), rs.getString("admin_id"), Action.valueOf(rs.getString("action")),
                        rs.getString("target_type"), rs.getString("target_id"), rs.getString("details"),
                        rs.getObject("occurred_at", LocalDateTime.class).toInstant(ZoneOffset.UTC))).list();
    }

    /** True when every row's link and hash are intact and the newest row is the head. */
    @Transactional(readOnly = true)
    public boolean verify() {
        record Row(String adminId, String action, String type, String target, String details, LocalDateTime at, String prev, String hash) {}
        List<Row> rows = jdbc.sql("SELECT admin_id, action, target_type, target_id, details, occurred_at, prev_hash, hash "
                        + "FROM admin_audit ORDER BY seq")
                .query((rs, n) -> new Row(rs.getString(1), rs.getString(2), rs.getString(3), rs.getString(4), rs.getString(5),
                        rs.getObject(6, LocalDateTime.class), rs.getString(7), rs.getString(8))).list();
        String expectedPrevious = ZERO;
        for (Row row : rows) {
            if (!row.prev().equals(expectedPrevious)
                    || !row.hash().equals(hash(row.prev(), row.adminId(), row.action(), row.type(), row.target(), row.details(), row.at()))) {
                return false;
            }
            expectedPrevious = row.hash();
        }
        return expectedPrevious.equals(jdbc.sql("SELECT hash FROM admin_audit_head WHERE id = 1").query(String.class).single());
    }

    private static String hash(String previous, String adminId, String action, String type, String target, String details,
                               LocalDateTime at) {
        // A separator that cannot occur in the fields keeps "ab","c" apart from "a","bc".
        String joined = String.join("\u001f", previous, nullToEmpty(adminId), action, nullToEmpty(type), nullToEmpty(target),
                nullToEmpty(details), at.toString());
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(joined.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }

    private static String nullToEmpty(String value) {
        return value == null ? "" : value;
    }
}
