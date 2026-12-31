package com.clinics.patients;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.EnumSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.audit.AuditService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.patients.MedicalInterview.Allergy;
import com.clinics.patients.MedicalInterview.Medicine;
import com.clinics.patients.MedicalInterview.QuestionAnswer;
import com.clinics.patients.MedicalInterview.StepState;
import com.clinics.shared.ApiException;
import com.clinics.sync.SyncLog;

/**
 * The optional medical history (D25, D80). Every save, including an unchanged «لا تغيير», marks it
 * reviewed now and keeps a copy, so earlier answers are never lost.
 *
 * <p>The same save sent again is answered with what is stored, so a device that lost the answer can send it once more;
 * a different one that carries an old version is a 409 STALE_VERSION.
 *
 * <p>A save replaces the whole history: what the request leaves out is cleared. The alert codes are derived on
 * every save from the ticked conditions, the answers, the medicines, and the allergies, and stored with it.
 * Sensitive conditions ({@link MedicalCondition#sensitive()}) are shown by name only to the clinic's doctor.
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

    /**
     * {@code recorded} is false and {@code version} 0 until the first save. {@code conditions} are the ticked ones;
     * {@code alerts} are every code the history raises, HIGH then CAUTION. A question or step that is absent from
     * {@code answers} or {@code steps} was not asked.
     */
    public record History(boolean recorded, List<MedicalCondition> conditions, List<MedicalCondition> alerts,
                          Map<String, QuestionAnswer> answers, Map<String, StepState> steps,
                          List<Medicine> medicines, List<Allergy> allergies, String medications, String details,
                          Instant reviewedAt, long version, List<String> otherConditions) {}

    /**
     * An empty conditions list means the doctor confirmed no known conditions. The four interview fields are
     * optional, and one that is left out is cleared.
     */
    public record Input(@NotNull @Size(max = 60) List<@NotNull MedicalCondition> conditions,
                        @Size(max = 500) String medications, @Size(max = 2000) String details,
                        @Size(max = 40) Map<String, @NotNull @Valid QuestionAnswer> answers,
                        @Size(max = 10) Map<String, @NotNull StepState> steps,
                        @Size(max = MedicalInterview.MAX_MEDICINES) List<@NotNull @Valid Medicine> medicines,
                        @Size(max = MedicalInterview.MAX_ALLERGIES) List<@NotNull @Valid Allergy> allergies,
                        @NotNull @Min(0) Long version,
                        @Size(max = MAX_OTHER) List<@NotBlank @Size(max = 80) String> otherConditions) {}

    /** The most diseases added by name (D99) on one patient. */
    public static final int MAX_OTHER = 20;

    private record Row(String conditions, String answers, String steps, String medicines, String allergies,
                       String alertCodes, String medications, String details, LocalDateTime reviewedAt, long version,
                       String otherConditions) {}

    /** Reading the medical history is recorded as a view of the patient, so this transaction can write. */
    @Transactional
    public History get(Actor actor, String patientId) {
        actor.require(Permission.MEDICAL_READ);
        patients.requireExists(actor.clinicId(), patientId);
        History history = load(actor, patientId);
        audit.record(actor, AuditService.Action.PATIENT_VIEWED, patientId, 0);
        return history;
    }

    private History load(Actor actor, String patientId) {
        return row(actor, patientId, false).map(row -> history(row, actor.clinicDoctor()))
                .orElse(new History(false, List.of(), List.of(), Map.of(), Map.of(), List.of(), List.of(), null, null,
                        null, 0, List.of()));
    }

    /** {@code latest} reads what is committed now, whatever this transaction saw before, and holds it. */
    private Optional<Row> row(Actor actor, String patientId, boolean latest) {
        return jdbc.sql("""
                SELECT conditions, answers, steps, medicines, allergies, COALESCE(alert_codes, conditions) AS alert_codes,
                       medications, details, reviewed_at, version, other_conditions
                FROM patient_medical_histories WHERE clinic_id = :clinic AND patient_id = :patient
                """ + (latest ? "FOR UPDATE" : ""))
                .param("clinic", actor.clinicId()).param("patient", patientId).query(Row.class).optional();
    }

    private static History history(Row row, boolean doctor) {
        var data = MedicalInterview.read(row.answers(), row.steps(), row.medicines(), row.allergies());
        var conditions = MedicalCondition.forReader(MedicalCondition.parse(row.conditions()), doctor);
        var alerts = MedicalCondition.alerts(
                MedicalCondition.forReader(MedicalCondition.parse(row.alertCodes()), doctor));
        return new History(true, conditions, alerts, data.answers(), data.steps(), data.medicines(),
                data.allergies(), row.medications(), row.details(),
                row.reviewedAt().toInstant(ZoneOffset.UTC), row.version(),
                MedicalInterview.names(row.otherConditions()));
    }

    @Transactional
    public History save(Actor actor, String patientId, Input input) {
        actor.require(Permission.MEDICAL_WRITE);
        patients.requireExists(actor.clinicId(), patientId);
        Sex sex = jdbc.sql("SELECT sex FROM patients WHERE clinic_id = :clinic AND id = :id")
                .param("clinic", actor.clinicId()).param("id", patientId)
                .query((rs, row) -> rs.getString("sex") == null ? null : Sex.valueOf(rs.getString("sex")))
                .optional().orElse(null);
        var data = MedicalInterview.Data.checked(input.answers(), input.steps(), input.medicines(), input.allergies(), sex);
        var ticked = ticked(actor, patientId, input.conditions());
        var alerts = EnumSet.copyOf(ticked);
        alerts.addAll(data.raised());
        String conditions = MedicalCondition.json(ticked);
        String alertCodes = MedicalCondition.json(alerts);
        String answers = MedicalInterview.store(data.answers());
        String steps = MedicalInterview.store(data.steps());
        String medicines = MedicalInterview.store(data.medicines());
        String allergies = MedicalInterview.store(data.allergies());
        String others = input.otherConditions() == null ? null
                : MedicalInterview.store(input.otherConditions().stream().map(String::strip).distinct().toList());
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        long version = input.version() + 1;
        var wanted = new Row(conditions, answers, steps, medicines, allergies, alertCodes, optional(input.medications()),
                optional(input.details()), now, version, others);
        if (input.version() == 0) {
            try {
                jdbc.sql("""
                        INSERT INTO patient_medical_histories (patient_id, clinic_id, conditions, answers, steps, medicines,
                                                               allergies, alert_codes, medications, details,
                                                               reviewed_at, version, other_conditions)
                        VALUES (:patient, :clinic, :conditions, :answers, :steps, :medicines, :allergies, :alerts,
                                :medications, :details, :now, 1, :others)
                        """)
                        .param("patient", patientId).param("clinic", actor.clinicId()).param("conditions", conditions)
                        .param("answers", answers).param("steps", steps).param("medicines", medicines)
                        .param("allergies", allergies).param("alerts", alertCodes)
                        .param("medications", optional(input.medications())).param("details", optional(input.details()))
                        .param("now", now).param("others", others).update();
            } catch (DuplicateKeyException exists) {
                return repeated(actor, patientId, wanted);
            }
        } else {
            int changed = jdbc.sql("""
                    UPDATE patient_medical_histories SET conditions = :conditions, answers = :answers, steps = :steps,
                        medicines = :medicines, allergies = :allergies, alert_codes = :alerts,
                        medications = :medications, details = :details, reviewed_at = :now, version = version + 1, other_conditions = :others
                    WHERE clinic_id = :clinic AND patient_id = :patient AND version = :version
                    """)
                    .param("conditions", conditions).param("answers", answers).param("steps", steps)
                    .param("medicines", medicines).param("allergies", allergies).param("alerts", alertCodes)
                    .param("medications", optional(input.medications()))
                    .param("details", optional(input.details())).param("now", now).param("others", others)
                    .param("clinic", actor.clinicId()).param("patient", patientId).param("version", input.version()).update();
            if (changed == 0) return repeated(actor, patientId, wanted);
        }
        jdbc.sql("""
                INSERT INTO patient_medical_history_revisions (patient_id, version, clinic_id, conditions, answers, steps,
                                                               medicines, allergies, alert_codes, medications,
                                                               details, saved_at, saved_by, other_conditions)
                VALUES (:patient, :version, :clinic, :conditions, :answers, :steps, :medicines, :allergies, :alerts,
                        :medications, :details, :now, :account, :others)
                """)
                .param("patient", patientId).param("version", version).param("clinic", actor.clinicId())
                .param("conditions", conditions).param("answers", answers).param("steps", steps)
                .param("medicines", medicines).param("allergies", allergies).param("alerts", alertCodes)
                .param("medications", optional(input.medications()))
                .param("details", optional(input.details())).param("now", now).param("account", actor.accountId())
                .param("others", others).update();
        sync.record(actor, SyncLog.Kind.MEDICAL_HISTORY, patientId);
        audit.record(actor, AuditService.Action.MEDICAL_HISTORY_SAVED, patientId, version);
        // What the caller just saved; reading it back here needs no MEDICAL_READ.
        return load(actor, patientId);
    }

    /** The answer to a save whose version is not the stored one: what is stored when this very save made it, else 409. */
    private History repeated(Actor actor, String patientId, Row wanted) {
        Row stored = row(actor, patientId, true).orElseThrow(MedicalHistoryService::stale);
        if (!sameSave(stored, wanted)) throw stale();
        return history(stored, actor.clinicDoctor());
    }

    /** Compares what the columns mean, because MySQL writes JSON its own way. */
    private static boolean sameSave(Row stored, Row wanted) {
        return stored.version() == wanted.version()
                && MedicalCondition.parse(stored.conditions()).equals(MedicalCondition.parse(wanted.conditions()))
                && MedicalInterview.read(stored.answers(), stored.steps(), stored.medicines(), stored.allergies())
                        .equals(MedicalInterview.read(wanted.answers(), wanted.steps(), wanted.medicines(), wanted.allergies()))
                && Objects.equals(stored.medications(), wanted.medications())
                && Objects.equals(stored.details(), wanted.details())
                && MedicalInterview.names(stored.otherConditions()).equals(MedicalInterview.names(wanted.otherConditions()));
    }

    /**
     * The conditions to store. A code that is only ever derived is refused. Someone other than the clinic's doctor
     * cannot see the sensitive conditions, so what they send for those is ignored and the stored ones are kept:
     * otherwise their save would silently erase them.
     */
    private EnumSet<MedicalCondition> ticked(Actor actor, String patientId, List<MedicalCondition> sent) {
        boolean doctor = actor.clinicDoctor();
        var ticked = EnumSet.noneOf(MedicalCondition.class);
        for (MedicalCondition code : sent) {
            if (!doctor && (code.sensitive() || code == MedicalCondition.REVIEW_WITH_DOCTOR)) continue;
            if (!code.tickable()) {
                throw ApiException.invalid("The code " + code.name() + " is raised by an answer and cannot be ticked.");
            }
            ticked.add(code);
        }
        if (!doctor) {
            jdbc.sql("SELECT conditions FROM patient_medical_histories WHERE clinic_id = :clinic AND patient_id = :patient")
                    .param("clinic", actor.clinicId()).param("patient", patientId).query(String.class).optional()
                    .ifPresent(stored -> MedicalCondition.parse(stored).stream()
                            .filter(MedicalCondition::sensitive).forEach(ticked::add));
        }
        return ticked;
    }

    private static ApiException stale() {
        return ApiException.conflict("STALE_VERSION", "Reload the medical history before saving.");
    }

    private static String optional(String value) {
        return value == null || value.isBlank() ? null : value.strip();
    }
}
