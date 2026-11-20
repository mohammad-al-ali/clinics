package com.clinics.patients;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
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
import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;

@Service
public class PatientService implements PatientLookup {
    // The medical-history subquery is a primary-key lookup, so lists carry alerts without a join.
    private static final String COLUMNS = "SELECT id, name, phone, sex, birth_date, birth_date_estimated, address, "
            + "occupation, referral_source, notes, created_at, version, (SELECT h.conditions FROM "
            + "patient_medical_histories h WHERE h.patient_id = patients.id) AS conditions FROM patients";
    private static final LocalDate EARLIEST_BIRTH = LocalDate.of(1900, 1, 1);
    private static final int CANDIDATES = 50;
    private final JdbcClient jdbc;
    private final AuditService audit;
    public PatientService(JdbcClient jdbc, AuditService audit) {
        this.jdbc = jdbc;
        this.audit = audit;
    }

    /**
     * The full patient form (D24): name, phone, sex, and birth date are required. An age entered
     * instead of a date is sent as an estimated birth date.
     */
    public record PatientInput(@NotBlank @Size(max=160) String name, @NotBlank @Size(max=40) String phone,
                               @NotNull Sex sex, @NotNull LocalDate birthDate, Boolean birthDateEstimated,
                               @Size(max=120) String address, @Size(max=80) String occupation,
                               ReferralSource referralSource, @Size(max=1000) String notes) {}

    /** Name and phone only, for booking a new patient quickly; the record stays incomplete. */
    public record NewPatient(@NotBlank @Size(max=160) String name, @NotBlank @Size(max=40) String phone) {}

    public record Update(@NotBlank @Size(max=160) String name, @NotBlank @Size(max=40) String phone,
                         @NotNull Sex sex, @NotNull LocalDate birthDate, Boolean birthDateEstimated,
                         @Size(max=120) String address, @Size(max=80) String occupation,
                         ReferralSource referralSource, @Size(max=1000) String notes,
                         @NotNull @Min(0) Long version) {
        PatientInput fields() {
            return new PatientInput(name, phone, sex, birthDate, birthDateEstimated, address, occupation,
                    referralSource, notes);
        }
    }

    /** Empty optional fields are left out of the JSON, as openapi.yaml describes them. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Patient(String id, String name, String phone, Sex sex, LocalDate birthDate,
                          boolean birthDateEstimated, String address, String occupation,
                          ReferralSource referralSource, String notes, Instant createdAt, long version,
                          List<MedicalCondition> alerts, boolean medicalHistoryRecorded) {
        /** Sex or birth date is missing, as after a quick booking. */
        @JsonProperty("profileIncomplete")
        public boolean profileIncomplete() {
            return sex == null || birthDate == null;
        }
    }

    public record Page(List<Patient> items, int page, int size, long total) {}

    private static final RowMapper<Patient> MAPPER = (rs, row) -> new Patient(rs.getString("id"),
            rs.getString("name"), rs.getString("phone"),
            rs.getString("sex") == null ? null : Sex.valueOf(rs.getString("sex")),
            rs.getObject("birth_date", LocalDate.class), rs.getBoolean("birth_date_estimated"),
            rs.getString("address"), rs.getString("occupation"),
            rs.getString("referral_source") == null ? null : ReferralSource.valueOf(rs.getString("referral_source")),
            rs.getString("notes"),
            rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC), rs.getLong("version"),
            MedicalCondition.alerts(MedicalCondition.parse(rs.getString("conditions"))), rs.getString("conditions") != null);

    @Transactional
    public Patient create(ClinicContext.Clinic clinic, PatientInput input) {
        checkBirthDate(clinic, input.birthDate());
        String id = UUID.randomUUID().toString();
        jdbc.sql("""
                INSERT INTO patients (id, clinic_id, name, phone, sex, birth_date, birth_date_estimated, address,
                                      occupation, referral_source, notes, created_at)
                VALUES (:id, :clinic, :name, :phone, :sex, :birth, :estimated, :address, :occupation, :referral,
                        :notes, :now)
                """)
                .param("id", id).param("clinic", clinic.id()).param("name", input.name().strip())
                .param("phone", input.phone().strip()).param("sex", input.sex().name())
                .param("birth", input.birthDate()).param("estimated", Boolean.TRUE.equals(input.birthDateEstimated()))
                .param("address", optional(input.address())).param("occupation", optional(input.occupation()))
                .param("referral", input.referralSource() == null ? null : input.referralSource().name())
                .param("notes", optional(input.notes())).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        return get(clinic.id(), id);
    }

    /** A patient booked quickly by name and phone. Sex and birth date are completed later. */
    @Transactional
    public Patient createQuick(String clinicId, NewPatient input) {
        String id = UUID.randomUUID().toString();
        jdbc.sql("INSERT INTO patients (id, clinic_id, name, phone, created_at) VALUES (:id, :clinic, :name, :phone, :now)")
                .param("id", id).param("clinic", clinicId).param("name", input.name().strip())
                .param("phone", input.phone().strip()).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        return get(clinicId, id);
    }

    public Patient get(String clinicId, String id) {
        return jdbc.sql(COLUMNS + " WHERE clinic_id = :clinic AND id = :id")
                .param("clinic", clinicId).param("id", id).query(MAPPER).optional().orElseThrow(ApiException::notFound);
    }

    @Transactional
    public Patient update(ClinicContext.Clinic clinic, String id, Update update) {
        PatientInput input = update.fields();
        checkBirthDate(clinic, input.birthDate());
        int changed = jdbc.sql("""
                UPDATE patients SET name = :name, phone = :phone, sex = :sex, birth_date = :birth,
                    birth_date_estimated = :estimated, address = :address, occupation = :occupation,
                    referral_source = :referral, notes = :notes, version = version + 1
                WHERE clinic_id = :clinic AND id = :id AND version = :version
                """)
                .param("name", input.name().strip()).param("phone", input.phone().strip())
                .param("sex", input.sex().name()).param("birth", input.birthDate())
                .param("estimated", Boolean.TRUE.equals(input.birthDateEstimated()))
                .param("address", optional(input.address())).param("occupation", optional(input.occupation()))
                .param("referral", input.referralSource() == null ? null : input.referralSource().name())
                .param("notes", optional(input.notes()))
                .param("clinic", clinic.id()).param("id", id).param("version", update.version()).update();
        Patient patient = get(clinic.id(), id);
        if (changed == 0) {
            throw ApiException.conflict("STALE_VERSION", "Reload the patient before applying changes.");
        }
        audit.record(clinic, AuditService.Action.PATIENT_UPDATED, id, patient.version());
        return patient;
    }

    /**
     * Newest first. Names match the spelling variants speech and typing produce (ة/ه, ى/ي,
     * diacritics); phones match a typed part as written.
     */
    public Page search(String clinicId, String query, int page, int size) {
        String escaped = query.strip().replace("!", "!!").replace("%", "!%").replace("_", "!_");
        String clause = " WHERE clinic_id = :clinic AND (name LIKE :name ESCAPE '!' OR phone LIKE :q ESCAPE '!')";
        var items = jdbc.sql(COLUMNS + clause + " ORDER BY created_at DESC, id DESC LIMIT :size OFFSET :offset")
                .param("clinic", clinicId).param("name", "%" + namePattern(query) + "%").param("q", "%" + escaped + "%")
                .param("size", size).param("offset", (long) page * size).query(MAPPER).list();
        long total = jdbc.sql("SELECT COUNT(*) FROM patients" + clause)
                .param("clinic", clinicId).param("name", "%" + namePattern(query) + "%").param("q", "%" + escaped + "%")
                .query(Long.class).single();
        return new Page(items, page, size, total);
    }

    /** A birth date from 1900 up to the clinic's today. */
    private static void checkBirthDate(ClinicContext.Clinic clinic, LocalDate birthDate) {
        if (birthDate.isBefore(EARLIEST_BIRTH) || birthDate.isAfter(LocalDate.now(ZoneId.of(clinic.timezone())))) {
            throw ApiException.invalid("Enter a birth date between 1900 and today.");
        }
    }

    private static String optional(String value) {
        return value == null || value.isBlank() ? null : value.strip();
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
