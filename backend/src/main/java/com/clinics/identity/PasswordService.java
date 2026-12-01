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
     * @param email the signed-in account's email, which is what the sign-in counters are keyed by
     * @param address the client address the request came from
     */
    public void change(Actor actor, String email, String address, HttpSession session, String current, String next) {
        OptionalLong wait = throttle.lockedFor(email, address);
        if (wait.isPresent()) throw ApiException.tooManyAttempts(wait.getAsLong());
        String hash = jdbc.sql("SELECT password_hash FROM accounts WHERE id = :id").param("id", actor.accountId())
                .query(String.class).optional().orElseThrow(ApiException::unauthenticated);
        if (current == null || !passwords.matches(current, hash)) {
            throttle.recordFailure(email, address);
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_CURRENT_PASSWORD", "The current password is wrong.");
        }
        transaction.executeWithoutResult(status -> {
            accounts.changePassword(actor.accountId(), next);
            audit.record(actor, AuditService.Action.PASSWORD_CHANGED, actor.accountId(), 0);
        });
        throttle.clearEmail(email);
        if (session != null) stamps.remember(session, email);
    }
}
