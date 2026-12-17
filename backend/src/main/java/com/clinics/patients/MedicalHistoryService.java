package com.clinics.patients;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.audit.AuditService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.shared.ApiException;
import com.clinics.sync.SyncLog;

/**
 * The optional medical history (D25). Every save, including an unchanged «لا تغيير», marks it
 * reviewed now and keeps a copy, so earlier answers are never lost.
 */
@Service
public class MedicalHistoryService {
    private final JdbcClient jdbc;
    private final PatientService patients;
    private final AuditService audit;

    private final SyncLog sync;

    public MedicalHistoryService(JdbcClient jdbc, PatientService patients, AuditService audit, SyncLog sync) {
        this.sync = sync;
        this.jdbc = jdbc;
        this.patients = patients;
        this.audit = audit;
    }

    /** {@code recorded} is false and {@code version} 0 until the first save. */
    public record History(boolean recorded, List<MedicalCondition> conditions, List<MedicalCondition> alerts,
                          String medications, String details, Instant reviewedAt, long version) {}

    /** An empty list means the doctor confirmed no known conditions. */
    public record Input(@NotNull @Size(max = 60) List<@NotNull MedicalCondition> conditions,
                        @Size(max = 500) String medications, @Size(max = 2000) String details,
                        @NotNull @Min(0) Long version) {}

    private record Row(String conditions, String medications, String details, LocalDateTime reviewedAt, long version) {}

    /** Reading the medical history is recorded as a view of the patient, so this transaction can write. */
    @Transactional
    public History get(Actor actor, String patientId) {
        actor.require(Permission.MEDICAL_READ);
        patients.requireExists(actor.clinicId(), patientId);
        History history = load(actor.clinicId(), patientId);
        audit.record(actor, AuditService.Action.PATIENT_VIEWED, patientId, 0);
        return history;
    }

    private History load(String clinicId, String patientId) {
        return jdbc.sql("""
                SELECT conditions, medications, details, reviewed_at, version FROM patient_medical_histories
                WHERE clinic_id = :clinic AND patient_id = :patient
                """)
                .param("clinic", clinicId).param("patient", patientId).query(Row.class).optional()
                .map(row -> {
                    var conditions = MedicalCondition.parse(row.conditions());
                    return new History(true, conditions, MedicalCondition.alerts(conditions), row.medications(),
                            row.details(), row.reviewedAt().toInstant(ZoneOffset.UTC), row.version());
                })
                .orElse(new History(false, List.of(), List.of(), null, null, null, 0));
    }

    @Transactional
    public History save(Actor actor, String patientId, Input input) {
        actor.require(Permission.MEDICAL_WRITE);
        patients.requireExists(actor.clinicId(), patientId);
        String conditions = MedicalCondition.json(input.conditions());
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        long version = input.version() + 1;
        if (input.version() == 0) {
            try {
                jdbc.sql("""
                        INSERT INTO patient_medical_histories (patient_id, clinic_id, conditions, medications, details,
                                                               reviewed_at, version)
                        VALUES (:patient, :clinic, :conditions, :medications, :details, :now, 1)
                        """)
                        .param("patient", patientId).param("clinic", actor.clinicId()).param("conditions", conditions)
                        .param("medications", optional(input.medications())).param("details", optional(input.details()))
                        .param("now", now).update();
            } catch (DuplicateKeyException exists) {
                throw stale();
            }
        } else {
            int changed = jdbc.sql("""
                    UPDATE patient_medical_histories SET conditions = :conditions, medications = :medications,
                        details = :details, reviewed_at = :now, version = version + 1
                    WHERE clinic_id = :clinic AND patient_id = :patient AND version = :version
                    """)
                    .param("conditions", conditions).param("medications", optional(input.medications()))
                    .param("details", optional(input.details())).param("now", now)
                    .param("clinic", actor.clinicId()).param("patient", patientId).param("version", input.version()).update();
            if (changed == 0) throw stale();
        }
        jdbc.sql("""
                INSERT INTO patient_medical_history_revisions (patient_id, version, clinic_id, conditions, medications,
                                                               details, saved_at, saved_by)
                VALUES (:patient, :version, :clinic, :conditions, :medications, :details, :now, :account)
                """)
                .param("patient", patientId).param("version", version).param("clinic", actor.clinicId())
                .param("conditions", conditions).param("medications", optional(input.medications()))
                .param("details", optional(input.details())).param("now", now).param("account", actor.accountId())
                .update();
        sync.record(actor, SyncLog.Kind.MEDICAL_HISTORY, patientId);
        audit.record(actor, AuditService.Action.MEDICAL_HISTORY_SAVED, patientId, version);
        // What the caller just saved; reading it back here needs no MEDICAL_READ.
        return load(actor.clinicId(), patientId);
    }

    private static ApiException stale() {
        return ApiException.conflict("STALE_VERSION", "Reload the medical history before saving.");
    }

    private static String optional(String value) {
        return value == null || value.isBlank() ? null : value.strip();
    }
}
