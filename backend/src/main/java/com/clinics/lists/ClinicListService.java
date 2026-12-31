package com.clinics.lists;

import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.Arrays;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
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

    /** The names the clinic added, oldest first, and the ones it removed. */
    public record Items(List<String> items, List<String> hidden) {}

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
            if (actor.can(kind.needed)) usable.put(kind, items(load(actor.clinicId(), kind)));
        }
        return usable;
    }

    @Transactional(readOnly = true)
    public Items list(Actor actor, Kind kind) {
        actor.require(kind.needed);
        return items(load(actor.clinicId(), kind));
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
        String cleaned = ArabicText.clean(name);
        if (cleaned == null || cleaned.isBlank()) throw ApiException.invalid("A name is required.");
        if (cleaned.length() > kind.maxLength) throw ApiException.invalid("At most " + kind.maxLength + " characters.");
        String key = ArabicText.foldName(cleaned);
        // Two changes of one clinic's lists wait for each other, so neither the limit nor a repeat can race.
        jdbc.sql("SELECT id FROM clinics WHERE id = :clinic FOR UPDATE").param("clinic", actor.clinicId())
                .query(String.class).single();
        var stored = load(actor.clinicId(), kind);
        var existing = stored.stream().filter(item -> item.key().equals(key)).findFirst();
        if (existing.isPresent() && existing.get().hidden() == hidden) return items(stored);
        if (stored.stream().filter(item -> item.hidden() == hidden).count() >= MAX_ITEMS) {
            throw ApiException.invalid("At most " + MAX_ITEMS + " entries.");
        }
        jdbc.sql("INSERT INTO clinic_list_items (clinic_id, kind, name, name_key, hidden, created_at) "
                        + "VALUES (:clinic, :kind, :name, :key, :hidden, :now) ON DUPLICATE KEY UPDATE hidden = :hidden")
                .param("clinic", actor.clinicId()).param("kind", kind.name()).param("name", cleaned).param("key", key)
                .param("hidden", hidden).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        sync.record(actor, SyncLog.Kind.CLINIC_LIST);
        return items(load(actor.clinicId(), kind));
    }

    private static Items items(List<Stored> stored) {
        return new Items(stored.stream().filter(item -> !item.hidden()).map(Stored::name).toList(),
                stored.stream().filter(Stored::hidden).map(Stored::name).toList());
    }

    private List<Stored> load(String clinicId, Kind kind) {
        return jdbc.sql("SELECT name, name_key, hidden FROM clinic_list_items WHERE clinic_id = :clinic "
                        + "AND kind = :kind ORDER BY created_at, name_key")
                .param("clinic", clinicId).param("kind", kind.name())
                .query((rs, row) -> new Stored(rs.getString("name"), rs.getString("name_key"),
                        rs.getBoolean("hidden"))).list();
    }
}
