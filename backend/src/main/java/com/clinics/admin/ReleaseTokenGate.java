package com.clinics.admin;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.LongSupplier;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Component;
import com.clinics.updates.UpdateProperties;

/**
 * The only thing that guards the CI route (docs/RELEASES.md, "Registering a release from CI"): a secret the server never
 * holds. It holds the SHA-256 of the token ({@code clinics.updates.release-token-sha256}), hashes what a caller sends and
 * compares the two hashes in constant time. A blank (or malformed) setting means there is no route. Wrong tokens are counted
 * per client address per minute in memory, like the policy route's limit; with a token of 256 bits guessing is not a risk
 * to begin with, and the count only keeps a script from filling the log. The address is only as good as the proxy
 * (backend/README.md, "Behind a reverse proxy").
 */
@Component
class ReleaseTokenGate {
    private static final Logger LOG = LoggerFactory.getLogger(ReleaseTokenGate.class);
    private static final Pattern SHA256 = Pattern.compile("[0-9a-fA-F]{64}");
    private static final int REMEMBERED = 10_000;
    /** Every call from one address, right token or not, in a minute. CI makes one. */
    static final int REQUESTS_PER_MINUTE = 30;
    /** A header longer than this is not a token, and is not hashed. */
    private static final int LONGEST_TOKEN = 512;

    private record Count(long minute, int calls) {}

    private final byte[] expected;
    private final int failuresPerMinute;
    private final LongSupplier millis;
    private final Map<String, Count> requests = new ConcurrentHashMap<>();
    private final Map<String, Count> failures = new ConcurrentHashMap<>();

    @Autowired
    ReleaseTokenGate(UpdateProperties properties) {
        this(properties.releaseTokenSha256(), properties.releaseTokenFailuresPerMinute(), System::currentTimeMillis);
    }

    ReleaseTokenGate(String sha256, int failuresPerMinute, LongSupplier millis) {
        String configured = sha256 == null ? "" : sha256.strip();
        if (configured.isEmpty()) {
            this.expected = null;
        } else if (!SHA256.matcher(configured).matches()) {
            LOG.warn("clinics.updates.release-token-sha256 is not 64 hexadecimal characters; the release registration route is off.");
            this.expected = null;
        } else {
            this.expected = HexFormat.of().parseHex(configured);
        }
        this.failuresPerMinute = failuresPerMinute;
        this.millis = millis;
    }

    boolean enabled() {
        return expected != null;
    }

    /** True when the token hashes to the configured value. The comparison does not stop at the first different byte. */
    boolean matches(String token) {
        if (expected == null || token == null || token.length() > LONGEST_TOKEN) return false;
        return MessageDigest.isEqual(sha256(token.getBytes(StandardCharsets.UTF_8)), expected);
    }

    /** Counts a call; false when this address has made too many calls this minute. */
    boolean allow(String address) {
        return count(requests, address) <= REQUESTS_PER_MINUTE;
    }

    /** True when this address already sent as many wrong tokens this minute as are allowed. */
    boolean locked(String address) {
        Count count = failures.get(key(address));
        return count != null && count.minute() == minute() && count.calls() >= failuresPerMinute;
    }

    void failed(String address) {
        count(failures, address);
    }

    private int count(Map<String, Count> counts, String address) {
        long minute = minute();
        if (counts.size() >= REMEMBERED) counts.entrySet().removeIf(entry -> entry.getValue().minute() < minute);
        if (counts.size() >= REMEMBERED) counts.clear();
        return counts.merge(key(address), new Count(minute, 1),
                (old, fresh) -> old.minute() == minute ? new Count(minute, old.calls() + 1) : fresh).calls();
    }

    private long minute() {
        return millis.getAsLong() / 60_000;
    }

    private static String key(String address) {
        return address == null ? "" : address;
    }

    private static byte[] sha256(byte[] bytes) {
        try {
            return MessageDigest.getInstance("SHA-256").digest(bytes);
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }
}
