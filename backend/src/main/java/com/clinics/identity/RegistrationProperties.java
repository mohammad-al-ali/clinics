package com.clinics.identity;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * {@code enabled}: whether POST /api/auth/register is open. It is open by default (D81): a doctor creates the clinic's
 * account himself and starts a trial. {@code maxPerAddressPerDay} bounds how many clinics one client address may
 * register in 24 hours; it is generous because many people share one address behind a mobile carrier.
 */
@ConfigurationProperties("clinics.registration")
public record RegistrationProperties(@DefaultValue("true") boolean enabled, @DefaultValue("10") int maxPerAddressPerDay) {}
