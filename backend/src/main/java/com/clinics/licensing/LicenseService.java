package com.clinics.licensing;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import java.util.function.IntSupplier;
import com.fasterxml.jackson.annotation.JsonInclude;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.shared.ApiException;

/**
 * The server's decision about whether a clinic may use the product. The stored row says what the owner
 * chose; {@link #effective} says what applies now, so a trial or a licence that has reached its date stops
 * without anyone touching the row. A change never deletes data and is recorded in {@code license_event}.
 * A clinic without a row is treated as revoked: a clinic is given its row when it is created, so a missing
 * one is a defect that must not grant use.
 */
@Service
public class LicenseService {
    private final JdbcClient jdbc;
    private final PlatformSettings settings;

    public LicenseService(JdbcClient jdbc, PlatformSettings settings) {
        this.jdbc = jdbc;
        this.settings = settings;
    }

    /**
     * What the owner sets. {@code trialEndsAt} is required for TRIAL. {@code validUntil} may be null for ACTIVE
     * (no end date). {@code enforcement} overrides the default of EXPIRED (read-only for the owner's grace days, then
     * blocked) and SUSPENDED (blocked); a revoked clinic is always blocked.
     */
    public record Change(LicenseStatus status, String plan, Instant trialEndsAt, Instant validUntil,
                         Enforcement enforcement, String reason) {}

    /**
     * What applies to a clinic now. {@code endsAt} is the date that ended or will end the current period, when there is one.
     * {@code enforcement} is null while the licence is usable. {@code blocksAt} is when an expired clinic that is still
     * read-only becomes blocked (the owner's expired-read-only days after it expired); it is absent for any other state,
     * and for a licence whose enforcement the owner chose himself, which never changes by itself.
     */
    public record Effective(LicenseStatus status, @JsonInclude(JsonInclude.Include.NON_NULL) Instant endsAt,
                            @JsonInclude(JsonInclude.Include.NON_NULL) Enforcement enforcement,
                            @JsonInclude(JsonInclude.Include.NON_NULL) Instant blocksAt) {
        public Effective(LicenseStatus status, Instant endsAt, Enforcement enforcement) {
            this(status, endsAt, enforcement, null);
        }

        public boolean usable() {
            return enforcement == null;
        }
    }

    /** {@code updatedAt} is when the owner last set the row: the start of the read-only period of an expiry with no date. */
    record Row(LicenseStatus status, Instant trialEndsAt, Instant validUntil, Enforcement enforcement, Instant updatedAt) {}

    /** The row as the owner last set it, for the administrator. What applies now is {@link #effective(Stored, Instant, int)}. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Stored(LicenseStatus status, String plan, Instant trialEndsAt, Instant validUntil, Enforcement enforcement,
                         Instant updatedAt) {}

    /** One change from the history. {@code from} is null for the clinic's first licence. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Event(LicenseStatus from, LicenseStatus to, Instant trialEndsAt, Instant validUntil, Enforcement enforcement,
                        String reason, String changedBy, Instant occurredAt) {}

    private static final String STORED = "SELECT clinic_id, status, plan, trial_ends_at, valid_until, enforcement, updated_at "
            + "FROM clinic_license";

    public Optional<Stored> stored(String clinicId) {
        return jdbc.sql(STORED + " WHERE clinic_id = :clinic").param("clinic", clinicId)
                .query((rs, row) -> stored(rs)).optional();
    }

    /** Every clinic's stored licence, by clinic id. */
    public Map<String, Stored> storedAll() {
        var all = new LinkedHashMap<String, Stored>();
        jdbc.sql(STORED).query(rs -> {
            all.put(rs.getString("clinic_id"), stored(rs));
        });
        return all;
    }

    private static Stored stored(java.sql.ResultSet rs) throws java.sql.SQLException {
        return new Stored(LicenseStatus.valueOf(rs.getString("status")), rs.getString("plan"),
                instant(rs.getObject("trial_ends_at", LocalDateTime.class)), instant(rs.getObject("valid_until", LocalDateTime.class)),
                enforcement(rs.getString("enforcement")), instant(rs.getObject("updated_at", LocalDateTime.class)));
    }

    /**
     * What a stored licence means at {@code now}; a null one (a clinic with no row) is revoked. {@code expiredReadOnlyDays}
     * is the owner's setting ({@link PlatformSettings.Settings}).
     */
    public static Effective effective(Stored stored, Instant now, int expiredReadOnlyDays) {
        return effective(Optional.ofNullable(stored).map(row -> new Row(row.status(), row.trialEndsAt(), row.validUntil(),
                row.enforcement(), row.updatedAt())), now, () -> expiredReadOnlyDays);
    }

    /** The clinic's licence changes, newest first. */
    public List<Event> history(String clinicId, int limit) {
        return jdbc.sql("""
                SELECT from_status, to_status, trial_ends_at, valid_until, enforcement, reason, changed_by, occurred_at
                FROM license_event WHERE clinic_id = :clinic ORDER BY occurred_at DESC, id DESC LIMIT :limit
                """).param("clinic", clinicId).param("limit", limit)
                .query((rs, row) -> new Event(
                        rs.getString("from_status") == null ? null : LicenseStatus.valueOf(rs.getString("from_status")),
                        LicenseStatus.valueOf(rs.getString("to_status")), instant(rs.getObject("trial_ends_at", LocalDateTime.class)),
                        instant(rs.getObject("valid_until", LocalDateTime.class)), enforcement(rs.getString("enforcement")),
                        rs.getString("reason"), rs.getString("changed_by"),
                        instant(rs.getObject("occurred_at", LocalDateTime.class)))).list();
    }

    private static Enforcement enforcement(String stored) {
        return stored == null ? null : Enforcement.valueOf(stored);
    }

    /** Computed from the stored row and the server's clock, never from the device's. */
    public Effective effective(String clinicId) {
        // The setting is read only when an expiry needs it, so a clinic that may work costs no extra query.
        return effective(row(clinicId, false), Instant.now(), () -> settings.get().expiredReadOnlyDays());
    }

    static Effective effective(Optional<Row> stored, Instant now, IntSupplier expiredReadOnlyDays) {
        if (stored.isEmpty()) return new Effective(LicenseStatus.REVOKED, null, Enforcement.BLOCK);
        Row row = stored.get();
        return switch (row.status()) {
            case TRIAL -> ended(row.trialEndsAt(), now)
                    ? expired(row.trialEndsAt(), row.trialEndsAt(), row.enforcement(), now, expiredReadOnlyDays)
                    : new Effective(LicenseStatus.TRIAL, row.trialEndsAt(), null);
            case ACTIVE -> ended(row.validUntil(), now)
                    ? expired(row.validUntil(), row.validUntil(), row.enforcement(), now, expiredReadOnlyDays)
                    : new Effective(LicenseStatus.ACTIVE, row.validUntil(), null);
            // Set by hand (or a clinic registered with no trial): without a date, it expired when the owner set it.
            case EXPIRED -> expired(row.validUntil(), row.validUntil() != null ? row.validUntil() : row.updatedAt(),
                    row.enforcement(), now, expiredReadOnlyDays);
            case SUSPENDED -> new Effective(LicenseStatus.SUSPENDED, row.validUntil(),
                    row.enforcement() != null ? row.enforcement() : Enforcement.BLOCK);
            case REVOKED -> new Effective(LicenseStatus.REVOKED, null, Enforcement.BLOCK);
        };
    }

    private static boolean ended(Instant end, Instant now) {
        return end != null && !end.isAfter(now);
    }

    /**
     * An expired clinic is read-only (D48) for the owner's number of days after {@code since}, then blocked. A licence
     * whose enforcement the owner chose himself keeps it: that choice never changes with time. With no date to count
     * from (which a stored row always has), the clinic is blocked rather than left read-only forever.
     */
    private static Effective expired(Instant endsAt, Instant since, Enforcement override, Instant now, IntSupplier days) {
        if (override != null) return new Effective(LicenseStatus.EXPIRED, endsAt, override);
        if (since == null) return new Effective(LicenseStatus.EXPIRED, endsAt, Enforcement.BLOCK);
        Instant blocksAt = since.plus(Duration.ofDays(days.getAsInt()));
        if (!now.isBefore(blocksAt)) return new Effective(LicenseStatus.EXPIRED, endsAt, Enforcement.BLOCK);
        return new Effective(LicenseStatus.EXPIRED, endsAt, Enforcement.READ_ONLY, blocksAt);
    }

    /**
     * Sets a clinic's licence, creating it if the clinic has none. {@code changedBy} is "system" or the
     * administrator, for the history. The row and its event are written together.
     */
    @Transactional
    public void apply(String clinicId, Change change, String changedBy) {
        if (change.status() == LicenseStatus.TRIAL && change.trialEndsAt() == null) {
            throw ApiException.invalid("A trial needs an end date.");
        }
        Optional<Row> before = row(clinicId, true);
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        // A trial keeps its own date; the other states keep validUntil. The unused date is cleared so one row never holds two stories.
        Instant trialEnd = change.status() == LicenseStatus.TRIAL ? change.trialEndsAt() : null;
        Instant validUntil = change.status() == LicenseStatus.TRIAL ? null : change.validUntil();
        if (before.isPresent()) {
            jdbc.sql("""
                    UPDATE clinic_license SET status = :status, plan = :plan, trial_ends_at = :trial,
                           valid_until = :until, enforcement = :enforcement, version = version + 1, updated_at = :now
                    WHERE clinic_id = :clinic
                    """).param("status", change.status().name()).param("plan", change.plan()).param("trial", utc(trialEnd))
                    .param("until", utc(validUntil)).param("enforcement", name(change.enforcement()))
                    .param("now", now).param("clinic", clinicId).update();
        } else {
            jdbc.sql("""
                    INSERT INTO clinic_license (clinic_id, status, plan, trial_ends_at, valid_until, enforcement, version, updated_at)
                    VALUES (:clinic, :status, :plan, :trial, :until, :enforcement, 0, :now)
                    """).param("clinic", clinicId).param("status", change.status().name()).param("plan", change.plan())
                    .param("trial", utc(trialEnd)).param("until", utc(validUntil))
                    .param("enforcement", name(change.enforcement())).param("now", now).update();
        }
        jdbc.sql("""
                INSERT INTO license_event (id, clinic_id, from_status, to_status, trial_ends_at, valid_until, enforcement,
                                           reason, changed_by, occurred_at)
                VALUES (:id, :clinic, :from, :to, :trial, :until, :enforcement, :reason, :by, :now)
                """).param("id", UUID.randomUUID().toString()).param("clinic", clinicId)
                .param("from", before.map(row -> row.status().name()).orElse(null)).param("to", change.status().name())
                .param("trial", utc(trialEnd)).param("until", utc(validUntil)).param("enforcement", name(change.enforcement()))
                .param("reason", change.reason()).param("by", changedBy).param("now", now).update();
    }

    private Optional<Row> row(String clinicId, boolean forUpdate) {
        return jdbc.sql("SELECT status, trial_ends_at, valid_until, enforcement, updated_at FROM clinic_license WHERE clinic_id = :clinic"
                        + (forUpdate ? " FOR UPDATE" : ""))
                .param("clinic", clinicId)
                .query((rs, row) -> new Row(LicenseStatus.valueOf(rs.getString("status")),
                        instant(rs.getObject("trial_ends_at", LocalDateTime.class)), instant(rs.getObject("valid_until", LocalDateTime.class)),
                        rs.getString("enforcement") == null ? null : Enforcement.valueOf(rs.getString("enforcement")),
                        instant(rs.getObject("updated_at", LocalDateTime.class))))
                .optional();
    }

    /** The database stores UTC wall-clock values, read without any zone conversion like the rest of the code. */
    private static Instant instant(LocalDateTime stored) {
        return stored == null ? null : stored.toInstant(ZoneOffset.UTC);
    }

    private static LocalDateTime utc(Instant instant) {
        return instant == null ? null : LocalDateTime.ofInstant(instant, ZoneOffset.UTC);
    }

    private static String name(Enforcement enforcement) {
        return enforcement == null ? null : enforcement.name();
    }
}
