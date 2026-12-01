package com.clinics.identity;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.boot.context.properties.bind.Binder;
import org.springframework.boot.context.properties.source.MapConfigurationPropertySource;
import org.yaml.snakeyaml.LoaderOptions;
import org.yaml.snakeyaml.Yaml;
import org.yaml.snakeyaml.constructor.SafeConstructor;

/**
 * The shipped defaults, which the integration tests override: registration closed, the sign-in
 * limits, graceful shutdown, and the proxy setting. Reads the application's own configuration.
 */
class SecurityDefaultsTest {
    @Test
    void propertiesDefaultToAClosedRegistrationAndTheAgreedLimits() {
        var source = new Binder(new MapConfigurationPropertySource(Map.of()));
        assertThat(source.bindOrCreate("clinics.registration", RegistrationProperties.class).enabled()).isFalse();
        SecurityProperties security = source.bindOrCreate("clinics.security", SecurityProperties.class);
        assertThat(security.maxFailuresPerEmail()).isEqualTo(5);
        assertThat(security.maxFailuresPerIp()).isEqualTo(30);
        assertThat(security.failureWindow()).isEqualTo(Duration.ofMinutes(15));
        assertThat(security.lockDuration()).isEqualTo(Duration.ofMinutes(15));
        assertThat(security.policy()).isEqualTo(SecurityProperties.DEFAULT_CSP);
    }

    @Test
    void theContentSecurityPolicyIsAProperty() {
        var custom = new Binder(new MapConfigurationPropertySource(Map.of("clinics.security.content-security-policy",
                "default-src 'none'"))).bindOrCreate("clinics.security", SecurityProperties.class);
        assertThat(custom.policy()).isEqualTo("default-src 'none'");
        assertThat(SecurityProperties.DEFAULT_CSP).contains("default-src 'self'", "script-src 'self' 'wasm-unsafe-eval'",
                "object-src 'none'", "frame-ancestors 'none'", "worker-src 'self' blob:");
    }

    @Test
    @SuppressWarnings("unchecked")
    void applicationYmlClosesRegistrationTrustsForwardHeadersAndShutsDownGracefully() throws Exception {
        Map<String, Object> yaml;
        try (InputStream input = Files.newInputStream(Path.of("src/main/resources/application.yml"))) {
            yaml = new Yaml(new SafeConstructor(new LoaderOptions())).load(input);
        }
        var clinics = (Map<String, Map<String, Object>>) yaml.get("clinics");
        assertThat(clinics.get("registration").get("enabled")).isEqualTo("${CLINICS_REGISTRATION_ENABLED:false}");
        var server = (Map<String, Object>) yaml.get("server");
        assertThat(server).containsEntry("shutdown", "graceful").containsEntry("forward-headers-strategy", "framework");
        var spring = (Map<String, Map<String, Object>>) yaml.get("spring");
        assertThat(spring.get("lifecycle")).containsEntry("timeout-per-shutdown-phase", "20s");
        var hikari = (Map<String, Object>) ((Map<String, Object>) spring.get("datasource")).get("hikari");
        assertThat(hikari).containsEntry("maximum-pool-size", "${DB_POOL_MAX:10}");
    }
}
