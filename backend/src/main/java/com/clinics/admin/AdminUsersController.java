package com.clinics.admin;

import java.time.Instant;
import java.util.List;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.shared.ApiException;

/**
 * The administrators as a group (D92). Every route needs a FULL token; adding, disabling, and enabling also need the
 * second factor proven in the last five minutes (a code or a fingerprint). Every administrator has the same powers.
 */
@RestController
@RequestMapping("/admin/api/admins")
class AdminUsersController {
    record NewAdminRequest(@NotBlank @Size(max = 40) String username) {}

    /** The new administrator and the temporary password, shown once. */
    record CreatedResponse(String id, String username, String status, boolean enrolled, Instant createdAt, int deviceCount,
                           String temporaryPassword) {
        @Override
        public String toString() {
            return "CreatedResponse[]";
        }
    }

    private final AdminUsers admins;

    AdminUsersController(AdminUsers admins) {
        this.admins = admins;
    }

    @GetMapping
    List<AdminUsers.Summary> list() {
        return admins.list();
    }

    /** The password is in this answer only; it is not stored in the clear and cannot be shown again. */
    @PostMapping
    ResponseEntity<CreatedResponse> create(Authentication authentication, @Valid @RequestBody NewAdminRequest request) {
        var principal = principal(authentication);
        AdminSessions.requireRecentSecondFactor(principal);
        AdminUsers.Created created = admins.create(principal, request.username());
        AdminUsers.Summary admin = created.admin();
        return ResponseEntity.status(HttpStatus.CREATED).cacheControl(CacheControl.noStore())
                .body(new CreatedResponse(admin.id(), admin.username(), admin.status(), admin.enrolled(), admin.createdAt(),
                        admin.deviceCount(), created.temporaryPassword()));
    }

    @PostMapping("/{id}/disable")
    AdminUsers.Summary disable(Authentication authentication, @PathVariable String id) {
        var principal = principal(authentication);
        AdminSessions.requireRecentSecondFactor(principal);
        return admins.disable(principal, existing(id));
    }

    @PostMapping("/{id}/enable")
    AdminUsers.Summary enable(Authentication authentication, @PathVariable String id) {
        var principal = principal(authentication);
        AdminSessions.requireRecentSecondFactor(principal);
        return admins.enable(principal, existing(id));
    }

    /** An id of the wrong shape names nobody. */
    private static String existing(String id) {
        if (!AdminDevices.isId(id)) throw ApiException.notFound();
        return AdminDevices.normaliseId(id);
    }

    private static AdminSessions.Principal principal(Authentication authentication) {
        return ((AdminTokenFilter.AdminAuthentication) authentication).getPrincipal();
    }
}
