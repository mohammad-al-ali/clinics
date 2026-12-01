package com.clinics.audit;

import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.UUID;

import com.clinics.identity.Actor;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AuditService {
    public enum Action { PATIENT_UPDATED, MEDICAL_HISTORY_SAVED, APPOINTMENT_STATUS_CHANGED, APPOINTMENT_RESCHEDULED,
        PAYMENT_RECORDED, CHARGE_ADDED, LEDGER_ENTRY_REVERSED, STAFF_ADDED, STAFF_UPDATED, STAFF_DISABLED,
        STAFF_ENABLED, STAFF_PASSWORD_SET }

    private final JdbcClient jdbc;

    public AuditService(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    /** Records who did it: the acting account, in the clinic it acted in. Metadata only. */
    @Transactional(propagation = Propagation.MANDATORY)
    public void record(Actor actor, Action action, String targetId, long targetVersion) {
        jdbc.sql("""
                INSERT INTO audit_events (id, clinic_id, actor_account_id, action, target_id, target_version, occurred_at)
                VALUES (:id, :clinic, :actor, :action, :target, :version, :at)
                """)
                .param("id", UUID.randomUUID().toString()).param("clinic", actor.clinicId())
                .param("actor", actor.accountId()).param("action", action.name())
                .param("target", targetId).param("version", targetVersion)
                .param("at", LocalDateTime.now(ZoneOffset.UTC)).update();
    }
}
