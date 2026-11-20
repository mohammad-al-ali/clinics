package com.clinics.patients;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.Comparator;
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
import com.clinics.shared.ArabicText;

@Service
public class PatientService implements PatientLookup {
    private static final String COLUMNS = "SELECT id, name, phone, created_at, version FROM patients";
    private static final int CANDIDATES = 50;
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

    @Override
    public List<Patient> matchName(String clinicId, String name, int limit) {
        String folded = ArabicText.foldName(name);
        if (folded.isEmpty()) return List.of();
        // The SQL pattern only narrows candidates; the folded comparison below decides.
        var candidates = jdbc.sql(COLUMNS + " WHERE clinic_id = :clinic AND name LIKE :q ESCAPE '!'"
                + " ORDER BY created_at, id LIMIT " + CANDIDATES)
                .param("clinic", clinicId).param("q", "%" + namePattern(name) + "%").query(MAPPER).list();
        return candidates.stream()
                .filter(patient -> ArabicText.foldName(patient.name()).contains(folded))
                .sorted(Comparator.comparing(patient -> !ArabicText.foldName(patient.name()).equals(folded)))
                .limit(limit).toList();
    }

    @Override
    public List<Patient> matchPhone(String clinicId, String phone, int limit) {
        String digits = ArabicText.digits(phone);
        if (digits.length() < 4) return List.of();
        String tail = digits.substring(digits.length() - 3);
        var candidates = jdbc.sql(COLUMNS + " WHERE clinic_id = :clinic AND (phone LIKE :ascii OR phone LIKE :arabic)"
                + " ORDER BY created_at, id LIMIT " + CANDIDATES)
                .param("clinic", clinicId).param("ascii", "%" + tail + "%")
                .param("arabic", "%" + ArabicText.arabicIndic(tail) + "%").query(MAPPER).list();
        return candidates.stream().filter(patient -> ArabicText.samePhone(patient.phone(), digits))
                .limit(limit).toList();
    }

    @Override
    public long count(String clinicId) {
        return jdbc.sql("SELECT COUNT(*) FROM patients WHERE clinic_id = :clinic")
                .param("clinic", clinicId).query(Long.class).single();
    }

    @Override
    public long countCreated(String clinicId, LocalDateTime startUtc, LocalDateTime endUtc) {
        return jdbc.sql("SELECT COUNT(*) FROM patients WHERE clinic_id = :clinic AND created_at >= :start AND created_at < :end")
                .param("clinic", clinicId).param("start", startUtc).param("end", endUtc).query(Long.class).single();
    }

    /**
     * LIKE pattern tolerant of the spelling variants speech recognition produces. Diacritics are
     * removed, spaces match any run of characters, and word-final taa marbuta/haa and alef
     * maksura/yaa match either letter. Hamza forms already compare equal under the column collation.
     */
    static String namePattern(String name) {
        String escaped = ArabicText.clean(name).replace("!", "!!").replace("%", "!%").replace("_", "!_");
        return escaped.replaceAll("[ةه](?=\\s|$)", "_").replaceAll("[ىي](?=\\s|$)", "_").replace(' ', '%');
    }
}
