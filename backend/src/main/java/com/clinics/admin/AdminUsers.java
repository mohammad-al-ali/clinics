package com.clinics.admin;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.shared.ApiException;

/**
 * The administrators as a group (D92): list them, add one, disable and re-enable one. Every administrator has the same
 * powers, so there is no role. An administrator is never deleted (the audit keeps the name). Each change is written into
 * the chained audit in the same transaction. Nothing secret leaves here except the temporary password of a new
 * administrator, once, in {@link Created}.
 */
@Service
public class AdminUsers {
    /** {@code deviceCount} is the number of trusted phones that can sign in now. */
    public record Summary(String id, String username, String status, boolean enrolled, Instant createdAt, int deviceCount) {}

    /** The new administrator and the temporary password, returned once. Never printed. */
    public record Created(Summary admin, String temporaryPassword) {
        @Override
        public String toString() {
            return "Created[]";
        }
    }

    private final JdbcClient jdbc;
    private final AdminAccounts accounts;
    private final AdminSessions sessions;
    private final AdminDevices devices;
    private final AdminAuditLog audit;

    public AdminUsers(JdbcClient jdbc, AdminAccounts accounts, AdminSessions sessions, AdminDevices devices, AdminAuditLog audit) {
        this.jdbc = jdbc;
        this.accounts = accounts;
        this.sessions = sessions;
        this.devices = devices;
        this.audit = audit;
    }

    /** Every administrator, oldest first. */
    @Transactional(readOnly = true)
    public List<Summary> list() {
        return jdbc.sql("SELECT id FROM admin_user ORDER BY created_at, username").query(String.class).list().stream()
                .map(id -> summary(id)).toList();
    }

    /** Adds an administrator with a temporary password made here, which they must replace at the first sign-in. */
    @Transactional
    public Created create(AdminSessions.Principal actor, String username) {
        AdminAccounts.Created created = accounts.createWithTemporaryPassword(username);
        audit.record(actor.adminId(), AdminAuditLog.Action.ADMIN_CREATED, "admin", created.admin().id(), null);
        return new Created(summary(created.admin().id()), created.temporaryPassword());
    }

    /**
     * Disables an administrator: every session and trusted phone of theirs ends and they cannot sign in until enabled
     * again. Nobody disables themselves, and the last active administrator cannot be disabled. Disabling one who is
     * already disabled changes nothing.
     */
    @Transactional
    public Summary disable(AdminSessions.Principal actor, String targetId) {
        // Locks every active administrator in one order, so two administrators disabling each other cannot both succeed.
        List<String> active = jdbc.sql("SELECT id FROM admin_user WHERE status = 'ACTIVE' ORDER BY id FOR UPDATE")
                .query(String.class).list();
        String status = status(targetId);
        if (targetId.equals(actor.adminId())) {
            throw ApiException.conflict("CANNOT_DISABLE_SELF", "You cannot disable your own account.");
        }
        if (!status.equals("DISABLED")) {
            if (active.size() <= 1) {
                throw ApiException.conflict("LAST_ADMINISTRATOR", "The last active administrator cannot be disabled.");
            }
            jdbc.sql("UPDATE admin_user SET status = 'DISABLED' WHERE id = :id").param("id", targetId).update();
            sessions.revokeAll(targetId);
            devices.revokeAll(targetId);
            audit.record(actor.adminId(), AdminAuditLog.Action.ADMIN_DISABLED, "admin", targetId, null);
        }
        return summary(targetId);
    }

    /** Lets a disabled administrator sign in again. Their phones stay revoked; they enable the fingerprint again. */
    @Transactional
    public Summary enable(AdminSessions.Principal actor, String targetId) {
        if (!status(targetId).equals("ACTIVE")) {
            jdbc.sql("UPDATE admin_user SET status = 'ACTIVE' WHERE id = :id").param("id", targetId).update();
            audit.record(actor.adminId(), AdminAuditLog.Action.ADMIN_ENABLED, "admin", targetId, null);
        }
        return summary(targetId);
    }

    private String status(String id) {
        return jdbc.sql("SELECT status FROM admin_user WHERE id = :id").param("id", id).query(String.class).optional()
                .orElseThrow(ApiException::notFound);
    }

    private Summary summary(String id) {
        record Row(String username, String status, boolean enrolled, Instant createdAt) {}
        Row row = jdbc.sql("SELECT username, status, totp_confirmed_at IS NOT NULL AS enrolled, created_at FROM admin_user WHERE id = :id")
                .param("id", id)
                .query((rs, n) -> new Row(rs.getString("username"), rs.getString("status"), rs.getBoolean("enrolled"),
                        rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC)))
                .optional().orElseThrow(ApiException::notFound);
        return new Summary(id, row.username(), row.status(), row.enrolled(), row.createdAt(), devices.activeCount(id));
    }
}
