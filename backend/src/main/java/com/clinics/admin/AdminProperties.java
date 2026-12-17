package com.clinics.admin;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * {@code bootstrapUsername} and {@code bootstrapPassword} create the first administrator when there is none
 * (CLINICS_ADMIN_USERNAME, CLINICS_ADMIN_PASSWORD); remove them from the environment afterwards.
 * {@code secretKey} is the base64 of 32 random bytes (CLINICS_SECRET_KEY) that seals the authenticator secrets
 * at rest; without it nobody can enrol an authenticator, and the administrator cannot sign in.
 */
@ConfigurationProperties("clinics.admin")
public record AdminProperties(@DefaultValue("") String bootstrapUsername, @DefaultValue("") String bootstrapPassword,
                              @DefaultValue("") String secretKey) {
    /** A configuration object is easy to log by accident; it must never print the password or the key. */
    @Override
    public String toString() {
        return "AdminProperties[]";
    }
}
