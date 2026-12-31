package com.clinics.audit;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;

import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * The audit trail: who did what, to which record, when. Metadata only: an event never holds a
 * patient's name, a phone number, a note, a search text, or a password.
 */
@Service
public class AuditService {
    public enum Action { PATIENT_UPDATED, MEDICAL_HISTORY_SAVED, APPOINTMENT_STATUS_CHANGED, APPOINTMENT_RESCHEDULED,
        PAYMENT_RECORDED, CHARGE_ADDED, LEDGER_ENTRY_REVERSED, STAFF_ADDED, STAFF_UPDATED, STAFF_DISABLED,
        STAFF_ENABLED, STAFF_PASSWORD_SET,
        // Added in increment 1.4. Failed sign-ins are not events: they are the counters of LoginThrottle.
        LOGIN, LOGOUT, PATIENT_CREATED, APPOINTMENT_BOOKED, VISIT_RECORDED, ATTACHMENT_UPLOADED,
        ATTACHMENT_DOWNLOADED, PATIENT_VIEWED, PASSWORD_CHANGED,
        ACCOUNT_PHOTO_CHANGED, ACCOUNT_PHOTO_REMOVED,
        TOOTH_CHART_SAVED,
        // The doctor entered an activation code: the target is the subscription payment it recorded.
        LICENSE_ACTIVATED,
        // A diagnosis form was saved (draft or completed): the target is the patient, the version the form's new one.
        DIAGNOSIS_FORM_SAVED,
        // A prescription was issued (the target is its id; the version is how many allergy warnings were shown, 0 for
        // none) or cancelled (the target is its id, the version 0). Never the medicines or the reason.
        PRESCRIPTION_ISSUED, PRESCRIPTION_CANCELLED,
        // A treatment plan item was saved: the target is the patient, the version the item's new one. Never its wording or estimate.
        TREATMENT_PLAN_SAVED,
        // Money was handed back to a patient (D95): the target is the entry. Never the amount or the reason.
        REFUND_PAID,
        // The clinic recorded an expense, or cancelled one (D107); a correction is both. Never the amount or the category.
        EXPENSE_RECORDED, EXPENSE_CANCELLED,
        // The clinic's price list was saved (D109): the target is the clinic, the version the list's new one. Never a price.
        PRICE_LIST_SAVED,
        // The clinic's doctor saved the letterhead, or changed or removed the logo (D112): the target is the clinic. Never the text.
        LETTERHEAD_SAVED, CLINIC_LOGO_CHANGED, CLINIC_LOGO_REMOVED,
        // A person changed their own display name (the target is the account), or the clinic's doctor the clinic's
        // name (the target is the clinic). Never the old or the new name.
        ACCOUNT_PROFILE_CHANGED, CLINIC_RENAMED }

    public static final int MAX_PAGE = 100;

    /**
     * One event as the clinic's doctor reads it. The actor is shown by name (the display name, or the
     * local part of the email, or the phone, when the account has none), phone, and email; the last two are null when
     * the account has none.
     */
    public record Event(Action action, String actorAccountId, String actorName, String actorPhone, String actorEmail,
                        String targetId, Instant occurredAt) {}

    private final JdbcClient jdbc;

    public AuditService(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * Records who did it: the acting account, in the clinic it acted in. Metadata only. It joins the
     * transaction of the action it describes, so the two commit or roll back together.
     */
    @Transactional(propagation = Propagation.MANDATORY)
    public void record(Actor actor, Action action, String targetId, long targetVersion) {
        insert(actor, action, targetId, targetVersion);
    }

    /** For an event that has no other write to commit with, such as signing in or out. Opens its own transaction. */
    @Transactional
    public void recordAlone(Actor actor, Action action, String targetId) {
        insert(actor, action, targetId, 0);
    }

    private void insert(Actor actor, Action action, String targetId, long targetVersion) {
        jdbc.sql("""
                INSERT INTO audit_events (id, clinic_id, actor_account_id, action, target_id, target_version, occurred_at)
                VALUES (:id, :clinic, :actor, :action, :target, :version, :at)
                """)
                .param("id", UUID.randomUUID().toString()).param("clinic", actor.clinicId())
                .param("actor", actor.accountId()).param("action", action.name())
                .param("target", targetId).param("version", targetVersion)
                .param("at", LocalDateTime.now(ZoneOffset.UTC)).update();
    }

    /**
     * The caller's clinic's events, newest first, at most {@code limit} (1 to {@value #MAX_PAGE}).
     * {@code before} pages backwards: the events that happened strictly before that instant, which
     * is the {@code occurredAt} of the last event of the previous page.
     */
    @Transactional(readOnly = true)
    public List<Event> list(Actor actor, int limit, Instant before) {
        actor.require(Permission.STAFF_MANAGE);
        int size = Math.max(1, Math.min(limit, MAX_PAGE));
        var query = jdbc.sql("""
                SELECT e.action, e.actor_account_id, COALESCE(a.display_name, SUBSTRING_INDEX(a.email, '@', 1), a.phone) AS name,
                       a.phone, a.email, e.target_id, e.occurred_at
                FROM audit_events e JOIN accounts a ON a.id = e.actor_account_id
                WHERE e.clinic_id = :clinic
                """ + (before == null ? "" : " AND e.occurred_at < :before") + """
                 ORDER BY e.occurred_at DESC, e.id DESC LIMIT :size
                """)
                .param("clinic", actor.clinicId()).param("size", size);
        if (before != null) query = query.param("before", LocalDateTime.ofInstant(before, ZoneOffset.UTC));
        return query.query((rs, row) -> new Event(Action.valueOf(rs.getString("action")),
                rs.getString("actor_account_id"), rs.getString("name"), rs.getString("phone"), rs.getString("email"),
                rs.getString("target_id"),
                rs.getObject("occurred_at", LocalDateTime.class).toInstant(ZoneOffset.UTC))).list();
    }
}
