package com.clinics.identity;

import java.util.OptionalLong;
import jakarta.servlet.http.HttpSession;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import com.clinics.audit.AuditService;
import com.clinics.shared.ApiException;

/**
 * A person changing their own password. It needs only a signed-in session, not a permission. The
 * current password is checked first, under the same counters and locks as signing in: a wrong one
 * counts as a failure and a locked caller gets 429 without the password being checked. The change
 * and its audit event commit together. Every other session of the account then ends on its next
 * request (see {@link SessionStamp}), and the calling session is stamped again so it keeps working.
 * The failure is counted outside the change's transaction so that refusing the request keeps it.
 * The counters are keyed by the name the account signs in with: its phone, or its email when it has none.
 * The new password must be an eight-digit PIN ({@link PinPolicy}) for every clinic account; the current
 * one is only compared with the stored hash, so an account that still has a long password from before
 * D61 can make the change.
 */
@Service
public class PasswordService {
    private final JdbcClient jdbc;
    private final PasswordEncoder passwords;
    private final Accounts accounts;
    private final AuditService audit;
    private final LoginThrottle throttle;
    private final SessionStamp stamps;
    private final TransactionTemplate transaction;

    PasswordService(JdbcClient jdbc, PasswordEncoder passwords, Accounts accounts, AuditService audit,
                    LoginThrottle throttle, SessionStamp stamps, PlatformTransactionManager transactions) {
        this.jdbc = jdbc;
        this.passwords = passwords;
        this.accounts = accounts;
        this.audit = audit;
        this.throttle = throttle;
        this.stamps = stamps;
        this.transaction = new TransactionTemplate(transactions);
    }

    /**
     * @param address the client address the request came from
     */
    public void change(Actor actor, String address, HttpSession session, String current, String next) {
        String identifier = accounts.signInName(actor.accountId());
        OptionalLong wait = throttle.lockedFor(identifier, address);
        if (wait.isPresent()) throw ApiException.tooManyAttempts(wait.getAsLong());
        String hash = jdbc.sql("SELECT password_hash FROM accounts WHERE id = :id").param("id", actor.accountId())
                .query(String.class).optional().orElseThrow(ApiException::unauthenticated);
        if (current == null || !matches(current, hash)) {
            throttle.recordFailure(identifier, address);
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_CURRENT_PASSWORD", "The current password is wrong.");
        }
        transaction.executeWithoutResult(status -> {
            accounts.changePassword(actor.accountId(), next);
            audit.record(actor, AuditService.Action.PASSWORD_CHANGED, actor.accountId(), 0);
        });
        throttle.clear(identifier);
        if (session != null) stamps.remember(session, actor.accountId());
    }

    /**
     * Sets the PIN of a clinic's doctor who forgot it, on the administrator's word (D81). The caller proves who the
     * administrator is and records it; this replaces the hash, so every open session of the doctor ends on its next
     * request, and clears the sign-in counters of the account so a doctor who locked himself out can come in.
     */
    public void resetDoctorPin(String clinicId, String pin) {
        String accountId = jdbc.sql("SELECT doctor_id FROM clinics WHERE id = :id").param("id", clinicId)
                .query(String.class).optional().orElseThrow(ApiException::notFound);
        String identifier = accounts.signInName(accountId);
        transaction.executeWithoutResult(status -> accounts.changePassword(accountId, pin));
        throttle.clear(identifier);
    }

    /** A PIN typed in Arabic-Indic digits is compared as the Western digits it is stored as. */
    private boolean matches(String current, String hash) {
        if (passwords.matches(current, hash)) return true;
        String western = PinPolicy.normalise(current);
        return !western.equals(current) && passwords.matches(western, hash);
    }
}
