package com.clinics.admin;

import java.io.IOException;
import java.util.List;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.security.authentication.AbstractAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Reads "Authorization: Bearer ..." on /admin routes and, when the token is a live administrator token, signs the
 * request in with one authority naming what the token may do. A clinic's cookie is never looked at, and a clinic
 * account can never hold one of these tokens, so the two kinds of caller cannot be confused.
 */
final class AdminTokenFilter extends OncePerRequestFilter {
    /** The authenticated administrator of one request. */
    static final class AdminAuthentication extends AbstractAuthenticationToken {
        private final AdminSessions.Principal principal;

        AdminAuthentication(AdminSessions.Principal principal) {
            super(List.of(new SimpleGrantedAuthority(principal.kind().name())));
            this.principal = principal;
            setAuthenticated(true);
        }

        @Override
        public Object getCredentials() {
            return "";
        }

        @Override
        public AdminSessions.Principal getPrincipal() {
            return principal;
        }
    }

    private final AdminSessions sessions;

    AdminTokenFilter(AdminSessions sessions) {
        this.sessions = sessions;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String header = request.getHeader("Authorization");
        if (header != null && header.regionMatches(true, 0, "Bearer ", 0, 7)) {
            sessions.authenticate(header.substring(7).strip()).ifPresent(principal ->
                    SecurityContextHolder.getContext().setAuthentication(new AdminAuthentication(principal)));
        }
        chain.doFilter(request, response);
    }
}
