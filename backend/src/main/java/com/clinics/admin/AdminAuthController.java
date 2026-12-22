package com.clinics.admin;

import java.util.List;
import java.util.OptionalLong;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.identity.LoginThrottle;
import com.clinics.shared.ApiException;

/**
 * Signing in as the administrator: password, then an authenticator code (or a recovery code). The first time, the
 * password alone only allows setting up the authenticator. Failures count in the same durable throttle as clinic sign-ins,
 * per (username, address) pair and per address, and a wrong code also ends the token after five tries.
 *
 * <p>The username is not a secret, so an outsider must not be able to lock the owner out: the throttle's key for an
 * administrator includes the client address (see {@link LoginThrottle}). Every route below that counts a failure
 * passes the request's address. The per-token wrong-code counter ({@code AdminSessions.wrongCode}) is not an outsider
 * lock vector: it belongs to one token, and every token comes from a correct password (login), so it only ends the
 * session of someone who already knows the password.
 */
@RestController
@RequestMapping("/admin/api")
class AdminAuthController {
    record LoginRequest(@NotBlank @Size(max = 40) String username, @NotBlank @Size(max = 72) String password) {
        @Override
        public String toString() {
            return "LoginRequest[]";
        }
    }

    record CodeRequest(@NotBlank @Size(max = 20) String code) {
        @Override
        public String toString() {
            return "CodeRequest[]";
        }
    }

    record PasswordRequest(@NotBlank @Size(max = 72) String currentPassword, @NotBlank @Size(max = 72) String newPassword) {
        @Override
        public String toString() {
            return "PasswordRequest[]";
        }
    }

    /**
     * MFA_REQUIRED, ENROLMENT_REQUIRED, or PASSWORD_CHANGE_REQUIRED (a new administrator's temporary password), with the
     * short-lived token that may do only that next step.
     */
    record LoginResponse(String state, String token) {}
    record SessionResponse(String token, long expiresInSeconds) {}
    record MeResponse(String id, String username) {}
    record AuditEntry(long seq, String adminId, AdminAuditLog.Action action, String targetType, String targetId,
                      String details, java.time.Instant occurredAt) {}

    private final AdminAccounts accounts;
    private final AdminSessions sessions;
    private final AdminAuditLog audit;
    private final LoginThrottle throttle;
    private final AdminDevices devices;

    AdminAuthController(AdminAccounts accounts, AdminSessions sessions, AdminAuditLog audit, LoginThrottle throttle,
                        AdminDevices devices) {
        this.accounts = accounts;
        this.sessions = sessions;
        this.audit = audit;
        this.throttle = throttle;
        this.devices = devices;
    }

    @PostMapping("/auth/login")
    LoginResponse login(@Valid @RequestBody LoginRequest request, HttpServletRequest http) {
        String identifier = identifier(request.username());
        refuseWhileLocked(identifier, http.getRemoteAddr());
        var admin = accounts.checkPassword(request.username(), request.password());
        if (admin.isEmpty()) {
            throttle.recordFailure(identifier, http.getRemoteAddr());
            throw new ApiException(HttpStatus.UNAUTHORIZED, "INVALID_CREDENTIALS", "The username or password is wrong.");
        }
        if (admin.get().mustChangePassword()) {
            // A temporary password opens nothing but the step that replaces it.
            return new LoginResponse("PASSWORD_CHANGE_REQUIRED", sessions.issue(admin.get().id(), AdminSessions.Kind.PASSWORD_CHANGE, false));
        }
        return nextStep(admin.get().id(), admin.get().enrolled());
    }

    private LoginResponse nextStep(String adminId, boolean enrolled) {
        String token = sessions.issue(adminId, enrolled ? AdminSessions.Kind.PENDING_MFA : AdminSessions.Kind.ENROLLING, false);
        return new LoginResponse(enrolled ? "MFA_REQUIRED" : "ENROLMENT_REQUIRED", token);
    }

    /**
     * A new administrator's first step: replaces the temporary password. Needs the PASSWORD_CHANGE token. A wrong
     * temporary password counts like a failed sign-in. Every token of the administrator ends; the answer is the token for
     * the next step (setting up the authenticator), so the new password is not typed again.
     */
    @PostMapping("/auth/password/initial")
    LoginResponse replaceTemporaryPassword(Authentication authentication, @Valid @RequestBody PasswordRequest request, HttpServletRequest http) {
        var principal = principal(authentication);
        String identifier = identifier(principal.username());
        refuseWhileLocked(identifier, http.getRemoteAddr());
        if (!accounts.replaceTemporaryPassword(principal.adminId(), principal.username(), request.currentPassword(), request.newPassword())) {
            throttle.recordFailure(identifier, http.getRemoteAddr());
            sessions.wrongCode(principal);
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_CURRENT_PASSWORD", "The temporary password is wrong.");
        }
        throttle.clear(identifier, http.getRemoteAddr());
        audit.record(principal.adminId(), AdminAuditLog.Action.ADMIN_PASSWORD_CHANGED, "admin", principal.adminId(), "first sign-in");
        sessions.revokeAll(principal.adminId());
        devices.revokeAll(principal.adminId());
        return nextStep(principal.adminId(), accounts.find(principal.username()).map(AdminAccounts.Admin::enrolled).orElse(false));
    }

    @PostMapping("/auth/mfa")
    SessionResponse mfa(Authentication authentication, @Valid @RequestBody CodeRequest request, HttpServletRequest http) {
        var principal = principal(authentication);
        String identifier = identifier(principal.username());
        refuseWhileLocked(identifier, http.getRemoteAddr());
        var proof = accounts.verifySecondFactor(principal.adminId(), request.code());
        if (proof.isEmpty()) {
            throttle.recordFailure(identifier, http.getRemoteAddr());
            sessions.wrongCode(principal);
            throw new ApiException(HttpStatus.UNAUTHORIZED, "INVALID_CODE", "The code is wrong.");
        }
        sessions.revoke(principal);
        throttle.clear(identifier, http.getRemoteAddr()); // This address's pair only; see LoginThrottle.
        if (proof.get() == AdminAccounts.Proof.RECOVERY_CODE) {
            audit.record(principal.adminId(), AdminAuditLog.Action.ADMIN_RECOVERY_CODE_USED, "admin", principal.adminId(), null);
        }
        audit.record(principal.adminId(), AdminAuditLog.Action.ADMIN_LOGIN, "admin", principal.adminId(), null);
        return new SessionResponse(sessions.issue(principal.adminId(), AdminSessions.Kind.FULL, true), AdminSessions.IDLE.toSeconds());
    }

    @PostMapping("/auth/enrol/start")
    AdminAccounts.Enrolment startEnrolment(Authentication authentication) {
        var principal = principal(authentication);
        return accounts.startEnrolment(principal.adminId(), principal.username());
    }

    /** Returns the recovery codes once. The person then signs in again, which proves the authenticator works. */
    @PostMapping("/auth/enrol/confirm")
    List<String> confirmEnrolment(Authentication authentication, @Valid @RequestBody CodeRequest request, HttpServletRequest http) {
        var principal = principal(authentication);
        String identifier = identifier(principal.username());
        refuseWhileLocked(identifier, http.getRemoteAddr());
        try {
            List<String> codes = accounts.confirmEnrolment(principal.adminId(), request.code());
            sessions.revoke(principal);
            audit.record(principal.adminId(), AdminAuditLog.Action.ADMIN_MFA_ENROLLED, "admin", principal.adminId(), null);
            return codes;
        } catch (ApiException wrong) {
            if ("INVALID_CODE".equals(wrong.code())) {
                throttle.recordFailure(identifier, http.getRemoteAddr());
                sessions.wrongCode(principal);
            }
            throw wrong;
        }
    }

    /** Proves the second factor again, so a sensitive action is allowed for the next five minutes. */
    @PostMapping("/auth/step-up")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void stepUp(Authentication authentication, @Valid @RequestBody CodeRequest request, HttpServletRequest http) {
        var principal = principal(authentication);
        String identifier = identifier(principal.username());
        refuseWhileLocked(identifier, http.getRemoteAddr());
        if (accounts.verifySecondFactor(principal.adminId(), request.code()).isEmpty()) {
            throttle.recordFailure(identifier, http.getRemoteAddr());
            sessions.wrongCode(principal);
            throw new ApiException(HttpStatus.UNAUTHORIZED, "INVALID_CODE", "The code is wrong.");
        }
        sessions.markSecondFactor(principal);
        audit.record(principal.adminId(), AdminAuditLog.Action.ADMIN_STEP_UP, "admin", principal.adminId(), null);
    }

    /**
     * Changes the administrator's password. It needs the current one and the second factor proven in the last five
     * minutes, and it ends every token and revokes every trusted phone of the administrator, this one included: the next
     * step is to sign in again.
     */
    @PostMapping("/auth/password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void changePassword(Authentication authentication, @Valid @RequestBody PasswordRequest request, HttpServletRequest http) {
        var principal = principal(authentication);
        AdminSessions.requireRecentSecondFactor(principal);
        String identifier = identifier(principal.username());
        refuseWhileLocked(identifier, http.getRemoteAddr());
        if (!accounts.changePassword(principal.adminId(), principal.username(), request.currentPassword(), request.newPassword())) {
            throttle.recordFailure(identifier, http.getRemoteAddr());
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_CURRENT_PASSWORD", "The current password is wrong.");
        }
        audit.record(principal.adminId(), AdminAuditLog.Action.ADMIN_PASSWORD_CHANGED, "admin", principal.adminId(), null);
        sessions.revokeAll(principal.adminId());
        devices.revokeAll(principal.adminId()); // The fingerprint is enabled again on each phone after signing in.
    }

    /** New recovery codes, shown once; the old ones stop working and every trusted phone is revoked. Needs the second factor proven in the last five minutes. */
    @PostMapping("/auth/recovery-codes")
    List<String> renewRecoveryCodes(Authentication authentication) {
        var principal = principal(authentication);
        AdminSessions.requireRecentSecondFactor(principal);
        List<String> codes = accounts.renewRecoveryCodes(principal.adminId());
        devices.revokeAll(principal.adminId());
        audit.record(principal.adminId(), AdminAuditLog.Action.ADMIN_RECOVERY_CODES_RENEWED, "admin", principal.adminId(), null);
        return codes;
    }

    @PostMapping("/auth/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void logout(Authentication authentication) {
        var principal = principal(authentication);
        audit.record(principal.adminId(), AdminAuditLog.Action.ADMIN_LOGOUT, "admin", principal.adminId(), null);
        sessions.revoke(principal);
    }

    @GetMapping("/me")
    MeResponse me(Authentication authentication) {
        var principal = principal(authentication);
        return new MeResponse(principal.adminId(), principal.username());
    }

    @GetMapping("/audit")
    List<AuditEntry> audit(@RequestParam(defaultValue = "50") int limit) {
        return audit.latest(limit).stream().map(entry -> new AuditEntry(entry.seq(), entry.adminId(), entry.action(),
                entry.targetType(), entry.targetId(), entry.details(), entry.occurredAt())).toList();
    }

    private static AdminSessions.Principal principal(Authentication authentication) {
        return ((AdminTokenFilter.AdminAuthentication) authentication).getPrincipal();
    }

    /** The throttle keeps one namespace for names, so an administrator's is prefixed and cannot collide with a clinic's. */
    private static String identifier(String username) {
        return "admin:" + AdminAccounts.normalise(username);
    }

    private void refuseWhileLocked(String identifier, String address) {
        OptionalLong locked = throttle.lockedFor(identifier, address);
        if (locked.isPresent()) throw ApiException.tooManyAttempts(locked.getAsLong());
    }
}
