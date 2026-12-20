package com.clinics.updates;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;

/**
 * Which build of the doctors' app each clinic last used: what a signed-in request says in X-Clinics-Build. It is written
 * when the value changes and otherwise at most once an hour, so it costs almost nothing per request. A phone that is
 * offline keeps its last value, and a clinic with two devices shows whichever spoke last. The build comes from the app and
 * is only a statistic: nothing is decided on it except an estimate of who a change would reach.
 */
@Service
public class BuildReports {
    private static final Logger LOG = LoggerFactory.getLogger(BuildReports.class);
    /** More clinics than this and the memory of what was written is dropped, which only means a few extra writes. */
    private static final int REMEMBERED = 20_000;

    private record Written(int build, Instant at) {}

    private final JdbcClient jdbc;
    private final Duration every;
    private final Map<String, Written> written = new ConcurrentHashMap<>();

    public BuildReports(JdbcClient jdbc, UpdateProperties properties) {
        this.jdbc = jdbc;
        this.every = properties.reportEvery();
    }

    /** Never throws: a statistic must not fail a request. */
    public void report(String clinicId, int build, Instant now) {
        Written last = written.get(clinicId);
        if (last != null && last.build() == build && last.at().plus(every).isAfter(now)) return;
        try {
            jdbc.sql("UPDATE clinics SET last_build = :build, last_build_at = :now WHERE id = :id")
                    .param("build", build).param("now", LocalDateTime.ofInstant(now, ZoneOffset.UTC)).param("id", clinicId).update();
            if (written.size() >= REMEMBERED) written.clear();
            written.put(clinicId, new Written(build, now));
        } catch (DataAccessException unwritable) {
            LOG.warn("A reported build could not be recorded.");
        }
    }

    /** Clinics per reported build, and how many never reported one. */
    public record Adoption(Map<Integer, Long> byBuild, long unknown, long total) {}

    public Adoption adoption() {
        Map<Integer, Long> byBuild = new LinkedHashMap<>();
        long[] unknown = {0};
        jdbc.sql("SELECT last_build, COUNT(*) FROM clinics GROUP BY last_build ORDER BY last_build").query((rs, row) -> {
            int build = rs.getInt(1);
            if (rs.wasNull()) unknown[0] = rs.getLong(2);
            else byBuild.put(build, rs.getLong(2));
            return null;
        }).list();
        long total = unknown[0] + byBuild.values().stream().mapToLong(Long::longValue).sum();
        return new Adoption(byBuild, unknown[0], total);
    }
}
