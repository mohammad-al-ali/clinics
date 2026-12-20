package com.clinics.admin;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import com.fasterxml.jackson.annotation.JsonInclude;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.identity.PasswordService;
import com.clinics.identity.RegistrationService;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.LicenseStatus;
import com.clinics.licensing.PlatformSettings;
import com.clinics.licensing.Subscriptions;
import com.clinics.shared.ApiException;

/**
 * What the administrator does with clinics (docs/PLATFORM_READINESS.md, P3b): lists them, creates one with its doctor,
 * and sets its licence. Only who the clinic is and what its licence says leaves here; no patient, appointment, visit,
 * or money record is read. Every write goes into the administrator's chained audit in the same transaction.
 */
@Service
public class AdminClinics {
    /** The most clinics one list answers. There is no paging yet; the owner's clinics are far fewer. */
    static final int MAX_LISTED = 500;
    static final int MAX_EVENTS = 50;

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Doctor(String name, String email, String phone) {}

    /** {@code effective} is what applies now; {@code stored} is what the administrator last set. */
    public record License(LicenseService.Effective effective, LicenseService.Stored stored) {}

    /**
     * {@code createdAt} is absent for a clinic from before it was recorded; {@code selfRegistered} tells who made it.
     * {@code daysLeft} is the whole days, rounded up, until a usable clinic's trial or paid period ends; it is absent
     * when the licence has no end date or the clinic may not work.
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Clinic(String id, String name, String timezone, Doctor doctor, int activeMembers, License license,
                         Instant createdAt, boolean selfRegistered, Long daysLeft) {}

    /** {@code payments} are the clinic's activations, newest first; {@code codes} are its codes not yet entered. */
    public record Details(Clinic clinic, List<LicenseService.Event> events, List<Subscriptions.Payment> payments,
                          List<Subscriptions.PendingCode> codes) {}

    public record NewClinic(String clinicName, String timezone, String doctorName, String email, String phone, String pin,
                            LicenseService.Change license) {
        @Override
        public String toString() {
            return "NewClinic[]";
        }
    }

    private record Row(String id, String name, String timezone, String doctorName, String email, String phone, int members,
                       Instant createdAt, boolean selfRegistered) {}

    private static final String SELECT = """
            SELECT c.id, c.name, c.timezone, c.created_at, c.registered_address IS NOT NULL AS self_registered,
                   a.display_name, a.email, a.phone,
                   (SELECT COUNT(*) FROM clinic_memberships m WHERE m.clinic_id = c.id AND m.status = 'ACTIVE') AS members
            FROM clinics c JOIN accounts a ON a.id = c.doctor_id
            """;

    private final JdbcClient jdbc;
    private final LicenseService licenses;
    private final RegistrationService registrations;
    private final AdminAuditLog audit;
    private final Subscriptions subscriptions;
    private final PasswordService passwords;
    private final PlatformSettings settings;

    public AdminClinics(JdbcClient jdbc, LicenseService licenses, RegistrationService registrations, AdminAuditLog audit,
                        Subscriptions subscriptions, PasswordService passwords, PlatformSettings settings) {
        this.settings = settings;
        this.subscriptions = subscriptions;
        this.passwords = passwords;
        this.jdbc = jdbc;
        this.licenses = licenses;
        this.registrations = registrations;
        this.audit = audit;
    }

    /** By name. */
    @Transactional(readOnly = true)
    public List<Clinic> list() {
        Map<String, LicenseService.Stored> stored = licenses.storedAll();
        Instant now = Instant.now();
        int graceDays = settings.get().expiredReadOnlyDays();
        return jdbc.sql(SELECT + "ORDER BY c.name, c.id LIMIT :limit").param("limit", MAX_LISTED)
                .query(AdminClinics::row).list().stream().map(row -> clinic(row, stored.get(row.id()), now, graceDays)).toList();
    }

    @Transactional(readOnly = true)
    public Details get(String clinicId) {
        return new Details(one(clinicId), licenses.history(clinicId, MAX_EVENTS), subscriptions.payments(clinicId, MAX_EVENTS),
                subscriptions.pendingCodes(clinicId));
    }

    /**
     * Creates the clinic, its doctor's account, and its licence together. The doctor's first PIN is the one given
     * here; the doctor changes it after signing in. This is the only way a clinic comes to exist while public
     * registration is closed (D48).
     */
    @Transactional
    public Details create(AdminSessions.Principal admin, NewClinic request) {
        LicenseService.Change license = checked(request.license());
        if (license.status() != LicenseStatus.TRIAL && license.status() != LicenseStatus.ACTIVE) {
            throw ApiException.invalid("A new clinic starts as TRIAL or ACTIVE.");
        }
        var created = registrations.register(new RegistrationService.Registration(request.email(), request.phone(),
                request.pin(), request.clinicName(), request.timezone(), request.doctorName()), license, admin.adminId());
        String clinicId = created.clinic().id();
        audit.record(admin.adminId(), AdminAuditLog.Action.CLINIC_CREATED, "clinic", clinicId, describe(null, license));
        return get(clinicId);
    }

    /**
     * Sets the clinic's licence. It applies to the clinic's very next request, since the licence is read on each one.
     * Revoking needs the second factor proven in the last five minutes. No data is deleted by any status. Stopping a
     * clinic (SUSPENDED, EXPIRED, REVOKED) also cancels its unused activation codes, so an old code cannot start it again.
     */
    @Transactional
    public Details changeLicense(AdminSessions.Principal admin, String clinicId, LicenseService.Change requested) {
        LicenseService.Change change = checked(requested);
        Clinic before = one(clinicId);
        LicenseStatus from = before.license().stored() == null ? null : before.license().stored().status();
        // Revoking, and lifting a revocation, are the two moves that take or give back a clinic wholesale: same proof for both.
        if (change.status() == LicenseStatus.REVOKED || from == LicenseStatus.REVOKED) AdminSessions.requireRecentSecondFactor(admin);
        licenses.apply(clinicId, change, admin.adminId());
        audit.record(admin.adminId(), AdminAuditLog.Action.LICENSE_CHANGED, "clinic", clinicId, describe(from, change));
        if (change.status() != LicenseStatus.TRIAL && change.status() != LicenseStatus.ACTIVE) {
            int cancelled = subscriptions.cancelCodes(clinicId);
            if (cancelled > 0) {
                audit.record(admin.adminId(), AdminAuditLog.Action.ACTIVATION_CODE_CANCELLED, "clinic", clinicId,
                        cancelled + " unused code(s) cancelled because the clinic was stopped");
            }
        }
        return get(clinicId);
    }

    /**
     * Whoever gives a revoked clinic its use back, by activating it or by making it a code to enter, proves the second
     * factor first, exactly as revoking does; otherwise a stolen administrator token could undo a revocation quietly.
     */
    @Transactional(readOnly = true)
    public void requireStepUpToLift(AdminSessions.Principal admin, String clinicId) {
        LicenseService.Stored stored = licenses.stored(clinicId).orElse(null);
        if (stored != null && stored.status() == LicenseStatus.REVOKED) AdminSessions.requireRecentSecondFactor(admin);
    }

    /**
     * Adds days to a clinic's trial or paid period without recording a payment: a gift, or more time to try. The
     * days are added to the end date when it is still ahead, otherwise to now, so a trial or a period that ran out
     * starts again for that long. A suspended, expired-by-hand, or revoked clinic is not extended: lift that first.
     */
    @Transactional
    public Details extend(AdminSessions.Principal admin, String clinicId, Integer days, String reason) {
        if (days == null || days < 1 || days > 3660) throw ApiException.invalid("Extend by 1 to 3660 days.");
        Clinic before = one(clinicId);
        LicenseService.Stored stored = before.license().stored();
        if (stored == null || (stored.status() != LicenseStatus.TRIAL && stored.status() != LicenseStatus.ACTIVE)) {
            throw ApiException.invalid("Only a trial or an active licence can be extended.");
        }
        Instant now = Instant.now();
        Instant end = stored.status() == LicenseStatus.TRIAL ? stored.trialEndsAt() : stored.validUntil();
        if (end == null) throw ApiException.invalid("This licence has no end date to extend.");
        Instant next = (end.isAfter(now) ? end : now).plus(java.time.Duration.ofDays(days));
        String why = blankToNull(reason);
        LicenseService.Change change = checked(new LicenseService.Change(stored.status(), stored.plan(),
                stored.status() == LicenseStatus.TRIAL ? next : null, stored.status() == LicenseStatus.TRIAL ? null : next,
                stored.enforcement(), "extended " + days + " days" + (why == null ? "" : "; " + why)));
        licenses.apply(clinicId, change, admin.adminId());
        audit.record(admin.adminId(), AdminAuditLog.Action.LICENSE_CHANGED, "clinic", clinicId, describe(stored.status(), change));
        return get(clinicId);
    }

    /**
     * Gives the clinic's doctor a new PIN when he forgot his. Whoever sets a PIN could sign in as that doctor, so this
     * needs the second factor proven in the last five minutes and is written to the audit, without the PIN. The
     * doctor's open sessions end, and he should change the PIN after signing in.
     */
    @Transactional
    public void resetDoctorPin(AdminSessions.Principal admin, String clinicId, String pin) {
        AdminSessions.requireRecentSecondFactor(admin);
        one(clinicId);
        passwords.resetDoctorPin(clinicId, pin);
        audit.record(admin.adminId(), AdminAuditLog.Action.DOCTOR_PIN_RESET, "clinic", clinicId, null);
    }

    private Clinic one(String clinicId) {
        Row row = jdbc.sql(SELECT + "WHERE c.id = :id").param("id", clinicId).query(AdminClinics::row).optional()
                .orElseThrow(ApiException::notFound);
        return clinic(row, licenses.stored(clinicId).orElse(null), Instant.now(), settings.get().expiredReadOnlyDays());
    }

    /** A date that sets when a trial or a licence ends must still be ahead; to end one now, choose EXPIRED or SUSPENDED. */
    private static LicenseService.Change checked(LicenseService.Change change) {
        if (change == null || change.status() == null) throw ApiException.invalid("A licence status is required.");
        Instant now = Instant.now();
        if (change.status() == LicenseStatus.TRIAL) {
            if (change.trialEndsAt() == null) throw ApiException.invalid("A trial needs an end date.");
            if (!change.trialEndsAt().isAfter(now)) throw ApiException.invalid("The trial's end date must be in the future.");
        }
        if (change.status() == LicenseStatus.ACTIVE && change.validUntil() != null && !change.validUntil().isAfter(now)) {
            throw ApiException.invalid("An active licence's end date must be in the future.");
        }
        String plan = blankToNull(change.plan());
        if (plan != null && !plan.matches("[A-Za-z0-9_-]{1,40}")) {
            throw ApiException.invalid("A plan is up to 40 letters, digits, dashes, or underscores.");
        }
        String reason = blankToNull(change.reason());
        if (reason != null && reason.length() > 200) throw ApiException.invalid("A reason is at most 200 characters.");
        return new LicenseService.Change(change.status(), plan, change.trialEndsAt(), change.validUntil(),
                change.enforcement(), reason);
    }

    /** Short metadata for the audit: the statuses, the date, the override, and the administrator's own reason. */
    private static String describe(LicenseStatus from, LicenseService.Change change) {
        var text = new StringBuilder(from == null ? "" : from.name() + " > ").append(change.status().name());
        Instant end = change.status() == LicenseStatus.TRIAL ? change.trialEndsAt() : change.validUntil();
        if (end != null) text.append("; until ").append(end);
        if (change.enforcement() != null) text.append("; ").append(change.enforcement().name());
        if (change.plan() != null) text.append("; plan ").append(change.plan());
        if (change.reason() != null) text.append("; ").append(change.reason());
        return text.toString();
    }

    private static Clinic clinic(Row row, LicenseService.Stored stored, Instant now, int expiredReadOnlyDays) {
        LicenseService.Effective effective = LicenseService.effective(stored, now, expiredReadOnlyDays);
        Long daysLeft = effective.usable() && effective.endsAt() != null
                ? Math.max(0, Math.ceilDiv(java.time.Duration.between(now, effective.endsAt()).toSeconds(), 86_400L)) : null;
        return new Clinic(row.id(), row.name(), row.timezone(), new Doctor(row.doctorName(), row.email(), row.phone()),
                row.members(), new License(effective, stored), row.createdAt(), row.selfRegistered(), daysLeft);
    }

    private static Row row(java.sql.ResultSet rs, int index) throws java.sql.SQLException {
        return new Row(rs.getString("id"), rs.getString("name"), rs.getString("timezone"), rs.getString("display_name"),
                rs.getString("email"), rs.getString("phone"), rs.getInt("members"),
                rs.getObject("created_at", LocalDateTime.class) == null ? null
                        : rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC),
                rs.getBoolean("self_registered"));
    }

    private static String blankToNull(String value) {
        return value == null || value.isBlank() ? null : value.strip();
    }
}
