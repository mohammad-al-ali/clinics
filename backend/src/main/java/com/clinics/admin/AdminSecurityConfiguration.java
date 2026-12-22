package com.clinics.admin;

import java.io.IOException;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.access.intercept.AuthorizationFilter;

/**
 * The administrator's own security chain, ahead of the clinics' one and matching only /admin. It keeps no servlet session
 * and sets no cookie, so there is nothing to forge across sites and no CSRF token to ask for: the caller proves itself
 * with a bearer token on every request. Each route names the kind of token it accepts. The exceptions are the login and
 * the two device routes that sign in with a phone's signature, which take none.
 */
@Configuration
@EnableConfigurationProperties(AdminProperties.class)
class AdminSecurityConfiguration {
    @Bean
    @Order(1)
    SecurityFilterChain adminSecurity(HttpSecurity http, AdminSessions sessions) throws Exception {
        http.securityMatcher("/admin/**")
                .csrf(csrf -> csrf.disable())
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .headers(headers -> headers
                        .contentTypeOptions(Customizer.withDefaults())
                        .frameOptions(frames -> frames.deny())
                        .httpStrictTransportSecurity(hsts -> hsts.maxAgeInSeconds(31_536_000)))
                .authorizeHttpRequests(auth -> auth
                        .requestMatchers(HttpMethod.POST, "/admin/api/auth/login").permitAll()
                        .requestMatchers(HttpMethod.POST, "/admin/api/auth/mfa").hasAuthority("PENDING_MFA")
                        .requestMatchers("/admin/api/auth/enrol/**").hasAuthority("ENROLLING")
                        // A new administrator's temporary password opens only the step that replaces it.
                        .requestMatchers(HttpMethod.POST, "/admin/api/auth/password/initial").hasAuthority("PASSWORD_CHANGE")
                        // A phone proves itself with a signature, so these two take no token. Step-up needs a full one (below).
                        .requestMatchers(HttpMethod.POST, "/admin/api/auth/device/challenge", "/admin/api/auth/device/login").permitAll()
                        .anyRequest().hasAuthority("FULL"))
                .addFilterBefore(new AdminTokenFilter(sessions), AuthorizationFilter.class)
                .exceptionHandling(errors -> errors
                        .authenticationEntryPoint((req, res, ex) -> error(res, 401, "AUTHENTICATION_REQUIRED"))
                        // Only a token of the wrong kind gets here (the others are refused as unsigned): start again.
                        .accessDeniedHandler((req, res, ex) -> error(res, 401, "AUTHENTICATION_REQUIRED")))
                .requestCache(cache -> cache.disable())
                .logout(logout -> logout.disable())
                .httpBasic(basic -> basic.disable())
                .formLogin(form -> form.disable());
        return http.build();
    }

    private static void error(HttpServletResponse response, int status, String code) throws IOException {
        response.setStatus(status);
        response.setContentType("application/problem+json");
        response.getWriter().write("{\"type\":\"about:blank\",\"status\":" + status + ",\"code\":\"" + code + "\"}");
    }
}
