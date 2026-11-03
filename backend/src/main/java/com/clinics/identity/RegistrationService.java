package com.clinics.identity;

import java.nio.charset.StandardCharsets;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.Locale;
import java.util.UUID;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.shared.ApiException;

@Service
public class RegistrationService {
    private final JdbcClient jdbc;
    private final PasswordEncoder passwords;

    public RegistrationService(JdbcClient jdbc, PasswordEncoder passwords) {
        this.jdbc = jdbc;
        this.passwords = passwords;
    }

    public record Registration(@NotBlank @Email @Size(max=254) String email,
            @NotBlank @Size(min=12, max=72) String password,
            @NotBlank @Size(max=160) String clinicName,
            @NotBlank @Size(max=80) String timezone) {}
    public record RegisteredDoctor(String doctorId, String email, ClinicContext.Clinic clinic) {}

    @Transactional
    public RegisteredDoctor register(Registration request) {
        if (!ZoneId.getAvailableZoneIds().contains(request.timezone())) {
            throw ApiException.invalid("Use an IANA timezone, for example Asia/Baghdad or Asia/Damascus.");
        }
        String email = request.email().strip().toLowerCase(Locale.ROOT);
        if (!StandardCharsets.US_ASCII.newEncoder().canEncode(email)
                || request.password().getBytes(StandardCharsets.UTF_8).length > 72) {
            throw ApiException.invalid("Email must be ASCII and password must not exceed 72 UTF-8 bytes.");
        }
        String doctorId = UUID.randomUUID().toString();
        String clinicId = UUID.randomUUID().toString();
        jdbc.sql("INSERT INTO doctors (id, email, password_hash, created_at) VALUES (:id, :email, :hash, :now)")
                .param("id", doctorId).param("email", email)
                .param("hash", passwords.encode(request.password()))
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        jdbc.sql("INSERT INTO clinics (id, doctor_id, name, timezone) VALUES (:id, :doctor, :name, :timezone)")
                .param("id", clinicId).param("doctor", doctorId).param("name", request.clinicName().strip())
                .param("timezone", request.timezone()).update();
        return new RegisteredDoctor(doctorId, email,
                new ClinicContext.Clinic(clinicId, doctorId, request.clinicName().strip(), request.timezone()));
    }
}
