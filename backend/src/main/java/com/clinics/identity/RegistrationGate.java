package com.clinics.identity;

import java.io.IOException;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.web.filter.OncePerRequestFilter;
import com.clinics.licensing.PlatformSettings;

/**
 * While {@code clinics.registration.enabled} is false, every request to /api/auth/register answers
 * 403 REGISTRATION_CLOSED before anything else happens: no CSRF check, no body parsing, no account.
 * The answer carries the support number (D101), so the person knows whom to ask. The administrator's own route
 * creates clinics either way.
 */
final class RegistrationGate extends OncePerRequestFilter {
    private final RegistrationProperties registration;

    private final PlatformSettings settings;

    RegistrationGate(RegistrationProperties registration, PlatformSettings settings) {
        this.registration = registration;
        this.settings = settings;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        String path = ApiPaths.of(request);
        return registration.enabled() || !path.equals("/api/auth/register");
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        // The stored number is a plus and digits only (PlatformSettings), so it needs no escaping.
        SecurityConfiguration.error(response, 403, "REGISTRATION_CLOSED",
                "\"supportWhatsapp\":\"" + settings.get().supportWhatsapp() + "\"");
    }
}
