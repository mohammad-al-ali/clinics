package com.clinics.identity;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * Whether POST /api/auth/register is open. It is closed by default: a clinic is created by the super
 * admin (a later increment). Turn it on only for local development and the browser test.
 */
@ConfigurationProperties("clinics.registration")
public record RegistrationProperties(@DefaultValue("false") boolean enabled) {}
