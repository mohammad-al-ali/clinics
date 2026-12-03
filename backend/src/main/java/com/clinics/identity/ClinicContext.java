package com.clinics.identity;

import java.util.EnumSet;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Component;
import org.springframework.web.context.request.RequestAttributes;
import org.springframework.web.context.request.RequestContextHolder;
import com.clinics.shared.ApiException;

/**
 * Resolves who is calling: the signed-in account, the clinic of its active membership, and the
 * permissions that membership holds. This is the only place a clinic is resolved from a session. The
 * session's principal name is the account id, whichever identifier (phone or email) the person signed in with.
 * It reads the database on every request, so a changed permission or a disabled membership takes
 * effect on the caller's next request without signing in again.
 */
@Component
public class ClinicContext {
    private static final String CACHED = ClinicContext.class.getName() + ".caller";

    private final JdbcClient jdbc;

    public ClinicContext(JdbcClient jdbc) { this.jdbc = jdbc; }

    /** {@code doctorId} is the account of the doctor the clinic belongs to, who holds every permission. */
    public record Clinic(String id, String doctorId, String name, String timezone) {}

    private record Membership(String clinicId, String doctorId, String name, String timezone, String accountId,
                              String membershipId, String role, String jobTitle) {}

    private record Cached(String accountId, Optional<Actor> actor) {}

    /** The caller, or 401 when the account has no single active membership (disabled, removed, or several). */
    public Actor current(Authentication authentication) {
        return find(authentication).orElseThrow(ApiException::unauthenticated);
    }

    /**
     * The caller of the current request, read once per request: the security filters and the
     * controller ask for the same caller.
     */
    public Optional<Actor> find(Authentication authentication) {
        if (authentication == null || !authentication.isAuthenticated() || authentication.getName() == null) {
            return Optional.empty();
        }
        String accountId = authentication.getName();
        RequestAttributes request = RequestContextHolder.getRequestAttributes();
        if (request == null) return find(accountId);
        if (request.getAttribute(CACHED, RequestAttributes.SCOPE_REQUEST) instanceof Cached cached
                && cached.accountId().equals(accountId)) {
            return cached.actor();
        }
        Optional<Actor> actor = find(accountId);
        request.setAttribute(CACHED, new Cached(accountId, actor), RequestAttributes.SCOPE_REQUEST);
        return actor;
    }

    /**
     * The account's active membership as stored now. Exactly one clinic is resolved. An account
     * with several active memberships is refused rather than placed in one of them: until the
     * caller can choose a clinic, guessing could write one clinic's records into another.
     */
    public Optional<Actor> find(String accountId) {
        List<Membership> active = jdbc.sql("""
                SELECT c.id AS clinic_id, c.doctor_id, c.name, c.timezone, a.id AS account_id,
                       m.id AS membership_id, m.role, m.job_title
                FROM accounts a
                JOIN clinic_memberships m ON m.account_id = a.id AND m.status = 'ACTIVE'
                JOIN clinics c ON c.id = m.clinic_id
                WHERE a.id = :account LIMIT 2
                """)
                .param("account", accountId).query(Membership.class).list();
        return active.size() == 1 ? Optional.of(actor(active.get(0))) : Optional.empty();
    }

    private Actor actor(Membership membership) {
        Set<Permission> permissions = EnumSet.noneOf(Permission.class);
        // The clinic's doctor stores no keys and holds them all; see Actor.
        if (!membership.accountId().equals(membership.doctorId())) {
            jdbc.sql("SELECT permission FROM membership_permissions WHERE clinic_id = :clinic AND membership_id = :id")
                    .param("clinic", membership.clinicId()).param("id", membership.membershipId())
                    .query(String.class).list().forEach(key -> Permission.stored(key).ifPresent(permissions::add));
        }
        return new Actor(new Clinic(membership.clinicId(), membership.doctorId(), membership.name(), membership.timezone()),
                membership.accountId(), Role.valueOf(membership.role()), membership.jobTitle(), permissions);
    }
}
