package com.clinics.assistant;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayDeque;
import java.util.Deque;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.Semaphore;
import org.springframework.stereotype.Component;

/**
 * Protects the provider quota: a rate limit per signed-in account and a global concurrency bound.
 * State is in memory, which matches the single-instance pilot.
 */
@Component
class AssistantLimits {
    private final AssistantProperties properties;
    private final Semaphore running;
    private final Map<String, Deque<Instant>> calls = new ConcurrentHashMap<>();

    AssistantLimits(AssistantProperties properties) {
        this.properties = properties;
        this.running = new Semaphore(Math.max(1, properties.maxConcurrent()));
    }

    /** Counts one request for the account and holds a model slot until the permit is closed. */
    Permit acquire(String accountId) {
        Instant now = Instant.now();
        Deque<Instant> recent = calls.computeIfAbsent(accountId, ignored -> new ArrayDeque<>());
        synchronized (recent) {
            Instant dayAgo = now.minus(Duration.ofDays(1));
            while (!recent.isEmpty() && !recent.peekFirst().isAfter(dayAgo)) recent.pollFirst();
            Instant minuteAgo = now.minusSeconds(60);
            long lastMinute = recent.stream().filter(time -> time.isAfter(minuteAgo)).count();
            if (lastMinute >= properties.perDoctorPerMinute() || recent.size() >= properties.perDoctorPerDay()) {
                throw AssistantErrors.rateLimited();
            }
            if (!running.tryAcquire()) throw AssistantErrors.unavailable();
            recent.addLast(now);
        }
        return running::release;
    }

    interface Permit extends AutoCloseable {
        @Override
        void close();
    }
}
