package com.clinics.identity;

import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.EnumSet;
import java.util.Set;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.audit.AuditService;
import com.clinics.shared.ApiException;

/**
 * Adds a secretary to the caller's clinic and edits what that person may do
 * (docs/STAFF_ACCESS.md). No HTTP route exposes it yet: the screens and endpoints are increment
 * 1.2, which will call these operations. Every operation needs STAFF_MANAGE and stays inside the
 * caller's clinic.
 */
@Service
public class StaffService {
    private final JdbcClient jdbc;
    private final Accounts accounts;
    private final AuditService audit;

    public StaffService(JdbcClient jdbc, Accounts accounts, AuditService audit) {
        this.jdbc = jdbc;
        this.accounts = accounts;
        this.audit = audit;
    }

    /** {@code jobTitle} is free text such as «ممرضة», or null. */
    public record NewMember(String email, String password, Role role, String jobTitle, boolean treatsPatients) {}

    public record Member(String id, String accountId, String email, Role role, String jobTitle,
                         boolean treatsPatients, boolean active, Set<Permission> permissions) {}

    private record Row(String id, String accountId, String email, String role, String jobTitle,
                       boolean treatsPatients, String status) {}

    /**
     * Creates the person's account and a membership that starts with the role's preset. Only a
     * SECRETARY can be added for now: the clinic's doctor is created with the clinic, and further
     * doctors come with a later increment. The email must be new, since an account holds one
     * membership for now.
     */
    @Transactional
    public Member addMember(Actor actor, NewMember input) {
        actor.require(Permission.STAFF_MANAGE);
        if (input.role() != Role.SECRETARY) throw ApiException.invalid("Only a secretary can be added.");
        String title = input.jobTitle() == null || input.jobTitle().isBlank() ? null : input.jobTitle().strip();
        if (title != null && title.length() > 80) throw ApiException.invalid("The job title is too long.");
        Set<Permission> permissions = grantable(actor, input.role().preset());
        Accounts.Created account = accounts.create(input.email(), input.password());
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
        audit.record(actor, AuditService.Action.MEMBER_ADDED, id, 0);
        return load(actor.clinicId(), id);
    }

    /**
     * Replaces the keys a member holds with any keys of the catalogue the caller holds, finance
     * included. The member's next request already obeys them.
     */
    @Transactional
    public Member setPermissions(Actor actor, String membershipId, Set<Permission> permissions) {
        actor.require(Permission.STAFF_MANAGE);
        Member member = editable(actor, membershipId);
        jdbc.sql("DELETE FROM membership_permissions WHERE clinic_id = :clinic AND membership_id = :id")
                .param("clinic", actor.clinicId()).param("id", member.id()).update();
        store(actor.clinicId(), member.id(), grantable(actor, permissions));
        audit.record(actor, AuditService.Action.MEMBER_PERMISSIONS_CHANGED, member.id(), 0);
        return load(actor.clinicId(), member.id());
    }

    /** The member can no longer sign in, and the sessions they have open stop on their next request. */
    @Transactional
    public Member disable(Actor actor, String membershipId) {
        actor.require(Permission.STAFF_MANAGE);
        Member member = editable(actor, membershipId);
        jdbc.sql("UPDATE clinic_memberships SET status = 'DISABLED' WHERE clinic_id = :clinic AND id = :id")
                .param("clinic", actor.clinicId()).param("id", member.id()).update();
        audit.record(actor, AuditService.Action.MEMBER_DISABLED, member.id(), 0);
        return load(actor.clinicId(), member.id());
    }

    /**
     * A member of the caller's clinic that may be changed: never the clinic's doctor, who cannot
     * lose a permission or be disabled, and never the caller's own membership.
     */
    private Member editable(Actor actor, String membershipId) {
        Member member = load(actor.clinicId(), membershipId);
        if (member.accountId().equals(actor.clinic().doctorId()) || member.accountId().equals(actor.accountId())) {
            throw ApiException.denied();
        }
        return member;
    }

    /** Nobody hands out a key they do not hold themselves; the clinic's doctor holds them all. */
    private static Set<Permission> grantable(Actor actor, Set<Permission> requested) {
        if (requested == null) throw ApiException.invalid("Choose the permissions.");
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

    private Member load(String clinicId, String membershipId) {
        Row row = jdbc.sql("""
                SELECT m.id, m.account_id, a.email, m.role, m.job_title, m.treats_patients, m.status
                FROM clinic_memberships m JOIN accounts a ON a.id = m.account_id
                WHERE m.clinic_id = :clinic AND m.id = :id
                """)
                .param("clinic", clinicId).param("id", membershipId).query(Row.class).optional()
                .orElseThrow(ApiException::notFound);
        Set<Permission> permissions = EnumSet.noneOf(Permission.class);
        jdbc.sql("SELECT permission FROM membership_permissions WHERE clinic_id = :clinic AND membership_id = :id")
                .param("clinic", clinicId).param("id", membershipId).query(String.class).list()
                .forEach(key -> Permission.stored(key).ifPresent(permissions::add));
        return new Member(row.id(), row.accountId(), row.email(), Role.valueOf(row.role()), row.jobTitle(),
                row.treatsPatients(), row.status().equals("ACTIVE"), permissions);
    }
}
