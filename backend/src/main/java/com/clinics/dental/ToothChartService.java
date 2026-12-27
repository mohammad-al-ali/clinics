package com.clinics.dental;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.Arrays;
import java.util.EnumSet;
import java.util.List;
import java.util.Objects;
import java.util.regex.Pattern;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.audit.AuditService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;
import com.clinics.sync.SyncLog;

/**
 * The tooth chart (D83, C1): one current row per tooth that was examined, and every change kept. A tooth with no row
 * was never examined; the server never makes it sound. The chart is read with the visits permission and changed with
 * the visits-write permission, so a secretary reads it and cannot change it, as with visits.
 */
@Service
public class ToothChartService {
    /** FDI: permanent teeth 11 to 48, primary teeth 51 to 85. */
    public static final Pattern TOOTH = Pattern.compile("^([1-4][1-8]|[5-8][1-5])$");

    private final JdbcClient jdbc;
    private final PatientService patients;
    private final AuditService audit;
    private final SyncLog sync;

    public ToothChartService(JdbcClient jdbc, PatientService patients, AuditService audit, SyncLog sync) {
        this.jdbc = jdbc;
        this.patients = patients;
        this.audit = audit;
        this.sync = sync;
    }

    public record Tooth(String tooth, ToothState state, List<ToothSurface> surfaces, String note,
                        boolean needsTreatment, Instant updatedAt, long version) {}

    public record Chart(List<Tooth> teeth) {}

    /** {@code version} is 0 for a tooth that has no row yet, then the version last read. */
    public record Input(@NotNull ToothState state, @Size(max = 5) List<@NotNull ToothSurface> surfaces,
                        @Size(max = 300) String note, @NotNull @Min(0) Long version) {}

    public record Change(long version, ToothState state, List<ToothSurface> surfaces, String note, Instant savedAt,
                         String savedBy) {}

    private record Row(String tooth, String state, String surfaces, String note, LocalDateTime updatedAt, long version) {}

    @Transactional(readOnly = true)
    public Chart chart(Actor actor, String patientId) {
        actor.require(Permission.VISITS_READ);
        patients.requireExists(actor.clinicId(), patientId);
        return new Chart(load(actor.clinicId(), patientId, null));
    }

    @Transactional(readOnly = true)
    public List<Change> history(Actor actor, String patientId, String tooth) {
        actor.require(Permission.VISITS_READ);
        patients.requireExists(actor.clinicId(), patientId);
        requireTooth(tooth);
        return jdbc.sql("""
                SELECT h.version, h.state, h.surfaces, h.note, h.saved_at,
                       COALESCE(a.display_name, SUBSTRING_INDEX(a.email, '@', 1), a.phone) AS saved_by
                FROM tooth_state_history h JOIN accounts a ON a.id = h.saved_by
                WHERE h.clinic_id = :clinic AND h.patient_id = :patient AND h.tooth = :tooth
                ORDER BY h.version DESC
                """)
                .param("clinic", actor.clinicId()).param("patient", patientId).param("tooth", tooth)
                .query((rs, row) -> new Change(rs.getLong("version"), ToothState.valueOf(rs.getString("state")),
                        parseSurfaces(rs.getString("surfaces")), rs.getString("note"),
                        rs.getObject("saved_at", LocalDateTime.class).toInstant(ZoneOffset.UTC), rs.getString("saved_by")))
                .list();
    }

    /**
     * Records the state of one tooth. The same request sent again is answered with what is stored, so a device that
     * lost the answer can send it once more; a different one that carries an old version is a 409 STALE_VERSION.
     */
    @Transactional
    public Tooth save(Actor actor, String patientId, String tooth, Input input) {
        actor.require(Permission.VISITS_WRITE);
        patients.requireExists(actor.clinicId(), patientId);
        requireTooth(tooth);
        var surfaces = EnumSet.noneOf(ToothSurface.class);
        if (input.surfaces() != null) surfaces.addAll(input.surfaces());
        if (!surfaces.isEmpty() && (input.state() == ToothState.MISSING || input.state() == ToothState.IMPLANT)) {
            throw ApiException.invalid("A " + input.state().name() + " tooth has no surfaces to mark.");
        }
        String stored = surfaces.isEmpty() ? null : String.join(",", surfaces.stream().map(Enum::name).toList());
        String note = input.note() == null || input.note().isBlank() ? null : input.note().strip();
        var current = load(actor.clinicId(), patientId, tooth).stream().findFirst();
        if (current.isPresent() && current.get().version() != input.version()) {
            var existing = current.get();
            boolean same = existing.state() == input.state() && existing.surfaces().equals(List.copyOf(surfaces))
                    && Objects.equals(existing.note(), note);
            if (same) return existing;
            throw stale();
        }
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        long version = input.version() + 1;
        if (current.isEmpty()) {
            if (input.version() != 0) throw stale();
            try {
                jdbc.sql("""
                        INSERT INTO tooth_states (clinic_id, patient_id, tooth, state, surfaces, note, updated_at, updated_by,
                                                  version)
                        VALUES (:clinic, :patient, :tooth, :state, :surfaces, :note, :now, :account, 1)
                        """)
                        .param("clinic", actor.clinicId()).param("patient", patientId).param("tooth", tooth)
                        .param("state", input.state().name()).param("surfaces", stored).param("note", note)
                        .param("now", now).param("account", actor.accountId()).update();
            } catch (DuplicateKeyException exists) {
                throw stale();
            }
        } else {
            int changed = jdbc.sql("""
                    UPDATE tooth_states SET state = :state, surfaces = :surfaces, note = :note, updated_at = :now,
                        updated_by = :account, version = version + 1
                    WHERE clinic_id = :clinic AND patient_id = :patient AND tooth = :tooth AND version = :version
                    """)
                    .param("state", input.state().name()).param("surfaces", stored).param("note", note)
                    .param("now", now).param("account", actor.accountId()).param("clinic", actor.clinicId())
                    .param("patient", patientId).param("tooth", tooth).param("version", input.version()).update();
            if (changed == 0) throw stale();
        }
        jdbc.sql("""
                INSERT INTO tooth_state_history (clinic_id, patient_id, tooth, version, state, surfaces, note, saved_at,
                                                 saved_by)
                VALUES (:clinic, :patient, :tooth, :version, :state, :surfaces, :note, :now, :account)
                """)
                .param("clinic", actor.clinicId()).param("patient", patientId).param("tooth", tooth)
                .param("version", version).param("state", input.state().name()).param("surfaces", stored)
                .param("note", note).param("now", now).param("account", actor.accountId()).update();
        sync.record(actor, SyncLog.Kind.TOOTH_CHART, patientId);
        // The event names the patient and the new version, never the finding.
        audit.record(actor, AuditService.Action.TOOTH_CHART_SAVED, patientId, version);
        return load(actor.clinicId(), patientId, tooth).get(0);
    }

    /**
     * A procedure of a visit changes the tooth it names (D100), so the chart is not written twice. Nothing changes
     * when the tooth already has that state, or when its entry is from after the day of the visit: a visit entered
     * late never overrides a newer finding. The note stays; the marked surfaces stay only for a filling.
     */
    public void performed(Actor actor, String patientId, String tooth, ToothState state, Instant occurred) {
        var current = load(actor.clinicId(), patientId, tooth).stream().findFirst();
        if (current.isPresent() && (current.get().state() == state
                || current.get().updatedAt().minus(1, ChronoUnit.DAYS).isAfter(occurred))) {
            return;
        }
        List<ToothSurface> surfaces = state == ToothState.FILLED && current.isPresent()
                ? current.get().surfaces() : List.of();
        save(actor, patientId, tooth, new Input(state, surfaces, current.map(Tooth::note).orElse(null),
                current.map(Tooth::version).orElse(0L)));
    }

    private List<Tooth> load(String clinicId,
 String patientId, String tooth) {
        return jdbc.sql("SELECT tooth, state, surfaces, note, updated_at, version FROM tooth_states "
                + "WHERE clinic_id = :clinic AND patient_id = :patient" + (tooth == null ? "" : " AND tooth = :tooth")
                + " ORDER BY tooth")
                .param("clinic", clinicId).param("patient", patientId)
                .params(tooth == null ? java.util.Map.of() : java.util.Map.of("tooth", tooth))
                .query(Row.class).list().stream().map(ToothChartService::toTooth).toList();
    }

    private static Tooth toTooth(Row row) {
        var state = ToothState.valueOf(row.state());
        return new Tooth(row.tooth(), state, parseSurfaces(row.surfaces()), row.note(), state.needsTreatment(),
                row.updatedAt().toInstant(ZoneOffset.UTC), row.version());
    }

    /** The stored comma list, in the order of the enum; a code no longer known is skipped. */
    public static List<ToothSurface> parseSurfaces(String stored) {
        if (stored == null || stored.isBlank()) return List.of();
        var codes = Arrays.asList(stored.split(","));
        return Arrays.stream(ToothSurface.values()).filter(surface -> codes.contains(surface.name())).toList();
    }

    private static void requireTooth(String tooth) {
        if (!TOOTH.matcher(tooth).matches()) throw ApiException.invalid("The tooth must be an FDI code such as 36 or 84.");
    }

    private static ApiException stale() {
        return ApiException.conflict("STALE_VERSION", "Reload the tooth chart before saving.");
    }
}
