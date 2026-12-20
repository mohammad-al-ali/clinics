package com.clinics.diagnosis;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.HashSet;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.audit.AuditService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;
import com.clinics.shared.Fingerprints;
import com.clinics.sync.SyncLog;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.node.ObjectNode;

/**
 * Diagnosis forms (D87, C2): a template stored as data, and the forms a doctor fills from it for a patient, optionally
 * for one visit. A form is a draft until it is completed and keeps the template it used. Every save is kept in the
 * form's history. The server only stores and validates: it never changes the tooth chart from a form (the client
 * suggests that from the options' {@code suggestsState} and the doctor confirms it). Forms are read with the visits
 * permission and written with visits-write, so a secretary reads them and cannot change them, as with the tooth chart.
 */
@Service
public class DiagnosisService {
    /** The largest stored answers, in bytes of JSON. */
    static final int MAX_ANSWER_BYTES = 32 * 1024;
    /** The most forms listed for one patient. */
    static final int MAX_LIST = 200;

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private final JdbcClient jdbc;
    private final PatientService patients;
    private final AuditService audit;
    private final SyncLog sync;

    public DiagnosisService(JdbcClient jdbc, PatientService patients, AuditService audit, SyncLog sync) {
        this.jdbc = jdbc;
        this.patients = patients;
        this.audit = audit;
        this.sync = sync;
    }

    /** {@code builtIn} is a set every clinic reads; {@code latest} is the highest version of its code the clinic can use. */
    public record Template(String id, String code, int version, String name, boolean builtIn, boolean latest,
                           JsonNode definition) {}

    /** {@code version} is 0 for a form that is not stored yet, then the version last read. */
    public record Input(@NotNull UUID templateId, @NotNull JsonNode answers, UUID visitId, @NotNull @Min(0) Long version,
                        boolean complete) {}

    public record Form(String id, String patientId, String visitId, String templateId, String templateCode,
                       int templateVersion, JsonNode answers, Instant completedAt, long version, Instant createdAt,
                       Instant updatedAt) {}

    public record Summary(String id, String visitId, String templateId, String templateCode, int templateVersion,
                          Instant completedAt, long version, Instant createdAt, Instant updatedAt) {}

    private record TemplateRow(String id, String clinicId, String code, int version, String name, String definition) {}

    private record FormRow(String id, String patientId, String visitId, String templateId, String templateCode,
                           int templateVersion, String answers, LocalDateTime completedAt, long version,
                           LocalDateTime createdAt, LocalDateTime updatedAt) {}

    private static final String FORM_COLUMNS = "SELECT id, patient_id, visit_id, template_id, template_code, "
            + "template_version, answers, completed_at, version, created_at, updated_at FROM diagnosis_forms ";

    /** Every template the clinic can use: the built-in ones and its own copies, every version, newest version first. */
    @Transactional(readOnly = true)
    public List<Template> templates(Actor actor) {
        actor.require(Permission.VISITS_READ);
        List<TemplateRow> rows = jdbc.sql("""
                SELECT id, clinic_id, code, version, name, definition FROM diagnosis_templates
                WHERE clinic_id IS NULL OR clinic_id = :clinic ORDER BY code, version DESC, id
                """)
                .param("clinic", actor.clinicId())
                .query((rs, row) -> new TemplateRow(rs.getString("id"), rs.getString("clinic_id"), rs.getString("code"),
                        rs.getInt("version"), rs.getString("name"), rs.getString("definition"))).list();
        Set<String> seen = new HashSet<>();
        return rows.stream().map(row -> new Template(row.id(), row.code(), row.version(), row.name(),
                row.clinicId() == null, seen.add(row.code()), JSON.readTree(row.definition()))).toList();
    }

    @Transactional(readOnly = true)
    public List<Summary> forms(Actor actor, String patientId) {
        actor.require(Permission.VISITS_READ);
        patients.requireExists(actor.clinicId(), patientId);
        return jdbc.sql("SELECT id, visit_id, template_id, template_code, template_version, completed_at, version, "
                + "created_at, updated_at FROM diagnosis_forms WHERE clinic_id = :clinic AND patient_id = :patient "
                + "ORDER BY updated_at DESC, id LIMIT " + MAX_LIST)
                .param("clinic", actor.clinicId()).param("patient", patientId)
                .query((rs, row) -> new Summary(rs.getString("id"), rs.getString("visit_id"), rs.getString("template_id"),
                        rs.getString("template_code"), rs.getInt("template_version"),
                        utc(rs.getObject("completed_at", LocalDateTime.class)), rs.getLong("version"),
                        utc(rs.getObject("created_at", LocalDateTime.class)),
                        utc(rs.getObject("updated_at", LocalDateTime.class)))).list();
    }

    @Transactional(readOnly = true)
    public Form form(Actor actor, String patientId, String formId) {
        actor.require(Permission.VISITS_READ);
        patients.requireExists(actor.clinicId(), patientId);
        return load(actor.clinicId(), formId).filter(row -> row.patientId().equals(patientId)).map(DiagnosisService::toForm)
                .orElseThrow(ApiException::notFound);
    }

    /**
     * Creates or updates a form. The same request sent again after it was saved is answered with what is stored, so a
     * device that lost the answer can repeat it; any other request that carries an old version is a 409
     * STALE_VERSION. A completed form stays completed: a draft save of one is a 409 FORM_COMPLETED when the version is
     * current and a stale 409 when it is old.
     */
    @Transactional
    public Form save(Actor actor, String patientId, String formId, Input input) {
        actor.require(Permission.VISITS_WRITE);
        String clinic = actor.clinicId();
        patients.requireExists(clinic, patientId);
        String templateId = input.templateId().toString();
        TemplateRow template = template(clinic, templateId);
        String visit = visit(clinic, patientId, input.visitId());
        ObjectNode answers = DiagnosisAnswers.check(DiagnosisDefinition.parse(JSON.readTree(template.definition())),
                input.answers(), input.complete());
        String stored = JSON.writeValueAsString(answers);
        if (stored.getBytes(StandardCharsets.UTF_8).length > MAX_ANSWER_BYTES) {
            throw ApiException.invalid("The answers are too large.");
        }
        Optional<FormRow> current = load(clinic, formId);
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        long version = input.version() + 1;
        if (current.isPresent()) {
            FormRow existing = current.get();
            if (!existing.patientId().equals(patientId)) throw Fingerprints.idInUse();
            if (existing.version() != input.version()) {
                if (same(existing, template, visit, answers, input.complete())) return toForm(existing);
                throw stale();
            }
            if (!existing.templateId().equals(templateId)) {
                throw ApiException.invalid("A form keeps the template it was started with.");
            }
            if (existing.completedAt() != null && !input.complete()) {
                throw ApiException.conflict("FORM_COMPLETED", "A completed form cannot go back to a draft.");
            }
            LocalDateTime completed = !input.complete() ? null : existing.completedAt() != null ? existing.completedAt() : now;
            int changed = jdbc.sql("""
                    UPDATE diagnosis_forms SET visit_id = :visit, answers = :answers, completed_at = :completed,
                        version = version + 1, updated_at = :now, updated_by = :account
                    WHERE clinic_id = :clinic AND patient_id = :patient AND id = :id AND version = :version
                    """)
                    .param("visit", visit).param("answers", stored).param("completed", completed).param("now", now)
                    .param("account", actor.accountId()).param("clinic", clinic).param("patient", patientId)
                    .param("id", formId).param("version", input.version()).update();
            if (changed == 0) throw stale();
        } else {
            if (input.version() != 0) throw stale();
            try {
                jdbc.sql("""
                        INSERT INTO diagnosis_forms (id, clinic_id, patient_id, visit_id, template_id, template_code,
                            template_version, answers, completed_at, version, created_at, created_by, updated_at,
                            updated_by)
                        VALUES (:id, :clinic, :patient, :visit, :template, :code, :templateVersion, :answers, :completed,
                            1, :now, :account, :now, :account)
                        """)
                        .param("id", formId).param("clinic", clinic).param("patient", patientId).param("visit", visit)
                        .param("template", templateId).param("code", template.code())
                        .param("templateVersion", template.version()).param("answers", stored)
                        .param("completed", input.complete() ? now : null).param("now", now)
                        .param("account", actor.accountId()).update();
            } catch (DuplicateKeyException taken) {
                // Another request made the form first, or the id belongs to another clinic's form.
                if (load(clinic, formId).filter(row -> row.patientId().equals(patientId)).isEmpty()) {
                    throw Fingerprints.idInUse();
                }
                throw stale();
            }
        }
        jdbc.sql("""
                INSERT INTO diagnosis_form_history (form_id, version, clinic_id, patient_id, visit_id, answers, completed,
                                                    saved_at, saved_by)
                VALUES (:form, :version, :clinic, :patient, :visit, :answers, :completed, :now, :account)
                """)
                .param("form", formId).param("version", version).param("clinic", clinic).param("patient", patientId)
                .param("visit", visit).param("answers", stored).param("completed", input.complete()).param("now", now)
                .param("account", actor.accountId()).update();
        sync.record(actor, SyncLog.Kind.DIAGNOSIS_FORM, patientId);
        // The event names the patient and the new version, never what was found.
        audit.record(actor, AuditService.Action.DIAGNOSIS_FORM_SAVED, patientId, version);
        return toForm(load(clinic, formId).orElseThrow());
    }

    /** The stored answers of a form, as the JSON they were saved as; used by the sync feed. */
    public static JsonNode parseAnswers(String stored) {
        return JSON.readTree(stored);
    }

    private boolean same(FormRow existing, TemplateRow template, String visit, ObjectNode answers, boolean complete) {
        if (!existing.templateId().equals(template.id()) || (existing.completedAt() != null) != complete
                || !Objects.equals(existing.visitId(), visit)) {
            return false;
        }
        // The stored answers go through the same check, so both sides are in the same canonical shape.
        var definition = DiagnosisDefinition.parse(JSON.readTree(template.definition()));
        return DiagnosisAnswers.check(definition, JSON.readTree(existing.answers()), false).equals(answers);
    }

    private TemplateRow template(String clinicId, String id) {
        return jdbc.sql("SELECT id, clinic_id, code, version, name, definition FROM diagnosis_templates "
                + "WHERE id = :id AND (clinic_id IS NULL OR clinic_id = :clinic)")
                .param("id", id).param("clinic", clinicId)
                .query((rs, row) -> new TemplateRow(rs.getString("id"), rs.getString("clinic_id"), rs.getString("code"),
                        rs.getInt("version"), rs.getString("name"), rs.getString("definition")))
                .optional().orElseThrow(ApiException::notFound);
    }

    /** The visit's id when it is a visit of this patient in this clinic; another clinic's or patient's is a 404. */
    private String visit(String clinicId, String patientId, UUID visitId) {
        if (visitId == null) return null;
        jdbc.sql("SELECT 1 FROM dental_visits WHERE clinic_id = :clinic AND patient_id = :patient AND id = :id")
                .param("clinic", clinicId).param("patient", patientId).param("id", visitId.toString())
                .query(Integer.class).optional().orElseThrow(ApiException::notFound);
        return visitId.toString();
    }

    private Optional<FormRow> load(String clinicId, String formId) {
        return jdbc.sql(FORM_COLUMNS + "WHERE clinic_id = :clinic AND id = :id")
                .param("clinic", clinicId).param("id", formId)
                .query((rs, row) -> new FormRow(rs.getString("id"), rs.getString("patient_id"), rs.getString("visit_id"),
                        rs.getString("template_id"), rs.getString("template_code"), rs.getInt("template_version"),
                        rs.getString("answers"), rs.getObject("completed_at", LocalDateTime.class), rs.getLong("version"),
                        rs.getObject("created_at", LocalDateTime.class), rs.getObject("updated_at", LocalDateTime.class)))
                .optional();
    }

    private static Form toForm(FormRow row) {
        return new Form(row.id(), row.patientId(), row.visitId(), row.templateId(), row.templateCode(),
                row.templateVersion(), JSON.readTree(row.answers()), utc(row.completedAt()), row.version(),
                utc(row.createdAt()), utc(row.updatedAt()));
    }

    private static Instant utc(LocalDateTime time) {
        return time == null ? null : time.toInstant(ZoneOffset.UTC);
    }

    private static ApiException stale() {
        return ApiException.conflict("STALE_VERSION", "Reload the diagnosis form before saving.");
    }
}
