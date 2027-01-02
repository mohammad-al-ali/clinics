package com.clinics.lists;

import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.Arrays;
import java.util.EnumMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.patients.MedicalCondition;
import com.clinics.shared.ApiException;
import com.clinics.shared.ArabicText;
import com.clinics.sync.SyncLog;

/**
 * How a clinic's pick lists differ from the built-in ones (D99, D110): the names it added, and the names it removed,
 * which may be built-in ones. The built-in names live in the app. Removing takes a name out of the choices only; what
 * was recorded with it keeps it. Each list takes the permission that writes where it is used. Adding a name that is
 * there, or removing one that is not, changes nothing, so a repeat is safe.
 */
@Service
public class ClinicListService {
    public enum Kind {
        PROCEDURE(Permission.VISITS_WRITE, 80), DISEASE(Permission.MEDICAL_WRITE, 80),
        ALLERGY(Permission.MEDICAL_WRITE, 80),
        /** The patient form's lists: whoever registers patients adds to them. */
        AREA(Permission.PATIENTS_WRITE, 80), OCCUPATION(Permission.PATIENTS_WRITE, 80),
        /** The booking form's list. */
        VISIT_REASON(Permission.APPOINTMENTS_WRITE, 80),
        /** The prescription form's lists; the lengths are those of a prescription line. */
        MEDICINE(Permission.PRESCRIPTIONS_WRITE, 120), DOSE(Permission.PRESCRIPTIONS_WRITE, 60),
        FREQUENCY(Permission.PRESCRIPTIONS_WRITE, 60), DURATION(Permission.PRESCRIPTIONS_WRITE, 60);

        private final Permission needed;
        private final int maxLength;

        Kind(Permission needed, int maxLength) {
            this.needed = needed;
            this.maxLength = maxLength;
        }
    }

    /** At most as many added names, and at most as many removed ones. */
    public static final int MAX_ITEMS = 300;

    /** At most as many medicines linked to one allergy. */
    public static final int MAX_LINKED = 50;

    public enum Level { HIGH, CAUTION, RECORD }

    /** What the clinic set for one disease or allergy (D117); {@code name} is its own name or a built-in code. */
    public record Setting(String name, Level level, List<String> medicines) {}

    /** The names the clinic added, oldest first, the ones it removed, and what it set for any of them. */
    public record Items(List<String> items, List<String> hidden, List<Setting> settings) {}

    private record Stored(String name, String key, boolean hidden) {}

    private final JdbcClient jdbc;
    private final SyncLog sync;

    public ClinicListService(JdbcClient jdbc, SyncLog sync) {
        this.jdbc = jdbc;
        this.sync = sync;
    }

    /** Any one of these opens at least one list. */
    public static Permission[] permissions() {
        return Arrays.stream(Kind.values()).map(kind -> kind.needed).distinct().toArray(Permission[]::new);
    }

    /** Every list the caller may use, for a device that keeps them. */
    @Transactional(readOnly = true)
    public Map<Kind, Items> usable(Actor actor) {
        var usable = new EnumMap<Kind, Items>(Kind.class);
        for (Kind kind : Kind.values()) {
            if (actor.can(kind.needed)) usable.put(kind, read(actor.clinicId(), kind));
        }
        return usable;
    }

    @Transactional(readOnly = true)
    public Items list(Actor actor, Kind kind) {
        actor.require(kind.needed);
        return read(actor.clinicId(), kind);
    }

    /**
     * Replaces what is set for one disease or allergy; nothing set takes the row away. Only a name the clinic added takes
     * a level, as the built-in conditions keep theirs, and only an allergy takes medicines. A repeat changes nothing.
     */
    @Transactional
    public Items set(Actor actor, Kind kind, String name, Level level, List<String> medicines) {
        actor.require(kind.needed);
        String cleaned = cleaned(kind, name);
        var linked = new LinkedHashMap<String, String>();
        for (String medicine : medicines == null ? List.<String>of() : medicines) {
            String each = cleaned(Kind.MEDICINE, medicine);
            linked.putIfAbsent(ArabicText.foldName(each), each);
        }
        if (kind != Kind.ALLERGY && !linked.isEmpty()) throw ApiException.invalid("Only an allergy has medicines.");
        if (linked.size() > MAX_LINKED) throw ApiException.invalid("At most " + MAX_LINKED + " medicines.");
        if (level != null && Arrays.stream(MedicalCondition.values()).anyMatch(code -> code.name().equals(cleaned))) {
            throw ApiException.invalid("A built-in condition keeps its level.");
        }
        String key = ArabicText.foldName(cleaned);
        lock(actor.clinicId());
        var wanted = level == null && linked.isEmpty() ? null : new Setting(cleaned, level, List.copyOf(linked.values()));
        var all = settings(actor.clinicId(), kind);
        var stored = all.stream().filter(setting -> ArabicText.foldName(setting.name()).equals(key)).findFirst()
                .orElse(null);
        if (wanted == null ? stored == null : stored != null && stored.level() == wanted.level()
                && stored.medicines().equals(wanted.medicines())) {
            return read(actor.clinicId(), kind);
        }
        if (wanted == null) {
            jdbc.sql("DELETE FROM clinic_list_settings WHERE clinic_id = :clinic AND kind = :kind AND name_key = :key")
                    .param("clinic", actor.clinicId()).param("kind", kind.name()).param("key", key).update();
        } else {
            if (stored == null && all.size() >= MAX_ITEMS) throw ApiException.invalid("At most " + MAX_ITEMS + " entries.");
            jdbc.sql("INSERT INTO clinic_list_settings (clinic_id, kind, name_key, name, level, medicines) "
                            + "VALUES (:clinic, :kind, :key, :name, :level, :medicines) "
                            + "ON DUPLICATE KEY UPDATE level = :level, medicines = :medicines")
                    .param("clinic", actor.clinicId()).param("kind", kind.name()).param("key", key)
                    .param("name", cleaned).param("level", level == null ? null : level.name())
                    .param("medicines", String.join("\n", wanted.medicines())).update();
        }
        sync.record(actor, SyncLog.Kind.CLINIC_LIST);
        return read(actor.clinicId(), kind);
    }

    /** Adding a name that was removed brings it back. */
    @Transactional
    public Items add(Actor actor, Kind kind, String name) {
        return put(actor, kind, name, false);
    }

    @Transactional
    public Items remove(Actor actor, Kind kind, String name) {
        return put(actor, kind, name, true);
    }

    private Items put(Actor actor, Kind kind, String name, boolean hidden) {
        actor.require(kind.needed);
        String cleaned = cleaned(kind, name);
        String key = ArabicText.foldName(cleaned);
        // Two changes of one clinic's lists wait for each other, so neither the limit nor a repeat can race.
        lock(actor.clinicId());
        var stored = load(actor.clinicId(), kind);
        var existing = stored.stream().filter(item -> item.key().equals(key)).findFirst();
        if (existing.isPresent() && existing.get().hidden() == hidden) return read(actor.clinicId(), kind);
        if (stored.stream().filter(item -> item.hidden() == hidden).count() >= MAX_ITEMS) {
            throw ApiException.invalid("At most " + MAX_ITEMS + " entries.");
        }
        jdbc.sql("INSERT INTO clinic_list_items (clinic_id, kind, name, name_key, hidden, created_at) "
                        + "VALUES (:clinic, :kind, :name, :key, :hidden, :now) ON DUPLICATE KEY UPDATE hidden = :hidden")
                .param("clinic", actor.clinicId()).param("kind", kind.name()).param("name", cleaned).param("key", key)
                .param("hidden", hidden).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        sync.record(actor, SyncLog.Kind.CLINIC_LIST);
        return read(actor.clinicId(), kind);
    }

    private static String cleaned(Kind kind, String name) {
        String cleaned = ArabicText.clean(name);
        if (cleaned == null || cleaned.isBlank()) throw ApiException.invalid("A name is required.");
        if (cleaned.length() > kind.maxLength) throw ApiException.invalid("At most " + kind.maxLength + " characters.");
        return cleaned;
    }

    private void lock(String clinicId) {
        jdbc.sql("SELECT id FROM clinics WHERE id = :clinic FOR UPDATE").param("clinic", clinicId)
                .query(String.class).single();
    }

    private Items read(String clinicId, Kind kind) {
        var stored = load(clinicId, kind);
        return new Items(stored.stream().filter(item -> !item.hidden()).map(Stored::name).toList(),
                stored.stream().filter(Stored::hidden).map(Stored::name).toList(),
                kind == Kind.DISEASE || kind == Kind.ALLERGY ? settings(clinicId, kind) : List.of());
    }

    private List<Setting> settings(String clinicId, Kind kind) {
        return jdbc.sql("SELECT name, level, medicines FROM clinic_list_settings WHERE clinic_id = :clinic "
                        + "AND kind = :kind ORDER BY name_key")
                .param("clinic", clinicId).param("kind", kind.name())
                .query((rs, row) -> new Setting(rs.getString("name"),
                        rs.getString("level") == null ? null : Level.valueOf(rs.getString("level")),
                        rs.getString("medicines").isEmpty() ? List.<String>of()
                                : List.of(rs.getString("medicines").split("\n")))).list();
    }

    private List<Stored> load(String clinicId, Kind kind) {
        return jdbc.sql("SELECT name, name_key, hidden FROM clinic_list_items WHERE clinic_id = :clinic "
                        + "AND kind = :kind ORDER BY created_at, name_key")
                .param("clinic", clinicId).param("kind", kind.name())
                .query((rs, row) -> new Stored(rs.getString("name"), rs.getString("name_key"),
                        rs.getBoolean("hidden"))).list();
    }
}
