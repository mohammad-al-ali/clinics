package com.clinics.identity;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.HexFormat;
import java.util.UUID;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import java.util.List;
import com.clinics.legal.LegalDocuments;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.LicenseStatus;
import com.clinics.licensing.PlatformSettings;
import com.clinics.shared.ApiException;

/** Creates a clinic together with its doctor's account and membership. */
@Service
public class RegistrationService {
    private final JdbcClient jdbc;
    private final Accounts accounts;
    private final LicenseService licenses;
    private final PlatformSettings settings;
    private final RegistrationProperties properties;
    private final LegalDocuments legal;

    public RegistrationService(JdbcClient jdbc, Accounts accounts, LicenseService licenses, PlatformSettings settings,
                               RegistrationProperties properties, LegalDocuments legal) {
        this.legal = legal;
        this.jdbc = jdbc;
        this.accounts = accounts;
        this.licenses = licenses;
        this.settings = settings;
        this.properties = properties;
    }

    /**
     * At least one of {@code email} and {@code phone} is required; the doctor signs in with either.
     * {@code password} is the doctor's eight-digit PIN (D61). Its shape is checked by {@link PinPolicy},
     * not by the request validation, so a wrong one answers 400 WEAK_PASSWORD PIN_FORMAT. It is kept out
     * of {@link #toString()} so a log line never carries it. {@code name} is the doctor's display name and
     * is required (D63): 1 to 80 characters after trimming, checked again by {@link Accounts} for callers
     * that do not come through the request validation. {@code acceptedTerms} and {@code acceptedPrivacy} are the
     * versions of the terms of use and the privacy policy the doctor was shown and accepted (D103); they are only
     * looked at when the doctor registers himself, see {@link #register(Registration, String)}.
     */
    public record Registration(@Email @Size(max=254) String email,
            @Size(max=40) String phone,
            @NotBlank @Size(max=72) String password,
            @NotBlank @Size(max=160) String clinicName,
            @NotBlank @Size(max=80) String timezone,
            @NotBlank @Size(max=80) String name,
            Integer acceptedTerms,
            Integer acceptedPrivacy) {
        /** Without an acceptance: the administrator's own creation, and a server with nothing published. */
        public Registration(String email, String phone, String password, String clinicName, String timezone, String name) {
            this(email, phone, password, clinicName, timezone, name, null, null);
        }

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
     * A doctor registering the clinic himself (D81). The clinic starts a trial of the length the owner set; with a
     * length of zero it starts expired, so it reads but cannot write until the owner activates it.
     */
    @Transactional
    public RegisteredDoctor register(Registration request) {
        return register(request, null);
    }

    /**
     * The same, from a client address. One address may register a bounded number of clinics in 24 hours
     * (429 TOO_MANY_ATTEMPTS beyond it), since nothing verifies the phone or the email yet.
     *
     * <p>A doctor who registers himself must have accepted the current terms of use and privacy policy (D103): for each
     * of the two that is published, the request names its current version, otherwise 400 LEGAL_ACCEPTANCE_REQUIRED and
     * nothing is created. The acceptance is stored with the account, in this transaction.
     */
    @Transactional
    public RegisteredDoctor register(Registration request, String address) {
        List<LegalDocuments.Acceptance> accepted = legal.requireCurrent(request.acceptedTerms(), request.acceptedPrivacy());
        String addressHash = address == null ? null : digest(address);
        if (addressHash != null) {
            // Serialises registrations from one address, so two at once cannot both pass the count.
            jdbc.sql("SELECT GET_LOCK(:name, 5)").param("name", "clinics-register-" + addressHash.substring(0, 32)).query(Integer.class).single();
            try {
                long recent = jdbc.sql("SELECT COUNT(*) FROM clinics WHERE registered_address = :address AND created_at > :since")
                        .param("address", addressHash).param("since", LocalDateTime.now(ZoneOffset.UTC).minusDays(1))
                        .query(Long.class).single();
                if (recent >= properties.maxPerAddressPerDay()) throw ApiException.tooManyAttempts(Duration.ofHours(1).toSeconds());
                return register(request, firstLicense(), "system", addressHash, accepted);
            } finally {
                jdbc.sql("SELECT RELEASE_LOCK(:name)").param("name", "clinics-register-" + addressHash.substring(0, 32)).query(Integer.class).optional();
            }
        }
        return register(request, firstLicense(), "system", null, accepted);
    }

    private LicenseService.Change firstLicense() {
        int days = settings.get().trialDays();
        return days > 0
                ? new LicenseService.Change(LicenseStatus.TRIAL, null, Instant.now().plus(Duration.ofDays(days)), null, null, "registered; trial of " + days + " days")
                : new LicenseService.Change(LicenseStatus.EXPIRED, null, null, null, null, "registered; no trial");
    }

    /**
     * Creates the clinic with the licence the administrator chose; {@code changedBy} goes into the licence history.
     * No acceptance of the terms is asked or stored here, whatever the request carries: the administrator cannot accept
     * for the doctor, who is asked at the first sign-in (GET /api/legal/pending).
     */
    @Transactional
    public RegisteredDoctor register(Registration request, LicenseService.Change license, String changedBy) {
        return register(request, license, changedBy, null, List.of());
    }

    private RegisteredDoctor register(Registration request, LicenseService.Change license, String changedBy, String addressHash,
                                      List<LegalDocuments.Acceptance> accepted) {
        if (!ZoneId.getAvailableZoneIds().contains(request.timezone())) {
            throw ApiException.invalid("Use an IANA timezone, for example Asia/Baghdad or Asia/Damascus.");
        }
        Accounts.Created doctor = accounts.createDoctor(request.email(), request.phone(), request.password(), request.name());
        legal.record(doctor.id(), accepted);
        String clinicId = UUID.randomUUID().toString();
        jdbc.sql("INSERT INTO clinics (id, doctor_id, name, timezone, created_at, registered_address) "
                        + "VALUES (:id, :doctor, :name, :timezone, :now, :address)")
                .param("id", clinicId).param("doctor", doctor.id()).param("name", request.clinicName().strip())
                .param("timezone", request.timezone()).param("now", LocalDateTime.now(ZoneOffset.UTC))
                .param("address", addressHash).update();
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

    private static String digest(String value) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }
}
