package com.clinics.lists;

import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.shared.ApiException;
import com.clinics.shared.ArabicText;

/**
 * The clinic's own entries of the pick lists (D99). Each list takes the permission that writes where it is used.
 * Adding a name that is already there changes nothing, so a repeat is safe.
 */
@Service
public class ClinicListService {
    public enum Kind {
        PROCEDURE(Permission.VISITS_WRITE), DISEASE(Permission.MEDICAL_WRITE), ALLERGY(Permission.MEDICAL_WRITE),
        /** The patient form's lists: whoever registers patients adds to them. */
        AREA(Permission.PATIENTS_WRITE), OCCUPATION(Permission.PATIENTS_WRITE);

        private final Permission needed;

        Kind(Permission needed) {
            this.needed = needed;
        }
    }

    public static final int MAX_ITEMS = 300;

    public record Items(List<String> items) {}

    private final JdbcClient jdbc;

    public ClinicListService(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    @Transactional(readOnly = true)
    public Items list(Actor actor, Kind kind) {
        actor.require(kind.needed);
        return load(actor.clinicId(), kind);
    }

    @Transactional
    public Items add(Actor actor, Kind kind, String name) {
        actor.require(kind.needed);
        String cleaned = ArabicText.clean(name);
        if (cleaned == null || cleaned.isBlank()) throw ApiException.invalid("A name is required.");
        String key = ArabicText.foldName(cleaned);
        var existing = load(actor.clinicId(), kind);
        if (existing.items().stream().anyMatch(item -> ArabicText.foldName(item).equals(key))) return existing;
        if (existing.items().size() >= MAX_ITEMS) throw ApiException.invalid("At most " + MAX_ITEMS + " entries.");
        try {
            jdbc.sql("INSERT INTO clinic_list_items (clinic_id, kind, name, name_key, created_at) "
                            + "VALUES (:clinic, :kind, :name, :key, :now)")
                    .param("clinic", actor.clinicId()).param("kind", kind.name()).param("name", cleaned)
                    .param("key", key).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        } catch (DuplicateKeyException already) {
            // Added by another request in between: the list has it, which is all that was asked.
        }
        return load(actor.clinicId(), kind);
    }

    private Items load(String clinicId, Kind kind) {
        return new Items(jdbc.sql("SELECT name FROM clinic_list_items WHERE clinic_id = :clinic AND kind = :kind "
                        + "ORDER BY created_at, name_key")
                .param("clinic", clinicId).param("kind", kind.name()).query(String.class).list());
    }
}
