package com.clinics.identity;

import java.io.IOException;
import java.util.OptionalLong;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Answers a sign-in with 429 TOO_MANY_ATTEMPTS while the email or the client address is locked, and
 * never reaches the password check then. It runs after the CSRF check, so a request without a token
 * is refused first and never counted. The failures themselves are counted by the failure handler of
 * the login form (see {@link SecurityConfiguration}).
 */
final class LoginThrottleFilter extends OncePerRequestFilter {
    private final LoginThrottle throttle;

    LoginThrottleFilter(LoginThrottle throttle) {
        this.throttle = throttle;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        String path = request.getRequestURI().substring(request.getContextPath().length());
        return !request.getMethod().equals("POST") || !path.equals("/api/auth/login");
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        OptionalLong wait = throttle.lockedFor(request.getParameter("email"), request.getRemoteAddr());
        if (wait.isEmpty()) {
            chain.doFilter(request, response);
            return;
        }
        response.setHeader("Retry-After", Long.toString(wait.getAsLong()));
        SecurityConfiguration.error(response, 429, "TOO_MANY_ATTEMPTS");
    }
}
