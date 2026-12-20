package com.clinics.updates;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.LongSupplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import com.clinics.updates.UpdatePolicy.AppState;
import com.clinics.updates.UpdatePolicy.Decision;
import com.clinics.updates.UpdatePolicy.Release;
import com.clinics.updates.UpdatePolicy.Window;

/**
 * The owner's releases and policy as the server reads them on every request (the public route and the refusal of an old
 * build). They are kept in memory for a short time so a request does not read the database, and dropped the moment an
 * administrator's change commits in this process. With more than one server process a change would take up to the cache
 * time to reach the others; the pilot has one. When the database cannot be read the last good copy keeps serving, and with
 * none the server enforces nothing, so a hiccup of its own never locks a clinic out.
 */
@Service
public class UpdatePolicies {
    private static final Logger LOG = LoggerFactory.getLogger(UpdatePolicies.class);

    private record Snapshot(Map<AppId, AppState> apps, long loadedAt) {}

    private final JdbcClient jdbc;
    private final long ttlNanos;
    private final LongSupplier nanos;
    private final AtomicLong generation = new AtomicLong();
    private volatile Snapshot snapshot;

    @Autowired
    public UpdatePolicies(JdbcClient jdbc, UpdateProperties properties) {
        this(jdbc, properties.cacheTtl(), System::nanoTime);
    }

    UpdatePolicies(JdbcClient jdbc, Duration ttl, LongSupplier nanos) {
        this.jdbc = jdbc;
        this.ttlNanos = ttl.toNanos();
        this.nanos = nanos;
    }

    /** What the app with this build, in this rollout bucket, must do now. */
    public Decision evaluate(AppId app, int build, String installId, Instant now) {
        return UpdatePolicy.decide(state(app), build, UpdatePolicy.bucket(installId), now);
    }

    /** From memory when fresh. Never throws: see the class comment. */
    public AppState state(AppId app) {
        Snapshot current = snapshot;
        if (current != null && nanos.getAsLong() - current.loadedAt() < ttlNanos) return current.apps().getOrDefault(app, AppState.EMPTY);
        long started = generation.get();
        try {
            Map<AppId, AppState> fresh = loadAll();
            // A change that committed while this was reading must not be hidden by what was read before it.
            if (generation.get() == started) snapshot = new Snapshot(fresh, nanos.getAsLong());
            return fresh.getOrDefault(app, AppState.EMPTY);
        } catch (DataAccessException unreadable) {
            LOG.warn("The update policy could not be read; serving the last copy, or none.");
            return current == null ? AppState.EMPTY : current.apps().getOrDefault(app, AppState.EMPTY);
        }
    }

    /** Straight from the database, for an administrator inside a transaction. */
    public AppState load(AppId app) {
        return loadAll().getOrDefault(app, AppState.EMPTY);
    }

    /** Drops the copy now. */
    public void invalidate() {
        generation.incrementAndGet();
        snapshot = null;
    }

    /** Drops the copy when the surrounding transaction commits (now when there is none), so nobody caches the old data again. */
    public void invalidateAfterCommit() {
        if (!TransactionSynchronizationManager.isSynchronizationActive()) {
            invalidate();
            return;
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCompletion(int status) {
                invalidate();
            }
        });
    }

    private Map<AppId, AppState> loadAll() {
        Map<AppId, List<Release>> releases = new EnumMap<>(AppId.class);
        jdbc.sql("SELECT app, build, version_name, apk_url, sha256, size_bytes, notes_ar, status, requirement, mandatory_from, "
                        + "rollout_percent FROM app_release ORDER BY app, build")
                .query((rs, row) -> {
                    LocalDateTime from = rs.getObject("mandatory_from", LocalDateTime.class);
                    releases.computeIfAbsent(AppId.valueOf(rs.getString("app")), key -> new ArrayList<>()).add(new Release(
                            rs.getInt("build"), rs.getString("version_name"), rs.getString("apk_url"), rs.getString("sha256"),
                            rs.getLong("size_bytes"), rs.getString("notes_ar"), ReleaseStatus.valueOf(rs.getString("status")),
                            ReleaseRequirement.valueOf(rs.getString("requirement")), from == null ? null : from.toInstant(ZoneOffset.UTC),
                            rs.getInt("rollout_percent")));
                    return null;
                }).list();
        Map<AppId, AppState> apps = new EnumMap<>(AppId.class);
        jdbc.sql("SELECT app, min_build, maintenance_message, maintenance_until FROM app_policy").query((rs, row) -> {
            AppId app = AppId.valueOf(rs.getString("app"));
            LocalDateTime until = rs.getObject("maintenance_until", LocalDateTime.class);
            apps.put(app, new AppState(rs.getInt("min_build"),
                    until == null ? null : new Window(rs.getString("maintenance_message"), until.toInstant(ZoneOffset.UTC)),
                    List.copyOf(releases.getOrDefault(app, List.of()))));
            return null;
        }).list();
        return apps;
    }
}
