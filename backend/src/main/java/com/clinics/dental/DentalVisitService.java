package com.clinics.dental;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.format.DateTimeParseException;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import java.util.regex.Pattern;

import com.clinics.audit.AuditService;
import com.clinics.finance.LedgerService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;
import com.clinics.sync.SyncLog;
import com.clinics.shared.Fingerprints;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.RowCallbackHandler;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

@Service
public class DentalVisitService implements VisitLookup {
    private static final Instant EARLIEST = Instant.parse("1000-01-01T00:00:00Z");
    private static final Pattern FDI = Pattern.compile("[1-4][1-8]|[5-8][1-5]");

    private final JdbcClient jdbc;
    private final PatientService patients;
    private final LedgerService ledger;
    private final AuditService audit;

    private final SyncLog sync;

    public DentalVisitService(JdbcClient jdbc, PatientService patients, LedgerService ledger, AuditService audit,
            ObjectMapper json, SyncLog sync, ToothChartService chart) {
        this.chart = chart;
        this.sync = sync;
        this.json = json;
        this.jdbc = jdbc;
        this.patients = patients;
        this.ledger = ledger;
        this.audit = audit;
    }

    private final ObjectMapper json;
    private final ToothChartService chart;

    /** The built-in procedures that say what the tooth is afterwards. */
    private static final Map<String, ToothState> LEAVES = Map.of("حشوة", ToothState.FILLED,
            "علاج عصب", ToothState.ROOT_CANAL, "خلع", ToothState.MISSING, "تاج", ToothState.CROWN,
            "جسر", ToothState.BRIDGE);

    /**
     * {@code fee} adds a charge to the patient's account in the same transaction (D28). The visit
     * itself never carries the fee back: it is read from the ledger, which needs FINANCE_READ.
     * {@code planItemId} names the treatment plan item this visit is a session of (D97), when it is one.
     */
    public record Input(@NotNull JsonNode occurredAt, JsonNode notes,
                        @Size(max = 50) List<@NotNull ProcedureInput> procedures,
                        @jakarta.validation.Valid LedgerService.Money fee, UUID feeEntryId, UUID planItemId) {}
    public record ProcedureInput(JsonNode description, JsonNode toothCode) {}
    public record Procedure(String description, String toothCode) {}
    public record Visit(String id, Instant occurredAt, Instant createdAt, String notes, List<Procedure> procedures) {}

    /** A visit with a fee also adds a charge, so it needs FINANCE_WRITE as well. */
    @Transactional
    public Visit record(Actor actor, UUID patient, UUID key, Input request) {
        actor.require(Permission.VISITS_WRITE);
        if (request.fee() != null) actor.require(Permission.FINANCE_WRITE);
        String clinic = actor.clinicId();
        patients.requireExists(clinic, patient.toString());
        Instant now = Instant.now();
        Instant occurred = occurrence(request.occurredAt(), now);
        Instant created = now.truncatedTo(ChronoUnit.MICROS);
        String notes = text(request.notes(), 4000, "notes");
        List<Procedure> procedures = request.procedures() == null ? List.of() : request.procedures()
                .stream().map(DentalVisitService::procedure).toList();
        if (notes == null && procedures.isEmpty()) {
            throw ApiException.invalid("Enter notes or at least one performed procedure.");
        }

        // A session belongs to a plan item of this patient in this clinic; any other id is a 404.
        String planItem = request.planItemId() == null ? null : request.planItemId().toString();
        if (planItem != null) {
            jdbc.sql("SELECT 1 FROM treatment_plan_items WHERE clinic_id = :clinic AND patient_id = :patient AND id = :id")
                    .param("clinic", clinic).param("patient", patient.toString()).param("id", planItem)
                    .query(Integer.class).optional().orElseThrow(ApiException::notFound);
        }

        // With a key the visit's id is the key; the same request sent again returns the stored visit.
        String id = key == null ? UUID.randomUUID().toString() : key.toString();
        String hash = key == null ? null : Fingerprints.of(json, request);
        if (key != null) {
            var again = repeat(clinic, patient, id, hash);
            if (again.isPresent()) return again.get();
        }
        try {
        jdbc.sql("""
                INSERT INTO dental_visits (id, clinic_id, patient_id, occurred_at, created_at, notes, request_hash,
                    plan_item_id)
                VALUES (:id, :clinic, :patient, :occurred, :created, :notes, :hash, :planItem)
                """)
                .param("id", id).param("clinic", clinic).param("patient", patient.toString())
                .param("occurred", LocalDateTime.ofInstant(occurred, ZoneOffset.UTC))
                .param("created", LocalDateTime.ofInstant(created, ZoneOffset.UTC))
                .param("notes", notes).param("hash", hash).param("planItem", planItem).update();
        } catch (DuplicateKeyException taken) {
            return repeat(clinic, patient, id, hash).orElseThrow(Fingerprints::idInUse);
        }
        for (int index = 0; index < procedures.size(); index++) {
            Procedure procedure = procedures.get(index);
            jdbc.sql("""
                    INSERT INTO dental_visit_procedures (visit_id, line_number, description, tooth_code)
                    VALUES (:visit, :position, :description, :tooth)
                    """)
                    .param("visit", id).param("position", index)
                    .param("description", procedure.description()).param("tooth", procedure.toothCode()).update();
        }
        for (Procedure procedure : procedures) {
            ToothState state = LEAVES.get(procedure.description());
            if (state != null && procedure.toothCode() != null) {
                chart.performed(actor, patient.toString(), procedure.toothCode(), state, occurred);
            }
        }
        if (request.fee() != null) ledger.chargeVisit(actor, patient, id, request.feeEntryId(), request.fee(), occurred);
        sync.record(actor, SyncLog.Kind.VISIT, id);
        // The plan's sessions and amounts are read from its visits, so the plan changed too.
        if (planItem != null) sync.record(actor, SyncLog.Kind.TREATMENT_PLAN, patient.toString());
        audit.record(actor, AuditService.Action.VISIT_RECORDED, id, 0);
        return new Visit(id, occurred, created, notes, procedures);
    }

    private record Stored(String hash) {}

    /** The stored visit when the same request made it; the id of another request or clinic is refused. */
    private Optional<Visit> repeat(String clinic, UUID patient, String id, String hash) {
        var stored = jdbc.sql("SELECT patient_id, request_hash FROM dental_visits WHERE clinic_id = :clinic AND id = :id")
                .param("clinic", clinic).param("id", id)
                .query((rs, row) -> java.util.Map.entry(rs.getString("patient_id"), new Stored(rs.getString("request_hash"))))
                .optional();
        if (stored.isEmpty()) return Optional.empty();
        if (hash == null || !hash.equals(stored.get().getValue().hash())
                || !stored.get().getKey().equals(patient.toString())) {
            throw Fingerprints.idInUse();
        }
        var visits = jdbc.sql("SELECT id, occurred_at, created_at, notes FROM dental_visits WHERE clinic_id = :clinic AND id = :id")
                .param("clinic", clinic).param("id", id)
                .query((rs, row) -> new Visit(rs.getString("id"),
                        rs.getObject("occurred_at", LocalDateTime.class).toInstant(ZoneOffset.UTC),
                        rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC),
                        rs.getString("notes"), List.of())).single();
        var procedures = jdbc.sql("SELECT description, tooth_code FROM dental_visit_procedures WHERE visit_id = :id ORDER BY line_number")
                .param("id", id).query((rs, row) -> new Procedure(rs.getString("description"), rs.getString("tooth_code"))).list();
        return Optional.of(new Visit(visits.id(), visits.occurredAt(), visits.createdAt(), visits.notes(), procedures));
    }

    @Transactional(readOnly = true)
    public List<Visit> history(Actor actor, UUID patient, int page, int size) {
        actor.require(Permission.VISITS_READ);
        String clinic = actor.clinicId();
        patients.requireExists(clinic, patient.toString());
        var visits = jdbc.sql("""
                SELECT id, occurred_at, created_at, notes FROM dental_visits
                WHERE clinic_id = :clinic AND patient_id = :patient
                ORDER BY occurred_at DESC, id DESC LIMIT :size OFFSET :offset
                """)
                .param("clinic", clinic).param("patient", patient.toString())
                .param("size", size).param("offset", (long) page * size)
                .query((rs, row) -> new Visit(rs.getString("id"),
                        rs.getObject("occurred_at", LocalDateTime.class).toInstant(ZoneOffset.UTC),
                        rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC),
                        rs.getString("notes"), List.of())).list();
        if (visits.isEmpty()) return visits;

        var procedures = new HashMap<String, List<Procedure>>();
        jdbc.sql("""
                SELECT visit_id, description, tooth_code FROM dental_visit_procedures
                WHERE visit_id IN (:ids) ORDER BY visit_id, line_number
                """)
                .param("ids", visits.stream().map(Visit::id).toList())
                .query((RowCallbackHandler) rs ->
                    procedures.computeIfAbsent(rs.getString("visit_id"), ignored -> new ArrayList<>())
                            .add(new Procedure(rs.getString("description"), rs.getString("tooth_code"))));
        return visits.stream().map(visit -> new Visit(visit.id(), visit.occurredAt(), visit.createdAt(),
                visit.notes(), List.copyOf(procedures.getOrDefault(visit.id(), List.of())))).toList();
    }

    @Override
    public long countCompleted(Actor actor, String patientId, LocalDateTime startUtc, LocalDateTime endUtc) {
        actor.require(Permission.STATISTICS_READ);
        var query = jdbc.sql("""
                SELECT COUNT(*) FROM dental_visits
                WHERE clinic_id = :clinic AND occurred_at >= :start AND occurred_at < :end
                """ + (patientId == null ? "" : " AND patient_id = :patient"))
                .param("clinic", actor.clinicId()).param("start", startUtc).param("end", endUtc);
        if (patientId != null) query = query.param("patient", patientId);
        return query.query(Long.class).single();
    }

    @Override
    public Optional<Visit> latest(Actor actor, String patientId) {
        actor.require(Permission.VISITS_READ);
        return history(actor, UUID.fromString(patientId), 0, 1).stream().findFirst();
    }

    private static Instant occurrence(JsonNode value, Instant now) {
        if (value == null || !value.isString()) throw ApiException.invalid("Enter visit time with a UTC offset.");
        try {
            Instant instant = OffsetDateTime.parse(value.stringValue()).toInstant();
            if (instant.isBefore(EARLIEST) || instant.isAfter(now)) {
                throw ApiException.invalid("Visit time is outside the supported range.");
            }
            return instant.truncatedTo(ChronoUnit.MICROS);
        } catch (DateTimeParseException error) {
            throw ApiException.invalid("Enter visit time with a UTC offset.");
        }
    }

    private static Procedure procedure(ProcedureInput input) {
        String description = text(input.description(), 240, "procedure description");
        if (description == null) throw ApiException.invalid("Enter a description for each procedure.");
        JsonNode tooth = input.toothCode();
        if (tooth == null || tooth.isNull()) return new Procedure(description, null);
        if (!tooth.isString() || !FDI.matcher(tooth.stringValue()).matches()) {
            throw ApiException.invalid("Use a valid two-digit FDI tooth code.");
        }
        return new Procedure(description, tooth.stringValue());
    }

    private static String text(JsonNode input, int limit, String field) {
        if (input == null || input.isNull()) return null;
        if (!input.isString()) throw ApiException.invalid("Enter text for " + field + ".");
        String value = input.stringValue();
        if (value.codePointCount(0, value.length()) > limit) {
            throw ApiException.invalid("The " + field + " exceeds its length limit.");
        }
        return value.isBlank() ? null : value.strip();
    }
}
