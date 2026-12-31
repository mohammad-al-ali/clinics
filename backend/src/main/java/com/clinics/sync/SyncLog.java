package com.clinics.sync;

import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.lists.ClinicListService;
import java.util.List;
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
    /**
     * What a device keeps, and the permissions of which any one lets an account read it (D33); a kind without one is
     * for every member of the clinic.
     */
    public enum Kind {
        PATIENT(Permission.PATIENTS_READ), APPOINTMENT(Permission.APPOINTMENTS_READ),
        MEDICAL_HISTORY(Permission.MEDICAL_READ), VISIT(Permission.VISITS_READ),
        LEDGER_ENTRY(Permission.FINANCE_READ), TOOTH_CHART(Permission.VISITS_READ),
        DIAGNOSIS_FORM(Permission.VISITS_READ), PRESCRIPTION(Permission.PRESCRIPTIONS_READ),
        // One item per patient holding the plan's items; the estimates are removed for a caller without FINANCE_READ.
        TREATMENT_PLAN(Permission.VISITS_READ),
        EXPENSE(Permission.EXPENSES_READ),
        // One item for the whole clinic, each identified by the clinic's id. They open to whoever may read them online.
        EXPENSE_CATEGORY(Permission.EXPENSES_READ, Permission.EXPENSES_WRITE),
        // Holds only the lists the caller may use.
        CLINIC_LIST(ClinicListService.permissions()),
        PRICE_LIST(Permission.FINANCE_READ, Permission.FINANCE_WRITE),
        // The logo's id, not its picture.
        LETTERHEAD;

        private final List<Permission> reads;

        Kind(Permission... reads) {
            this.reads = List.of(reads);
        }

        public boolean readableBy(Actor actor) {
            return reads.isEmpty() || reads.stream().anyMatch(actor::can);
        }
    }

    private final JdbcClient jdbc;

    public SyncLog(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    /** A change to one of the kinds that are a single item for the whole clinic. */
    @Transactional(propagation = Propagation.MANDATORY)
    public void record(Actor actor, Kind kind) {
        record(actor, kind, actor.clinicId());
    }

    /** A medical history is identified by its patient's id. */
    @Transactional(propagation = Propagation.MANDATORY)
    public void record(Actor actor, Kind kind, String id) {
        jdbc.sql("INSERT INTO sync_log (clinic_id, entity, entity_id) VALUES (:clinic, :entity, :id)")
                .param("clinic", actor.clinicId()).param("entity", kind.name()).param("id", id).update();
    }
}
