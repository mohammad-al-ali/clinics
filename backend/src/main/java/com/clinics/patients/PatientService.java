package com.clinics.patients;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.Comparator;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.ObjectMapper;
import com.clinics.audit.AuditService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.shared.ApiException;
import com.clinics.sync.SyncLog;
import com.clinics.shared.Fingerprints;
import com.clinics.shared.ArabicText;
import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;

@Service
public class PatientService implements PatientLookup {
    // The medical-history subquery is a primary-key lookup, so lists carry alerts without a join.
    private static final String COLUMNS = "SELECT id, name, phone, sex, birth_date, birth_date_estimated, address, "
            + "occupation, referral_source, notes, created_at, version, (SELECT COALESCE(h.alert_codes, h.conditions) FROM "
            + "patient_medical_histories h WHERE h.patient_id = patients.id) AS conditions FROM patients";
    private static final LocalDate EARLIEST_BIRTH = LocalDate.of(1900, 1, 1);
    private static final int CANDIDATES = 50;
    private final JdbcClient jdbc;
    private final AuditService audit;
    private final ObjectMapper json;
    private final SyncLog sync;
    public PatientService(JdbcClient jdbc, AuditService audit, ObjectMapper json, SyncLog sync) {
        this.jdbc = jdbc;
        this.audit = audit;
        this.json = json;
        this.sync = sync;
    }

    /**
     * The full patient form (D24): name and sex are required (D98); phone and birth date may be left out. An age entered
     * instead of a date is sent as an estimated birth date.
     */
    public record PatientInput(@NotBlank @Size(max=160) String name, @Size(max=40) String phone,
                               @NotNull Sex sex, LocalDate birthDate, Boolean birthDateEstimated,
                               @Size(max=120) String address, @Size(max=80) String occupation,
                               ReferralSource referralSource, @Size(max=1000) String notes) {}

    /** A name, and a phone when it is known (D73), for booking a new patient quickly; the record stays incomplete. */
    /** {@code id} is chosen by a device that may be offline, so what it books next can point at the patient. */
    public record NewPatient(@NotBlank @Size(max=160) String name, @Size(max=40) String phone,
            @JsonInclude(JsonInclude.Include.NON_NULL) UUID id) {}

    public record Update(@NotBlank @Size(max=160) String name, @Size(max=40) String phone,
                         @NotNull Sex sex, LocalDate birthDate, Boolean birthDateEstimated,
                         @Size(max=120) String address, @Size(max=80) String occupation,
                         ReferralSource referralSource, @Size(max=1000) String notes,
                         @NotNull @Min(0) Long version) {
        PatientInput fields() {
            return new PatientInput(name, phone, sex, birthDate, birthDateEstimated, address, occupation,
                    referralSource, notes);
        }
    }

    /**
     * Empty optional fields are left out of the JSON, as openapi.yaml describes them. {@code alerts}
     * is null, and so left out, for a caller without MEDICAL_READ.
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Patient(String id, String name, String phone, Sex sex, LocalDate birthDate,
                          boolean birthDateEstimated, String address, String occupation,
                          ReferralSource referralSource, String notes, Instant createdAt, long version,
                          List<MedicalCondition> alerts, boolean medicalHistoryRecorded) {
        Patient withoutAlerts() {
            return withAlerts(null);
        }

        Patient withAlerts(List<MedicalCondition> shown) {
            return new Patient(id, name, phone, sex, birthDate, birthDateEstimated, address, occupation,
                    referralSource, notes, createdAt, version, shown, medicalHistoryRecorded);
        }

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

    /**
     * With a {@code key} the patient's id is the key, and sending the same request again returns the
     * stored patient instead of a second one (OFFLINE_SYNC.md). The key reused for another request
     * is refused.
     */
    @Transactional
    public Patient create(Actor actor, UUID key, PatientInput input) {
        actor.require(Permission.PATIENTS_WRITE);
        checkBirthDate(actor, input.birthDate());
        String id = key == null ? UUID.randomUUID().toString() : key.toString();
        String hash = key == null ? null : Fingerprints.of(json, input);
        if (key != null) {
            var again = repeat(actor, id, hash);
            if (again.isPresent()) return again.get();
        }
        try {
            jdbc.sql("""
                    INSERT INTO patients (id, clinic_id, name, phone, sex, birth_date, birth_date_estimated, address,
                                          occupation, referral_source, notes, request_hash, created_at)
                    VALUES (:id, :clinic, :name, :phone, :sex, :birth, :estimated, :address, :occupation, :referral,
                            :notes, :hash, :now)
                    """)
                    .param("id", id).param("clinic", actor.clinicId()).param("name", input.name().strip())
                    .param("phone", optional(input.phone())).param("sex", input.sex().name())
                    .param("birth", input.birthDate()).param("estimated", input.birthDate() != null && Boolean.TRUE.equals(input.birthDateEstimated()))
                    .param("address", optional(input.address())).param("occupation", optional(input.occupation()))
                    .param("referral", input.referralSource() == null ? null : input.referralSource().name())
                    .param("notes", optional(input.notes())).param("hash", hash)
                    .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        } catch (DuplicateKeyException taken) {
            // A request with the same key got in between, or the id is another clinic's record.
            return repeat(actor, id, hash).orElseThrow(Fingerprints::idInUse);
        }
        sync.record(actor, SyncLog.Kind.PATIENT, id);
        audit.record(actor, AuditService.Action.PATIENT_CREATED, id, 0);
        return visible(actor, load(actor.clinicId(), id));
    }

    private record Stored(String hash) {}

    /** The patient of this clinic with that id when the same request made it; a different request is refused. */
    private Optional<Patient> repeat(Actor actor, String id, String hash) {
        var stored = jdbc.sql("SELECT request_hash FROM patients WHERE clinic_id = :clinic AND id = :id")
                .param("clinic", actor.clinicId()).param("id", id)
                .query((rs, row) -> new Stored(rs.getString("request_hash"))).optional();
        if (stored.isEmpty()) return Optional.empty();
        if (hash == null || !hash.equals(stored.get().hash())) throw Fingerprints.idInUse();
        return Optional.of(visible(actor, load(actor.clinicId(), id)));
    }

    /** A patient booked quickly. Sex, birth date, and a missing phone are completed later. */
    @Transactional
    public Patient createQuick(Actor actor, NewPatient input) {
        actor.require(Permission.PATIENTS_WRITE);
        String id = input.id() == null ? UUID.randomUUID().toString() : input.id().toString();
        try {
            jdbc.sql("INSERT INTO patients (id, clinic_id, name, phone, created_at) VALUES (:id, :clinic, :name, :phone, :now)")
                    .param("id", id).param("clinic", actor.clinicId()).param("name", input.name().strip())
                    .param("phone", optional(input.phone())).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        } catch (DuplicateKeyException taken) {
            throw Fingerprints.idInUse();
        }
        sync.record(actor, SyncLog.Kind.PATIENT, id);
        audit.record(actor, AuditService.Action.PATIENT_CREATED, id, 0);
        return visible(actor, load(actor.clinicId(), id));
    }

    @Override
    public Patient get(Actor actor, String id) {
        actor.require(Permission.PATIENTS_READ);
        return visible(actor, load(actor.clinicId(), id));
    }

    /**
     * Opens one patient's record for a person (GET /api/patients/{id}) and records that they did.
     * {@link #get} stays free of writes for the assistant, which only prepares drafts.
     */
    @Transactional
    public Patient view(Actor actor, String id) {
        Patient patient = get(actor, id);
        audit.record(actor, AuditService.Action.PATIENT_VIEWED, id, 0);
        return patient;
    }

    /**
     * 404 unless the patient belongs to the clinic. It returns nothing, so it needs no permission:
     * the other services call it after checking their own, to keep another clinic's record a 404.
     */
    public void requireExists(String clinicId, String id) {
        jdbc.sql("SELECT 1 FROM patients WHERE clinic_id = :clinic AND id = :id")
                .param("clinic", clinicId).param("id", id).query(Integer.class).optional()
                .orElseThrow(ApiException::notFound);
    }

    private Patient load(String clinicId, String id) {
        return jdbc.sql(COLUMNS + " WHERE clinic_id = :clinic AND id = :id")
                .param("clinic", clinicId).param("id", id).query(MAPPER).optional().orElseThrow(ApiException::notFound);
    }

    /**
     * Medical alerts leave the server only for a caller who may read the medical history, and a sensitive
     * condition is named only to the clinic's doctor (D80): anyone else sees «يتطلب مراجعة الطبيب» instead.
     */
    private static Patient visible(Actor actor, Patient patient) {
        if (!actor.can(Permission.MEDICAL_READ)) return patient.withoutAlerts();
        if (actor.clinicDoctor()) return patient;
        return patient.withAlerts(MedicalCondition.alerts(MedicalCondition.forReader(patient.alerts(), false)));
    }

    private static List<Patient> visible(Actor actor, List<Patient> patients) {
        return patients.stream().map(patient -> visible(actor, patient)).toList();
    }

    /**
     * Replaces the record. The same request sent again is answered with what is stored, so a device that lost the
     * answer can send it once more; a different one that carries an old version is a 409 STALE_VERSION.
     */
    @Transactional
    public Patient update(Actor actor, String id, Update update) {
        actor.require(Permission.PATIENTS_WRITE);
        PatientInput input = update.fields();
        checkBirthDate(actor, input.birthDate());
        int changed = jdbc.sql("""
                UPDATE patients SET name = :name, phone = :phone, sex = :sex, birth_date = :birth,
                    birth_date_estimated = :estimated, address = :address, occupation = :occupation,
                    referral_source = :referral, notes = :notes, version = version + 1
                WHERE clinic_id = :clinic AND id = :id AND version = :version
                """)
                .param("name", input.name().strip()).param("phone", optional(input.phone()))
                .param("sex", input.sex().name()).param("birth", input.birthDate())
                .param("estimated", input.birthDate() != null && Boolean.TRUE.equals(input.birthDateEstimated()))
                .param("address", optional(input.address())).param("occupation", optional(input.occupation()))
                .param("referral", input.referralSource() == null ? null : input.referralSource().name())
                .param("notes", optional(input.notes()))
                .param("clinic", actor.clinicId()).param("id", id).param("version", update.version()).update();
        Patient patient = load(actor.clinicId(), id);
        if (changed == 0) {
            if (saved(patient, update)) return visible(actor, patient);
            throw ApiException.conflict("STALE_VERSION", "Reload the patient before applying changes.");
        }
        sync.record(actor, SyncLog.Kind.PATIENT, id);
        audit.record(actor, AuditService.Action.PATIENT_UPDATED, id, patient.version());
        return visible(actor, patient);
    }

    /** Whether the stored record is what this very request made of the version it carries. */
    private static boolean saved(Patient stored, Update update) {
        PatientInput input = update.fields();
        return stored.version() == update.version() + 1 && stored.name().equals(input.name().strip())
                && Objects.equals(stored.phone(), optional(input.phone())) && stored.sex() == input.sex()
                && Objects.equals(stored.birthDate(), input.birthDate())
                && stored.birthDateEstimated()
                        == (input.birthDate() != null && Boolean.TRUE.equals(input.birthDateEstimated()))
                && Objects.equals(stored.address(), optional(input.address()))
                && Objects.equals(stored.occupation(), optional(input.occupation()))
                && stored.referralSource() == input.referralSource()
                && Objects.equals(stored.notes(), optional(input.notes()));
    }

    /**
     * Newest first. Names match the spelling variants speech and typing produce (ة/ه, ى/ي,
     * diacritics); phones match a typed part as written.
     */
    public Page search(Actor actor, String query, int page, int size) {
        actor.require(Permission.PATIENTS_READ);
        String clinicId = actor.clinicId();
        String escaped = query.strip().replace("!", "!!").replace("%", "!%").replace("_", "!_");
        String clause = " WHERE clinic_id = :clinic AND (name LIKE :name ESCAPE '!' OR phone LIKE :q ESCAPE '!')";
        var items = jdbc.sql(COLUMNS + clause + " ORDER BY created_at DESC, id DESC LIMIT :size OFFSET :offset")
                .param("clinic", clinicId).param("name", "%" + namePattern(query) + "%").param("q", "%" + escaped + "%")
                .param("size", size).param("offset", (long) page * size).query(MAPPER).list();
        long total = jdbc.sql("SELECT COUNT(*) FROM patients" + clause)
                .param("clinic", clinicId).param("name", "%" + namePattern(query) + "%").param("q", "%" + escaped + "%")
                .query(Long.class).single();
        return new Page(visible(actor, items), page, size, total);
    }

    /** A birth date, when there is one, from 1900 up to the clinic's today. */
    private static void checkBirthDate(Actor actor, LocalDate birthDate) {
        if (birthDate == null) return;
        if (birthDate.isBefore(EARLIEST_BIRTH)
                || birthDate.isAfter(LocalDate.now(ZoneId.of(actor.clinic().timezone())))) {
            throw ApiException.invalid("Enter a birth date between 1900 and today.");
        }
    }

    private static String optional(String value) {
        return value == null || value.isBlank() ? null : value.strip();
    }

    @Override
    public List<Patient> matchName(Actor actor, String name, int limit) {
        actor.require(Permission.PATIENTS_READ);
        String folded = ArabicText.foldName(name);
        if (folded.isEmpty()) return List.of();
        // The SQL pattern only narrows candidates; the folded comparison below decides.
        var candidates = jdbc.sql(COLUMNS + " WHERE clinic_id = :clinic AND name LIKE :q ESCAPE '!'"
                + " ORDER BY created_at, id LIMIT " + CANDIDATES)
                .param("clinic", actor.clinicId()).param("q", "%" + namePattern(name) + "%").query(MAPPER).list();
        return visible(actor, candidates.stream()
                .filter(patient -> ArabicText.foldName(patient.name()).contains(folded))
                .sorted(Comparator.comparing(patient -> !ArabicText.foldName(patient.name()).equals(folded)))
                .limit(limit).toList());
    }

    @Override
    public List<Patient> matchPhone(Actor actor, String phone, int limit) {
        actor.require(Permission.PATIENTS_READ);
        String digits = ArabicText.digits(phone);
        if (digits.length() < 4) return List.of();
        String tail = digits.substring(digits.length() - 3);
        var candidates = jdbc.sql(COLUMNS + " WHERE clinic_id = :clinic AND (phone LIKE :ascii OR phone LIKE :arabic)"
                + " ORDER BY created_at, id LIMIT " + CANDIDATES)
                .param("clinic", actor.clinicId()).param("ascii", "%" + tail + "%")
                .param("arabic", "%" + ArabicText.arabicIndic(tail) + "%").query(MAPPER).list();
        return visible(actor, candidates.stream().filter(patient -> ArabicText.samePhone(patient.phone(), digits))
                .limit(limit).toList());
    }

    @Override
    public long count(Actor actor) {
        actor.require(Permission.STATISTICS_READ);
        return jdbc.sql("SELECT COUNT(*) FROM patients WHERE clinic_id = :clinic")
                .param("clinic", actor.clinicId()).query(Long.class).single();
    }

    @Override
    public long countCreated(Actor actor, LocalDateTime startUtc, LocalDateTime endUtc) {
        actor.require(Permission.STATISTICS_READ);
        return jdbc.sql("SELECT COUNT(*) FROM patients WHERE clinic_id = :clinic AND created_at >= :start AND created_at < :end")
                .param("clinic", actor.clinicId()).param("start", startUtc).param("end", endUtc).query(Long.class).single();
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
