package com.clinics.appointments;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.*;
import java.time.temporal.ChronoUnit;
import java.util.HexFormat;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.identity.ClinicContext;
import com.clinics.patients.MedicalCondition;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.ObjectMapper;

@Service
public class AppointmentService implements AppointmentLookup {
    private final JdbcClient jdbc;
    private final PatientService patients;
    private final ObjectMapper json;

    public AppointmentService(JdbcClient jdbc, PatientService patients, ObjectMapper json) {
        this.jdbc = jdbc;
        this.patients = patients;
        this.json = json;
    }

    public record Booking(UUID patientId, @Valid PatientService.NewPatient newPatient,
            @NotNull OffsetDateTime arrivalAt) {}
    public record Schedule(@NotNull OffsetDateTime arrivalAt, @NotNull @Min(0) Long version) {}
    public enum ArrivalStatus { BOOKED, ARRIVED, CANCELLED }
    public record StatusChange(@NotNull ArrivalStatus status, @NotNull @Min(0) Long version) {}
    public record Appointment(String id, String patientId, String patientName, String patientPhone,
            Instant arrivalAt, ArrivalStatus status, long version, List<MedicalCondition> patientAlerts,
            boolean patientProfileIncomplete) {}
    private record RequestFingerprint(UUID patientId, PatientService.NewPatient newPatient, String arrivalAt) {}
    private record Retry(String id, String requestHash) {}

    private static final String SELECT = "SELECT a.id, a.patient_id, p.name, p.phone, a.arrival_at, a.status, a.version, "
            + "p.sex IS NULL OR p.birth_date IS NULL AS incomplete, (SELECT h.conditions FROM patient_medical_histories h "
            + "WHERE h.patient_id = a.patient_id) AS conditions "
            + "FROM appointments a JOIN patients p ON p.id = a.patient_id AND p.clinic_id = a.clinic_id ";
    private static final RowMapper<Appointment> MAPPER = (rs, row) -> new Appointment(rs.getString("id"),
            rs.getString("patient_id"), rs.getString("name"), rs.getString("phone"),
            rs.getObject("arrival_at", LocalDateTime.class).toInstant(ZoneOffset.UTC),
            ArrivalStatus.valueOf(rs.getString("status")), rs.getLong("version"),
            MedicalCondition.alerts(MedicalCondition.parse(rs.getString("conditions"))), rs.getBoolean("incomplete"));

    @Transactional
    public Appointment book(String clinicId, UUID idempotencyKey, Booking request) {
        if ((request.patientId() == null) == (request.newPatient() == null)) {
            throw ApiException.invalid("Supply exactly one of patientId or newPatient.");
        }
        LocalDateTime arrival = arrival(request.arrivalAt());
        var normalized = request.newPatient() == null ? null
                : new PatientService.NewPatient(request.newPatient().name().strip(), request.newPatient().phone().strip());
        String hash = fingerprint(new RequestFingerprint(request.patientId(), normalized,
                arrival.toInstant(ZoneOffset.UTC).toString()));

        // A per-clinic lock serializes retries across threads/processes sharing MySQL.
        // It is not an overlap lock: equal or nearby arrival times are intentionally allowed.
        lockClinic(clinicId);
        var retry = jdbc.sql("SELECT id, request_hash FROM appointments WHERE clinic_id = :clinic AND idempotency_key = :key")
                .param("clinic", clinicId).param("key", idempotencyKey.toString()).query(Retry.class).optional();
        if (retry.isPresent()) {
            if (!retry.get().requestHash().equals(hash)) {
                throw ApiException.conflict("IDEMPOTENCY_CONFLICT", "This key was already used for a different booking.");
            }
            return get(clinicId, retry.get().id());
        }

        String patientId = request.patientId() == null ? patients.createQuick(clinicId, normalized).id()
                : patients.get(clinicId, request.patientId().toString()).id();
        String id = UUID.randomUUID().toString();
        jdbc.sql("INSERT INTO appointments (id, clinic_id, patient_id, arrival_at, status, idempotency_key, request_hash, created_at) "
                + "VALUES (:id, :clinic, :patient, :arrival, 'BOOKED', :key, :hash, :now)")
                .param("id", id).param("clinic", clinicId).param("patient", patientId).param("arrival", arrival)
                .param("key", idempotencyKey.toString()).param("hash", hash)
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        return get(clinicId, id);
    }

    public Appointment get(String clinicId, String id) {
        return jdbc.sql(SELECT + "WHERE a.clinic_id = :clinic AND a.id = :id")
                .param("clinic", clinicId).param("id", id).query(MAPPER).optional().orElseThrow(ApiException::notFound);
    }

    public record Counts(long booked, long arrived, long cancelled) {}

    @Override
    public Counts countArrivals(String clinicId, LocalDateTime startUtc, LocalDateTime endUtc) {
        return jdbc.sql("""
                SELECT COUNT(CASE WHEN status = 'BOOKED' THEN 1 END) AS booked,
                       COUNT(CASE WHEN status = 'ARRIVED' THEN 1 END) AS arrived,
                       COUNT(CASE WHEN status = 'CANCELLED' THEN 1 END) AS cancelled
                FROM appointments WHERE clinic_id = :clinic AND arrival_at >= :start AND arrival_at < :end
                """)
                .param("clinic", clinicId).param("start", startUtc).param("end", endUtc)
                .query((rs, row) -> new Counts(rs.getLong("booked"), rs.getLong("arrived"),
                        rs.getLong("cancelled"))).single();
    }

    @Override
    public Optional<Appointment> nextBooked(String clinicId, String patientId, LocalDateTime fromUtc) {
        var query = jdbc.sql(SELECT + "WHERE a.clinic_id = :clinic AND a.status = 'BOOKED' AND a.arrival_at >= :from "
                        + (patientId == null ? "" : "AND a.patient_id = :patient ") + "ORDER BY a.arrival_at, a.id LIMIT 1")
                .param("clinic", clinicId).param("from", fromUtc);
        if (patientId != null) query = query.param("patient", patientId);
        return query.query(MAPPER).optional();
    }

    @Override
    public List<Appointment> forDay(ClinicContext.Clinic clinic, LocalDate requestedDate) {
        ZoneId zone = ZoneId.of(clinic.timezone());
        LocalDate date = requestedDate == null ? LocalDate.now(zone) : requestedDate;
        if (date.getYear() < 1001 || date.getYear() > 9998) {
            throw ApiException.invalid("Date is outside the supported calendar range.");
        }
        LocalDateTime from = LocalDateTime.ofInstant(date.atStartOfDay(zone).toInstant(), ZoneOffset.UTC);
        LocalDateTime to = LocalDateTime.ofInstant(date.plusDays(1).atStartOfDay(zone).toInstant(), ZoneOffset.UTC);
        return jdbc.sql(SELECT + "WHERE a.clinic_id = :clinic AND a.arrival_at >= :from AND a.arrival_at < :to ORDER BY a.arrival_at, a.id")
                .param("clinic", clinic.id()).param("from", from).param("to", to).query(MAPPER).list();
    }

    @Transactional
    public Appointment reschedule(String clinicId, String id, Schedule request) {
        LocalDateTime arrival = arrival(request.arrivalAt());
        lockClinic(clinicId);
        Appointment current = get(clinicId, id);
        checkMutable(current, request.version());
        jdbc.sql("UPDATE appointments SET arrival_at = :arrival, version = version + 1 WHERE clinic_id = :clinic AND id = :id")
                .param("arrival", arrival).param("clinic", clinicId).param("id", id).update();
        return get(clinicId, id);
    }

    @Transactional
    public Appointment changeStatus(String clinicId, String id, StatusChange request) {
        if (request.status() == ArrivalStatus.BOOKED) {
            throw ApiException.invalid("Choose ARRIVED or CANCELLED.");
        }
        lockClinic(clinicId);
        Appointment current = get(clinicId, id);
        checkMutable(current, request.version());
        jdbc.sql("UPDATE appointments SET status = :status, version = version + 1 WHERE clinic_id = :clinic AND id = :id")
                .param("status", request.status().name()).param("clinic", clinicId).param("id", id).update();
        return get(clinicId, id);
    }

    private void lockClinic(String clinicId) {
        jdbc.sql("SELECT id FROM clinics WHERE id = :id FOR UPDATE").param("id", clinicId)
                .query(String.class).optional().orElseThrow(ApiException::notFound);
    }

    private void checkMutable(Appointment appointment, long expectedVersion) {
        if (appointment.version() != expectedVersion) {
            throw ApiException.conflict("STALE_VERSION", "Reload the booking before changing it.");
        }
        if (appointment.status() != ArrivalStatus.BOOKED) {
            throw ApiException.conflict("INVALID_STATUS_TRANSITION", "Only booked arrivals can be changed.");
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
