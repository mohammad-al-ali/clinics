package com.clinics.identity;

import java.io.IOException;
import java.util.OptionalLong;
import java.util.regex.Pattern;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletRequestWrapper;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Answers a sign-in with 429 TOO_MANY_ATTEMPTS while the identifier or the client address is locked, and
 * never reaches the password check then. It runs after the CSRF check, so a request without a token
 * is refused first and never counted. The failures themselves are counted by the failure handler of
 * the login form (see {@link SecurityConfiguration}).
 *
 * <p>It also reads the form the way D60 needs, for everything after it: the form's {@code identifier}
 * (a phone or an email) is the one name the rest of the chain sees, taken from the old {@code email}
 * parameter when {@code identifier} is absent so the current client keeps working; and a password of
 * exactly eight digits typed in Arabic-Indic or Persian digits is read as Western digits, as a PIN is
 * stored. Nothing else about the password's shape is checked here: an account that still has a long
 * password from before D61 signs in with it (those had at least 12 characters, so the rewrite never
 * touches one).
 */
final class LoginThrottleFilter extends OncePerRequestFilter {
    static final String IDENTIFIER = "identifier";
    private static final Pattern EIGHT_DIGITS = Pattern.compile("[0-9]{8}");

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
        HttpServletRequest form = new SignInForm(request);
        OptionalLong wait = throttle.lockedFor(form.getParameter(IDENTIFIER), request.getRemoteAddr());
        if (wait.isEmpty()) {
            chain.doFilter(form, response);
            return;
        }
        response.setHeader("Retry-After", Long.toString(wait.getAsLong()));
        SecurityConfiguration.error(response, 429, "TOO_MANY_ATTEMPTS");
    }

    private static final class SignInForm extends HttpServletRequestWrapper {
        SignInForm(HttpServletRequest request) {
            super(request);
        }

        @Override
        public String getParameter(String name) {
            if (name.equals(IDENTIFIER)) {
                String identifier = super.getParameter(IDENTIFIER);
                return identifier != null ? identifier : super.getParameter("email");
            }
            if (name.equals("password")) {
                String password = super.getParameter("password");
                if (password == null) return null;
                String digits = PinPolicy.normalise(password);
                return EIGHT_DIGITS.matcher(digits).matches() ? digits : password;
            }
            return super.getParameter(name);
        }
    }
}
