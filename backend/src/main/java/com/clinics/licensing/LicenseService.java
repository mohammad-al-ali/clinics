package com.clinics.licensing;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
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

    public LicenseService(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * What the owner sets. {@code trialEndsAt} is required for TRIAL. {@code validUntil} may be null for ACTIVE
     * (no end date). {@code enforcement} overrides the default of EXPIRED and SUSPENDED; a revoked clinic is always blocked.
     */
    public record Change(LicenseStatus status, String plan, Instant trialEndsAt, Instant validUntil,
                         Enforcement enforcement, String reason) {}

    /**
     * What applies to a clinic now. {@code endsAt} is the date that ended or will end the current period, when there is one.
     * {@code enforcement} is null while the licence is usable.
     */
    public record Effective(LicenseStatus status, @JsonInclude(JsonInclude.Include.NON_NULL) Instant endsAt,
                            @JsonInclude(JsonInclude.Include.NON_NULL) Enforcement enforcement) {
        public boolean usable() {
            return enforcement == null;
        }
    }

    record Row(LicenseStatus status, Instant trialEndsAt, Instant validUntil, Enforcement enforcement) {}

    /** The row as the owner last set it, for the administrator. What applies now is {@link #effective(Stored, Instant)}. */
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

    /** What a stored licence means at {@code now}; a null one (a clinic with no row) is revoked. */
    public static Effective effective(Stored stored, Instant now) {
        return effective(Optional.ofNullable(stored).map(row -> new Row(row.status(), row.trialEndsAt(), row.validUntil(),
                row.enforcement())), now);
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
        return effective(row(clinicId, false), Instant.now());
    }

    static Effective effective(Optional<Row> stored, Instant now) {
        if (stored.isEmpty()) return new Effective(LicenseStatus.REVOKED, null, Enforcement.BLOCK);
        Row row = stored.get();
        return switch (row.status()) {
            case TRIAL -> ended(row.trialEndsAt(), now)
                    ? unusable(LicenseStatus.EXPIRED, row.trialEndsAt(), row.enforcement())
                    : new Effective(LicenseStatus.TRIAL, row.trialEndsAt(), null);
            case ACTIVE -> ended(row.validUntil(), now)
                    ? unusable(LicenseStatus.EXPIRED, row.validUntil(), row.enforcement())
                    : new Effective(LicenseStatus.ACTIVE, row.validUntil(), null);
            case EXPIRED -> unusable(LicenseStatus.EXPIRED, row.validUntil(), row.enforcement());
            case SUSPENDED -> unusable(LicenseStatus.SUSPENDED, row.validUntil(), row.enforcement());
            case REVOKED -> new Effective(LicenseStatus.REVOKED, null, Enforcement.BLOCK);
        };
    }

    private static boolean ended(Instant end, Instant now) {
        return end != null && !end.isAfter(now);
    }

    /** An expired clinic is read-only (D48) and a suspended one is blocked, unless the owner chose otherwise. */
    private static Effective unusable(LicenseStatus status, Instant endsAt, Enforcement override) {
        Enforcement defaultFor = status == LicenseStatus.SUSPENDED ? Enforcement.BLOCK : Enforcement.READ_ONLY;
        return new Effective(status, endsAt, override != null ? override : defaultFor);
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
        return jdbc.sql("SELECT status, trial_ends_at, valid_until, enforcement FROM clinic_license WHERE clinic_id = :clinic"
                        + (forUpdate ? " FOR UPDATE" : ""))
                .param("clinic", clinicId)
                .query((rs, row) -> new Row(LicenseStatus.valueOf(rs.getString("status")),
                        instant(rs.getObject("trial_ends_at", LocalDateTime.class)), instant(rs.getObject("valid_until", LocalDateTime.class)),
                        rs.getString("enforcement") == null ? null : Enforcement.valueOf(rs.getString("enforcement"))))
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
