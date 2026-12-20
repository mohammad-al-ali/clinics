package com.clinics.updates;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;
import org.springframework.context.annotation.Configuration;

/**
 * {@code cacheTtl}: how long the server keeps the owner's releases and minimum builds in memory before it reads them again
 * (an administrator's change in this process applies at once, whatever this says). {@code policyPerMinute}: how many
 * requests one client address may make to the public policy route in a minute. {@code reportEvery}: how often one clinic's
 * reported build is written, unless it changed. {@code releaseTokenSha256}: the SHA-256 (64 hex) of the secret that lets CI
 * register a STAGED release (docs/RELEASES.md, "Registering a release from CI"); blank means the route does not exist.
 * {@code releaseTokenFailuresPerMinute}: wrong tokens one client address may send in a minute before it is refused.
 */
@ConfigurationProperties("clinics.updates")
public record UpdateProperties(@DefaultValue("30s") Duration cacheTtl, @DefaultValue("60") int policyPerMinute,
                               @DefaultValue("1h") Duration reportEvery, @DefaultValue("") String releaseTokenSha256,
                               @DefaultValue("10") int releaseTokenFailuresPerMinute) {
    @Configuration
    @EnableConfigurationProperties(UpdateProperties.class)
    static class Registration {}
}
