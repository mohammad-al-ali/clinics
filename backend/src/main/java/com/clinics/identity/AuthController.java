package com.clinics.identity;

import java.util.List;
import com.fasterxml.jackson.annotation.JsonInclude;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.security.web.csrf.CsrfToken;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.shared.ApiException;

@RestController
@RequestMapping("/api/auth")
public class AuthController {
    private final RegistrationService registrations;
    private final ClinicContext clinics;
    private final PasswordService passwords;

    public AuthController(RegistrationService registrations, ClinicContext clinics, PasswordService passwords) {
        this.registrations = registrations;
        this.clinics = clinics;
        this.passwords = passwords;
    }

    public record CsrfResponse(String token, String headerName) {}

    /**
     * The new password is checked against the policy of the caller's role: twelve characters or more for a
     * doctor, an eight-digit PIN for a secretary (D60). Both are kept out of {@link #toString()} so a log line never carries them.
     */
    public record PasswordChange(@NotBlank @Size(max = 72) String currentPassword,
                                 @NotBlank @Size(max = 72) String newPassword) {
        @Override
        public String toString() {
            return "PasswordChange[]";
        }
    }

    /**
     * The caller's clinic, then who the caller is in it. The permission keys let the client hide
     * what the caller cannot do; the server decides on every request whatever the client shows.
     */
    public record Me(String id, String doctorId, String name, String timezone, String accountId, Role role,
                     @JsonInclude(JsonInclude.Include.NON_NULL) String jobTitle, List<Permission> permissions) {}

    @GetMapping("/csrf")
    public CsrfResponse csrf(CsrfToken token) {
        return new CsrfResponse(token.getToken(), token.getHeaderName());
    }

    @PostMapping("/register")
    @ResponseStatus(HttpStatus.CREATED)
    public RegistrationService.RegisteredDoctor register(@Valid @RequestBody RegistrationService.Registration request) {
        return registrations.register(request);
    }

    /** Needs a signed-in session and no permission: everyone may change their own password. */
    @PostMapping("/password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void changePassword(Authentication authentication, HttpServletRequest http,
                               @Valid @RequestBody PasswordChange request) {
        Actor actor = clinics.current(authentication);
        // A doctor's password under 12 characters is a malformed request, as it was before PINs existed.
        if (actor.role() != Role.SECRETARY && request.newPassword().length() < PasswordPolicy.MIN_LENGTH) {
            throw ApiException.invalid("The password must be 12 characters to 72 UTF-8 bytes.");
        }
        passwords.change(actor, http.getRemoteAddr(), http.getSession(false), request.currentPassword(),
                request.newPassword());
    }

    @GetMapping("/me")
    public Me me(Authentication authentication) {
        Actor actor = clinics.current(authentication);
        ClinicContext.Clinic clinic = actor.clinic();
        return new Me(clinic.id(), clinic.doctorId(), clinic.name(), clinic.timezone(), actor.accountId(), actor.role(),
                actor.jobTitle(), List.copyOf(actor.permissions()));
    }
}
