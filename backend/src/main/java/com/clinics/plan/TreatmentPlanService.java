package com.clinics.plan;

import java.math.BigDecimal;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;
import com.fasterxml.jackson.annotation.JsonInclude;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.audit.AuditService;
import com.clinics.dental.ToothChartService;
import com.clinics.dental.VisitProcedure;
import com.clinics.finance.Currency;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;
import com.clinics.shared.Fingerprints;
import com.clinics.sync.SyncLog;

/**
 * The treatment plan (D90, C3): one ordered list of items per patient, each with a status, an optional tooth and
 * procedure, an optional estimate, and an optional link to the visit that did it. An item is never deleted; every saved
 * version is kept in its history. The plan is read with the visits permission and written with visits-write, so a
 * secretary reads it and cannot change it, as with the tooth chart.
 *
 * <p>An estimate is money (D33). It is returned, and counted in the totals, only to a caller who holds FINANCE_READ;
 * anyone else gets the items without it and no totals. It is set or changed only by a caller who holds FINANCE_WRITE:
 * a request from anyone else that carries an estimate other than the stored one is a 403, and a request that leaves
 * the estimate out keeps what is stored, without showing it.
 */
@Service
public class TreatmentPlanService {
    /** The amount of the ledger: text, up to 12 digits and 2 decimals, so no binary floating-point number changes it. */
    static final String AMOUNT = "^\\d{1,12}(\\.\\d{1,2})?$";
    /** FDI: permanent teeth 11 to 48, primary teeth 51 to 85. */
    static final String TOOTH_CODE = "^([1-4][1-8]|[5-8][1-5])$";
    /** The most items one patient's plan holds, so a list stays small. */
    static final int MAX_ITEMS = 200;
    static final int MAX_DESCRIPTION = 120;
    static final int MAX_NOTE = 300;

    private static final java.util.regex.Pattern AMOUNT_FORMAT = java.util.regex.Pattern.compile(AMOUNT);

    private final JdbcClient jdbc;
    private final PatientService patients;
    private final AuditService audit;
    private final SyncLog sync;

    public TreatmentPlanService(JdbcClient jdbc, PatientService patients, AuditService audit, SyncLog sync) {
        this.jdbc = jdbc;
        this.patients = patients;
        this.audit = audit;
        this.sync = sync;
    }

    /** An estimate: the amount as text and its own currency; there is no conversion between the two. */
    public record Estimate(@NotNull @Pattern(regexp = AMOUNT) String amount, @NotNull Currency currency) {}

    /**
     * The whole item, which the request replaces; {@code version} is 0 for an item that is not stored yet, then the
     * version last read. {@code estimate} follows the money rule of the service: only FINANCE_WRITE sets or clears it.
     */
    public record Input(@Pattern(regexp = TOOTH_CODE) String tooth, VisitProcedure procedure,
                        @NotBlank @Size(max = MAX_DESCRIPTION) String description, @NotNull PlanStatus status,
                        @Valid Estimate estimate, @Size(max = MAX_NOTE) String note,
                        @NotNull @Min(0) @Max(1_000_000) Integer sortOrder, UUID visitId,
                        @NotNull @Min(0) Long version) {}

    /** Null fields are left out; {@code estimate} is also left out for a caller without FINANCE_READ. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Item(String id, String tooth, VisitProcedure procedure, String description, PlanStatus status,
                       Estimate estimate, String note, int sortOrder, String visitId, long version, Instant createdAt,
                       Instant updatedAt) {}

    /** What is left to do and what is done in one currency, as amounts; no other money moves between currencies. */
    public record CurrencyTotal(Currency currency, String remaining, String done) {}

    public record Totals(List<CurrencyTotal> byCurrency) {}

    /**
     * The items in order, how many there are in each status (not financial, so everyone who reads the plan gets them),
     * and the totals, which are left out for a caller without FINANCE_READ.
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Plan(List<Item> items, Map<String, Integer> counts, Totals totals) {}

    private record Money(BigDecimal amount, Currency currency) {
        boolean same(Money other) {
            return other != null && currency == other.currency && amount.compareTo(other.amount) == 0;
        }
    }

    private record Row(String id, String patientId, String tooth, String procedure, String description, String status,
                       BigDecimal estimateAmount, String estimateCurrency, String note, int sortOrder, String visitId,
                       long version, LocalDateTime createdAt, LocalDateTime updatedAt) {
        Money money() {
            return estimateAmount == null ? null : new Money(estimateAmount, Currency.valueOf(estimateCurrency));
        }
    }

    /** What a request stores, after it was cleaned and the money rule was applied. */
    private record Fields(String tooth, String procedure, String description, PlanStatus status, Money money,
                          String note, int sortOrder, String visitId) {
        boolean matches(Row row) {
            Money stored = row.money();
            return Objects.equals(row.tooth(), tooth) && Objects.equals(row.procedure(), procedure)
                    && row.description().equals(description) && row.status().equals(status.name())
                    && (stored == null ? money == null : stored.same(money)) && Objects.equals(row.note(), note)
                    && row.sortOrder() == sortOrder && Objects.equals(row.visitId(), visitId);
        }
    }

    private static final String COLUMNS = "SELECT id, patient_id, tooth, procedure_code, description, status, "
            + "estimate_amount, estimate_currency, note, sort_order, visit_id, version, created_at, updated_at "
            + "FROM treatment_plan_items ";

    @Transactional(readOnly = true)
    public Plan plan(Actor actor, String patientId) {
        actor.require(Permission.VISITS_READ);
        patients.requireExists(actor.clinicId(), patientId);
        boolean money = actor.can(Permission.FINANCE_READ);
        List<Row> rows = jdbc.sql(COLUMNS + "WHERE clinic_id = :clinic AND patient_id = :patient "
                + "ORDER BY sort_order, created_at, id LIMIT " + MAX_ITEMS)
                .param("clinic", actor.clinicId()).param("patient", patientId)
                .query((rs, n) -> row(rs)).list();

        var counts = new LinkedHashMap<String, Integer>();
        for (PlanStatus status : PlanStatus.values()) counts.put(status.name(), 0);
        var remaining = new EnumMap<Currency, BigDecimal>(Currency.class);
        var done = new EnumMap<Currency, BigDecimal>(Currency.class);
        for (Currency currency : Currency.values()) {
            remaining.put(currency, BigDecimal.ZERO.setScale(2));
            done.put(currency, BigDecimal.ZERO.setScale(2));
        }
        var items = new ArrayList<Item>();
        for (Row row : rows) {
            PlanStatus status = PlanStatus.valueOf(row.status());
            counts.merge(status.name(), 1, Integer::sum);
            Money estimate = row.money();
            if (money && estimate != null) {
                if (status == PlanStatus.DONE) done.merge(estimate.currency(), estimate.amount(), BigDecimal::add);
                else if (status.pending()) remaining.merge(estimate.currency(), estimate.amount(), BigDecimal::add);
            }
            items.add(toItem(row, money));
        }
        Totals totals = null;
        if (money) {
            var byCurrency = new ArrayList<CurrencyTotal>();
            for (Currency currency : Currency.values()) {
                byCurrency.add(new CurrencyTotal(currency, remaining.get(currency).toPlainString(),
                        done.get(currency).toPlainString()));
            }
            totals = new Totals(List.copyOf(byCurrency));
        }
        return new Plan(List.copyOf(items), counts, totals);
    }

    /**
     * Creates or updates one item. The same request sent again after it was saved is answered with what is stored, so
     * a device that lost the answer can repeat it; any other request that carries an old version is a 409
     * STALE_VERSION. An id that belongs to another patient's item or another clinic's is a 409 IDEMPOTENCY_CONFLICT.
     */
    @Transactional
    public Item save(Actor actor, String patientId, String itemId, Input input) {
        actor.require(Permission.VISITS_WRITE);
        String clinic = actor.clinicId();
        patients.requireExists(clinic, patientId);
        String visit = visit(clinic, patientId, input.visitId());
        String tooth = input.tooth();
        if (tooth != null && !ToothChartService.TOOTH.matcher(tooth).matches()) {
            throw ApiException.invalid("The tooth must be an FDI code such as 36 or 84.");
        }
        String description = input.description() == null ? "" : input.description().strip();
        if (description.isEmpty() || description.length() > MAX_DESCRIPTION) {
            throw ApiException.invalid("The description is required, up to " + MAX_DESCRIPTION + " characters.");
        }
        String note = input.note() == null || input.note().isBlank() ? null : input.note().strip();
        if (note != null && note.length() > MAX_NOTE) {
            throw ApiException.invalid("The note is up to " + MAX_NOTE + " characters.");
        }
        Money requested = money(input.estimate());

        Optional<Row> current = load(clinic, itemId);
        if (current.isPresent() && !current.get().patientId().equals(patientId)) throw Fingerprints.idInUse();

        // The money rule (D33). Without FINANCE_WRITE an estimate may only be the one the caller was shown and sends
        // back unchanged, which needs FINANCE_READ: a caller who cannot read it never learns, from the answer, whether a
        // guess was right. Whoever cannot see the stored estimate (no FINANCE_READ) keeps it when the request omits it.
        boolean mayWrite = actor.can(Permission.FINANCE_WRITE);
        boolean mayRead = actor.can(Permission.FINANCE_READ);
        Money stored = current.map(Row::money).orElse(null);
        Money estimate;
        if (requested != null && !mayWrite) {
            if (!mayRead || !requested.same(stored)) throw ApiException.denied();
            estimate = stored;
        } else if (requested != null) {
            estimate = requested;
        } else {
            estimate = mayWrite && mayRead ? null : stored;
        }
        var fields = new Fields(tooth, input.procedure() == null ? null : input.procedure().name(), description,
                input.status(), estimate, note, input.sortOrder(), visit);

        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        long version = input.version() + 1;
        if (current.isPresent()) {
            Row existing = current.get();
            if (existing.version() != input.version()) {
                if (fields.matches(existing)) return toItem(existing, mayRead);
                throw stale();
            }
            int changed = jdbc.sql("""
                    UPDATE treatment_plan_items SET tooth = :tooth, procedure_code = :procedure,
                        description = :description, status = :status, estimate_amount = :amount,
                        estimate_currency = :currency, note = :note, sort_order = :sort, visit_id = :visit,
                        version = version + 1, updated_at = :now, updated_by = :account
                    WHERE clinic_id = :clinic AND patient_id = :patient AND id = :id AND version = :version
                    """)
                    .param("tooth", fields.tooth()).param("procedure", fields.procedure())
                    .param("description", fields.description()).param("status", fields.status().name())
                    .param("amount", amount(fields.money())).param("currency", currency(fields.money()))
                    .param("note", fields.note()).param("sort", fields.sortOrder()).param("visit", fields.visitId())
                    .param("now", now).param("account", actor.accountId()).param("clinic", clinic)
                    .param("patient", patientId).param("id", itemId).param("version", input.version()).update();
            if (changed == 0) throw stale();
        } else {
            if (input.version() != 0) throw stale();
            Long held = jdbc.sql("SELECT COUNT(*) FROM treatment_plan_items WHERE clinic_id = :clinic AND patient_id = :patient")
                    .param("clinic", clinic).param("patient", patientId).query(Long.class).single();
            if (held >= MAX_ITEMS) {
                throw ApiException.invalid("A plan holds at most " + MAX_ITEMS + " items.");
            }
            try {
                jdbc.sql("""
                        INSERT INTO treatment_plan_items (id, clinic_id, patient_id, tooth, procedure_code, description,
                            status, estimate_amount, estimate_currency, note, sort_order, visit_id, version, created_at,
                            created_by, updated_at, updated_by)
                        VALUES (:id, :clinic, :patient, :tooth, :procedure, :description, :status, :amount, :currency,
                            :note, :sort, :visit, 1, :now, :account, :now, :account)
                        """)
                        .param("id", itemId).param("clinic", clinic).param("patient", patientId)
                        .param("tooth", fields.tooth()).param("procedure", fields.procedure())
                        .param("description", fields.description()).param("status", fields.status().name())
                        .param("amount", amount(fields.money())).param("currency", currency(fields.money()))
                        .param("note", fields.note()).param("sort", fields.sortOrder()).param("visit", fields.visitId())
                        .param("now", now).param("account", actor.accountId()).update();
            } catch (DuplicateKeyException taken) {
                // Another request made the item first, or the id belongs to another clinic's item.
                if (load(clinic, itemId).filter(row -> row.patientId().equals(patientId)).isEmpty()) {
                    throw Fingerprints.idInUse();
                }
                throw stale();
            }
        }
        jdbc.sql("""
                INSERT INTO treatment_plan_item_history (item_id, version, clinic_id, patient_id, tooth, procedure_code,
                    description, status, estimate_amount, estimate_currency, note, sort_order, visit_id, saved_at,
                    saved_by)
                VALUES (:item, :version, :clinic, :patient, :tooth, :procedure, :description, :status, :amount,
                    :currency, :note, :sort, :visit, :now, :account)
                """)
                .param("item", itemId).param("version", version).param("clinic", clinic).param("patient", patientId)
                .param("tooth", fields.tooth()).param("procedure", fields.procedure())
                .param("description", fields.description()).param("status", fields.status().name())
                .param("amount", amount(fields.money())).param("currency", currency(fields.money()))
                .param("note", fields.note()).param("sort", fields.sortOrder()).param("visit", fields.visitId())
                .param("now", now).param("account", actor.accountId()).update();
        sync.record(actor, SyncLog.Kind.TREATMENT_PLAN, patientId);
        // The event names the patient and the new version, never the item, its wording, or its estimate.
        audit.record(actor, AuditService.Action.TREATMENT_PLAN_SAVED, patientId, version);
        return toItem(load(clinic, itemId).orElseThrow(), mayRead);
    }

    /** The visit's id when it is a visit of this patient in this clinic; another clinic's or patient's is a 404. */
    private String visit(String clinicId, String patientId, UUID visitId) {
        if (visitId == null) return null;
        jdbc.sql("SELECT 1 FROM dental_visits WHERE clinic_id = :clinic AND patient_id = :patient AND id = :id")
                .param("clinic", clinicId).param("patient", patientId).param("id", visitId.toString())
                .query(Integer.class).optional().orElseThrow(ApiException::notFound);
        return visitId.toString();
    }

    /** The estimate of a request as a number with two decimals, more than zero; null for none. */
    private static Money money(Estimate estimate) {
        if (estimate == null) return null;
        if (estimate.amount() == null || estimate.currency() == null
                || !AMOUNT_FORMAT.matcher(estimate.amount()).matches()) {
            throw ApiException.invalid("The estimate needs an amount such as 150000 or 25.50 and a currency.");
        }
        BigDecimal amount = new BigDecimal(estimate.amount());
        amount = amount.scale() < 2 ? amount.setScale(2) : amount;
        if (amount.signum() <= 0) throw ApiException.invalid("The estimate must be more than zero.");
        return new Money(amount, estimate.currency());
    }

    private static BigDecimal amount(Money money) {
        return money == null ? null : money.amount();
    }

    private static String currency(Money money) {
        return money == null ? null : money.currency().name();
    }

    private Optional<Row> load(String clinicId, String itemId) {
        return jdbc.sql(COLUMNS + "WHERE clinic_id = :clinic AND id = :id")
                .param("clinic", clinicId).param("id", itemId).query((rs, n) -> row(rs)).optional();
    }

    private static Row row(ResultSet rs) throws SQLException {
        return new Row(rs.getString("id"), rs.getString("patient_id"), rs.getString("tooth"),
                rs.getString("procedure_code"), rs.getString("description"), rs.getString("status"),
                rs.getBigDecimal("estimate_amount"), rs.getString("estimate_currency"), rs.getString("note"),
                rs.getInt("sort_order"), rs.getString("visit_id"), rs.getLong("version"),
                rs.getObject("created_at", LocalDateTime.class), rs.getObject("updated_at", LocalDateTime.class));
    }

    /** The estimate leaves here only for a caller who may read money. */
    private static Item toItem(Row row, boolean withMoney) {
        Money money = withMoney ? row.money() : null;
        return new Item(row.id(), row.tooth(), procedure(row.procedure()), row.description(),
                PlanStatus.valueOf(row.status()),
                money == null ? null : new Estimate(money.amount().toPlainString(), money.currency()), row.note(),
                row.sortOrder(), row.visitId(), row.version(), row.createdAt().toInstant(ZoneOffset.UTC),
                row.updatedAt().toInstant(ZoneOffset.UTC));
    }

    /** The code as the enum has it; a code the list no longer has is shown as none. */
    private static VisitProcedure procedure(String code) {
        if (code == null) return null;
        try {
            return VisitProcedure.valueOf(code);
        } catch (IllegalArgumentException unknown) {
            return null;
        }
    }

    private static ApiException stale() {
        return ApiException.conflict("STALE_VERSION", "Reload the treatment plan before saving.");
    }
}
