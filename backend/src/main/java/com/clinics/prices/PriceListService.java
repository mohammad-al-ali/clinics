package com.clinics.prices;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import com.clinics.audit.AuditService;
import com.clinics.finance.Currency;
import com.clinics.finance.LedgerService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.shared.ApiException;
import com.clinics.shared.ArabicText;
import com.clinics.sync.SyncLog;
import com.fasterxml.jackson.annotation.JsonInclude;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * What the clinic asks for each procedure (D109). The app fills a visit's fee and a treatment's estimate from it; the
 * server never charges from it, so a changed price changes nothing already recorded. Prices are financial data (D33).
 */
@Service
public class PriceListService {
    /** The built-in procedures and as many as a clinic may add (ClinicListService). */
    public static final int MAX_ITEMS = 320;

    public record Item(@NotBlank @Size(max = 80) String name,
            @NotNull @Pattern(regexp = "^\\d{1,12}(\\.\\d{1,2})?$") String price) {}
    public record ListInput(@NotNull Currency currency, @NotNull @Size(max = MAX_ITEMS) List<@NotNull @Valid Item> items,
            @NotNull @Min(0) Long version) {}

    /** The whole list. A clinic that never saved one has no currency and version 0. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record PriceList(Currency currency, List<Item> items, long version) {}

    private record Head(Currency currency, long version) {}
    private record Priced(String name, BigDecimal price) {}

    private final JdbcClient jdbc;
    private final AuditService audit;
    private final SyncLog sync;

    public PriceListService(JdbcClient jdbc, AuditService audit, SyncLog sync) {
        this.jdbc = jdbc;
        this.sync = sync;
        this.audit = audit;
    }

    /** Whoever records fees needs it as much as whoever reads money. */
    @Transactional(readOnly = true)
    public PriceList get(Actor actor) {
        if (!actor.can(Permission.FINANCE_WRITE)) actor.require(Permission.FINANCE_READ);
        return load(actor.clinicId());
    }

    /** Replaces the whole list. Sending the stored list again changes nothing, so a retry after a lost answer is safe. */
    @Transactional
    public PriceList save(Actor actor, ListInput input) {
        actor.require(Permission.FINANCE_WRITE);
        String clinic = actor.clinicId();
        var wanted = new TreeMap<String, Priced>();
        for (Item item : input.items()) {
            String name = ArabicText.clean(item.name());
            if (name.isBlank()) throw ApiException.invalid("A name is required.");
            if (wanted.put(ArabicText.foldName(name), new Priced(name, LedgerService.amount(item.price()))) != null) {
                throw ApiException.invalid("A procedure is priced once.");
            }
        }
        // Two saves of one clinic's list wait for each other.
        jdbc.sql("SELECT id FROM clinics WHERE id = :clinic FOR UPDATE").param("clinic", clinic)
                .query(String.class).single();
        Head stored = head(clinic);
        if (stored.currency() == input.currency() && items(clinic).equals(wanted)) return load(clinic);
        if (stored.version() != input.version()) {
            throw ApiException.conflict("STALE_VERSION", "Reload the price list before saving.");
        }
        long version = stored.version() + 1;
        jdbc.sql("""
                INSERT INTO price_lists (clinic_id, currency, version, updated_at)
                VALUES (:clinic, :currency, :version, :now)
                ON DUPLICATE KEY UPDATE currency = :currency, version = :version, updated_at = :now
                """).param("clinic", clinic).param("currency", input.currency().name()).param("version", version)
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        jdbc.sql("DELETE FROM price_list_items WHERE clinic_id = :clinic").param("clinic", clinic).update();
        wanted.forEach((key, item) -> jdbc.sql("""
                INSERT INTO price_list_items (clinic_id, name_key, name, price) VALUES (:clinic, :key, :name, :price)
                """).param("clinic", clinic).param("key", key).param("name", item.name()).param("price", item.price())
                .update());
        sync.record(actor, SyncLog.Kind.PRICE_LIST);
        audit.record(actor, AuditService.Action.PRICE_LIST_SAVED, clinic, version);
        return load(clinic);
    }

    private PriceList load(String clinic) {
        Head head = head(clinic);
        return new PriceList(head.currency(), items(clinic).values().stream()
                .map(item -> new Item(item.name(), item.price().toPlainString())).toList(), head.version());
    }

    private Head head(String clinic) {
        return jdbc.sql("SELECT currency, version FROM price_lists WHERE clinic_id = :clinic").param("clinic", clinic)
                .query((rs, row) -> new Head(Currency.valueOf(rs.getString("currency")), rs.getLong("version")))
                .optional().orElse(new Head(null, 0));
    }

    private Map<String, Priced> items(String clinic) {
        var items = new TreeMap<String, Priced>();
        jdbc.sql("SELECT name_key, name, price FROM price_list_items WHERE clinic_id = :clinic").param("clinic", clinic)
                .query((rs, row) -> items.put(rs.getString("name_key"),
                        new Priced(rs.getString("name"), rs.getBigDecimal("price")))).list();
        return items;
    }
}
