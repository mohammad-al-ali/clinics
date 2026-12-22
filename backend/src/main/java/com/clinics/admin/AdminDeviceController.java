package com.clinics.admin;

import java.time.Instant;
import java.util.List;
import java.util.OptionalLong;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.identity.LoginThrottle;
import com.clinics.shared.ApiException;

/**
 * The trusted phones of the signed-in administrator, and the two routes that sign in with a phone's signature (D92,
 * docs/ADMIN_ACCESS.md). What a phone signs, and why a refusal never says why, is in {@link AdminDevices}.
 *
 * <p>Throttling. A refused proof counts in the same durable throttle as a wrong password. For the unauthenticated
 * routes the identifier is {@code admin:device:<device id>}: it starts with {@code admin:}, so {@link LoginThrottle} keys it
 * by (identifier, client address) and an outsider who guesses a device id locks only his own address, never the owner
 * at another one; the per-address limit still applies to every address. A device that does not exist is counted exactly
 * like one that does. The step-up counts under the administrator's name, like the authenticator code.
 */
@RestController
@RequestMapping("/admin/api")
class AdminDeviceController {
    private static final String ID = "[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}";

    /** {@code publicKey} is the base64 of the key's X.509 SubjectPublicKeyInfo encoding (an ECDSA P-256 key). */
    record EnrolRequest(@NotBlank @Size(max = 60) String label, @NotBlank @Size(max = 200) String publicKey) {
        @Override
        public String toString() {
            return "EnrolRequest[]";
        }
    }

    record EnrolResponse(String id, String adminId, String label, Instant createdAt) {}

    record ChallengeRequest(@NotBlank @Pattern(regexp = ID) String deviceId) {}

    /** {@code challenge} is the text the server issued; {@code signature} is the base64 of the DER ECDSA signature. */
    record ProofRequest(@NotBlank @Pattern(regexp = ID) String deviceId, @NotBlank @Pattern(regexp = "[A-Za-z0-9_-]{16,64}") String challenge,
                        @NotBlank @Size(max = 200) String signature) {
        @Override
        public String toString() {
            return "ProofRequest[]";
        }
    }

    private final AdminDevices devices;
    private final AdminSessions sessions;
    private final AdminAuditLog audit;
    private final LoginThrottle throttle;

    AdminDeviceController(AdminDevices devices, AdminSessions sessions, AdminAuditLog audit, LoginThrottle throttle) {
        this.devices = devices;
        this.sessions = sessions;
        this.audit = audit;
        this.throttle = throttle;
    }

    // ---- the signed-in administrator's phones ----

    /** Needs a FULL token and the second factor proven in the last five minutes (a code or a fingerprint). */
    @PostMapping("/devices")
    @ResponseStatus(HttpStatus.CREATED)
    EnrolResponse enrol(Authentication authentication, @Valid @RequestBody EnrolRequest request) {
        var principal = principal(authentication);
        AdminSessions.requireRecentSecondFactor(principal);
        AdminDevices.Device device = devices.enrol(principal.adminId(), request.label(), request.publicKey());
        return new EnrolResponse(device.id(), principal.adminId(), device.label(), device.createdAt());
    }

    @GetMapping("/devices")
    List<AdminDevices.Device> list(Authentication authentication) {
        return devices.list(principal(authentication).adminId());
    }

    /** Only the caller's own phone. Another administrator's phone and one that never existed both answer 404; revoking one already revoked answers 204 again. */
    @DeleteMapping("/devices/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void revoke(Authentication authentication, @PathVariable String id) {
        if (!AdminDevices.isId(id)) throw ApiException.notFound();
        if (devices.revoke(principal(authentication).adminId(), id) == AdminDevices.Revocation.NOT_FOUND) throw ApiException.notFound();
    }

    // ---- signing in with a phone ----

    /** No token. The same answer, in the same time, whether or not the device exists. */
    @PostMapping("/auth/device/challenge")
    AdminDevices.Challenge challenge(@Valid @RequestBody ChallengeRequest request, HttpServletRequest http) {
        refuseWhileLocked(deviceIdentifier(request.deviceId()), http.getRemoteAddr());
        return devices.issueChallenge(request.deviceId(), http.getRemoteAddr());
    }

    /** No token. The proof is the phone's signature; the answer is a full session whose second factor counts as proven. */
    @PostMapping("/auth/device/login")
    AdminAuthController.SessionResponse login(@Valid @RequestBody ProofRequest request, HttpServletRequest http) {
        String identifier = deviceIdentifier(request.deviceId());
        refuseWhileLocked(identifier, http.getRemoteAddr());
        var proven = devices.verify(AdminDevices.Purpose.LOGIN, request.deviceId(), request.challenge(), request.signature(), null);
        if (proven.isEmpty()) {
            throttle.recordFailure(identifier, http.getRemoteAddr());
            throw refused();
        }
        throttle.clear(identifier, http.getRemoteAddr());
        audit.record(proven.get().adminId(), AdminAuditLog.Action.ADMIN_DEVICE_LOGIN, "admin_device", proven.get().deviceId(), null);
        return new AdminAuthController.SessionResponse(sessions.issue(proven.get().adminId(), AdminSessions.Kind.FULL, true),
                AdminSessions.IDLE.toSeconds());
    }

    /** A FULL token and the proof of one of the caller's own phones: the second factor counts as proven for five minutes. */
    @PostMapping("/auth/device/step-up")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void stepUp(Authentication authentication, @Valid @RequestBody ProofRequest request, HttpServletRequest http) {
        var principal = principal(authentication);
        String identifier = "admin:" + AdminAccounts.normalise(principal.username());
        refuseWhileLocked(identifier, http.getRemoteAddr());
        var proven = devices.verify(AdminDevices.Purpose.STEP_UP, request.deviceId(), request.challenge(), request.signature(),
                principal.adminId());
        if (proven.isEmpty()) {
            throttle.recordFailure(identifier, http.getRemoteAddr());
            sessions.wrongCode(principal);
            throw refused();
        }
        sessions.markSecondFactor(principal);
        audit.record(principal.adminId(), AdminAuditLog.Action.ADMIN_DEVICE_STEP_UP, "admin_device", proven.get().deviceId(), null);
    }

    /** One answer for every reason. */
    private static ApiException refused() {
        return new ApiException(HttpStatus.UNAUTHORIZED, "DEVICE_PROOF_REFUSED", "The fingerprint was not accepted. Sign in with your password.");
    }

    /** Starts with "admin:", so the throttle counts it per client address (see the class comment). */
    private static String deviceIdentifier(String deviceId) {
        return "admin:device:" + AdminDevices.normaliseId(deviceId);
    }

    private void refuseWhileLocked(String identifier, String address) {
        OptionalLong locked = throttle.lockedFor(identifier, address);
        if (locked.isPresent()) throw ApiException.tooManyAttempts(locked.getAsLong());
    }

    private static AdminSessions.Principal principal(Authentication authentication) {
        return ((AdminTokenFilter.AdminAuthentication) authentication).getPrincipal();
    }
}
