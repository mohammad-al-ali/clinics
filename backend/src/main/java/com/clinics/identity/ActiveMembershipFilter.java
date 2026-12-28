package com.clinics.identity;

import java.io.IOException;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import org.springframework.security.authentication.AnonymousAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Ends the open session of a member who was disabled or removed, or whose password the doctor
 * replaced since the session was opened: the next API request of that session answers 401 and the
 * session is invalidated. The public routes stay reachable, so the client can fetch a token and
 * show the sign-in screen.
 */
final class ActiveMembershipFilter extends OncePerRequestFilter {
    /** The session attribute naming the remembered device (its digest), so that use of the app keeps it alive. */
    static final String REMEMBERED = "clinics.remembered";
    private static final String TOUCHED = "clinics.remembered.at";
    private final ClinicContext clinics;
    private final SessionStamp stamps;

    private final RememberedLogins remembered;

    ActiveMembershipFilter(ClinicContext clinics, SessionStamp stamps, RememberedLogins remembered) {
        this.remembered = remembered;
        this.clinics = clinics;
        this.stamps = stamps;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        String path = ApiPaths.of(request);
        return !ApiPaths.isApi(path) || path.equals("/api/auth/csrf") || path.equals("/api/auth/register")
                || path.equals("/api/auth/resume")
                || path.equals("/api/health") || path.equals("/api/app/policy") || path.equals("/api/app/legal");
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
        boolean signedIn = authentication != null && authentication.isAuthenticated()
                && !(authentication instanceof AnonymousAuthenticationToken);
        // Still the person who signed in: the membership is active and the password has not been replaced.
        if (!signedIn || (clinics.find(authentication).isPresent()
                && stamps.matches(request.getSession(false), authentication.getName()))) {
            if (signedIn) touchRemembered(request.getSession(false));
            chain.doFilter(request, response);
            return;
        }
        HttpSession session = request.getSession(false);
        if (session != null) session.invalidate();
        SecurityContextHolder.clearContext();
        SecurityConfiguration.error(response, 401, "AUTHENTICATION_REQUIRED");
    }

    /** At most once a minute. */
    private void touchRemembered(HttpSession session) {
        if (session == null || !(session.getAttribute(REMEMBERED) instanceof String device)) return;
        long now = System.currentTimeMillis();
        if (session.getAttribute(TOUCHED) instanceof Long at && now - at < 60_000) return;
        session.setAttribute(TOUCHED, now);
        remembered.touch(device);
    }
}
