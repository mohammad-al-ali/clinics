package com.clinics.sync;

import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Writes one row for each change a device keeps, in the transaction of the change itself, so a rolled
 * back change leaves nothing and a committed one is never missing (OFFLINE_SYNC.md).
 */
@Component
public class SyncLog {
    /** What a device keeps, and the permission that lets an account read it (D33). */
    public enum Kind {
        PATIENT(Permission.PATIENTS_READ), APPOINTMENT(Permission.APPOINTMENTS_READ),
        MEDICAL_HISTORY(Permission.MEDICAL_READ), VISIT(Permission.VISITS_READ),
        LEDGER_ENTRY(Permission.FINANCE_READ), TOOTH_CHART(Permission.VISITS_READ),
        DIAGNOSIS_FORM(Permission.VISITS_READ), PRESCRIPTION(Permission.PRESCRIPTIONS_READ),
        // One item per patient holding the plan's items; the estimates are removed for a caller without FINANCE_READ.
        TREATMENT_PLAN(Permission.VISITS_READ);

        private final Permission reads;

        Kind(Permission reads) {
            this.reads = reads;
        }

        public Permission reads() {
            return reads;
        }
    }

    private final JdbcClient jdbc;

    public SyncLog(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    /** A medical history is identified by its patient's id. */
    @Transactional(propagation = Propagation.MANDATORY)
    public void record(Actor actor, Kind kind, String id) {
        jdbc.sql("INSERT INTO sync_log (clinic_id, entity, entity_id) VALUES (:clinic, :entity, :id)")
                .param("clinic", actor.clinicId()).param("entity", kind.name()).param("id", id).update();
    }
}
