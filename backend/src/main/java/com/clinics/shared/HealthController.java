package com.clinics.shared;

import java.util.Map;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * For a load balancer or an uptime monitor: unauthenticated, and it says nothing but whether the
 * database answers. No version, no address, no error text.
 */
@RestController
public class HealthController {
    private final JdbcClient jdbc;

    public HealthController(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    @GetMapping("/api/health")
    public ResponseEntity<Map<String, String>> health() {
        boolean up;
        try {
            up = Integer.valueOf(1).equals(jdbc.sql("SELECT 1").query(Integer.class).single());
        } catch (RuntimeException unreachable) {
            up = false;
        }
        return ResponseEntity.status(up ? HttpStatus.OK : HttpStatus.SERVICE_UNAVAILABLE)
                .cacheControl(CacheControl.noStore()).body(Map.of("status", up ? "UP" : "DOWN"));
    }
}
