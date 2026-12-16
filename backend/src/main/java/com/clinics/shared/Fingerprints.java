package com.clinics.shared;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.ObjectMapper;

/** The SHA-256 of a request, to tell an exact repeat of a create from another request that reuses its id. */
public final class Fingerprints {
    private Fingerprints() {}

    public static String of(ObjectMapper json, Object request) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(json.writeValueAsBytes(request)));
        } catch (NoSuchAlgorithmException | JacksonException failure) {
            throw new IllegalStateException("Unable to fingerprint the request.", failure);
        }
    }

    /** The error for an id that belongs to another request, or to another clinic's record. */
    public static ApiException idInUse() {
        return ApiException.conflict("IDEMPOTENCY_CONFLICT", "This id or key was already used for a different request.");
    }
}
