package com.clinics.identity;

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
    public ClinicContext.Clinic me(Authentication authentication) {
        return clinics.current(authentication);
    }
}
