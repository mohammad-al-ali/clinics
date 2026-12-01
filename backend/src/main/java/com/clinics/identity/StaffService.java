package com.clinics.identity;

import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.EnumSet;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.audit.AuditService;
import com.clinics.shared.ApiException;

/**
 * Adds a secretary to the caller's clinic and edits what that person may do (docs/STAFF_ACCESS.md);
 * {@link StaffController} exposes it. Every operation needs STAFF_MANAGE and stays inside the
 * caller's clinic. STAFF_MANAGE itself is never handed out: only the clinic's doctor holds it.
 * Nothing here is deleted: disabling a member is the removal, and the account and its audit trail
 * stay.
 */
@Service
public class StaffService {
    static final int JOB_TITLE_MAX = 80;

    private final JdbcClient jdbc;
    private final Accounts accounts;
    private final AuditService audit;

    public StaffService(JdbcClient jdbc, Accounts accounts, AuditService audit) {
        this.jdbc = jdbc;
        this.accounts = accounts;
        this.audit = audit;
    }

    /**
     * {@code jobTitle} is free text such as «ممرضة», or null. {@code permissions} null means the
     * role's preset. The password is a temporary one the doctor chose; it is kept out of
     * {@link #toString()} so a log line never carries it.
     */
    public record NewMember(String email, String password, Role role, String jobTitle, boolean treatsPatients,
                            Set<Permission> permissions) {
        public NewMember(String email, String password, Role role, String jobTitle, boolean treatsPatients) {
            this(email, password, role, jobTitle, treatsPatients, null);
        }

        @Override
        public String toString() {
            return "NewMember[role=" + role + "]";
        }
    }

    /**
     * What to change on a member; a null field stays as it is. {@code changesJobTitle} tells an
     * absent title from one to clear (a null or blank {@code jobTitle} then clears it).
     */
    public record Update(boolean changesJobTitle, String jobTitle, Set<Permission> permissions, Boolean active) {}

    /** {@code permissions} are the keys held now; for the clinic's doctor, all of them. */
    public record Member(String id, String accountId, String email, Role role, String jobTitle,
                         boolean treatsPatients, boolean active, Set<Permission> permissions, boolean clinicDoctor) {}

    private record Row(String id, String accountId, String email, String role, String jobTitle,
                       boolean treatsPatients, String status) {}

    private record Key(String membershipId, String permission) {}

    /** Every member of the caller's clinic, the clinic's doctor first, disabled members included. */
    @Transactional(readOnly = true)
    public List<Member> list(Actor actor) {
        actor.require(Permission.STAFF_MANAGE);
        List<Row> rows = jdbc.sql("""
                SELECT m.id, m.account_id, a.email, m.role, m.job_title, m.treats_patients, m.status
                FROM clinic_memberships m JOIN accounts a ON a.id = m.account_id
                WHERE m.clinic_id = :clinic
                ORDER BY (m.account_id = :doctor) DESC, m.created_at, m.id
                """)
                .param("clinic", actor.clinicId()).param("doctor", actor.clinic().doctorId()).query(Row.class).list();
        Map<String, Set<Permission>> stored = new HashMap<>();
        jdbc.sql("SELECT membership_id, permission FROM membership_permissions WHERE clinic_id = :clinic")
                .param("clinic", actor.clinicId()).query(Key.class).list()
                .forEach(key -> Permission.stored(key.permission()).ifPresent(permission ->
                        stored.computeIfAbsent(key.membershipId(), id -> EnumSet.noneOf(Permission.class)).add(permission)));
        var members = new ArrayList<Member>();
        for (Row row : rows) {
            members.add(member(actor, row, stored.getOrDefault(row.id(), EnumSet.noneOf(Permission.class))));
        }
        return members;
    }

    /**
     * Creates the person's account and a membership that starts with the given permissions, or the
     * role's preset. Only a SECRETARY can be added for now: the clinic's doctor is created with the
     * clinic, and further doctors come with a later increment. The email must be new, since an
     * account holds one membership for now; a taken email answers 409 EMAIL_TAKEN whoever holds it.
     */
    @Transactional
    public Member addMember(Actor actor, NewMember input) {
        actor.require(Permission.STAFF_MANAGE);
        if (input.role() != Role.SECRETARY) throw ApiException.invalid("Only a secretary can be added.");
        String title = title(input.jobTitle());
        Set<Permission> permissions = grantable(actor, input.permissions() == null ? input.role().preset() : input.permissions());
        Accounts.Created account;
        try {
            account = accounts.create(input.email(), input.password());
        } catch (DuplicateKeyException taken) {
            throw ApiException.conflict("EMAIL_TAKEN", "This email already has an account.");
        }
        String id = UUID.randomUUID().toString();
        jdbc.sql("""
                INSERT INTO clinic_memberships (id, clinic_id, account_id, role, job_title, treats_patients, status,
                                                created_at)
                VALUES (:id, :clinic, :account, :role, :title, :treats, 'ACTIVE', :now)
                """)
                .param("id", id).param("clinic", actor.clinicId()).param("account", account.id())
                .param("role", input.role().name()).param("title", title).param("treats", input.treatsPatients())
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        store(actor.clinicId(), id, permissions);
        audit.record(actor, AuditService.Action.STAFF_ADDED, id, 0);
        return load(actor, id);
    }

    /**
     * Applies the changes together or none of them. Each change is audited only when it changes
     * something: the title or the keys (STAFF_UPDATED), and the status (STAFF_DISABLED or
     * STAFF_ENABLED). The member's next request already obeys them.
     */
    @Transactional
    public Member update(Actor actor, String membershipId, Update change) {
        actor.require(Permission.STAFF_MANAGE);
        Member member = editable(actor, membershipId);
        String title = change.changesJobTitle() ? title(change.jobTitle()) : member.jobTitle();
        Set<Permission> permissions = change.permissions() == null ? null : grantable(actor, change.permissions());

        boolean updated = false;
        if (!Objects.equals(title, member.jobTitle())) {
            jdbc.sql("UPDATE clinic_memberships SET job_title = :title WHERE clinic_id = :clinic AND id = :id")
                    .param("title", title).param("clinic", actor.clinicId()).param("id", member.id()).update();
            updated = true;
        }
        if (permissions != null && !permissions.equals(member.permissions())) {
            jdbc.sql("DELETE FROM membership_permissions WHERE clinic_id = :clinic AND membership_id = :id")
                    .param("clinic", actor.clinicId()).param("id", member.id()).update();
            store(actor.clinicId(), member.id(), permissions);
            updated = true;
        }
        if (updated) audit.record(actor, AuditService.Action.STAFF_UPDATED, member.id(), 0);
        if (change.active() != null && change.active() != member.active()) {
            jdbc.sql("UPDATE clinic_memberships SET status = :status WHERE clinic_id = :clinic AND id = :id")
                    .param("status", change.active() ? "ACTIVE" : "DISABLED")
                    .param("clinic", actor.clinicId()).param("id", member.id()).update();
            audit.record(actor, change.active() ? AuditService.Action.STAFF_ENABLED : AuditService.Action.STAFF_DISABLED,
                    member.id(), 0);
        }
        return load(actor, member.id());
    }

    /**
     * Replaces the keys a member holds with keys of the catalogue the caller holds, finance
     * included but never STAFF_MANAGE. The member's next request already obeys them.
     */
    @Transactional
    public Member setPermissions(Actor actor, String membershipId, Set<Permission> permissions) {
        return update(actor, membershipId, new Update(false, null, permissions, null));
    }

    /** The member can no longer sign in, and the sessions they have open stop on their next request. */
    @Transactional
    public Member disable(Actor actor, String membershipId) {
        return update(actor, membershipId, new Update(false, null, null, false));
    }

    /**
     * Sets a new temporary password for a member. The old password stops working at once, and the
     * sessions opened with it stop on their next request (see {@link SessionStamp}). The password is
     * hashed by the account store and appears nowhere else: not in the audit row, not in a message.
     */
    @Transactional
    public void setPassword(Actor actor, String membershipId, String password) {
        actor.require(Permission.STAFF_MANAGE);
        Member member = editable(actor, membershipId);
        accounts.changePassword(member.accountId(), password);
        audit.record(actor, AuditService.Action.STAFF_PASSWORD_SET, member.id(), 0);
    }

    /**
     * A member of the caller's clinic that may be changed: 404 for any other clinic's member, never
     * the clinic's doctor (409), and never the caller's own membership.
     */
    private Member editable(Actor actor, String membershipId) {
        Member member = load(actor, membershipId);
        if (member.clinicDoctor()) {
            throw new ApiException(HttpStatus.CONFLICT, "CLINIC_DOCTOR_PROTECTED",
                    "The clinic's doctor cannot be changed here.");
        }
        if (member.accountId().equals(actor.accountId())) throw ApiException.denied();
        return member;
    }

    private static String title(String requested) {
        String title = requested == null || requested.isBlank() ? null : requested.strip();
        if (title != null && title.length() > JOB_TITLE_MAX) throw ApiException.invalid("The job title is too long.");
        return title;
    }

    /**
     * Nobody hands out a key they do not hold themselves, and STAFF_MANAGE is not handed out at
     * all: the clinic's doctor is the only one who manages staff.
     */
    private static Set<Permission> grantable(Actor actor, Set<Permission> requested) {
        if (requested == null) throw ApiException.invalid("Choose the permissions.");
        if (requested.contains(Permission.STAFF_MANAGE)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "PERMISSION_NOT_GRANTABLE",
                    "This permission cannot be granted.");
        }
        if (!actor.permissions().containsAll(requested)) throw ApiException.denied();
        var granted = EnumSet.noneOf(Permission.class);
        granted.addAll(requested);
        return granted;
    }

    private void store(String clinicId, String membershipId, Set<Permission> permissions) {
        for (Permission permission : permissions) {
            jdbc.sql("INSERT INTO membership_permissions (clinic_id, membership_id, permission) VALUES (:clinic, :id, :key)")
                    .param("clinic", clinicId).param("id", membershipId).param("key", permission.name()).update();
        }
    }

    private Member load(Actor actor, String membershipId) {
        Row row = jdbc.sql("""
                SELECT m.id, m.account_id, a.email, m.role, m.job_title, m.treats_patients, m.status
                FROM clinic_memberships m JOIN accounts a ON a.id = m.account_id
                WHERE m.clinic_id = :clinic AND m.id = :id
                """)
                .param("clinic", actor.clinicId()).param("id", membershipId).query(Row.class).optional()
                .orElseThrow(ApiException::notFound);
        Set<Permission> permissions = EnumSet.noneOf(Permission.class);
        jdbc.sql("SELECT permission FROM membership_permissions WHERE clinic_id = :clinic AND membership_id = :id")
                .param("clinic", actor.clinicId()).param("id", membershipId).query(String.class).list()
                .forEach(key -> Permission.stored(key).ifPresent(permissions::add));
        return member(actor, row, permissions);
    }

    /** The clinic's doctor holds every key and stores none, so every key is what the member shows. */
    private static Member member(Actor actor, Row row, Set<Permission> stored) {
        boolean doctor = row.accountId().equals(actor.clinic().doctorId());
        return new Member(row.id(), row.accountId(), row.email(), Role.valueOf(row.role()), row.jobTitle(),
                row.treatsPatients(), row.status().equals("ACTIVE"),
                doctor ? EnumSet.allOf(Permission.class) : stored, doctor);
    }
}
