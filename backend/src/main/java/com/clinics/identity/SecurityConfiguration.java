package com.clinics.identity;

import java.util.Locale;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.core.userdetails.User;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;

@Configuration
public class SecurityConfiguration {
    @Bean
    PasswordEncoder passwordEncoder() { return new BCryptPasswordEncoder(12); }

    @Bean
    UserDetailsService userDetails(JdbcClient jdbc) {
        return rawEmail -> jdbc.sql("SELECT email, password_hash FROM doctors WHERE email = :email")
                .param("email", rawEmail.strip().toLowerCase(Locale.ROOT))
                .query((rs, row) -> User.withUsername(rs.getString("email"))
                        .password(rs.getString("password_hash")).roles("DOCTOR").build())
                .optional().orElseThrow(() -> new UsernameNotFoundException("Invalid credentials."));
    }

    @Bean
    SecurityFilterChain security(HttpSecurity http) throws Exception {
        http.authorizeHttpRequests(auth -> auth
                    .requestMatchers(HttpMethod.GET, "/", "/index.html", "/flutter.js", "/flutter_bootstrap.js",
                            "/flutter_service_worker.js", "/main.dart.js", "/main.dart.wasm", "/main.dart.mjs",
                            "/assets/**", "/canvaskit/**", "/icons/**", "/manifest.json", "/favicon.png",
                            "/version.json").permitAll()
                    .requestMatchers("/api/auth/csrf", "/api/auth/register", "/error").permitAll()
                    .requestMatchers(HttpMethod.PUT, "/api/patients/*").hasRole("DOCTOR")
                    .requestMatchers("/api/statistics/activity").hasRole("DOCTOR")
                    .requestMatchers("/api/patients/*/attachments", "/api/patients/*/attachments/**",
                            "/api/patients/*/visits", "/api/patients/*/visits/**",
                            "/api/patients/*/medical-history", "/api/patients/*/payments", "/api/patients/*/charges",
                            "/api/patients/*/ledger", "/api/patients/*/ledger/**",
                            "/api/patients/*/balance").hasRole("DOCTOR")
                    .requestMatchers("/api/assistant/**").hasRole("DOCTOR")
                    .anyRequest().authenticated())
                .formLogin(form -> form.loginProcessingUrl("/api/auth/login").usernameParameter("email")
                    .successHandler((req, res, auth) -> res.setStatus(204))
                    .failureHandler((req, res, ex) -> error(res, 401, "INVALID_CREDENTIALS")))
                .logout(logout -> logout.logoutUrl("/api/auth/logout")
                    .deleteCookies("JSESSIONID")
                    .logoutSuccessHandler((req, res, auth) -> res.setStatus(204)))
                .exceptionHandling(errors -> errors
                    .authenticationEntryPoint((req, res, ex) -> error(res, 401, "AUTHENTICATION_REQUIRED"))
                    .accessDeniedHandler((req, res, ex) -> error(res, 403, "ACCESS_DENIED")))
                .requestCache(cache -> cache.disable())
                .httpBasic(basic -> basic.disable());
        // Session-backed CSRF protection and session-fixation protection remain enabled.
        return http.build();
    }

    private static void error(HttpServletResponse response, int status, String code) throws java.io.IOException {
        response.setStatus(status);
        response.setContentType("application/problem+json");
        response.getWriter().write("{\"type\":\"about:blank\",\"status\":" + status + ",\"code\":\"" + code + "\"}");
    }
}
