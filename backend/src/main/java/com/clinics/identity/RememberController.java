package com.clinics.identity;

import com.clinics.audit.AuditService;
import com.clinics.shared.ApiException;
import jakarta.servlet.http.Cookie;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseCookie;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.authority.AuthorityUtils;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.userdetails.User;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import java.time.Duration;

/** Remembering a device and coming back on it without the code (D106, {@link RememberedLogins}). */
@RestController
@RequestMapping("/api/auth")
class RememberController {
    private final RememberedLogins logins;
    private final ClinicContext clinics;
    private final SessionStamp stamps;
    private final AuditService audit;
    private final boolean secure;

    RememberController(RememberedLogins logins, ClinicContext clinics, SessionStamp stamps, AuditService audit,
                       @Value("${server.servlet.session.cookie.secure:true}") boolean secure) {
        this.logins = logins;
        this.clinics = clinics;
        this.stamps = stamps;
        this.audit = audit;
        this.secure = secure;
    }

    record RememberRequest(@NotNull Integer idleMinutes) {}

    /** Needs a signed-in session. Replaces whatever this device was remembered as before. */
    @PostMapping("/remember")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void remember(Authentication authentication, HttpServletRequest request, HttpServletResponse response,
                  @Valid @RequestBody RememberRequest body) {
        if (!RememberedLogins.IDLE_MINUTES.contains(body.idleMinutes())) {
            throw ApiException.invalid("idleMinutes is 15, 60 or 43200.");
        }
        Actor actor = clinics.current(authentication);
        logins.forget(token(request));
        String token = logins.issue(actor.accountId(), body.idleMinutes());
        cookie(response, token, RememberedLogins.LIFETIME);
        request.getSession().setAttribute(ActiveMembershipFilter.REMEMBERED, RememberedLogins.digest(token));
    }

    /** Open to anyone: a locked device forgets itself without a session. */
    @DeleteMapping("/remember")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void forget(HttpServletRequest request, HttpServletResponse response) {
        logins.forget(token(request));
        cookie(response, "", Duration.ZERO);
        HttpSession session = request.getSession(false);
        if (session != null) session.removeAttribute(ActiveMembershipFilter.REMEMBERED);
    }

    /** A new session for a remembered device; 401 for every other caller, whatever the reason. */
    @PostMapping("/resume")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void resume(HttpServletRequest request, HttpServletResponse response) {
        String token = token(request);
        Actor actor = logins.use(token).flatMap(clinics::find).orElseThrow(() -> {
            cookie(response, "", Duration.ZERO);
            return ApiException.unauthenticated();
        });
        HttpSession old = request.getSession(false);
        if (old != null) old.invalidate();
        HttpSession session = request.getSession(true);
        var principal = User.withUsername(actor.accountId()).password("").authorities(AuthorityUtils.NO_AUTHORITIES).build();
        SecurityContext context = SecurityContextHolder.createEmptyContext();
        context.setAuthentication(UsernamePasswordAuthenticationToken.authenticated(principal, null, principal.getAuthorities()));
        session.setAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY, context);
        stamps.remember(session, actor.accountId());
        session.setAttribute(ActiveMembershipFilter.REMEMBERED, RememberedLogins.digest(token));
        audit.recordAlone(actor, AuditService.Action.LOGIN, actor.accountId());
    }

    static String token(HttpServletRequest request) {
        Cookie[] cookies = request.getCookies();
        if (cookies == null) return null;
        for (Cookie cookie : cookies) {
            if (cookie.getName().equals(RememberedLogins.COOKIE) && !cookie.getValue().isEmpty()) return cookie.getValue();
        }
        return null;
    }

    private void cookie(HttpServletResponse response, String value, Duration age) {
        response.addHeader(HttpHeaders.SET_COOKIE, ResponseCookie.from(RememberedLogins.COOKIE, value)
                .httpOnly(true).secure(secure).sameSite("Strict").path("/api/auth").maxAge(age).build().toString());
    }
}
