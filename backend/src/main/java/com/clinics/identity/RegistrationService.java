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
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.LicenseStatus;
import com.clinics.shared.ApiException;

/** Creates a clinic together with its doctor's account and membership. */
@Service
public class RegistrationService {
    private final JdbcClient jdbc;
    private final Accounts accounts;
    private final LicenseService licenses;

    public RegistrationService(JdbcClient jdbc, Accounts accounts, LicenseService licenses) {
        this.jdbc = jdbc;
        this.accounts = accounts;
        this.licenses = licenses;
    }

    /**
     * At least one of {@code email} and {@code phone} is required; the doctor signs in with either.
     * {@code password} is the doctor's eight-digit PIN (D61). Its shape is checked by {@link PinPolicy},
     * not by the request validation, so a wrong one answers 400 WEAK_PASSWORD PIN_FORMAT. It is kept out
     * of {@link #toString()} so a log line never carries it. {@code name} is the doctor's display name and
     * is required (D63): 1 to 80 characters after trimming, checked again by {@link Accounts} for callers
     * that do not come through the request validation.
     */
    public record Registration(@Email @Size(max=254) String email,
            @Size(max=40) String phone,
            @NotBlank @Size(max=72) String password,
            @NotBlank @Size(max=160) String clinicName,
            @NotBlank @Size(max=80) String timezone,
            @NotBlank @Size(max=80) String name) {
        /** By email. */
        public Registration(String email, String password, String clinicName, String timezone, String name) {
            this(email, null, password, clinicName, timezone, name);
        }

        @Override
        public String toString() {
            return "Registration[]";
        }
    }
    /** {@code doctorId} is the account id of the clinic's doctor; {@code email} or {@code phone} is null when not given. */
    public record RegisteredDoctor(String doctorId, String email, String phone, ClinicContext.Clinic clinic) {}

    /**
     * Public registration, when the server allows it. ACTIVE with no end date keeps the behaviour from before licences;
     * the owner sets a trial or an end date from the admin app (P3 of docs/PLATFORM_READINESS.md).
     */
    @Transactional
    public RegisteredDoctor register(Registration request) {
        return register(request, new LicenseService.Change(LicenseStatus.ACTIVE, null, null, null, null, "clinic created"), "system");
    }

    /** Creates the clinic with the licence the administrator chose; {@code changedBy} goes into the licence history. */
    @Transactional
    public RegisteredDoctor register(Registration request, LicenseService.Change license, String changedBy) {
        if (!ZoneId.getAvailableZoneIds().contains(request.timezone())) {
            throw ApiException.invalid("Use an IANA timezone, for example Asia/Baghdad or Asia/Damascus.");
        }
        Accounts.Created doctor = accounts.createDoctor(request.email(), request.phone(), request.password(), request.name());
        String clinicId = UUID.randomUUID().toString();
        jdbc.sql("INSERT INTO clinics (id, doctor_id, name, timezone) VALUES (:id, :doctor, :name, :timezone)")
                .param("id", clinicId).param("doctor", doctor.id()).param("name", request.clinicName().strip())
                .param("timezone", request.timezone()).update();
        // Every clinic has a licence from the moment it exists.
        licenses.apply(clinicId, license, changedBy);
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
