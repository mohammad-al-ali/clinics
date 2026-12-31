package com.clinics.expenses;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import com.clinics.audit.AuditService;
import com.clinics.finance.Currency;
import com.clinics.finance.LedgerService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.shared.ApiException;
import com.clinics.shared.Fingerprints;
import com.clinics.sync.SyncLog;
import com.fasterxml.jackson.annotation.JsonInclude;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.ObjectMapper;

/**
 * What the clinic spends, in Syrian pounds and dollars (D107). An expense is never edited or deleted: a mistake is
 * cancelled, or corrected, which cancels it and records the right one together. A cancelled expense stays in the list and
 * stops counting on its own day, so the month it was in is right again.
 *
 * <p>Amounts leave this service only for a caller with EXPENSES_READ; the expense returned to a writer repeats the
 * writer's own request. Income is what the patient ledger collected, never entered here, and is shown only to a caller
 * who may also read that ledger (FINANCE_READ).
 */
@Service
public class ExpenseService {
    static final int MAX_DAYS = 366;

    public record ExpenseInput(@NotNull @Pattern(regexp = "^\\d{1,12}(\\.\\d{1,2})?$") String amount,
            @NotNull Currency currency, @NotBlank @Size(max = 40) String category, LocalDate date,
            @Size(max = 200) String note) {}
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Expense(String id, String amount, Currency currency, String category, LocalDate date, String note,
            boolean cancelled, String correctsId, String recordedBy, Instant createdAt) {}
    public record CategoryTotal(String category, List<LedgerService.Balance> totals) {}
    /** {@code income} and {@code net} are absent, not zero, for a caller without FINANCE_READ. */
    public record Summary(LocalDate from, LocalDate to, List<LedgerService.Balance> expenses,
            List<CategoryTotal> categories,
            @JsonInclude(JsonInclude.Include.NON_NULL) List<LedgerService.Balance> income,
            @JsonInclude(JsonInclude.Include.NON_NULL) List<LedgerService.Balance> net) {}

    private record Request(String clinic, String amount, Currency currency, String category, LocalDate date, String note,
            String corrects) {}
    private record Stored(String clinic, String hash) {}

    private static final String SELECT = """
            SELECT e.id, e.amount, e.currency, e.category, e.expense_date, e.note, e.cancelled_at, e.corrects_id,
                   e.created_at, COALESCE(a.display_name, SUBSTRING_INDEX(a.email, '@', 1), a.phone) AS author
            FROM expenses e JOIN accounts a ON a.id = e.created_by
            """;
    private static final RowMapper<Expense> MAPPER = (rs, row) -> new Expense(rs.getString("id"),
            rs.getBigDecimal("amount").toPlainString(), Currency.valueOf(rs.getString("currency")),
            rs.getString("category"), rs.getObject("expense_date", LocalDate.class), rs.getString("note"),
            rs.getObject("cancelled_at") != null, rs.getString("corrects_id"), rs.getString("author"),
            rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC));

    private final JdbcClient jdbc;
    private final ExpenseCategories categories;
    private final LedgerService ledger;
    private final AuditService audit;
    private final ObjectMapper json;
    private final SyncLog sync;

    public ExpenseService(JdbcClient jdbc, ExpenseCategories categories, LedgerService ledger, AuditService audit,
            ObjectMapper json, SyncLog sync) {
        this.jdbc = jdbc;
        this.categories = categories;
        this.ledger = ledger;
        this.audit = audit;
        this.json = json;
        this.sync = sync;
    }

    @Transactional
    public Expense record(Actor actor, UUID key, ExpenseInput input) {
        actor.require(Permission.EXPENSES_WRITE);
        return add(actor, key, input, null);
    }

    /** Cancels the expense and records the right one in the same transaction, so neither is ever there alone. */
    @Transactional
    public Expense correct(Actor actor, UUID id, UUID key, ExpenseInput input) {
        actor.require(Permission.EXPENSES_WRITE, Permission.EXPENSES_READ);
        return add(actor, key, input, id.toString());
    }

    /** Repeating it changes nothing: the answer is the cancelled expense either way. */
    @Transactional
    public Expense cancel(Actor actor, UUID id) {
        actor.require(Permission.EXPENSES_WRITE, Permission.EXPENSES_READ);
        Expense expense = locked(actor, id.toString());
        if (expense.cancelled()) return expense;
        markCancelled(actor, expense.id());
        return get(actor.clinicId(), expense.id());
    }

    /** The expenses of the days from..to, the latest day first, cancelled ones included. */
    @Transactional(readOnly = true)
    public List<Expense> list(Actor actor, LocalDate from, LocalDate to, int page, int size) {
        actor.require(Permission.EXPENSES_READ);
        requireRange(from, to);
        return jdbc.sql(SELECT + "WHERE e.clinic_id = :clinic AND e.expense_date BETWEEN :from AND :to "
                        + "ORDER BY e.expense_date DESC, e.created_at DESC, e.id DESC LIMIT :size OFFSET :offset")
                .param("clinic", actor.clinicId()).param("from", from).param("to", to)
                .param("size", size).param("offset", (long) page * size).query(MAPPER).list();
    }

    /** For a device that keeps a copy: the given expenses, or the ones after an id, in id order (OFFLINE_SYNC.md). */
    @Transactional(readOnly = true)
    public List<Expense> page(Actor actor, List<String> ids, String after, int limit) {
        actor.require(Permission.EXPENSES_READ);
        var query = jdbc.sql(SELECT + "WHERE e.clinic_id = :clinic AND " + (ids != null ? "e.id IN (:ids)" : "e.id > :after")
                + " ORDER BY e.id LIMIT :limit").param("clinic", actor.clinicId()).param("limit", limit);
        return (ids != null ? query.param("ids", ids) : query.param("after", after)).query(MAPPER).list();
    }

    /** What was spent, by category and in all, and, for a caller who may see it, what came in and what is left. */
    @Transactional(readOnly = true)
    public Summary summary(Actor actor, LocalDate from, LocalDate to) {
        actor.require(Permission.EXPENSES_READ);
        requireRange(from, to);
        var spent = zeros();
        var byCategory = new LinkedHashMap<String, Map<Currency, BigDecimal>>();
        jdbc.sql("""
                SELECT category, currency, SUM(amount) AS total FROM expenses
                WHERE clinic_id = :clinic AND expense_date BETWEEN :from AND :to AND cancelled_at IS NULL
                GROUP BY category, currency ORDER BY category, currency
                """).param("clinic", actor.clinicId()).param("from", from).param("to", to)
                .query((rs, row) -> {
                    Currency currency = Currency.valueOf(rs.getString("currency"));
                    BigDecimal total = rs.getBigDecimal("total").setScale(2);
                    spent.merge(currency, total, BigDecimal::add);
                    return byCategory.computeIfAbsent(rs.getString("category"), name -> zeros()).put(currency, total);
                }).list();
        var rows = new ArrayList<CategoryTotal>();
        byCategory.forEach((name, totals) -> rows.add(new CategoryTotal(name, balances(totals))));
        if (!actor.can(Permission.FINANCE_READ)) return new Summary(from, to, balances(spent), rows, null, null);
        List<LedgerService.Balance> income = ledger.collected(actor, from, to);
        var net = zeros();
        income.forEach(each -> net.put(each.currency(), new BigDecimal(each.amount()).subtract(spent.get(each.currency()))));
        return new Summary(from, to, balances(spent), rows, income, balances(net));
    }

    private Expense add(Actor actor, UUID key, ExpenseInput input, String corrects) {
        String clinic = actor.clinicId();
        BigDecimal amount = LedgerService.amount(input.amount());
        LocalDate today = LocalDate.now(ZoneId.of(actor.clinic().timezone()));
        LocalDate day = input.date() == null ? today : input.date();
        if (day.isAfter(today) || day.getYear() < 2000) {
            throw ApiException.invalid("The date must be between the year 2000 and today.");
        }
        String category = categories.resolve(clinic, input.category());
        String note = input.note() == null || input.note().isBlank() ? null : input.note().strip();
        String id = key.toString();
        String hash = Fingerprints.of(json, new Request(clinic, amount.toPlainString(), input.currency(), category, day,
                note, corrects));
        // The key is the expense's id: the same request sent again gets the stored one, before anything else is judged.
        Optional<Stored> sent = jdbc.sql("SELECT clinic_id, request_hash FROM expenses WHERE id = :id").param("id", id)
                .query((rs, row) -> new Stored(rs.getString("clinic_id"), rs.getString("request_hash"))).optional();
        if (sent.isPresent()) {
            // A correction of another clinic's expense is «not found» whatever its key.
            if (corrects != null) locked(actor, corrects);
            if (!sent.get().clinic().equals(clinic) || !sent.get().hash().equals(hash)) throw Fingerprints.idInUse();
            return get(clinic, id);
        }
        if (corrects != null) {
            if (locked(actor, corrects).cancelled()) {
                throw ApiException.conflict("ALREADY_CANCELLED", "This expense was already cancelled or corrected.");
            }
            markCancelled(actor, corrects);
        }
        try {
            jdbc.sql("""
                    INSERT INTO expenses (id, clinic_id, amount, currency, category, expense_date, note, corrects_id,
                        request_hash, created_at, created_by)
                    VALUES (:id, :clinic, :amount, :currency, :category, :day, :note, :corrects, :hash, :at, :by)
                    """)
                    .param("id", id).param("clinic", clinic).param("amount", amount)
                    .param("currency", input.currency().name()).param("category", category).param("day", day)
                    .param("note", note).param("corrects", corrects).param("hash", hash)
                    .param("at", LocalDateTime.now(ZoneOffset.UTC)).param("by", actor.accountId()).update();
        } catch (DuplicateKeyException taken) {
            throw Fingerprints.idInUse();
        }
        sync.record(actor, SyncLog.Kind.EXPENSE, id);
        audit.record(actor, AuditService.Action.EXPENSE_RECORDED, id, 0);
        return get(clinic, id);
    }

    private void markCancelled(Actor actor, String id) {
        jdbc.sql("UPDATE expenses SET cancelled_at = :at, cancelled_by = :by WHERE id = :id AND clinic_id = :clinic")
                .param("at", LocalDateTime.now(ZoneOffset.UTC)).param("by", actor.accountId()).param("id", id)
                .param("clinic", actor.clinicId()).update();
        sync.record(actor, SyncLog.Kind.EXPENSE, id);
        audit.record(actor, AuditService.Action.EXPENSE_CANCELLED, id, 0);
    }

    private Expense locked(Actor actor, String id) {
        return jdbc.sql(SELECT + "WHERE e.clinic_id = :clinic AND e.id = :id FOR UPDATE OF e")
                .param("clinic", actor.clinicId()).param("id", id).query(MAPPER).optional()
                .orElseThrow(ApiException::notFound);
    }

    private Expense get(String clinic, String id) {
        return jdbc.sql(SELECT + "WHERE e.clinic_id = :clinic AND e.id = :id").param("clinic", clinic).param("id", id)
                .query(MAPPER).optional().orElseThrow(ApiException::notFound);
    }

    private static void requireRange(LocalDate from, LocalDate to) {
        if (from.getYear() < 2000 || to.getYear() > 9998 || from.isAfter(to)
                || ChronoUnit.DAYS.between(from, to) >= MAX_DAYS) {
            throw ApiException.invalid("Choose a valid date range of at most " + MAX_DAYS + " days.");
        }
    }

    private static EnumMap<Currency, BigDecimal> zeros() {
        var totals = new EnumMap<Currency, BigDecimal>(Currency.class);
        for (Currency currency : Currency.values()) totals.put(currency, BigDecimal.ZERO.setScale(2));
        return totals;
    }

    private static List<LedgerService.Balance> balances(Map<Currency, BigDecimal> totals) {
        var result = new ArrayList<LedgerService.Balance>();
        totals.forEach((currency, total) -> result.add(new LedgerService.Balance(currency, total.toPlainString())));
        return result;
    }
}
