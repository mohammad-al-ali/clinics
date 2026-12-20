package com.clinics.licensing;

import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.HexFormat;
import java.util.List;
import java.util.Locale;
import java.util.Optional;
import java.util.UUID;
import com.fasterxml.jackson.annotation.JsonInclude;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.finance.Currency;
import com.clinics.shared.ApiException;

/**
 * Plans and activations (D81). A plan is a length and a price. Activating a clinic on a plan makes its licence
 * ACTIVE until the end of the period and records one {@code subscription_payment} with the amount the owner took,
 * which is the plan's price unless he says otherwise. The owner activates directly, or hands the doctor a code
 * that does the same when the doctor enters it. The money itself changes hands outside the product.
 */
@Service
public class Subscriptions {
    public enum Source { DIRECT, CODE }

    public record Plan(String id, String name, int durationDays, BigDecimal price, Currency currency, boolean active) {}

    public record PlanInput(String name, Integer durationDays, BigDecimal price, Currency currency, Boolean active) {}

    /** {@code amount} and {@code currency} default to the plan's when null. */
    public record Terms(String planId, BigDecimal amount, Currency currency, String note) {}

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Payment(String id, String clinicId, String planId, String planName, BigDecimal amount, Currency currency,
                          Instant periodStart, Instant periodEnd, Source source, String note, Instant createdAt,
                          Instant voidedAt, String voidReason) {}

    /** A code not yet entered. {@code hint} is its last four characters; the code itself is not kept. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record PendingCode(String id, String hint, String planName, BigDecimal amount, Currency currency,
                              Instant createdAt, Instant expiresAt) {}

    /** The columns of a payment, in the order {@link #payment} reads them; {@code p} is the payment, {@code s} its plan. */
    public static final String PAYMENT_COLUMNS = "p.id, p.clinic_id, p.plan_id, s.name, p.amount, p.currency, p.period_start, "
            + "p.period_end, p.source, p.note, p.created_at, p.voided_at, p.void_reason";

    /** The raw code is returned once, here, and never again; the database has only its hash. */
    public record IssuedCode(String code, Instant expiresAt, Plan plan, BigDecimal amount, Currency currency) {}

    /** How long a code can be entered after it is made. */
    public static final Duration CODE_LIFE = Duration.ofDays(7);
    // No 0, O, 1, I: a code is read aloud or typed from a chat message.
    private static final String ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    private static final int CODE_LENGTH = 12;
    private static final BigDecimal MAX_AMOUNT = new BigDecimal("999999999999.99");
    private static final SecureRandom RANDOM = new SecureRandom();

    private final JdbcClient jdbc;
    private final LicenseService licenses;

    public Subscriptions(JdbcClient jdbc, LicenseService licenses) {
        this.jdbc = jdbc;
        this.licenses = licenses;
    }

    // ---- Plans ----

    /** Active ones first, then by name. */
    public List<Plan> plans() {
        return jdbc.sql("SELECT id, name, duration_days, price, currency, active FROM subscription_plan ORDER BY active DESC, name, id")
                .query(Subscriptions::plan).list();
    }

    @Transactional
    public Plan createPlan(PlanInput input) {
        Plan plan = checked(UUID.randomUUID().toString(), input);
        LocalDateTime now = now();
        jdbc.sql("""
                INSERT INTO subscription_plan (id, name, duration_days, price, currency, active, created_at, updated_at)
                VALUES (:id, :name, :days, :price, :currency, :active, :now, :now)
                """).param("id", plan.id()).param("name", plan.name()).param("days", plan.durationDays())
                .param("price", plan.price()).param("currency", plan.currency().name()).param("active", plan.active())
                .param("now", now).update();
        return plan;
    }

    /** Changes a plan for later activations. Periods already bought and amounts already recorded do not change. */
    @Transactional
    public Plan updatePlan(String id, PlanInput input) {
        Plan plan = checked(id, input);
        int changed = jdbc.sql("""
                UPDATE subscription_plan SET name = :name, duration_days = :days, price = :price, currency = :currency,
                       active = :active, updated_at = :now WHERE id = :id
                """).param("name", plan.name()).param("days", plan.durationDays()).param("price", plan.price())
                .param("currency", plan.currency().name()).param("active", plan.active()).param("now", now())
                .param("id", id).update();
        if (changed == 0) throw ApiException.notFound();
        return plan;
    }

    private static Plan checked(String id, PlanInput input) {
        String name = input.name() == null ? "" : input.name().strip();
        if (name.isEmpty() || name.length() > 80) throw ApiException.invalid("A plan needs a name of at most 80 characters.");
        if (input.durationDays() == null || input.durationDays() < 1 || input.durationDays() > 3660) {
            throw ApiException.invalid("A plan lasts 1 to 3660 days.");
        }
        if (input.currency() == null) throw ApiException.invalid("A plan's price is in SYP or USD.");
        return new Plan(id, name, input.durationDays(), amount(input.price()), input.currency(),
                input.active() == null || input.active());
    }

    // ---- Activation ----

    /**
     * Activates the clinic on the plan now. A clinic whose paid period has not ended keeps the days it has left: the
     * new period starts where the current one ends. Otherwise it starts now.
     */
    @Transactional
    public Payment activate(String clinicId, Terms terms, String adminId) {
        Plan plan = usablePlan(terms.planId());
        return activate(clinicId, plan, terms.amount() == null ? plan.price() : amount(terms.amount()),
                terms.currency() == null ? plan.currency() : terms.currency(), note(terms.note()), adminId, Source.DIRECT);
    }

    private Payment activate(String clinicId, Plan plan, BigDecimal amount, Currency currency, String note, String adminId,
                             Source source) {
        LicenseService.Stored stored = licenses.stored(clinicId).orElseThrow(ApiException::notFound);
        Instant now = Instant.now();
        boolean running = stored.status() == LicenseStatus.ACTIVE && stored.validUntil() != null && stored.validUntil().isAfter(now);
        Instant start = running ? stored.validUntil() : now;
        Instant end = start.plus(Duration.ofDays(plan.durationDays()));
        licenses.apply(clinicId, new LicenseService.Change(LicenseStatus.ACTIVE, plan.id(), null, end, null,
                (source == Source.CODE ? "activation code; " : "") + "plan " + plan.name()), adminId);
        String id = UUID.randomUUID().toString();
        LocalDateTime created = now();
        jdbc.sql("""
                INSERT INTO subscription_payment (id, clinic_id, plan_id, amount, currency, period_start, period_end, source,
                                                  admin_id, note, created_at)
                VALUES (:id, :clinic, :plan, :amount, :currency, :start, :end, :source, :admin, :note, :now)
                """).param("id", id).param("clinic", clinicId).param("plan", plan.id()).param("amount", amount)
                .param("currency", currency.name()).param("start", utc(start)).param("end", utc(end))
                .param("source", source.name()).param("admin", adminId).param("note", note).param("now", created).update();
        return new Payment(id, clinicId, plan.id(), plan.name(), amount, currency, start, end, source, note,
                created.toInstant(ZoneOffset.UTC), null, null);
    }

    /** The clinic's activations, newest first, voided ones included. */
    public List<Payment> payments(String clinicId, int limit) {
        return jdbc.sql("SELECT " + PAYMENT_COLUMNS + """
                 FROM subscription_payment p JOIN subscription_plan s ON s.id = p.plan_id
                WHERE p.clinic_id = :clinic ORDER BY p.created_at DESC, p.id LIMIT :limit
                """).param("clinic", clinicId).param("limit", limit).query(Subscriptions::payment).list();
    }

    public static Payment payment(java.sql.ResultSet rs, int index) throws java.sql.SQLException {
        return new Payment(rs.getString(1), rs.getString(2), rs.getString(3), rs.getString(4), rs.getBigDecimal(5),
                Currency.valueOf(rs.getString(6)), instant(rs.getObject(7, LocalDateTime.class)),
                instant(rs.getObject(8, LocalDateTime.class)), Source.valueOf(rs.getString(9)), rs.getString(10),
                instant(rs.getObject(11, LocalDateTime.class)), instant(rs.getObject(12, LocalDateTime.class)), rs.getString(13));
    }

    /**
     * Marks a payment recorded by mistake as void, so revenue no longer counts it. The row stays. The clinic's licence
     * is not touched: what the activation gave is taken back, when it should be, by setting the licence.
     */
    @Transactional
    public Payment voidPayment(String paymentId, String reason, String adminId) {
        String why = note(reason);
        int changed = jdbc.sql("UPDATE subscription_payment SET voided_at = :now, voided_by = :admin, void_reason = :why "
                        + "WHERE id = :id AND voided_at IS NULL")
                .param("now", now()).param("admin", adminId).param("why", why).param("id", paymentId).update();
        Payment payment = jdbc.sql("SELECT " + PAYMENT_COLUMNS
                        + " FROM subscription_payment p JOIN subscription_plan s ON s.id = p.plan_id WHERE p.id = :id")
                .param("id", paymentId).query(Subscriptions::payment).optional().orElseThrow(ApiException::notFound);
        if (changed == 0) throw ApiException.conflict("ALREADY_VOIDED", "This payment is already void.");
        return payment;
    }

    // ---- Codes ----

    /** Makes a code for this clinic only. Nothing is activated and no amount is recorded until the doctor enters it. */
    @Transactional
    public IssuedCode issueCode(String clinicId, Terms terms, String adminId) {
        Plan plan = usablePlan(terms.planId());
        if (licenses.stored(clinicId).isEmpty()) throw ApiException.notFound();
        BigDecimal amount = terms.amount() == null ? plan.price() : amount(terms.amount());
        Currency currency = terms.currency() == null ? plan.currency() : terms.currency();
        var raw = new StringBuilder();
        for (int index = 0; index < CODE_LENGTH; index++) raw.append(ALPHABET.charAt(RANDOM.nextInt(ALPHABET.length())));
        LocalDateTime now = now();
        LocalDateTime expires = now.plus(CODE_LIFE);
        jdbc.sql("""
                INSERT INTO activation_code (id, code_hash, code_hint, clinic_id, plan_id, amount, currency, note, created_by,
                                             created_at, expires_at)
                VALUES (:id, :hash, :hint, :clinic, :plan, :amount, :currency, :note, :admin, :now, :expires)
                """).param("id", UUID.randomUUID().toString()).param("hash", hash(raw.toString()))
                .param("hint", raw.substring(CODE_LENGTH - 4)).param("clinic", clinicId)
                .param("plan", plan.id()).param("amount", amount).param("currency", currency.name())
                .param("note", note(terms.note())).param("admin", adminId).param("now", now).param("expires", expires).update();
        String shown = raw.substring(0, 4) + "-" + raw.substring(4, 8) + "-" + raw.substring(8);
        return new IssuedCode(shown, expires.toInstant(ZoneOffset.UTC), plan, amount, currency);
    }

    /**
     * Activates the clinic with a code made for it. Empty when the code is unknown, made for another clinic, used,
     * cancelled, or expired; the caller answers all of those alike. The plan is the one chosen when the code was made,
     * even if it was switched off since.
     */
    @Transactional
    public Optional<Payment> redeem(String clinicId, String typed) {
        String code = typed == null ? "" : typed.toUpperCase(Locale.ROOT).replaceAll("[^A-Z0-9]", "");
        if (code.length() != CODE_LENGTH) return Optional.empty();
        record Row(String id, String planId, BigDecimal amount, String currency, String note, String admin) {}
        Optional<Row> row = jdbc.sql("""
                SELECT id, plan_id, amount, currency, note, created_by FROM activation_code
                WHERE code_hash = :hash AND clinic_id = :clinic AND used_at IS NULL AND cancelled_at IS NULL AND expires_at > :now
                FOR UPDATE
                """).param("hash", hash(code)).param("clinic", clinicId).param("now", now())
                .query((rs, n) -> new Row(rs.getString(1), rs.getString(2), rs.getBigDecimal(3), rs.getString(4), rs.getString(5),
                        rs.getString(6))).optional();
        if (row.isEmpty()) return Optional.empty();
        jdbc.sql("UPDATE activation_code SET used_at = :now WHERE id = :id").param("now", now()).param("id", row.get().id()).update();
        Plan plan = plan(row.get().planId()).orElseThrow();
        return Optional.of(activate(clinicId, plan, row.get().amount(), Currency.valueOf(row.get().currency()), row.get().note(),
                row.get().admin(), Source.CODE));
    }

    /** Cancels the clinic's unused codes, so a code made before the owner stopped a clinic cannot start it again. */
    @Transactional
    public int cancelCodes(String clinicId) {
        return jdbc.sql("UPDATE activation_code SET cancelled_at = :now WHERE clinic_id = :clinic AND used_at IS NULL AND cancelled_at IS NULL")
                .param("now", now()).param("clinic", clinicId).update();
    }

    /** The clinic's codes that can still be entered, newest first. */
    public List<PendingCode> pendingCodes(String clinicId) {
        return jdbc.sql("""
                SELECT c.id, c.code_hint, s.name, c.amount, c.currency, c.created_at, c.expires_at
                FROM activation_code c JOIN subscription_plan s ON s.id = c.plan_id
                WHERE c.clinic_id = :clinic AND c.used_at IS NULL AND c.cancelled_at IS NULL AND c.expires_at > :now
                ORDER BY c.created_at DESC, c.id
                """).param("clinic", clinicId).param("now", now())
                .query((rs, row) -> new PendingCode(rs.getString(1), rs.getString(2), rs.getString(3), rs.getBigDecimal(4),
                        Currency.valueOf(rs.getString(5)), instant(rs.getObject(6, LocalDateTime.class)),
                        instant(rs.getObject(7, LocalDateTime.class)))).list();
    }

    /** Cancels one unused code of the clinic. 404 when it is not one of them, or was used, cancelled, or has expired. */
    @Transactional
    public void cancelCode(String clinicId, String codeId) {
        int changed = jdbc.sql("UPDATE activation_code SET cancelled_at = :now WHERE id = :id AND clinic_id = :clinic "
                        + "AND used_at IS NULL AND cancelled_at IS NULL AND expires_at > :now")
                .param("now", now()).param("id", codeId).param("clinic", clinicId).update();
        if (changed == 0) throw ApiException.notFound();
    }

    // ---- helpers ----

    private Plan usablePlan(String planId) {
        Plan plan = planId == null ? null : plan(planId).orElse(null);
        if (plan == null || !plan.active()) throw ApiException.invalid("Choose an active plan.");
        return plan;
    }

    private Optional<Plan> plan(String id) {
        return jdbc.sql("SELECT id, name, duration_days, price, currency, active FROM subscription_plan WHERE id = :id")
                .param("id", id).query(Subscriptions::plan).optional();
    }

    private static Plan plan(java.sql.ResultSet rs, int index) throws java.sql.SQLException {
        return new Plan(rs.getString("id"), rs.getString("name"), rs.getInt("duration_days"), rs.getBigDecimal("price"),
                Currency.valueOf(rs.getString("currency")), rs.getBoolean("active"));
    }

    private static BigDecimal amount(BigDecimal value) {
        if (value == null || value.signum() < 0 || value.stripTrailingZeros().scale() > 2 || value.compareTo(MAX_AMOUNT) > 0) {
            throw ApiException.invalid("An amount is zero or more, with at most two decimals.");
        }
        return value.setScale(2);
    }

    private static String note(String value) {
        if (value == null || value.isBlank()) return null;
        if (value.strip().length() > 200) throw ApiException.invalid("A note is at most 200 characters.");
        return value.strip();
    }

    private static String hash(String code) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(code.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }

    private static LocalDateTime now() {
        return LocalDateTime.now(ZoneOffset.UTC);
    }

    private static LocalDateTime utc(Instant instant) {
        return LocalDateTime.ofInstant(instant, ZoneOffset.UTC);
    }

    private static Instant instant(LocalDateTime stored) {
        return stored == null ? null : stored.toInstant(ZoneOffset.UTC);
    }
}
