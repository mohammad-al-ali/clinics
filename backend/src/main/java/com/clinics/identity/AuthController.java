package com.clinics.identity;

import java.util.List;
import com.fasterxml.jackson.annotation.JsonInclude;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.security.web.csrf.CsrfToken;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/auth")
public class AuthController {
    private final RegistrationService registrations;
    private final ClinicContext clinics;

    public AuthController(RegistrationService registrations, ClinicContext clinics) {
        this.registrations = registrations;
        this.clinics = clinics;
    }

    public record CsrfResponse(String token, String headerName) {}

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

    @GetMapping("/me")
    public Me me(Authentication authentication) {
        Actor actor = clinics.current(authentication);
        ClinicContext.Clinic clinic = actor.clinic();
        return new Me(clinic.id(), clinic.doctorId(), clinic.name(), clinic.timezone(), actor.accountId(), actor.role(),
                actor.jobTitle(), List.copyOf(actor.permissions()));
    }
}
