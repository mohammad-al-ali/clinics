package com.clinics.identity;

import static com.clinics.identity.Permission.*;

import java.util.Arrays;
import jakarta.servlet.http.HttpServletResponse;
import com.clinics.licensing.PlatformSettings;
import org.springframework.boot.web.servlet.FilterRegistrationBean;
import org.springframework.core.Ordered;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.security.config.Customizer;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;
import org.springframework.security.web.csrf.CsrfFilter;
import org.springframework.security.web.header.writers.ReferrerPolicyHeaderWriter;
import com.clinics.audit.AuditService;
import com.clinics.licensing.LicenseService;
import com.clinics.updates.BuildReports;
import com.clinics.updates.UpdatePolicies;
import tools.jackson.databind.ObjectMapper;
import org.springframework.security.authentication.AnonymousAuthenticationToken;
import org.springframework.security.authorization.AuthorizationDecision;
import org.springframework.security.authorization.AuthorizationManager;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.authority.AuthorityUtils;
import org.springframework.security.core.userdetails.User;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.access.intercept.AuthorizationFilter;
import org.springframework.security.web.access.intercept.RequestAuthorizationContext;

@Configuration
@EnableConfigurationProperties({SecurityProperties.class, RegistrationProperties.class})
public class SecurityConfiguration {
    @Bean
    PasswordEncoder passwordEncoder() { return new BCryptPasswordEncoder(12); }

    /**
     * Ahead of every other filter, the security chains included: an API or administrator path that carries an encoded
     * character is refused, so that no filter can read a different path from the one the container routes (see {@link ApiPaths}).
     */
    @Bean
    FilterRegistrationBean<ApiPaths.Guard> encodedPathGuard() {
        FilterRegistrationBean<ApiPaths.Guard> registration = new FilterRegistrationBean<>(new ApiPaths.Guard());
        registration.setOrder(Ordered.HIGHEST_PRECEDENCE + 10);
        return registration;
    }

    /**
     * Just behind the encoded-path guard and ahead of every security chain: the owner's maintenance window and the refusal of
     * a build the policy says must update (see {@link AppPolicyFilter}). It needs no session, so it creates none.
     */
    @Bean
    FilterRegistrationBean<AppPolicyFilter> appPolicyFilter(UpdatePolicies policies, ObjectMapper json) {
        FilterRegistrationBean<AppPolicyFilter> registration = new FilterRegistrationBean<>(new AppPolicyFilter(policies, json));
        registration.setOrder(Ordered.HIGHEST_PRECEDENCE + 20);
        return registration;
    }

    private static final String ACTIVE_ONCE = """
            AND (SELECT COUNT(*) FROM clinic_memberships m WHERE m.account_id = a.id AND m.status = 'ACTIVE') = 1
            """;

    /**
     * Finds the account by the identifier typed at sign-in: an email, or a mobile number in
     * any spelling {@link PhoneNumbers} reads. Only an account with exactly one active clinic
     * membership can sign in, as {@link ClinicContext} resolves it. A disabled or removed member, an
     * unknown identifier, and text that is neither an email nor a phone all get the same
     * {@link UsernameNotFoundException}, which Spring answers (with its dummy password check) like a wrong
     * password. The principal's name is the account id, which is what {@link ClinicContext} and
     * {@link SessionStamp} look up, so the session names the account whichever identifier opened it.
     * The session carries no roles: what the caller may do is read from the membership on every request.
     */
    @Bean
    UserDetailsService userDetails(JdbcClient jdbc) {
        return identifier -> {
            SignInIdentifier.Parsed parsed = SignInIdentifier.parse(identifier);
            String sql = switch (parsed.kind()) {
                case EMAIL -> "SELECT a.id, a.password_hash FROM accounts a WHERE a.email = :value " + ACTIVE_ONCE;
                case PHONE -> "SELECT a.id, a.password_hash FROM accounts a WHERE a.phone = :value " + ACTIVE_ONCE;
                case UNKNOWN -> null;
            };
            if (sql == null) throw new UsernameNotFoundException("Invalid credentials.");
            return jdbc.sql(sql).param("value", parsed.value())
                    .query((rs, row) -> User.withUsername(rs.getString("id"))
                            .password(rs.getString("password_hash")).authorities(AuthorityUtils.NO_AUTHORITIES).build())
                    .optional().orElseThrow(() -> new UsernameNotFoundException("Invalid credentials."));
        };
    }

    /**
     * The URL rules are a coarse second layer: each area of the API needs one of that area's
     * permissions. The exact permission of each operation is checked at the entry of its
     * application service, which is where a new operation must be authorised.
     */
    @Bean
    SecurityFilterChain security(HttpSecurity http, ClinicContext clinics, SessionStamp stamps, LoginThrottle throttle,
                                 AuditService audit, SecurityProperties security,
                                 RegistrationProperties registration, LicenseService licenses,
                                 BuildReports buildReports, PlatformSettings platform,
                                 RememberedLogins remembered) throws Exception {
        http.headers(headers -> headers
                    // On every response. Strict-Transport-Security is written by Spring Security only when
                    // the request is secure, which behind a proxy comes from X-Forwarded-Proto.
                    .contentSecurityPolicy(csp -> csp.policyDirectives(security.policy()))
                    .contentTypeOptions(Customizer.withDefaults())
                    .referrerPolicy(referrer -> referrer.policy(ReferrerPolicyHeaderWriter.ReferrerPolicy.NO_REFERRER))
                    .permissionsPolicyHeader(policy -> policy.policy("camera=(self), microphone=(self), geolocation=()"))
                    .frameOptions(frames -> frames.deny())
                    .httpStrictTransportSecurity(hsts -> hsts.maxAgeInSeconds(31_536_000).includeSubDomains(false)))
                .authorizeHttpRequests(auth -> auth
                    .requestMatchers(HttpMethod.GET, "/", "/index.html", "/flutter.js", "/flutter_bootstrap.js",
                            "/flutter_service_worker.js", "/main.dart.js", "/main.dart.wasm", "/main.dart.mjs",
                            "/assets/**", "/canvaskit/**", "/icons/**", "/manifest.json", "/favicon.png",
                            "/version.json").permitAll()
                    .requestMatchers("/api/auth/csrf", "/api/auth/register", "/api/health", "/error").permitAll()
                    // A remembered device comes back, or forgets itself, without a session (D106).
                    .requestMatchers(HttpMethod.POST, "/api/auth/resume").permitAll()
                    .requestMatchers(HttpMethod.DELETE, "/api/auth/remember").permitAll()
                    // /api/app/legal: the terms and the privacy policy, read before an account exists (D103).
                    .requestMatchers(HttpMethod.GET, "/api/app/policy", "/api/app/legal").permitAll()
                    .requestMatchers("/api/statistics/**").access(anyOf(clinics, STATISTICS_READ))
                    .requestMatchers("/api/assistant/**").access(anyOf(clinics, ASSISTANT_USE))
                    .requestMatchers("/api/staff", "/api/staff/**", "/api/audit").access(anyOf(clinics, STAFF_MANAGE))
                    .requestMatchers("/api/patients/*/refunds").access(anyOf(clinics, FINANCE_REFUND))
                    .requestMatchers("/api/expenses", "/api/expenses/**").access(anyOf(clinics, EXPENSES_READ, EXPENSES_WRITE))
                    .requestMatchers("/api/finance/**").access(anyOf(clinics, FINANCE_READ))
                    .requestMatchers("/api/patients/*/payments", "/api/patients/*/charges", "/api/patients/*/ledger",
                            "/api/patients/*/ledger/**", "/api/patients/*/balance")
                        .access(anyOf(clinics, FINANCE_READ, FINANCE_WRITE))
                    .requestMatchers("/api/patients/*/medical-history").access(anyOf(clinics, MEDICAL_READ, MEDICAL_WRITE))
                    .requestMatchers("/api/patients/*/tooth-chart", "/api/patients/*/tooth-chart/**")
                        .access(anyOf(clinics, VISITS_READ, VISITS_WRITE))
                    .requestMatchers("/api/diagnosis/**", "/api/patients/*/diagnosis-forms",
                            "/api/patients/*/diagnosis-forms/**")
                        .access(anyOf(clinics, VISITS_READ, VISITS_WRITE))
                    .requestMatchers("/api/patients/*/treatment-plan", "/api/patients/*/treatment-plan/**")
                        .access(anyOf(clinics, VISITS_READ, VISITS_WRITE))
                    .requestMatchers("/api/prescriptions/**", "/api/patients/*/prescriptions",
                            "/api/patients/*/prescriptions/**")
                        .access(anyOf(clinics, PRESCRIPTIONS_READ, PRESCRIPTIONS_WRITE))
                    .requestMatchers("/api/patients/*/visits", "/api/patients/*/visits/**")
                        .access(anyOf(clinics, VISITS_READ, VISITS_WRITE))
                    .requestMatchers("/api/patients/*/attachments", "/api/patients/*/attachments/**")
                        .access(anyOf(clinics, FILES_READ, FILES_WRITE))
                    .requestMatchers("/api/appointments", "/api/appointments/**", "/api/patients/*/appointments")
                        .access(anyOf(clinics, APPOINTMENTS_READ, APPOINTMENTS_WRITE))
                    .requestMatchers("/api/clinic-lists/procedures").access(anyOf(clinics, VISITS_WRITE))
                    .requestMatchers("/api/clinic-lists/visit-reasons").access(anyOf(clinics, APPOINTMENTS_WRITE))
                    .requestMatchers("/api/clinic-lists/medicines", "/api/clinic-lists/doses",
                            "/api/clinic-lists/frequencies", "/api/clinic-lists/durations")
                        .access(anyOf(clinics, PRESCRIPTIONS_WRITE))
                    .requestMatchers("/api/clinic-lists/diseases", "/api/clinic-lists/allergies")
                        .access(anyOf(clinics, MEDICAL_WRITE))
                    .requestMatchers("/api/clinic-lists/areas", "/api/clinic-lists/occupations")
                        .access(anyOf(clinics, PATIENTS_WRITE))
                    .requestMatchers("/api/patients", "/api/patients/*").access(anyOf(clinics, PATIENTS_READ, PATIENTS_WRITE))
                    .anyRequest().authenticated())
                .addFilterBefore(new ActiveMembershipFilter(clinics, stamps, remembered), AuthorizationFilter.class)
                // The build the doctors' app says it is, kept per clinic for the owner's adoption count.
                .addFilterAfter(new BuildReportFilter(clinics, buildReports), ActiveMembershipFilter.class)
                // After the caller is known to be a current member: the clinic's licence (P2 of docs/PLATFORM_READINESS.md).
                .addFilterAfter(new LicenseFilter(clinics, licenses), ActiveMembershipFilter.class)
                // A closed registration answers before anything else, even before the CSRF check.
                .addFilterBefore(new RegistrationGate(registration, platform), CsrfFilter.class)
                // A locked identifier or address answers 429 before the password is looked at.
                .addFilterBefore(new LoginThrottleFilter(throttle), UsernamePasswordAuthenticationFilter.class)
                // LoginThrottleFilter makes "identifier" the form's one name (the old "email" is read when it is absent).
                .formLogin(form -> form.loginProcessingUrl("/api/auth/login")
                    .usernameParameter(LoginThrottleFilter.IDENTIFIER)
                    .successHandler((req, res, auth) -> {
                        // The session lives only while the password it was opened with does; auth names the account id.
                        stamps.remember(req.getSession(), auth.getName());
                        throttle.clear(req.getParameter(LoginThrottleFilter.IDENTIFIER));
                        clinics.find(auth).ifPresent(actor ->
                                audit.recordAlone(actor, AuditService.Action.LOGIN, actor.accountId()));
                        res.setStatus(204);
                    })
                    .failureHandler((req, res, ex) -> {
                        // Unknown identifier, wrong password, and a disabled member count and answer alike.
                        throttle.recordFailure(req.getParameter(LoginThrottleFilter.IDENTIFIER), req.getRemoteAddr());
                        error(res, 401, "INVALID_CREDENTIALS");
                    }))
                .logout(logout -> logout.logoutUrl("/api/auth/logout")
                    .deleteCookies("JSESSIONID")
                    .addLogoutHandler((req, res, auth) -> remembered.forget(RememberController.token(req)))
                    .logoutSuccessHandler((req, res, auth) -> {
                        if (auth != null) {
                            clinics.find(auth).ifPresent(actor ->
                                    audit.recordAlone(actor, AuditService.Action.LOGOUT, actor.accountId()));
                        }
                        res.setStatus(204);
                    }))
                .exceptionHandling(errors -> errors
                    .authenticationEntryPoint((req, res, ex) -> error(res, 401, "AUTHENTICATION_REQUIRED"))
                    .accessDeniedHandler((req, res, ex) -> error(res, 403, "ACCESS_DENIED")))
                .requestCache(cache -> cache.disable())
                .httpBasic(basic -> basic.disable());
        // Session-backed CSRF protection and session-fixation protection remain enabled.
        return http.build();
    }

    /** Grants a signed-in member who holds at least one of the permissions now. */
    private static AuthorizationManager<RequestAuthorizationContext> anyOf(ClinicContext clinics,
                                                                           Permission... permissions) {
        return (authentication, request) -> {
            Authentication caller = authentication.get();
            boolean signedIn = caller != null && caller.isAuthenticated()
                    && !(caller instanceof AnonymousAuthenticationToken);
            return new AuthorizationDecision(signedIn && clinics.find(caller)
                    .map(actor -> Arrays.stream(permissions).anyMatch(actor::can)).orElse(false));
        };
    }

    static void error(HttpServletResponse response, int status, String code) throws java.io.IOException {
        error(response, status, code, null);
    }

    /** { extra} is one more JSON member of the problem, already written, or null. */
    static void error(HttpServletResponse response, int status, String code, String extra) throws java.io.IOException {
        response.setStatus(status);
        response.setContentType("application/problem+json");
        response.getWriter().write("{\"type\":\"about:blank\",\"status\":" + status + ",\"code\":\"" + code + "\""
                + (extra == null ? "" : "," + extra) + "}");
    }
}
