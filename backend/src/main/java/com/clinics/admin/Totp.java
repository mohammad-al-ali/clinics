package com.clinics.admin;

import java.nio.ByteBuffer;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.time.Instant;
import java.util.OptionalLong;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;

/**
 * Time-based one-time passwords as in RFC 6238 (HMAC-SHA1, 30 second steps, six digits), which every authenticator
 * app understands. Built on the JDK's HMAC; the unit test runs the RFC's own vectors. A code is accepted for the
 * current step and one step either side, and only once: the caller passes the last step it accepted.
 */
final class Totp {
    static final int DIGITS = 6;
    static final long STEP_SECONDS = 30;

    private Totp() {}

    static int code(byte[] secret, long step, int digits) {
        try {
            Mac mac = Mac.getInstance("HmacSHA1");
            mac.init(new SecretKeySpec(secret, "HmacSHA1"));
            byte[] hash = mac.doFinal(ByteBuffer.allocate(8).putLong(step).array());
            int offset = hash[hash.length - 1] & 0x0f;
            int binary = ((hash[offset] & 0x7f) << 24) | ((hash[offset + 1] & 0xff) << 16)
                    | ((hash[offset + 2] & 0xff) << 8) | (hash[offset + 3] & 0xff);
            int modulus = 1;
            for (int i = 0; i < digits; i++) modulus *= 10;
            return binary % modulus;
        } catch (GeneralSecurityException failure) {
            throw new IllegalStateException(failure);
        }
    }

    static long stepAt(Instant time) {
        return Math.floorDiv(time.getEpochSecond(), STEP_SECONDS);
    }

    /** The step the code belongs to, if it is a valid code for a step after {@code lastAcceptedStep}. */
    static OptionalLong match(byte[] secret, String submitted, Instant now, long lastAcceptedStep) {
        if (submitted == null) return OptionalLong.empty();
        String digits = submitted.strip().replace(" ", "");
        if (digits.length() != DIGITS || !digits.chars().allMatch(c -> c >= '0' && c <= '9')) return OptionalLong.empty();
        long current = stepAt(now);
        OptionalLong found = OptionalLong.empty();
        // Check every candidate, so the time taken does not say which step matched.
        for (long step = current - 1; step <= current + 1; step++) {
            String expected = String.format("%0" + DIGITS + "d", code(secret, step, DIGITS));
            boolean same = MessageDigest.isEqual(expected.getBytes(java.nio.charset.StandardCharsets.US_ASCII),
                    digits.getBytes(java.nio.charset.StandardCharsets.US_ASCII));
            if (same && step > lastAcceptedStep) found = OptionalLong.of(step);
        }
        return found;
    }

    /** RFC 4648 base32 without padding, the form authenticator apps take. */
    static String base32(byte[] data) {
        String alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
        StringBuilder out = new StringBuilder();
        int buffer = 0, bits = 0;
        for (byte value : data) {
            buffer = (buffer << 8) | (value & 0xff);
            bits += 8;
            while (bits >= 5) {
                out.append(alphabet.charAt((buffer >> (bits - 5)) & 31));
                bits -= 5;
            }
        }
        if (bits > 0) out.append(alphabet.charAt((buffer << (5 - bits)) & 31));
        return out.toString();
    }
}
