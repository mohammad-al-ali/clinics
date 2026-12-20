package com.clinics.admin;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.servlet.util.matcher.PathPatternRequestMatcher;

/**
 * A chain of its own for the one machine route {@code POST /api/app/releases}, ahead of the clinics' chain and behind the
 * administrator's. It matches exactly that method and path, so CSRF is switched off for that and for nothing else: every other
 * request (including another method on the same path) stays in the clinics' chain with its CSRF check, its session, its licence
 * and membership filters. This chain has no session and no filter of its own: the route checks {@code X-Release-Token} itself.
 * The build-header and maintenance filter is a servlet filter ahead of every chain and skips this route too (AppPolicyFilter).
 */
@Configuration
class ReleaseTokenSecurityConfiguration {
    @Bean
    @Order(2)
    SecurityFilterChain releaseTokenSecurity(HttpSecurity http) throws Exception {
        http.securityMatcher(PathPatternRequestMatcher.withDefaults().matcher(HttpMethod.POST, "/api/app/releases"))
                .csrf(csrf -> csrf.disable())
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .headers(headers -> headers
                        .contentSecurityPolicy(csp -> csp.policyDirectives("default-src 'none'; frame-ancestors 'none'"))
                        .contentTypeOptions(Customizer.withDefaults())
                        .frameOptions(frames -> frames.deny())
                        .httpStrictTransportSecurity(hsts -> hsts.maxAgeInSeconds(31_536_000)))
                .authorizeHttpRequests(auth -> auth.anyRequest().permitAll())
                .requestCache(cache -> cache.disable())
                .logout(logout -> logout.disable())
                .httpBasic(basic -> basic.disable())
                .formLogin(form -> form.disable());
        return http.build();
    }
}
