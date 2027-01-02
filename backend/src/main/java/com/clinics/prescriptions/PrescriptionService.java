package com.clinics.prescriptions;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import com.clinics.audit.AuditService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.patients.MedicalCondition;
import com.clinics.patients.MedicalInterview;
import com.clinics.patients.MedicalInterview.Allergy;
import com.clinics.patients.MedicalInterview.AllergyClass;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;
import com.clinics.shared.Fingerprints;
import com.clinics.sync.SyncLog;
import com.fasterxml.jackson.annotation.JsonInclude;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.RowCallbackHandler;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.ObjectMapper;

/**
 * Prescriptions (C4): the medicines a doctor writes for a patient, optionally for one visit. A prescription is issued
 * once and never edited or deleted; it can be cancelled with a reason, and a correction is a cancellation plus a new
 * prescription. Each clinic numbers them without gaps. Issuing is idempotent on an id chosen by the device.
 *
 * <p>Issuing compares every medicine name with the patient's recorded allergies ({@link AllergyCheck}: a text match, not
 * a drug-class check) and returns the warnings. A warning never blocks the issue. The server gives no dosing advice and
 * has no drug list: suggestions are only the names this clinic prescribed before.
 */
@Service
public class PrescriptionService {
    static final int MAX_LINES = 20;
    static final int MAX_PAGE_SIZE = 100;
    static final int DEFAULT_PAGE_SIZE = 20;
    static final int MAX_SUGGESTIONS = 50;
    static final int DEFAULT_SUGGESTIONS = 20;
    /** The distinct medicine names read for the suggestions of one clinic; the most used come first. */
    private static final int SUGGESTION_POOL = 2000;

    private static final String CANCELLED = "CANCELLED";

    private final JdbcClient jdbc;
    private final PatientService patients;
    private final AuditService audit;
    private final SyncLog sync;
    private final ObjectMapper json;

    public PrescriptionService(JdbcClient jdbc, PatientService patients, AuditService audit, SyncLog sync,
            ObjectMapper json) {
        this.jdbc = jdbc;
        this.patients = patients;
        this.audit = audit;
        this.sync = sync;
        this.json = json;
    }

    /** The medicine is required; the rest is whatever the doctor wants the pharmacist and patient to read. */
    public record LineInput(@NotNull @Size(min = 1, max = 120) String medicine, @Size(max = 60) String dose,
                            @Size(max = 60) String frequency, @Size(max = 60) String duration,
                            @Size(max = 200) String note) {}

    /** The phone's number of a prescription: its code in the clinic and its own count. */
    public record PhoneNumber(@Min(1) int code, @Min(1) int number) {}

    /** {@code issuedAt} is when a phone wrote it, which may be before the server hears of it. */
    public record Input(UUID visitId, @NotNull @Size(min = 1, max = MAX_LINES) List<@NotNull @Valid LineInput> lines,
                        @Size(max = 1000) String note, @Valid PhoneNumber phone, Instant issuedAt) {}

    public record PhoneInput(@NotNull UUID deviceId) {}

    public record PhoneCode(int code) {}

    /** How long a phone may keep a prescription before sending it, for its own time to be believed. */
    private static final Duration OLDEST_UNSENT = Duration.ofDays(60);

    public record CheckInput(@NotNull @Size(min = 1, max = MAX_LINES) List<@NotNull @Valid LineInput> lines) {}

    public record CancelInput(@NotNull @Size(min = 1, max = 500) String reason) {}

    public record Line(String medicine, String dose, String frequency, String duration, String note) {}

    /**
     * {@code line} is a zero-based index into the request's lines. {@code allergy} is the allergy that matched, or null
     * when the caller may not read the medical history (the warning is then only «this line matches a recorded allergy»).
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Warning(int line, Allergy allergy) {}

    public record Check(List<Warning> warnings) {}

    /**
     * {@code warnings} are present only in the answer to an issue (and its repeat), computed against the allergies
     * recorded now; a read carries {@code warningCount}, how many were shown when it was issued.
     */
    public record Prescription(String id, String patientId, String visitId, long number, Integer phoneCode,
                               Integer phoneNumber, String status, Instant issuedAt,
                               String issuedBy, Instant cancelledAt, String cancelledBy, String cancelReason, String note,
                               int warningCount, List<Line> lines,
                               @JsonInclude(JsonInclude.Include.NON_NULL) List<Warning> warnings) {}

    private record Row(String id, String patientId, String visitId, long number, Integer phoneCode,
                       Integer phoneNumber, String status, LocalDateTime issuedAt,
                       String issuedBy, LocalDateTime cancelledAt, String cancelledBy, String cancelReason, String note,
                       int warningCount, String requestHash) {}

    /** What an exact repeat of an issue must be: the same patient, visit, note, and lines, once stripped. */
    private record Canonical(String patientId, String visitId, String note, List<Line> lines,
            @JsonInclude(JsonInclude.Include.NON_NULL) PhoneNumber phone,
            @JsonInclude(JsonInclude.Include.NON_NULL) String issuedAt) {}

    private static final String COLUMNS = "SELECT id, patient_id, visit_id, number, phone_code, phone_number, status, issued_at, issued_by, "
            + "cancelled_at, cancelled_by, cancel_reason, note, warning_count, request_hash FROM prescriptions ";

    /**
     * Issues a prescription. {@code key} is the prescription's id, chosen by the device. The same request again returns
     * the stored prescription; another request with that id, or an id of another clinic, is a 409 IDEMPOTENCY_CONFLICT.
     */
    @Transactional
    public Prescription issue(Actor actor, UUID patient, UUID key, Input request) {
        actor.require(Permission.PRESCRIPTIONS_WRITE);
        String clinic = actor.clinicId();
        String patientId = patient.toString();
        String id = key.toString();
        patients.requireExists(clinic, patientId);
        List<Line> lines = request.lines().stream().map(PrescriptionService::line).toList();
        String note = text(request.note());
        String visit = visit(clinic, patientId, request.visitId());
        String hash = Fingerprints.of(json, new Canonical(patientId, visit, note, lines, request.phone(),
                request.issuedAt() == null ? null : request.issuedAt().toString()));

        // Every issue of a clinic goes through its counter row, so a repeat is found and a number is taken in turn.
        long last = lockCounter(clinic);
        Optional<Row> stored = load(clinic, id);
        if (stored.isPresent()) {
            Row row = stored.get();
            if (!row.patientId().equals(patientId) || !hash.equals(row.requestHash())) throw Fingerprints.idInUse();
            return toPrescription(row, linesOf(List.of(id)).get(id), warnings(actor, patientId, names(lines)));
        }
        if (jdbc.sql("SELECT 1 FROM prescriptions WHERE id = :id").param("id", id).query(Integer.class).optional()
                .isPresent()) {
            throw Fingerprints.idInUse();
        }

        List<Warning> warnings = warnings(actor, patientId, names(lines));
        long number = last + 1;
        PhoneNumber phone = request.phone();
        if (phone != null && jdbc.sql("SELECT 1 FROM clinic_phones WHERE clinic_id = :clinic AND code = :code")
                .param("clinic", clinic).param("code", phone.code()).query(Integer.class).optional().isEmpty()) {
            throw ApiException.invalid("This phone is not registered in the clinic.");
        }
        LocalDateTime now = issuedAt(request);
        try {
            jdbc.sql("""
                    INSERT INTO prescriptions (id, clinic_id, patient_id, visit_id, number, phone_code, phone_number,
                        status, note, issued_at, issued_by, warning_count, request_hash)
                    VALUES (:id, :clinic, :patient, :visit, :number, :phoneCode, :phoneNumber, 'ISSUED', :note, :now,
                        :account, :warnings, :hash)
                    """)
                    .param("phoneCode", phone == null ? null : phone.code())
                    .param("phoneNumber", phone == null ? null : phone.number())
                    .param("id", id).param("clinic", clinic).param("patient", patientId).param("visit", visit)
                    .param("number", number).param("note", note).param("now", now).param("account", actor.accountId())
                    .param("warnings", warnings.size()).param("hash", hash).update();
        } catch (DuplicateKeyException taken) {
            // Only another clinic taking the same id at the same moment gets here: the clinic's own are serialised above.
            throw Fingerprints.idInUse();
        }
        jdbc.sql("UPDATE prescription_counters SET last_number = :number WHERE clinic_id = :clinic")
                .param("number", number).param("clinic", clinic).update();
        for (int index = 0; index < lines.size(); index++) {
            Line line = lines.get(index);
            jdbc.sql("""
                    INSERT INTO prescription_lines (prescription_id, line_number, clinic_id, medicine, dose, frequency,
                        duration, note)
                    VALUES (:prescription, :position, :clinic, :medicine, :dose, :frequency, :duration, :note)
                    """)
                    .param("prescription", id).param("position", index).param("clinic", clinic)
                    .param("medicine", line.medicine()).param("dose", line.dose()).param("frequency", line.frequency())
                    .param("duration", line.duration()).param("note", line.note()).update();
        }
        sync.record(actor, SyncLog.Kind.PRESCRIPTION, id);
        // The event names the prescription and how many warnings the doctor saw, never what was prescribed.
        audit.record(actor, AuditService.Action.PRESCRIPTION_ISSUED, id, warnings.size());
        return toPrescription(load(clinic, id).orElseThrow(), lines, warnings);
    }

    /** The phone's time when it is believable, else the server's. */
    private static LocalDateTime issuedAt(Input request) {
        Instant now = Instant.now();
        Instant written = request.issuedAt();
        boolean believed = request.phone() != null && written != null && written.isBefore(now.plusSeconds(300))
                && written.isAfter(now.minus(OLDEST_UNSENT));
        return LocalDateTime.ofInstant(believed ? written : now, ZoneOffset.UTC).truncatedTo(ChronoUnit.MICROS);
    }

    /** The short code of a phone in the clinic: the next free one the first time, the same one after. */
    @Transactional
    public PhoneCode phoneCode(Actor actor, PhoneInput request) {
        actor.require(Permission.PRESCRIPTIONS_WRITE);
        String clinic = actor.clinicId();
        String device = request.deviceId().toString();
        // The counter's lock also serialises the codes of a clinic.
        lockCounter(clinic);
        var known = jdbc.sql("SELECT code FROM clinic_phones WHERE clinic_id = :clinic AND device_id = :device")
                .param("clinic", clinic).param("device", device).query(Integer.class).optional();
        if (known.isPresent()) return new PhoneCode(known.get());
        int code = jdbc.sql("SELECT COALESCE(MAX(code), 0) + 1 FROM clinic_phones WHERE clinic_id = :clinic FOR UPDATE")
                .param("clinic", clinic).query(Integer.class).single();
        jdbc.sql("INSERT INTO clinic_phones (clinic_id, device_id, code) VALUES (:clinic, :device, :code)")
                .param("clinic", clinic).param("device", device).param("code", code).update();
        return new PhoneCode(code);
    }

    /**
     * What issuing these medicines would warn about, without saving anything. The caller needs PRESCRIPTIONS_WRITE. A
     * text match against the recorded allergies only; see {@link AllergyCheck}.
     */
    @Transactional(readOnly = true)
    public Check check(Actor actor, UUID patient, CheckInput request) {
        actor.require(Permission.PRESCRIPTIONS_WRITE);
        patients.requireExists(actor.clinicId(), patient.toString());
        List<Line> lines = request.lines().stream().map(PrescriptionService::line).toList();
        return new Check(warnings(actor, patient.toString(), names(lines)));
    }

    /** Cancels an issued prescription with a reason. Cancelling a cancelled one returns it unchanged. */
    @Transactional
    public Prescription cancel(Actor actor, UUID patient, UUID prescription, CancelInput request) {
        actor.require(Permission.PRESCRIPTIONS_WRITE);
        String clinic = actor.clinicId();
        String patientId = patient.toString();
        String id = prescription.toString();
        patients.requireExists(clinic, patientId);
        String reason = text(request.reason());
        if (reason == null) throw ApiException.invalid("Enter the reason for cancelling the prescription.");
        Row row = jdbc.sql(COLUMNS + "WHERE clinic_id = :clinic AND id = :id FOR UPDATE")
                .param("clinic", clinic).param("id", id).query(PrescriptionService::row).optional()
                .filter(found -> found.patientId().equals(patientId)).orElseThrow(ApiException::notFound);
        if (row.status().equals(CANCELLED)) return toPrescription(row, linesOf(List.of(id)).get(id), null);
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC).truncatedTo(ChronoUnit.MICROS);
        jdbc.sql("""
                UPDATE prescriptions SET status = 'CANCELLED', cancelled_at = :now, cancelled_by = :account,
                    cancel_reason = :reason
                WHERE clinic_id = :clinic AND id = :id AND status = 'ISSUED'
                """)
                .param("now", now).param("account", actor.accountId()).param("reason", reason).param("clinic", clinic)
                .param("id", id).update();
        sync.record(actor, SyncLog.Kind.PRESCRIPTION, id);
        audit.record(actor, AuditService.Action.PRESCRIPTION_CANCELLED, id, 0);
        return toPrescription(load(clinic, id).orElseThrow(), linesOf(List.of(id)).get(id), null);
    }

    @Transactional(readOnly = true)
    public Prescription get(Actor actor, UUID patient, UUID prescription) {
        actor.require(Permission.PRESCRIPTIONS_READ);
        patients.requireExists(actor.clinicId(), patient.toString());
        Row row = load(actor.clinicId(), prescription.toString()).filter(found -> found.patientId().equals(patient.toString()))
                .orElseThrow(ApiException::notFound);
        return toPrescription(row, linesOf(List.of(row.id())).get(row.id()), null);
    }

    /** The patient's prescriptions, newest first. */
    @Transactional(readOnly = true)
    public List<Prescription> list(Actor actor, UUID patient, int page, int size) {
        actor.require(Permission.PRESCRIPTIONS_READ);
        String clinic = actor.clinicId();
        patients.requireExists(clinic, patient.toString());
        List<Row> rows = jdbc.sql(COLUMNS + "WHERE clinic_id = :clinic AND patient_id = :patient "
                + "ORDER BY number DESC LIMIT :size OFFSET :offset")
                .param("clinic", clinic).param("patient", patient.toString()).param("size", size)
                .param("offset", (long) page * size).query(PrescriptionService::row).list();
        var lines = linesOf(rows.stream().map(Row::id).toList());
        return rows.stream().map(row -> toPrescription(row, lines.get(row.id()), null)).toList();
    }

    /**
     * The medicine names this clinic prescribed before, for the form's suggestions: the names on issued (not cancelled)
     * prescriptions, spellings that fold to the same text counted together. A name that starts with the typed text, or has
     * a word that does, comes before one that only contains it; within each, the most used first, then the most recent.
     * Nothing here is advice and there is no list other than the clinic's own.
     */
    @Transactional(readOnly = true)
    public List<String> medicines(Actor actor, String typed, int limit) {
        actor.require(Permission.PRESCRIPTIONS_WRITE);
        record Used(String name, long uses, LocalDateTime last) {}
        List<Used> pool = jdbc.sql("""
                SELECT MIN(l.medicine) AS name, COUNT(*) AS uses, MAX(p.issued_at) AS last_used
                FROM prescription_lines l JOIN prescriptions p ON p.clinic_id = l.clinic_id AND p.id = l.prescription_id
                WHERE l.clinic_id = :clinic AND p.status = 'ISSUED'
                GROUP BY l.medicine ORDER BY uses DESC, last_used DESC, name LIMIT :pool
                """)
                .param("clinic", actor.clinicId()).param("pool", SUGGESTION_POOL)
                .query((rs, row) -> new Used(rs.getString("name"), rs.getLong("uses"),
                        rs.getObject("last_used", LocalDateTime.class))).list();
        // Spellings that fold alike are one name: the first seen (the most used) is how it is shown.
        var merged = new LinkedHashMap<String, Used>();
        for (Used used : pool) {
            merged.merge(AllergyCheck.normalise(used.name()), used, (first, second) -> new Used(first.name(),
                    first.uses() + second.uses(), first.last().isAfter(second.last()) ? first.last() : second.last()));
        }
        String wanted = typed == null ? "" : AllergyCheck.normalise(typed);
        record Ranked(int tier, Used used) {}
        var ranked = new ArrayList<Ranked>();
        merged.forEach((key, used) -> {
            if (wanted.isEmpty() || key.startsWith(wanted) || key.contains(" " + wanted)) ranked.add(new Ranked(0, used));
            else if (key.contains(wanted)) ranked.add(new Ranked(1, used));
        });
        return ranked.stream().sorted(Comparator.comparingInt(Ranked::tier)
                        .thenComparing((Ranked entry) -> entry.used().uses(), Comparator.reverseOrder())
                        .thenComparing((Ranked entry) -> entry.used().last(), Comparator.reverseOrder())
                        .thenComparing((Ranked entry) -> entry.used().name()))
                .limit(limit).map(entry -> entry.used().name()).toList();
    }

    // ---- Internals ----

    /**
     * Makes sure the clinic has a counter row and locks it until the transaction ends. The row is read after the lock
     * with FOR UPDATE, so the value is the latest committed one even when the transaction already has a read snapshot.
     */
    private long lockCounter(String clinic) {
        jdbc.sql("INSERT INTO prescription_counters (clinic_id, last_number) VALUES (:clinic, 0) "
                + "ON DUPLICATE KEY UPDATE last_number = last_number").param("clinic", clinic).update();
        return jdbc.sql("SELECT last_number FROM prescription_counters WHERE clinic_id = :clinic FOR UPDATE")
                .param("clinic", clinic).query(Long.class).single();
    }

    /** The recorded allergies matched against the medicine names; see {@link AllergyCheck} for what the match is. */
    private List<Warning> warnings(Actor actor, String patientId, List<String> names) {
        var history = jdbc.sql("SELECT conditions, allergies FROM patient_medical_histories "
                + "WHERE clinic_id = :clinic AND patient_id = :patient")
                .param("clinic", actor.clinicId()).param("patient", patientId)
                .query((rs, row) -> new String[] {rs.getString("conditions"), rs.getString("allergies")}).optional();
        if (history.isEmpty()) return List.of();
        var allergies = new ArrayList<>(MedicalInterview.read(null, null, null, history.get()[1]).allergies());
        // An allergy ticked on the checklist of an older history, with no entry of that class in the list.
        for (MedicalCondition ticked : MedicalCondition.parse(history.get()[0])) {
            for (AllergyClass kind : AllergyClass.values()) {
                if (kind.raises() == ticked && allergies.stream().noneMatch(known -> known.kind() == kind)) {
                    allergies.add(new Allergy(kind, null, null, null));
                }
            }
        }
        // The details of an allergy are medical history: a caller who may not read it only learns which line matched.
        boolean detail = actor.can(Permission.MEDICAL_READ);
        var linked = new HashMap<String, List<String>>();
        jdbc.sql("SELECT name_key, medicines FROM clinic_list_settings WHERE clinic_id = :clinic AND kind = 'ALLERGY'")
                .param("clinic", actor.clinicId())
                .query((rs, row) -> linked.put(rs.getString("name_key"),
                        List.of(rs.getString("medicines").split("\n")))).list();
        return AllergyCheck.match(names, allergies, linked).stream()
                .map(match -> new Warning(match.line(), detail ? match.allergy() : null)).toList();
    }

    private static List<String> names(List<Line> lines) {
        return lines.stream().map(Line::medicine).toList();
    }

    private static Line line(LineInput input) {
        String medicine = text(input.medicine());
        if (medicine == null) throw ApiException.invalid("Enter the medicine name of each line.");
        return new Line(medicine, text(input.dose()), text(input.frequency()), text(input.duration()), text(input.note()));
    }

    private static String text(String value) {
        return value == null || value.isBlank() ? null : value.strip();
    }

    /** The visit's id when it is a visit of this patient in this clinic; another clinic's or patient's is a 404. */
    private String visit(String clinic, String patientId, UUID visitId) {
        if (visitId == null) return null;
        jdbc.sql("SELECT 1 FROM dental_visits WHERE clinic_id = :clinic AND patient_id = :patient AND id = :id")
                .param("clinic", clinic).param("patient", patientId).param("id", visitId.toString())
                .query(Integer.class).optional().orElseThrow(ApiException::notFound);
        return visitId.toString();
    }

    private Optional<Row> load(String clinic, String id) {
        return jdbc.sql(COLUMNS + "WHERE clinic_id = :clinic AND id = :id").param("clinic", clinic).param("id", id)
                .query(PrescriptionService::row).optional();
    }

    private static Row row(java.sql.ResultSet rs, int index) throws java.sql.SQLException {
        return new Row(rs.getString("id"), rs.getString("patient_id"), rs.getString("visit_id"), rs.getLong("number"),
                rs.getObject("phone_code", Integer.class), rs.getObject("phone_number", Integer.class),
                rs.getString("status"), rs.getObject("issued_at", LocalDateTime.class), rs.getString("issued_by"),
                rs.getObject("cancelled_at", LocalDateTime.class), rs.getString("cancelled_by"),
                rs.getString("cancel_reason"), rs.getString("note"), rs.getInt("warning_count"),
                rs.getString("request_hash"));
    }

    /** The lines of each prescription, in the doctor's order; a prescription id with no line maps to an empty list. */
    private HashMap<String, List<Line>> linesOf(List<String> ids) {
        var lines = new HashMap<String, List<Line>>();
        ids.forEach(id -> lines.put(id, new ArrayList<>()));
        if (ids.isEmpty()) return lines;
        jdbc.sql("SELECT prescription_id, medicine, dose, frequency, duration, note FROM prescription_lines "
                + "WHERE prescription_id IN (:ids) ORDER BY prescription_id, line_number")
                .param("ids", ids)
                .query((RowCallbackHandler) rs -> lines.get(rs.getString("prescription_id")).add(new Line(
                        rs.getString("medicine"), rs.getString("dose"), rs.getString("frequency"),
                        rs.getString("duration"), rs.getString("note"))));
        return lines;
    }

    private static Prescription toPrescription(Row row, List<Line> lines, List<Warning> warnings) {
        return new Prescription(row.id(), row.patientId(), row.visitId(), row.number(), row.phoneCode(),
                row.phoneNumber(), row.status(),
                utc(row.issuedAt()), row.issuedBy(), utc(row.cancelledAt()), row.cancelledBy(), row.cancelReason(),
                row.note(), row.warningCount(), List.copyOf(lines), warnings);
    }

    private static Instant utc(LocalDateTime time) {
        return time == null ? null : time.toInstant(ZoneOffset.UTC);
    }
}
