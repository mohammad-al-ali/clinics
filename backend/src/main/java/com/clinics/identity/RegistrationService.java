package com.clinics.identity;

import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.UUID;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.shared.ApiException;

/** Creates a clinic together with its doctor's account and membership. */
@Service
public class RegistrationService {
    private final JdbcClient jdbc;
    private final Accounts accounts;

    public RegistrationService(JdbcClient jdbc, Accounts accounts) {
        this.jdbc = jdbc;
        this.accounts = accounts;
    }

    /**
     * At least one of {@code email} and {@code phone} is required; the doctor signs in with either.
     * {@code password} is the doctor's eight-digit PIN (D61). Its shape is checked by {@link PinPolicy},
     * not by the request validation, so a wrong one answers 400 WEAK_PASSWORD PIN_FORMAT. It is kept out
     * of {@link #toString()} so a log line never carries it.
     */
    public record Registration(@Email @Size(max=254) String email,
            @Size(max=40) String phone,
            @NotBlank @Size(max=72) String password,
            @NotBlank @Size(max=160) String clinicName,
            @NotBlank @Size(max=80) String timezone,
            @Size(max=80) String name) {
        /** By email, with an optional name. */
        public Registration(String email, String password, String clinicName, String timezone, String name) {
            this(email, null, password, clinicName, timezone, name);
        }

        /** By email and without a name; the doctor is then shown by the local part of the email. */
        public Registration(String email, String password, String clinicName, String timezone) {
            this(email, null, password, clinicName, timezone, null);
        }

        @Override
        public String toString() {
            return "Registration[]";
        }
    }
    /** {@code doctorId} is the account id of the clinic's doctor; {@code email} or {@code phone} is null when not given. */
    public record RegisteredDoctor(String doctorId, String email, String phone, ClinicContext.Clinic clinic) {}

    @Transactional
    public RegisteredDoctor register(Registration request) {
        if (!ZoneId.getAvailableZoneIds().contains(request.timezone())) {
            throw ApiException.invalid("Use an IANA timezone, for example Asia/Baghdad or Asia/Damascus.");
        }
        Accounts.Created doctor = accounts.createDoctor(request.email(), request.phone(), request.password(), request.name());
        String clinicId = UUID.randomUUID().toString();
        jdbc.sql("INSERT INTO clinics (id, doctor_id, name, timezone) VALUES (:id, :doctor, :name, :timezone)")
                .param("id", clinicId).param("doctor", doctor.id()).param("name", request.clinicName().strip())
                .param("timezone", request.timezone()).update();
        jdbc.sql("""
                INSERT INTO clinic_memberships (id, clinic_id, account_id, role, treats_patients, status, created_at)
                VALUES (:id, :clinic, :account, 'DOCTOR', TRUE, 'ACTIVE', :now)
                """)
                .param("id", UUID.randomUUID().toString()).param("clinic", clinicId).param("account", doctor.id())
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        return new RegisteredDoctor(doctor.id(), doctor.email(), doctor.phone(),
                new ClinicContext.Clinic(clinicId, doctor.id(), request.clinicName().strip(), request.timezone()));
    }
}
