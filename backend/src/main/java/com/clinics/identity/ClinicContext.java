package com.clinics.identity;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Component;
import com.clinics.shared.ApiException;

@Component
public class ClinicContext {
    private final JdbcClient jdbc;

    public ClinicContext(JdbcClient jdbc) { this.jdbc = jdbc; }

    public record Clinic(String id, String doctorId, String name, String timezone) {}

    public Clinic current(Authentication authentication) {
        return jdbc.sql("SELECT c.id, c.doctor_id, c.name, c.timezone FROM clinics c "
                + "JOIN doctors d ON d.id = c.doctor_id WHERE d.email = :email")
                .param("email", authentication.getName()).query(Clinic.class).optional()
                .orElseThrow(ApiException::notFound);
    }
}
