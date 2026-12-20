package com.clinics.updates;

import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.LongSupplier;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Component;

/**
 * A count per client address per minute for the public policy route, in memory like the assistant's limits (one server).
 * An address is the left element of X-Forwarded-For behind the proxy, so the limit is only as good as the proxy
 * (backend/README.md, "Behind a reverse proxy"). Many clinics behind one carrier address share a count, so the default is
 * generous: a healthy app asks a few times a day.
 */
@Component
class PolicyRateLimiter {
    private static final int REMEMBERED = 10_000;

    private record Count(long minute, int requests) {}

    private final int perMinute;
    private final LongSupplier millis;
    private final Map<String, Count> counts = new ConcurrentHashMap<>();

    @Autowired
    PolicyRateLimiter(UpdateProperties properties) {
        this(properties.policyPerMinute(), System::currentTimeMillis);
    }

    PolicyRateLimiter(int perMinute, LongSupplier millis) {
        this.perMinute = perMinute;
        this.millis = millis;
    }

    /** True when this request is within the address's allowance for the current minute. */
    boolean allow(String address) {
        long minute = millis.getAsLong() / 60_000;
        if (counts.size() >= REMEMBERED) counts.entrySet().removeIf(entry -> entry.getValue().minute() < minute);
        if (counts.size() >= REMEMBERED) counts.clear();
        int requests = counts.merge(address == null ? "" : address, new Count(minute, 1),
                (old, fresh) -> old.minute() == minute ? new Count(minute, old.requests() + 1) : fresh).requests();
        return requests <= perMinute;
    }
}
