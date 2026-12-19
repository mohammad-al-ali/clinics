package com.clinics.identity;

import java.io.IOException;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * While {@code clinics.registration.enabled} is false, every request to /api/auth/register answers
 * 403 REGISTRATION_CLOSED before anything else happens: no CSRF check, no body parsing, no account.
 * The administrator's own route creates clinics either way.
 */
final class RegistrationGate extends OncePerRequestFilter {
    private final RegistrationProperties registration;

    RegistrationGate(RegistrationProperties registration) {
        this.registration = registration;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        String path = request.getRequestURI().substring(request.getContextPath().length());
        return registration.enabled() || !path.equals("/api/auth/register");
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        SecurityConfiguration.error(response, 403, "REGISTRATION_CLOSED");
    }
}
