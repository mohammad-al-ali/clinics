package com.clinics.identity;

import java.io.IOException;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.http.HttpMethod;
import org.springframework.security.authentication.AnonymousAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;
import com.clinics.licensing.Enforcement;
import com.clinics.licensing.LicenseService;

/**
 * Applies the clinic's licence to every record route (docs/PLATFORM_READINESS.md, P2). A signed-in caller of a
 * clinic whose licence is not usable gets 403 LICENSE_READ_ONLY on a write, or 403 LICENSE_BLOCKED on any request,
 * depending on the enforcement. Nothing is deleted. The account routes (sign-in, sign-out, the caller's own
 * account, password and photo) and the health check stay open, so a person can always sign out and read what the
 * licence says. The decision is read from the database on each request, so a change by the owner applies at once.
 */
final class LicenseFilter extends OncePerRequestFilter {
    private final ClinicContext clinics;
    private final LicenseService licenses;

    LicenseFilter(ClinicContext clinics, LicenseService licenses) {
        this.clinics = clinics;
        this.licenses = licenses;
    }

    /**
     * The only API routes a clinic may reach whatever its licence says, matched exactly on the decoded path: what a
     * person needs to sign in and out, to read what the licence says, to enter an activation code, and to keep their own
     * password, photo and name (PATCH /api/auth/me shares the path of the read, whatever the method). Anything else, under {@code /api/auth} or not, is checked against the licence.
     * The three legal routes (D103) are here because they hold no clinic record: the public text, and the person's own
     * pending documents and acceptance, which the app asks for right after sign-in, before it shows what the licence says.
     */
    static final java.util.Set<String> OPEN = java.util.Set.of("/api/health", "/api/auth/csrf", "/api/auth/register",
            "/api/auth/login", "/api/auth/logout", "/api/auth/me", "/api/auth/license/activate", "/api/auth/password",
            "/api/auth/photo", "/api/auth/remember", "/api/auth/resume", "/api/app/policy", "/api/app/legal", "/api/legal/pending", "/api/legal/acceptances");

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        String path = ApiPaths.of(request);
        return !ApiPaths.isApi(path) || OPEN.contains(path);
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
        boolean signedIn = authentication != null && authentication.isAuthenticated()
                && !(authentication instanceof AnonymousAuthenticationToken);
        var actor = signedIn ? clinics.find(authentication) : java.util.Optional.<Actor>empty();
        if (actor.isEmpty()) {
            // Not signed in, or no active membership: the other filters and the authorization rules answer.
            chain.doFilter(request, response);
            return;
        }
        var effective = licenses.effective(actor.get().clinicId());
        boolean read = HttpMethod.GET.matches(request.getMethod()) || HttpMethod.HEAD.matches(request.getMethod());
        if (effective.usable() || (effective.enforcement() == Enforcement.READ_ONLY && read)) {
            chain.doFilter(request, response);
            return;
        }
        SecurityConfiguration.error(response, 403,
                effective.enforcement() == Enforcement.READ_ONLY ? "LICENSE_READ_ONLY" : "LICENSE_BLOCKED");
    }
}
