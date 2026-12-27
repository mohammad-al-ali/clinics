package com.clinics.identity;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.OptionalInt;
import java.util.Set;
import java.util.regex.Pattern;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.web.filter.OncePerRequestFilter;
import com.clinics.updates.AppId;
import com.clinics.updates.UpdatePolicies;
import com.clinics.updates.UpdatePolicy;
import tools.jackson.databind.ObjectMapper;

/**
 * The server's own gate on old apps (docs/RELEASES.md, "Update policy"), ahead of the security chains so it needs no session
 * and creates none. For every {@code /api} route except the public policy, the health check
 * and the public legal text ({@link #EXEMPT}):
 * <ul>
 * <li>while the owner's maintenance window is running, 503 MAINTENANCE, whoever asks and with or without a build header;</li>
 * <li>when the request names its build in {@code X-Clinics-Build} (a whole number; the app in {@code X-Clinics-App}, the
 * doctors' app when absent; the install in {@code X-Clinics-Install}, a UUID that places it in a staged rollout) and the policy
 * says that build must update, 426 UPGRADE_REQUIRED with the policy document.</li>
 * </ul>
 * A request without a usable build header is never refused for its build: the web client, builds from before this existed
 * and tools send none, so a build that does not say what it is cannot be refused, which is why the app also blocks itself.
 * The administrator's own routes are not under {@code /api} and are never touched. The policy comes from memory, not the
 * database, on each request ({@link UpdatePolicies}).
 */
final class AppPolicyFilter extends OncePerRequestFilter {
    static final String BUILD = "X-Clinics-Build";
    static final String APP = "X-Clinics-App";
    static final String INSTALL = "X-Clinics-Install";
    /**
     * The only routes a refused or paused app can still reach: asking what to do, the health check, and the public text of
     * the terms and the privacy policy (D103), which is the owner's own published words and must stay readable from a
     * link whatever build asks. The signed-in legal routes are not here: an app that must update accepts after it did.
     */
    static final Set<String> EXEMPT = Set.of("/api/app/policy", "/api/health", "/api/app/legal");
    /** The machine route CI registers a STAGED release with: it must work during maintenance and while a build is mandatory. */
    static final String CI_RELEASES = "/api/app/releases";
    private static final Pattern WHOLE_NUMBER = Pattern.compile("[0-9]{1,10}");

    private final UpdatePolicies policies;
    private final ObjectMapper json;

    AppPolicyFilter(UpdatePolicies policies, ObjectMapper json) {
        this.policies = policies;
        this.json = json;
    }

    /** The build the request names, empty when it names none or not a whole number. */
    static OptionalInt build(HttpServletRequest request) {
        String text = request.getHeader(BUILD);
        if (text == null || !WHOLE_NUMBER.matcher(text.strip()).matches()) return OptionalInt.empty();
        long value = Long.parseLong(text.strip());
        return value > Integer.MAX_VALUE ? OptionalInt.empty() : OptionalInt.of((int) value);
    }

    /** The app the request names; the doctors' app when it names none, or one that does not exist. */
    static AppId app(HttpServletRequest request) {
        return AppId.parse(request.getHeader(APP)).orElse(AppId.DOCTOR);
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        String path = ApiPaths.of(request);
        return !ApiPaths.isApi(path) || EXEMPT.contains(path)
                || (CI_RELEASES.equals(path) && "POST".equals(request.getMethod()));
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        Instant now = Instant.now();
        AppId app = app(request);
        UpdatePolicy.AppState state = policies.state(app);
        UpdatePolicy.Maintenance maintenance = UpdatePolicy.maintenance(state, now);
        if (maintenance != null) {
            Map<String, Object> body = problem(503, "MAINTENANCE");
            body.put("maintenance", maintenance);
            response.setHeader("Retry-After", Long.toString(Math.max(1, Math.min(3600, Duration.between(now, maintenance.until()).toSeconds()))));
            write(response, 503, body);
            return;
        }
        OptionalInt build = build(request);
        if (build.isPresent()) {
            UpdatePolicy.Decision decision = UpdatePolicy.decide(state, build.getAsInt(), UpdatePolicy.bucket(request.getHeader(INSTALL)), now);
            if (decision.state() == UpdatePolicy.State.MANDATORY) {
                Map<String, Object> body = problem(426, "UPGRADE_REQUIRED");
                body.put("policy", decision);
                write(response, 426, body);
                return;
            }
        }
        chain.doFilter(request, response);
    }

    private static Map<String, Object> problem(int status, String code) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("type", "about:blank");
        body.put("status", status);
        body.put("code", code);
        return body;
    }

    private void write(HttpServletResponse response, int status, Map<String, Object> body) throws IOException {
        response.setStatus(status);
        response.setHeader("Cache-Control", "no-store");
        response.setContentType("application/problem+json");
        response.setCharacterEncoding(StandardCharsets.UTF_8.name());
        response.getWriter().write(json.writeValueAsString(body));
    }
}
