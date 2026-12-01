package com.clinics.identity;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * Sign-in throttling and response headers (increment 1.4). After {@code maxFailuresPerEmail}
 * failures for one email, or {@code maxFailuresPerIp} for one client address, inside
 * {@code failureWindow}, that key is locked for {@code lockDuration}. Tests may lower the limits.
 *
 * @param contentSecurityPolicy the Content-Security-Policy header; blank means {@link #DEFAULT_CSP}
 */
@ConfigurationProperties("clinics.security")
public record SecurityProperties(
        @DefaultValue("5") int maxFailuresPerEmail,
        @DefaultValue("30") int maxFailuresPerIp,
        @DefaultValue("15m") Duration failureWindow,
        @DefaultValue("15m") Duration lockDuration,
        @DefaultValue("") String contentSecurityPolicy) {

    /** For the Flutter web app served from the same origin as the API. Relax it by configuration, not by rebuilding. */
    public static final String DEFAULT_CSP = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; "
            + "style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self'; connect-src 'self'; "
            + "worker-src 'self' blob:; media-src 'self' blob:; object-src 'none'; base-uri 'self'; "
            + "form-action 'self'; frame-ancestors 'none'";

    public String policy() {
        return contentSecurityPolicy == null || contentSecurityPolicy.isBlank() ? DEFAULT_CSP : contentSecurityPolicy.strip();
    }
}
