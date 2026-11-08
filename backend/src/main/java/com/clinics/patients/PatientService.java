package com.clinics.patients;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.audit.AuditService;
import com.clinics.identity.ClinicContext;
import com.clinics.shared.ApiException;

@Service
public class PatientService {
    private final JdbcClient jdbc;
    private final AuditService audit;
    public PatientService(JdbcClient jdbc, AuditService audit) {
        this.jdbc = jdbc;
        this.audit = audit;
    }

    public record PatientInput(@NotBlank @Size(max=160) String name, @NotBlank @Size(max=40) String phone) {}
    public record Update(@NotBlank @Size(max=160) String name, @NotBlank @Size(max=40) String phone,
                         @NotNull @Min(0) Long version) {}
    public record Patient(String id, String name, String phone, Instant createdAt, long version) {}
    public record Page(List<Patient> items, int page, int size, long total) {}

    private static final RowMapper<Patient> MAPPER = (rs, row) -> new Patient(rs.getString("id"),
            rs.getString("name"), rs.getString("phone"),
            rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC), rs.getLong("version"));

    @Transactional
    public Patient create(String clinicId, PatientInput input) {
        String id = UUID.randomUUID().toString();
        jdbc.sql("INSERT INTO patients (id, clinic_id, name, phone, created_at) VALUES (:id, :clinic, :name, :phone, :now)")
                .param("id", id).param("clinic", clinicId).param("name", input.name().strip())
                .param("phone", input.phone().strip()).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        return get(clinicId, id);
    }

    public Patient get(String clinicId, String id) {
        return jdbc.sql("SELECT id, name, phone, created_at, version FROM patients WHERE clinic_id = :clinic AND id = :id")
                .param("clinic", clinicId).param("id", id).query(MAPPER).optional().orElseThrow(ApiException::notFound);
    }

    @Transactional
    public Patient update(ClinicContext.Clinic clinic, String id, Update input) {
        int changed = jdbc.sql("""
                UPDATE patients SET name = :name, phone = :phone, version = version + 1
                WHERE clinic_id = :clinic AND id = :id AND version = :version
                """)
                .param("name", input.name().strip()).param("phone", input.phone().strip())
                .param("clinic", clinic.id()).param("id", id).param("version", input.version()).update();
        Patient patient = get(clinic.id(), id);
        if (changed == 0) {
            throw ApiException.conflict("STALE_VERSION", "Reload the patient before applying changes.");
        }
        audit.record(clinic, AuditService.Action.PATIENT_UPDATED, id, patient.version());
        return patient;
    }

    public Page search(String clinicId, String query, int page, int size) {
        String escaped = query.strip().replace("!", "!!").replace("%", "!%").replace("_", "!_");
        String clause = " WHERE clinic_id = :clinic AND (name LIKE :q ESCAPE '!' OR phone LIKE :q ESCAPE '!')";
        var items = jdbc.sql("SELECT id, name, phone, created_at, version FROM patients" + clause
                + " ORDER BY created_at, id LIMIT :size OFFSET :offset")
                .param("clinic", clinicId).param("q", "%" + escaped + "%").param("size", size)
                .param("offset", (long) page * size).query(MAPPER).list();
        long total = jdbc.sql("SELECT COUNT(*) FROM patients" + clause)
                .param("clinic", clinicId).param("q", "%" + escaped + "%").query(Long.class).single();
        return new Page(items, page, size, total);
    }
}
