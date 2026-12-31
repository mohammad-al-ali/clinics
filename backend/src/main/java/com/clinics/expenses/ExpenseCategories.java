package com.clinics.expenses;

import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.shared.ApiException;
import com.clinics.shared.ArabicText;
import com.clinics.sync.SyncLog;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * The categories a clinic sorts its expenses by (D107): a built-in list that the clinic adds to and removes from.
 * Removing one takes it out of the choices only; expenses already recorded keep its name and still count under it.
 * «أخرى» always stays, so an expense can always be recorded.
 */
@Service
public class ExpenseCategories {
    static final String OTHER = "أخرى";
    static final List<String> BUILT_IN = List.of("إيجار", "رواتب", "مواد طبية", "مخبر الأسنان", "كهرباء وماء وإنترنت",
            "صيانة وأجهزة");
    public static final int MAX = 60;

    public record Category(String name, boolean removable) {}
    public record Categories(List<Category> categories) {}

    private record Known(String name, boolean hidden) {}

    private final JdbcClient jdbc;
    private final SyncLog sync;

    public ExpenseCategories(JdbcClient jdbc, SyncLog sync) {
        this.jdbc = jdbc;
        this.sync = sync;
    }

    /** The clinic's list in the order it is offered. Whoever records expenses needs it as much as whoever reads them. */
    @Transactional(readOnly = true)
    public Categories list(Actor actor) {
        if (!actor.can(Permission.EXPENSES_WRITE)) actor.require(Permission.EXPENSES_READ);
        return visible(known(actor.clinicId()));
    }

    /** Adding a name that is there changes nothing; adding one that was removed brings it back. */
    @Transactional
    public Categories add(Actor actor, String name) {
        actor.require(Permission.EXPENSES_WRITE);
        String cleaned = ArabicText.clean(name);
        if (cleaned.isBlank()) throw ApiException.invalid("A name is required.");
        String key = ArabicText.foldName(cleaned);
        lock(actor);
        var known = known(actor.clinicId());
        Known existing = known.get(key);
        if (existing != null && !existing.hidden()) return visible(known);
        if (visible(known).categories().size() >= MAX) throw ApiException.invalid("At most " + MAX + " categories.");
        store(actor, key, existing == null ? cleaned : existing.name(), false);
        return visible(known(actor.clinicId()));
    }

    /** Removing a name that is not in the list changes nothing, so a repeat is safe. */
    @Transactional
    public Categories remove(Actor actor, String name) {
        actor.require(Permission.EXPENSES_WRITE);
        String key = ArabicText.foldName(name);
        if (key.equals(ArabicText.foldName(OTHER))) throw ApiException.invalid("This category always stays.");
        lock(actor);
        var known = known(actor.clinicId());
        Known existing = known.get(key);
        if (existing != null && !existing.hidden()) store(actor, key, existing.name(), true);
        return visible(known(actor.clinicId()));
    }

    /**
     * The stored spelling of a category to record under. One that was removed is accepted: a form that was open, or a
     * device that was offline, must not lose the expense. A name the clinic never had is refused.
     */
    String resolve(String clinicId, String name) {
        Known known = known(clinicId).get(ArabicText.foldName(name));
        if (known == null) throw ApiException.invalid("Choose a category of the clinic's list.");
        return known.name();
    }

    /** Two changes of one clinic's list wait for each other, so neither the limit nor a repeat can race. */
    private void lock(Actor actor) {
        jdbc.sql("SELECT id FROM clinics WHERE id = :clinic FOR UPDATE").param("clinic", actor.clinicId())
                .query(String.class).single();
    }

    private void store(Actor actor, String key, String name, boolean hidden) {
        jdbc.sql("""
                INSERT INTO expense_categories (clinic_id, name, name_key, hidden, created_at)
                VALUES (:clinic, :name, :key, :hidden, :now) ON DUPLICATE KEY UPDATE hidden = :hidden
                """).param("clinic", actor.clinicId()).param("name", name).param("key", key).param("hidden", hidden)
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        sync.record(actor, SyncLog.Kind.EXPENSE_CATEGORY);
    }

    /** Every category the clinic has or had, by folded name: the built-in ones first, then its own, «أخرى» last. */
    private Map<String, Known> known(String clinicId) {
        var known = new LinkedHashMap<String, Known>();
        for (String name : BUILT_IN) known.put(ArabicText.foldName(name), new Known(name, false));
        jdbc.sql("SELECT name, name_key, hidden FROM expense_categories WHERE clinic_id = :clinic "
                        + "ORDER BY created_at, name_key").param("clinic", clinicId)
                .query((rs, row) -> known.put(rs.getString("name_key"),
                        new Known(rs.getString("name"), rs.getBoolean("hidden")))).list();
        known.put(ArabicText.foldName(OTHER), new Known(OTHER, false));
        return known;
    }

    private static Categories visible(Map<String, Known> known) {
        var shown = new ArrayList<Category>();
        for (Known each : known.values()) {
            if (!each.hidden()) shown.add(new Category(each.name(), !each.name().equals(OTHER)));
        }
        return new Categories(shown);
    }
}
