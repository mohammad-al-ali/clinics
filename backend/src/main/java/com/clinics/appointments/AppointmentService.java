package com.clinics.appointments;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.*;
import java.time.temporal.ChronoUnit;
import java.util.HexFormat;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.audit.AuditService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.patients.MedicalCondition;
import com.fasterxml.jackson.annotation.JsonInclude;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;
import com.clinics.sync.SyncLog;
import com.clinics.shared.Fingerprints;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.ObjectMapper;

@Service
public class AppointmentService implements AppointmentLookup {
    private final JdbcClient jdbc;
    private final PatientService patients;
    private final ObjectMapper json;
    private final AuditService audit;

    private final SyncLog sync;

    public AppointmentService(JdbcClient jdbc, PatientService patients, ObjectMapper json, AuditService audit,
            SyncLog sync) {
        this.sync = sync;
        this.jdbc = jdbc;
        this.patients = patients;
        this.json = json;
        this.audit = audit;
    }

    public record Booking(UUID patientId, @Valid PatientService.NewPatient newPatient,
            @NotNull OffsetDateTime arrivalAt, @Size(max = 80) String reason, @Size(max = 200) String note) {}
    public record Schedule(@NotNull OffsetDateTime arrivalAt, @NotNull @Min(0) Long version) {}
    public enum ArrivalStatus { BOOKED, ARRIVED, CANCELLED, NO_SHOW }
    /** BOOKED undoes a change; statusNote is the optional reason for a cancellation. */
    public record StatusChange(@NotNull ArrivalStatus status, @NotNull @Min(0) Long version,
            @Size(max = 120) String statusNote) {}
    /**
     * {@code patientAlerts} is null, and so left out, for a caller without MEDICAL_READ, and
     * {@code patientPhone} for a patient booked without one.
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Appointment(String id, String patientId, String patientName, String patientPhone,
            Instant arrivalAt, ArrivalStatus status, long version, List<MedicalCondition> patientAlerts,
            boolean patientProfileIncomplete, String reason, String note, String statusNote,
            boolean visitRecorded) {
        Appointment withoutAlerts() {
            return withAlerts(null);
        }

        Appointment withAlerts(List<MedicalCondition> shown) {
            return new Appointment(id, patientId, patientName, patientPhone, arrivalAt, status, version, shown,
                    patientProfileIncomplete, reason, note, statusNote, visitRecorded);
        }
    }
    // Reason and note are left out when absent, so bookings stored before they existed keep their hash.
    private record RequestFingerprint(UUID patientId, PatientService.NewPatient newPatient, String arrivalAt,
            @JsonInclude(JsonInclude.Include.NON_NULL) String reason,
            @JsonInclude(JsonInclude.Include.NON_NULL) String note) {}
    private record Retry(String id, String requestHash) {}

    private static final String COLUMNS = "SELECT a.id, a.patient_id, p.name, p.phone, a.arrival_at, a.status, a.version, "
            + "a.reason, a.note, a.status_note, p.sex IS NULL OR p.birth_date IS NULL AS incomplete, "
            + "(SELECT COALESCE(h.alert_codes, h.conditions) FROM patient_medical_histories h WHERE h.patient_id = a.patient_id) AS conditions, ";
    private static final String FROM = "FROM appointments a JOIN patients p ON p.id = a.patient_id AND p.clinic_id = a.clinic_id ";
    private static final String SELECT = COLUMNS + "FALSE AS visit_recorded " + FROM;
    /** The day list also says whether the patient already has a visit recorded that day. */
    private static final String SELECT_DAY = COLUMNS + "EXISTS (SELECT 1 FROM dental_visits v WHERE v.clinic_id = a.clinic_id "
            + "AND v.patient_id = a.patient_id AND v.occurred_at >= :from AND v.occurred_at < :to) AS visit_recorded " + FROM;
    private static final RowMapper<Appointment> MAPPER = (rs, row) -> new Appointment(rs.getString("id"),
            rs.getString("patient_id"), rs.getString("name"), rs.getString("phone"),
            rs.getObject("arrival_at", LocalDateTime.class).toInstant(ZoneOffset.UTC),
            ArrivalStatus.valueOf(rs.getString("status")), rs.getLong("version"),
            MedicalCondition.alerts(MedicalCondition.parse(rs.getString("conditions"))), rs.getBoolean("incomplete"),
            rs.getString("reason"), rs.getString("note"), rs.getString("status_note"), rs.getBoolean("visit_recorded"));

    /** Booking a new patient also creates the patient, so it needs PATIENTS_WRITE as well. */
    @Transactional
    public Appointment book(Actor actor, UUID idempotencyKey, Booking request) {
        actor.require(Permission.APPOINTMENTS_WRITE);
        if (request.newPatient() != null) actor.require(Permission.PATIENTS_WRITE);
        if ((request.patientId() == null) == (request.newPatient() == null)) {
            throw ApiException.invalid("Supply exactly one of patientId or newPatient.");
        }
        String clinicId = actor.clinicId();
        LocalDateTime arrival = arrival(request.arrivalAt());
        var normalized = request.newPatient() == null ? null
                : new PatientService.NewPatient(request.newPatient().name().strip(), stripped(request.newPatient().phone()),
                        request.newPatient().id());
        String note = stripped(request.note());
        String hash = fingerprint(new RequestFingerprint(request.patientId(), normalized,
                arrival.toInstant(ZoneOffset.UTC).toString(),
                stripped(request.reason()), note));

        // A per-clinic lock serializes retries across threads/processes sharing MySQL.
        // It is not an overlap lock: equal or nearby arrival times are intentionally allowed.
        lockClinic(clinicId);
        var retry = jdbc.sql("SELECT id, request_hash FROM appointments WHERE clinic_id = :clinic AND idempotency_key = :key")
                .param("clinic", clinicId).param("key", idempotencyKey.toString()).query(Retry.class).optional();
        if (retry.isPresent()) {
            if (!retry.get().requestHash().equals(hash)) {
                throw ApiException.conflict("IDEMPOTENCY_CONFLICT", "This key was already used for a different booking.");
            }
            return visible(actor, load(clinicId, retry.get().id()));
        }

        String patientId;
        if (request.patientId() == null) {
            patientId = patients.createQuick(actor, normalized).id();
        } else {
            patientId = request.patientId().toString();
            patients.requireExists(clinicId, patientId);
        }
        // The booking's id is its key, so a device that was offline already knows it (OFFLINE_SYNC.md).
        String id = idempotencyKey.toString();
        try {
        jdbc.sql("INSERT INTO appointments (id, clinic_id, patient_id, arrival_at, status, reason, note, idempotency_key, "
                + "request_hash, created_at) VALUES (:id, :clinic, :patient, :arrival, 'BOOKED', :reason, :note, :key, :hash, :now)")
                .param("reason", AppointmentReason.text(request.reason())).param("note", note)
                .param("id", id).param("clinic", clinicId).param("patient", patientId).param("arrival", arrival)
                .param("key", idempotencyKey.toString()).param("hash", hash)
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        } catch (DuplicateKeyException taken) {
            throw Fingerprints.idInUse();
        }
        // Only a new booking is audited; a retry with the same key returned earlier.
        sync.record(actor, SyncLog.Kind.APPOINTMENT, id);
        audit.record(actor, AuditService.Action.APPOINTMENT_BOOKED, id, 0);
        return visible(actor, load(clinicId, id));
    }

    public Appointment get(Actor actor, String id) {
        actor.require(Permission.APPOINTMENTS_READ);
        return visible(actor, load(actor.clinicId(), id));
    }

    private Appointment load(String clinicId, String id) {
        return jdbc.sql(SELECT + "WHERE a.clinic_id = :clinic AND a.id = :id")
                .param("clinic", clinicId).param("id", id).query(MAPPER).optional().orElseThrow(ApiException::notFound);
    }

    /**
     * Medical alerts leave the server only for a caller who may read the medical history, and a sensitive
     * condition is named only to the clinic's doctor (D80): anyone else sees «يتطلب مراجعة الطبيب» instead.
     */
    private static Appointment visible(Actor actor, Appointment appointment) {
        if (!actor.can(Permission.MEDICAL_READ)) return appointment.withoutAlerts();
        if (actor.clinicDoctor()) return appointment;
        return appointment.withAlerts(MedicalCondition.alerts(
                MedicalCondition.forReader(appointment.patientAlerts(), false)));
    }

    private static List<Appointment> visible(Actor actor, List<Appointment> appointments) {
        return appointments.stream().map(appointment -> visible(actor, appointment)).toList();
    }

    public record Counts(long booked, long arrived, long cancelled, long noShow) {}

    @Override
    public Counts countArrivals(Actor actor, LocalDateTime startUtc, LocalDateTime endUtc) {
        actor.require(Permission.STATISTICS_READ);
        return jdbc.sql("""
                SELECT COUNT(CASE WHEN status = 'BOOKED' THEN 1 END) AS booked,
                       COUNT(CASE WHEN status = 'ARRIVED' THEN 1 END) AS arrived,
                       COUNT(CASE WHEN status = 'CANCELLED' THEN 1 END) AS cancelled,
                       COUNT(CASE WHEN status = 'NO_SHOW' THEN 1 END) AS no_show
                FROM appointments WHERE clinic_id = :clinic AND arrival_at >= :start AND arrival_at < :end
                """)
                .param("clinic", actor.clinicId()).param("start", startUtc).param("end", endUtc)
                .query((rs, row) -> new Counts(rs.getLong("booked"), rs.getLong("arrived"),
                        rs.getLong("cancelled"), rs.getLong("no_show"))).single();
    }

    @Override
    public Optional<Appointment> nextBooked(Actor actor, String patientId, LocalDateTime fromUtc) {
        actor.require(Permission.APPOINTMENTS_READ);
        var query = jdbc.sql(SELECT + "WHERE a.clinic_id = :clinic AND a.status = 'BOOKED' AND a.arrival_at >= :from "
                        + (patientId == null ? "" : "AND a.patient_id = :patient ") + "ORDER BY a.arrival_at, a.id LIMIT 1")
                .param("clinic", actor.clinicId()).param("from", fromUtc);
        if (patientId != null) query = query.param("patient", patientId);
        return query.query(MAPPER).optional().map(appointment -> visible(actor, appointment));
    }

    @Override
    public List<Appointment> forDay(Actor actor, LocalDate requestedDate) {
        actor.require(Permission.APPOINTMENTS_READ);
        ZoneId zone = ZoneId.of(actor.clinic().timezone());
        LocalDate date = requestedDate == null ? LocalDate.now(zone) : requestedDate;
        if (date.getYear() < 1001 || date.getYear() > 9998) {
            throw ApiException.invalid("Date is outside the supported calendar range.");
        }
        LocalDateTime from = LocalDateTime.ofInstant(date.atStartOfDay(zone).toInstant(), ZoneOffset.UTC);
        LocalDateTime to = LocalDateTime.ofInstant(date.plusDays(1).atStartOfDay(zone).toInstant(), ZoneOffset.UTC);
        return visible(actor, jdbc.sql(SELECT_DAY + "WHERE a.clinic_id = :clinic AND a.arrival_at >= :from AND a.arrival_at < :to ORDER BY a.arrival_at, a.id")
                .param("clinic", actor.clinicId()).param("from", from).param("to", to).query(MAPPER).list());
    }

    /** A patient's arrivals from now on (soonest first) or before now (latest first), at most 50. */
    @Transactional(readOnly = true)
    public List<Appointment> forPatient(Actor actor, String patientId, boolean upcoming) {
        actor.require(Permission.APPOINTMENTS_READ);
        patients.requireExists(actor.clinicId(), patientId);
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        return visible(actor, jdbc.sql(SELECT + "WHERE a.clinic_id = :clinic AND a.patient_id = :patient AND a.arrival_at "
                        + (upcoming ? ">= :now ORDER BY a.arrival_at, a.id" : "< :now ORDER BY a.arrival_at DESC, a.id DESC")
                        + " LIMIT 50")
                .param("clinic", actor.clinicId()).param("patient", patientId).param("now", now).query(MAPPER).list());
    }

    @Transactional
    public Appointment reschedule(Actor actor, String id, Schedule request) {
        actor.require(Permission.APPOINTMENTS_WRITE);
        String clinicId = actor.clinicId();
        LocalDateTime arrival = arrival(request.arrivalAt());
        lockClinic(clinicId);
        Appointment current = load(clinicId, id);
        // The same request sent again after its answer was lost: it is done, and nothing is recorded twice.
        if (current.version() == request.version() + 1 && current.status() == ArrivalStatus.BOOKED
                && current.arrivalAt().equals(arrival.toInstant(ZoneOffset.UTC))) {
            return visible(actor, current);
        }
        checkVersion(current, request.version());
        if (current.status() != ArrivalStatus.BOOKED) {
            throw ApiException.conflict("INVALID_STATUS_TRANSITION", "Only booked arrivals can be rescheduled.");
        }
        jdbc.sql("UPDATE appointments SET arrival_at = :arrival, version = version + 1 WHERE clinic_id = :clinic AND id = :id")
                .param("arrival", arrival).param("clinic", clinicId).param("id", id).update();
        sync.record(actor, SyncLog.Kind.APPOINTMENT, id);
        audit.record(actor, AuditService.Action.APPOINTMENT_RESCHEDULED, id, current.version() + 1);
        return visible(actor, load(clinicId, id));
    }

    /**
     * BOOKED becomes ARRIVED, CANCELLED, or NO_SHOW; a late patient turns NO_SHOW into ARRIVED; and
     * BOOKED again undoes any of them. ARRIVED and NO_SHOW need the arrival day to have come.
     */
    @Transactional
    public Appointment changeStatus(Actor actor, String id, StatusChange request) {
        actor.require(Permission.APPOINTMENTS_WRITE);
        String clinicId = actor.clinicId();
        lockClinic(clinicId);
        Appointment current = load(clinicId, id);
        ArrivalStatus target = request.status();
        String note = target != ArrivalStatus.CANCELLED || request.statusNote() == null || request.statusNote().isBlank()
                ? null : request.statusNote().strip();
        // As for a new time: the same change sent again is already done.
        if (current.version() == request.version() + 1 && current.status() == target
                && Objects.equals(current.statusNote(), note)) {
            return visible(actor, current);
        }
        checkVersion(current, request.version());
        Set<ArrivalStatus> allowed = switch (current.status()) {
            case BOOKED -> Set.of(ArrivalStatus.ARRIVED, ArrivalStatus.CANCELLED, ArrivalStatus.NO_SHOW);
            case NO_SHOW -> Set.of(ArrivalStatus.ARRIVED, ArrivalStatus.BOOKED);
            case ARRIVED, CANCELLED -> Set.of(ArrivalStatus.BOOKED);
        };
        if (!allowed.contains(target)) {
            throw ApiException.conflict("INVALID_STATUS_TRANSITION", "This status change is not allowed.");
        }
        ZoneId zone = ZoneId.of(actor.clinic().timezone());
        if ((target == ArrivalStatus.ARRIVED || target == ArrivalStatus.NO_SHOW)
                && current.arrivalAt().atZone(zone).toLocalDate().isAfter(LocalDate.now(zone))) {
            throw ApiException.conflict("INVALID_STATUS_TRANSITION", "This arrival has not come yet.");
        }
        jdbc.sql("UPDATE appointments SET status = :status, status_note = :note, version = version + 1 "
                        + "WHERE clinic_id = :clinic AND id = :id")
                .param("status", target.name()).param("note", note).param("clinic", clinicId).param("id", id).update();
        sync.record(actor, SyncLog.Kind.APPOINTMENT, id);
        audit.record(actor, AuditService.Action.APPOINTMENT_STATUS_CHANGED, id, current.version() + 1);
        return visible(actor, load(clinicId, id));
    }

    /**
     * The reasons this clinic has used, most used first, for the booking form's suggestions (D70). A new
     * one is there as soon as a booking carries it. Spellings the column compares as equal appear once.
     */
    public List<String> reasons(Actor actor) {
        actor.require(Permission.APPOINTMENTS_READ);
        return jdbc.sql("SELECT MIN(reason) AS text FROM appointments WHERE clinic_id = :clinic AND reason IS NOT NULL "
                        + "GROUP BY reason ORDER BY COUNT(*) DESC, MAX(created_at) DESC, text LIMIT 100")
                .param("clinic", actor.clinicId()).query(String.class).list();
    }

    private static String stripped(String value) {
        return value == null || value.isBlank() ? null : value.strip();
    }

    private void lockClinic(String clinicId) {
        jdbc.sql("SELECT id FROM clinics WHERE id = :id FOR UPDATE").param("id", clinicId)
                .query(String.class).optional().orElseThrow(ApiException::notFound);
    }

    private void checkVersion(Appointment appointment, long expectedVersion) {
        if (appointment.version() != expectedVersion) {
            throw ApiException.conflict("STALE_VERSION", "Reload the booking before changing it.");
        }
    }

    private LocalDateTime arrival(OffsetDateTime value) {
        LocalDateTime utc = LocalDateTime.ofInstant(value.toInstant().truncatedTo(ChronoUnit.MICROS), ZoneOffset.UTC);
        if (utc.getYear() < 1001 || utc.getYear() > 9998) {
            throw ApiException.invalid("Arrival is outside the supported calendar range.");
        }
        return utc;
    }

    private String fingerprint(RequestFingerprint request) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(json.writeValueAsBytes(request)));
        } catch (NoSuchAlgorithmException | JacksonException failure) {
            throw new IllegalStateException("Unable to fingerprint booking request.", failure);
        }
    }
}
