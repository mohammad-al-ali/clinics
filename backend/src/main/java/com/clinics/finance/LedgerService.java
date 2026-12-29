package com.clinics.finance;

import java.math.BigDecimal;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.HexFormat;
import java.util.List;
import java.util.UUID;
import com.clinics.audit.AuditService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;
import com.clinics.sync.SyncLog;
import com.clinics.shared.Fingerprints;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.ObjectMapper;

/**
 * A patient's account in Syrian pounds and dollars (D28). Entries only ever get added: a charge
 * (what is owed) or a payment (what was paid), and a reversing entry to correct a mistake.
 *
 * <p>Money leaves this service only for a caller with FINANCE_READ. Recording needs FINANCE_WRITE;
 * the entry returned to the writer repeats the writer's own request. A reversal copies a stored
 * amount, so it needs both.
 */
@Service
public class LedgerService implements LedgerLookup {
    /**
     * A charge and a refund raise what the patient owes; a payment lowers it. A payment and a refund are money
     * that changed hands, so they are what counts in what was collected.
     */
    public enum Kind { CHARGE, PAYMENT, REFUND }

    /** The sign of an entry in the balance, before a reversal flips it. Kept in one place for every query. */
    private static final String SIGN = "CASE WHEN kind = 'PAYMENT' THEN -1 ELSE 1 END";
    /** What one entry does to the balance: its sign, flipped when it is a reversal, times its amount. */
    private static final String SIGNED = SIGN + " * CASE WHEN reverses_id IS NULL THEN 1 ELSE -1 END * amount";

    /** Which patients to list: those who owe the clinic, or those the clinic owes (paid ahead). */
    public enum Side { OWES, CREDIT }
    /** One patient's balance in one currency; the amount is signed as in {@link Balance}. */
    public record PatientBalance(String patientId, String name, String phone, Currency currency, String amount,
            LocalDate lastEntry) {}
    /** The side's total per currency over every patient, and one page of the patients behind it. */
    public record Outstanding(List<Balance> totals, List<PatientBalance> patients) {}

    /**
     * Money that changed hands, with whose it was: a payment, or a refund handed back. {@code reversal} marks the entry
     * that undoes another, so it counts the other way; {@code reversed} one that a later entry undid.
     */
    @com.fasterxml.jackson.annotation.JsonInclude(com.fasterxml.jackson.annotation.JsonInclude.Include.NON_NULL)
    public record Received(String id, String patientId, String patientName, Kind kind, String amount, Currency currency,
            LocalDate date, PaymentMethod method, boolean reversal, boolean reversed, Instant createdAt) {}

    private static final String AMOUNT = "^\\d{1,12}(\\.\\d{1,2})?$";

    /** Amounts are text so no binary floating-point number can change them on the way. */
    public record Money(@NotNull @Pattern(regexp = AMOUNT) String amount, @NotNull Currency currency) {}
    public record PaymentInput(@NotNull @Pattern(regexp = AMOUNT) String amount, @NotNull Currency currency,
            PaymentMethod method, LocalDate date, @Size(max = 200) String note) {}
    public record ChargeInput(@NotNull @Pattern(regexp = AMOUNT) String amount, @NotNull Currency currency,
            LocalDate date, @Size(max = 200) String note) {}
    /** Money handed back. The reason is required: it is what the account statement shows for the entry. */
    public record RefundInput(@NotNull @Pattern(regexp = AMOUNT) String amount, @NotNull Currency currency,
            LocalDate date, @NotBlank @Size(max = 200) String reason) {}
    public record ReversalInput(@Size(max = 200) String reason) {}
    public record Entry(String id, Kind kind, String amount, Currency currency, LocalDate date, PaymentMethod method,
            String visitId, String reversesId, boolean reversed, String note, Instant createdAt) {}
    public record Balance(Currency currency, String amount) {}

    private record Fingerprint(String patient, String kind, String amount, Currency currency, PaymentMethod method, LocalDate date,
            String note) {}
    private record Existing(Entry entry, String hash) {}

    private static final String SELECT = """
            SELECT e.id, e.kind, e.amount, e.currency, e.entry_date, e.method, e.visit_id, e.reverses_id, e.note,
                   e.created_at, e.request_hash,
                   EXISTS (SELECT 1 FROM ledger_entries r WHERE r.reverses_id = e.id) AS reversed
            FROM ledger_entries e
            """;
    private static final RowMapper<Entry> MAPPER = (rs, row) -> new Entry(rs.getString("id"),
            Kind.valueOf(rs.getString("kind")), rs.getBigDecimal("amount").toPlainString(),
            Currency.valueOf(rs.getString("currency")), rs.getObject("entry_date", LocalDate.class),
            rs.getString("method") == null ? null : PaymentMethod.valueOf(rs.getString("method")),
            rs.getString("visit_id"), rs.getString("reverses_id"), rs.getBoolean("reversed"), rs.getString("note"),
            rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC));

    private final JdbcClient jdbc;
    private final PatientService patients;
    private final AuditService audit;
    private final ObjectMapper json;

    private final SyncLog sync;

    public LedgerService(JdbcClient jdbc, PatientService patients, AuditService audit, ObjectMapper json,
            SyncLog sync) {
        this.sync = sync;
        this.jdbc = jdbc;
        this.patients = patients;
        this.audit = audit;
        this.json = json;
    }

    @Transactional
    public Entry recordPayment(Actor actor, UUID patient, UUID key, PaymentInput input) {
        actor.require(Permission.FINANCE_WRITE);
        PaymentMethod method = input.method() == null ? PaymentMethod.CASH : input.method();
        return add(actor, patient, key, null, Kind.PAYMENT, input.amount(), input.currency(), method, input.date(),
                input.note(), null, AuditService.Action.PAYMENT_RECORDED);
    }

    @Transactional
    public Entry addCharge(Actor actor, UUID patient, UUID key, ChargeInput input) {
        actor.require(Permission.FINANCE_WRITE);
        return add(actor, patient, key, null, Kind.CHARGE, input.amount(), input.currency(), null, input.date(),
                input.note(), null, AuditService.Action.CHARGE_ADDED);
    }

    /**
     * Money handed back to the patient, in cash (D95). It has its own key, FINANCE_REFUND, so recording payments
     * does not by itself allow paying money out.
     */
    @Transactional
    public Entry refund(Actor actor, UUID patient, UUID key, RefundInput input) {
        actor.require(Permission.FINANCE_REFUND);
        return add(actor, patient, key, null, Kind.REFUND, input.amount(), input.currency(), PaymentMethod.CASH,
                input.date(), input.reason(), null, AuditService.Action.REFUND_PAID);
    }

    /** The fee of a visit, added in the visit's own transaction. */
    @Transactional(propagation = Propagation.MANDATORY)
    public void chargeVisit(Actor actor, UUID patient, String visitId, UUID entryId, Money fee, Instant occurredAt) {
        actor.require(Permission.FINANCE_WRITE);
        LocalDate date = occurredAt.atZone(ZoneId.of(actor.clinic().timezone())).toLocalDate();
        add(actor, patient, null, entryId, Kind.CHARGE, fee.amount(), fee.currency(), null, date, null, visitId,
                AuditService.Action.CHARGE_ADDED);
    }

    private Entry add(Actor actor, UUID patient, UUID key, UUID entryId, Kind kind, String amountText,
            Currency currency, PaymentMethod method, LocalDate date, String note, String visitId,
            AuditService.Action action) {
        String clinic = actor.clinicId();
        patients.requireExists(clinic, patient.toString());
        BigDecimal amount = amount(amountText);
        LocalDate today = LocalDate.now(ZoneId.of(actor.clinic().timezone()));
        LocalDate day = date == null ? today : date;
        if (day.isAfter(today) || day.getYear() < 2000) {
            throw ApiException.invalid("The date must be between the year 2000 and today.");
        }
        String cleanNote = note == null || note.isBlank() ? null : note.strip();
        String hash = key == null ? null : fingerprint(new Fingerprint(patient.toString(), kind.name(), amount.toPlainString(), currency,
                method, day, cleanNote));
        if (key != null) {
            var existing = jdbc.sql(SELECT + "WHERE e.clinic_id = :clinic AND e.idempotency_key = :key")
                    .param("clinic", clinic).param("key", key.toString())
                    .query((rs, row) -> new Existing(MAPPER.mapRow(rs, row), rs.getString("request_hash"))).optional();
            if (existing.isPresent()) {
                // The same key with another request must never return the first entry as if it matched.
                if (!hash.equals(existing.get().hash())) {
                    throw ApiException.conflict("IDEMPOTENCY_CONFLICT", "This key was already used for a different entry.");
                }
                return existing.get().entry();
            }
        }
        // With a key the entry's id is the key; the fee of a visit may bring its own id (OFFLINE_SYNC.md).
        String id = key != null ? key.toString() : entryId != null ? entryId.toString() : UUID.randomUUID().toString();
        try {
        jdbc.sql("""
                INSERT INTO ledger_entries (id, clinic_id, patient_id, kind, amount, currency, entry_date, method,
                    visit_id, note, idempotency_key, request_hash, created_at, created_by)
                VALUES (:id, :clinic, :patient, :kind, :amount, :currency, :day, :method, :visit, :note, :key, :hash,
                    :at, :by)
                """)
                .param("id", id).param("clinic", clinic).param("patient", patient.toString())
                .param("kind", kind.name()).param("amount", amount).param("currency", currency.name())
                .param("day", day).param("method", method == null ? null : method.name()).param("visit", visitId)
                .param("note", cleanNote).param("key", key == null ? null : key.toString()).param("hash", hash)
                .param("at", LocalDateTime.now(ZoneOffset.UTC)).param("by", actor.accountId()).update();
        } catch (DuplicateKeyException taken) {
            throw Fingerprints.idInUse();
        }
        sync.record(actor, SyncLog.Kind.LEDGER_ENTRY, id);
        audit.record(actor, action, id, 0);
        return get(clinic, patient, id);
    }

    /** Copies the entry with today's date and a reason; the original stays, and the balance nets to zero. */
    @Transactional
    public Entry reverse(Actor actor, UUID patient, UUID entryId, UUID key, ReversalInput input) {
        actor.require(Permission.FINANCE_WRITE, Permission.FINANCE_READ);
        String clinic = actor.clinicId();
        patients.requireExists(clinic, patient.toString());
        String reason = input == null || input.reason() == null || input.reason().isBlank() ? null : input.reason().strip();
        if (key != null) {
            // The same reversal sent again returns the stored one, before "already reversed" is looked at.
            var sent = jdbc.sql(SELECT + "WHERE e.clinic_id = :clinic AND e.id = :id")
                    .param("clinic", clinic).param("id", key.toString()).query(MAPPER).optional();
            if (sent.isPresent()) {
                Entry stored = sent.get();
                boolean same = entryId.toString().equals(stored.reversesId())
                        && java.util.Objects.equals(reason, stored.note());
                if (!same) throw Fingerprints.idInUse();
                return stored;
            }
        }
        Entry original = jdbc.sql(SELECT + "WHERE e.clinic_id = :clinic AND e.patient_id = :patient AND e.id = :id FOR UPDATE")
                .param("clinic", clinic).param("patient", patient.toString()).param("id", entryId.toString())
                .query(MAPPER).optional().orElseThrow(ApiException::notFound);
        if (original.reversesId() != null) throw ApiException.invalid("A reversal cannot be reversed.");
        // Undoing a refund changes money paid out, so it needs the refund key too.
        if (original.kind() == Kind.REFUND) actor.require(Permission.FINANCE_REFUND);
        if (original.reversed()) throw ApiException.conflict("ALREADY_REVERSED", "This entry was already reversed.");
        String id = key == null ? UUID.randomUUID().toString() : key.toString();
        try {
        jdbc.sql("""
                INSERT INTO ledger_entries (id, clinic_id, patient_id, kind, amount, currency, entry_date, method,
                    reverses_id, note, created_at, created_by)
                VALUES (:id, :clinic, :patient, :kind, :amount, :currency, :day, :method, :reverses, :note, :at, :by)
                """)
                .param("id", id).param("clinic", clinic).param("patient", patient.toString())
                .param("kind", original.kind().name()).param("amount", new BigDecimal(original.amount()))
                .param("currency", original.currency().name())
                .param("day", LocalDate.now(ZoneId.of(actor.clinic().timezone())))
                .param("method", original.method() == null ? null : original.method().name())
                .param("reverses", original.id()).param("note", reason)
                .param("at", LocalDateTime.now(ZoneOffset.UTC)).param("by", actor.accountId()).update();
        } catch (DuplicateKeyException taken) {
            throw Fingerprints.idInUse();
        }
        // The original changes too: it is now reversed.
        sync.record(actor, SyncLog.Kind.LEDGER_ENTRY, id);
        sync.record(actor, SyncLog.Kind.LEDGER_ENTRY, original.id());
        audit.record(actor, AuditService.Action.LEDGER_ENTRY_REVERSED, id, 0);
        return get(clinic, patient, id);
    }

    @Transactional(readOnly = true)
    public List<Entry> entries(Actor actor, UUID patient, int page, int size) {
        actor.require(Permission.FINANCE_READ);
        String clinic = actor.clinicId();
        patients.requireExists(clinic, patient.toString());
        return jdbc.sql(SELECT + "WHERE e.clinic_id = :clinic AND e.patient_id = :patient "
                        + "ORDER BY e.created_at DESC, e.id DESC LIMIT :size OFFSET :offset")
                .param("clinic", clinic).param("patient", patient.toString())
                .param("size", size).param("offset", (long) page * size).query(MAPPER).list();
    }

    /** Owed minus paid, per currency; a reversal counts against the entry it reverses. Positive means the patient owes. */
    @Override
    @Transactional(readOnly = true)
    public List<Balance> balance(Actor actor, UUID patient) {
        actor.require(Permission.FINANCE_READ);
        String clinic = actor.clinicId();
        patients.requireExists(clinic, patient.toString());
        var totals = new EnumMap<Currency, BigDecimal>(Currency.class);
        for (Currency currency : Currency.values()) totals.put(currency, BigDecimal.ZERO.setScale(2));
        jdbc.sql("""
                SELECT currency, SUM(""" + SIGNED + """
                 ) AS total
                FROM ledger_entries WHERE clinic_id = :clinic AND patient_id = :patient GROUP BY currency
                """).param("clinic", clinic).param("patient", patient.toString())
                .query((rs, row) -> {
                    totals.put(Currency.valueOf(rs.getString("currency")), rs.getBigDecimal("total").setScale(2));
                    return null;
                }).list();
        var balances = new ArrayList<Balance>();
        totals.forEach((currency, total) -> balances.add(new Balance(currency, total.toPlainString())));
        return balances;
    }

    /**
     * Who owes the clinic, or whom the clinic owes, largest first (D95). A patient with a balance in both
     * currencies appears once per currency; nothing is converted. Needs the money key and the patient key,
     * because it names patients.
     */
    @Transactional(readOnly = true)
    public Outstanding outstanding(Actor actor, Side side, Currency currency, int page, int size) {
        actor.require(Permission.FINANCE_READ, Permission.PATIENTS_READ);
        String clinic = actor.clinicId();
        String grouped = "SELECT patient_id, currency, SUM(" + SIGNED + ") AS total, MAX(entry_date) AS last_entry "
                + "FROM ledger_entries WHERE clinic_id = :clinic GROUP BY patient_id, currency HAVING "
                + (side == Side.OWES ? "total > 0" : "total < 0");
        var totals = new EnumMap<Currency, BigDecimal>(Currency.class);
        for (Currency each : Currency.values()) totals.put(each, BigDecimal.ZERO.setScale(2));
        jdbc.sql("SELECT t.currency, SUM(t.total) AS total FROM (" + grouped + ") t GROUP BY t.currency")
                .param("clinic", clinic)
                .query((rs, row) -> {
                    totals.put(Currency.valueOf(rs.getString("currency")), rs.getBigDecimal("total").setScale(2));
                    return null;
                }).list();
        var sums = new ArrayList<Balance>();
        totals.forEach((each, total) -> sums.add(new Balance(each, total.toPlainString())));
        var rows = jdbc.sql("SELECT p.id, p.name, p.phone, t.currency, t.total, t.last_entry FROM (" + grouped + ") t "
                        + "JOIN patients p ON p.clinic_id = :clinic AND p.id = t.patient_id "
                        + (currency == null ? "" : "WHERE t.currency = :currency ")
                        + "ORDER BY ABS(t.total) DESC, p.id, t.currency LIMIT :size OFFSET :offset")
                .param("clinic", clinic).param("size", size).param("offset", (long) page * size);
        if (currency != null) rows = rows.param("currency", currency.name());
        return new Outstanding(sums, rows.query((rs, row) -> new PatientBalance(rs.getString("id"),
                rs.getString("name"), rs.getString("phone"), Currency.valueOf(rs.getString("currency")),
                rs.getBigDecimal("total").setScale(2).toPlainString(), rs.getObject("last_entry", LocalDate.class)))
                .list());
    }

    /** Payments received on the clinic-local days from..to, less refunds handed back, net of reversals, per currency. */
    @Transactional(readOnly = true)
    public List<Balance> collected(Actor actor, LocalDate from, LocalDate to) {
        actor.require(Permission.FINANCE_READ);
        String clinic = actor.clinicId();
        var totals = new EnumMap<Currency, BigDecimal>(Currency.class);
        for (Currency currency : Currency.values()) totals.put(currency, BigDecimal.ZERO.setScale(2));
        jdbc.sql("""
                SELECT currency, SUM(CASE WHEN kind = 'PAYMENT' THEN 1 ELSE -1 END
                                   * CASE WHEN reverses_id IS NULL THEN 1 ELSE -1 END * amount) AS total
                FROM ledger_entries
                WHERE clinic_id = :clinic AND kind IN ('PAYMENT', 'REFUND') AND entry_date BETWEEN :from AND :to
                GROUP BY currency
                """).param("clinic", clinic).param("from", from).param("to", to)
                .query((rs, row) -> {
                    totals.put(Currency.valueOf(rs.getString("currency")), rs.getBigDecimal("total").setScale(2));
                    return null;
                }).list();
        var result = new ArrayList<Balance>();
        totals.forEach((currency, total) -> result.add(new Balance(currency, total.toPlainString())));
        return result;
    }

    /** The entries behind {@link #collected}, the latest day first. Needs the patient key too, because it names patients. */
    @Transactional(readOnly = true)
    public List<Received> received(Actor actor, LocalDate from, LocalDate to, int page, int size) {
        actor.require(Permission.FINANCE_READ, Permission.PATIENTS_READ);
        if (from.getYear() < 2000 || to.getYear() > 9998 || from.isAfter(to)
                || java.time.temporal.ChronoUnit.DAYS.between(from, to) >= 366) {
            throw ApiException.invalid("Choose a valid date range of at most 366 days.");
        }
        return jdbc.sql("""
                SELECT e.id, e.patient_id, p.name, e.kind, e.amount, e.currency, e.entry_date, e.method, e.reverses_id,
                       e.created_at, EXISTS (SELECT 1 FROM ledger_entries r WHERE r.reverses_id = e.id) AS reversed
                FROM ledger_entries e JOIN patients p ON p.clinic_id = e.clinic_id AND p.id = e.patient_id
                WHERE e.clinic_id = :clinic AND e.kind IN ('PAYMENT', 'REFUND') AND e.entry_date BETWEEN :from AND :to
                ORDER BY e.entry_date DESC, e.created_at DESC, e.id DESC LIMIT :size OFFSET :offset
                """).param("clinic", actor.clinicId()).param("from", from).param("to", to)
                .param("size", size).param("offset", (long) page * size)
                .query((rs, row) -> new Received(rs.getString("id"), rs.getString("patient_id"), rs.getString("name"),
                        Kind.valueOf(rs.getString("kind")), rs.getBigDecimal("amount").toPlainString(),
                        Currency.valueOf(rs.getString("currency")), rs.getObject("entry_date", LocalDate.class),
                        rs.getString("method") == null ? null : PaymentMethod.valueOf(rs.getString("method")),
                        rs.getString("reverses_id") != null, rs.getBoolean("reversed"),
                        rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC))).list();
    }

    private Entry get(String clinic, UUID patient, String id) {
        return jdbc.sql(SELECT + "WHERE e.clinic_id = :clinic AND e.patient_id = :patient AND e.id = :id")
                .param("clinic", clinic).param("patient", patient.toString()).param("id", id)
                .query(MAPPER).optional().orElseThrow(ApiException::notFound);
    }

    /** A positive amount with at most two decimals; the pattern on the input already limits the digits. */
    public static BigDecimal amount(String text) {
        BigDecimal amount = new BigDecimal(text);
        amount = amount.scale() < 2 ? amount.setScale(2) : amount;
        if (amount.signum() <= 0) throw ApiException.invalid("The amount must be more than zero.");
        return amount;
    }

    private String fingerprint(Fingerprint value) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(json.writeValueAsBytes(value)));
        } catch (NoSuchAlgorithmException | JacksonException failure) {
            throw new IllegalStateException("Unable to fingerprint the entry.", failure);
        }
    }
}
