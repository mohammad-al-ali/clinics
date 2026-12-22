package com.clinics.admin;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.HexFormat;
import java.util.List;
import java.util.Locale;
import java.util.Optional;
import java.util.OptionalLong;
import java.util.UUID;
import java.util.regex.Pattern;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.identity.PasswordPolicy;
import com.clinics.shared.ApiException;

/**
 * The administrator's account: password, authenticator, and recovery codes. The password follows the long-password
 * rule kept for this account (D61). The authenticator secret is sealed in the database and a code works once.
 * An unknown user and a wrong password cost the same time, so the answer does not say which one it was.
 */
@Service
public class AdminAccounts {
    private static final Pattern USERNAME = Pattern.compile("[a-z0-9._-]{3,40}");
    private static final SecureRandom RANDOM = new SecureRandom();
    private static final String CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    static final int RECOVERY_CODES = 8;

    public record Admin(String id, String username, String passwordHash, boolean enrolled, boolean active,
                        boolean mustChangePassword) {}

    /** A new administrator and the temporary password the server made for them; the password is shown once and never stored. */
    public record Created(Admin admin, String temporaryPassword) {
        @Override
        public String toString() {
            return "Created[]";
        }
    }

    private final JdbcClient jdbc;
    private final PasswordEncoder encoder;
    private final SecretBox box;
    /** A hash of a random value, compared against when the user does not exist. */
    private final String dummyHash;

    public AdminAccounts(JdbcClient jdbc, PasswordEncoder encoder, SecretBox box) {
        this.jdbc = jdbc;
        this.encoder = encoder;
        this.box = box;
        this.dummyHash = encoder.encode(UUID.randomUUID().toString());
    }

    public static String normalise(String username) {
        return username == null ? "" : username.strip().toLowerCase(Locale.ROOT);
    }

    public long count() {
        return jdbc.sql("SELECT COUNT(*) FROM admin_user").query(Long.class).single();
    }

    /** The first administrator (the bootstrap): the password is the one given and need not be changed. */
    @Transactional
    public Admin create(String rawUsername, String password) {
        return insert(rawUsername, password, false);
    }

    /**
     * An administrator added by another one: the server makes a strong temporary password, which the new person must
     * replace at the first sign-in before anything else. The password is returned here once and is not kept in the clear.
     */
    @Transactional
    public Created createWithTemporaryPassword(String rawUsername) {
        String password = temporaryPassword();
        return new Created(insert(rawUsername, password, true), password);
    }

    private Admin insert(String rawUsername, String password, boolean mustChangePassword) {
        String username = normalise(rawUsername);
        if (!USERNAME.matcher(username).matches()) {
            throw ApiException.invalid("The username is 3 to 40 letters, digits, dots, dashes or underscores.");
        }
        PasswordPolicy.require(username, password);
        String id = UUID.randomUUID().toString();
        try {
            jdbc.sql("INSERT INTO admin_user (id, username, password_hash, status, must_change_password, created_at) "
                            + "VALUES (:id, :username, :hash, 'ACTIVE', :must, :now)")
                    .param("id", id).param("username", username).param("hash", encoder.encode(password))
                    .param("must", mustChangePassword).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        } catch (DuplicateKeyException taken) {
            throw ApiException.conflict("DATA_CONFLICT", "This username is taken.");
        }
        return find(username).orElseThrow();
    }

    public Optional<Admin> find(String rawUsername) {
        return jdbc.sql("SELECT id, username, password_hash, totp_confirmed_at IS NOT NULL AS enrolled, status = 'ACTIVE' AS active, "
                        + "must_change_password FROM admin_user WHERE username = :username").param("username", normalise(rawUsername))
                .query((rs, n) -> new Admin(rs.getString("id"), rs.getString("username"), rs.getString("password_hash"),
                        rs.getBoolean("enrolled"), rs.getBoolean("active"), rs.getBoolean("must_change_password"))).optional();
    }

    /** Always does one password comparison, whether or not the account exists or is active. */
    public Optional<Admin> checkPassword(String username, String password) {
        Optional<Admin> admin = find(username);
        boolean matches = encoder.matches(password == null ? "" : password, admin.map(Admin::passwordHash).orElse(dummyHash));
        return admin.filter(found -> matches && found.active());
    }

    /** Makes a new secret and keeps it, sealed, as pending. Returns what the authenticator app needs. */
    @Transactional
    public Enrolment startEnrolment(String adminId, String username) {
        if (!box.available()) throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "ADMIN_NOT_CONFIGURED", "The server key is not set.");
        if (isEnrolled(adminId)) throw ApiException.conflict("ALREADY_ENROLLED", "The authenticator is already set up.");
        byte[] secret = new byte[20];
        RANDOM.nextBytes(secret);
        jdbc.sql("UPDATE admin_user SET totp_pending = :pending WHERE id = :id").param("pending", box.seal(secret)).param("id", adminId).update();
        String encoded = Totp.base32(secret);
        String uri = "otpauth://totp/Clinics:" + username + "?secret=" + encoded + "&issuer=Clinics&digits=6&period=30";
        return new Enrolment(encoded, uri);
    }

    public record Enrolment(String secret, String uri) {}

    /** Confirms the pending secret with a code from the app, turns it on, and returns the recovery codes, shown once. */
    @Transactional
    public List<String> confirmEnrolment(String adminId, String code) {
        byte[] pending = jdbc.sql("SELECT totp_pending FROM admin_user WHERE id = :id AND totp_confirmed_at IS NULL FOR UPDATE")
                .param("id", adminId).query(byte[].class).optional().orElse(null);
        if (pending == null) throw ApiException.conflict("ENROLMENT_NOT_STARTED", "Start the setup first.");
        byte[] secret = box.open(pending);
        OptionalLong step = Totp.match(secret, code, Instant.now(), -1);
        if (step.isEmpty()) throw new ApiException(HttpStatus.UNAUTHORIZED, "INVALID_CODE", "The code is wrong.");
        jdbc.sql("UPDATE admin_user SET totp_secret = :secret, totp_pending = NULL, totp_confirmed_at = :now, totp_last_step = :step WHERE id = :id")
                .param("secret", box.seal(secret)).param("now", LocalDateTime.now(ZoneOffset.UTC)).param("step", step.getAsLong())
                .param("id", adminId).update();
        return renewRecoveryCodes(adminId);
    }

    /** Replaces every recovery code, used or not, with new ones, shown once. The old ones stop working. */
    @Transactional
    public List<String> renewRecoveryCodes(String adminId) {
        jdbc.sql("DELETE FROM admin_recovery_code WHERE admin_id = :id").param("id", adminId).update();
        List<String> codes = new ArrayList<>();
        for (int i = 0; i < RECOVERY_CODES; i++) {
            String recovery = recoveryCode();
            codes.add(recovery);
            jdbc.sql("INSERT INTO admin_recovery_code (id, admin_id, code_hash) VALUES (:id, :admin, :hash)")
                    .param("id", UUID.randomUUID().toString()).param("admin", adminId).param("hash", digest(recovery)).update();
        }
        return codes;
    }

    /** False when {@code current} is not the administrator's password; nothing changes then. The new one meets the same rule. */
    @Transactional
    public boolean changePassword(String adminId, String username, String current, String next) {
        String hash = jdbc.sql("SELECT password_hash FROM admin_user WHERE id = :id FOR UPDATE").param("id", adminId)
                .query(String.class).optional().orElseThrow(ApiException::unauthenticated);
        if (!encoder.matches(current == null ? "" : current, hash)) return false;
        PasswordPolicy.require(username, next);
        jdbc.sql("UPDATE admin_user SET password_hash = :hash, must_change_password = 0 WHERE id = :id").param("hash", encoder.encode(next))
                .param("id", adminId).update();
        return true;
    }

    /**
     * The new administrator's first step: replaces the temporary password. False when {@code temporary} is not the
     * password; 409 when no change is pending; the new one meets the long-password rule and differs from the temporary one.
     */
    @Transactional
    public boolean replaceTemporaryPassword(String adminId, String username, String temporary, String next) {
        record Row(String hash, boolean must) {}
        Row row = jdbc.sql("SELECT password_hash, must_change_password FROM admin_user WHERE id = :id FOR UPDATE").param("id", adminId)
                .query((rs, n) -> new Row(rs.getString(1), rs.getBoolean(2))).optional().orElseThrow(ApiException::unauthenticated);
        if (!encoder.matches(temporary == null ? "" : temporary, row.hash())) return false;
        if (!row.must()) throw ApiException.conflict("PASSWORD_CHANGE_NOT_PENDING", "No password change is pending.");
        PasswordPolicy.require(username, next);
        if (next.equals(temporary)) throw ApiException.invalid("Choose a password different from the temporary one.");
        jdbc.sql("UPDATE admin_user SET password_hash = :hash, must_change_password = 0 WHERE id = :id").param("hash", encoder.encode(next))
                .param("id", adminId).update();
        return true;
    }

    /** What proved the second factor. */
    public enum Proof { AUTHENTICATOR, RECOVERY_CODE }

    /** An authenticator code (once per 30 second step), or an unused recovery code, which is used up. Empty when neither fits. */
    @Transactional
    public Optional<Proof> verifySecondFactor(String adminId, String submitted) {
        record Row(byte[] secret, Long lastStep) {}
        Optional<Row> row = jdbc.sql("SELECT totp_secret, totp_last_step FROM admin_user WHERE id = :id AND totp_confirmed_at IS NOT NULL FOR UPDATE")
                .param("id", adminId).query((rs, n) -> new Row(rs.getBytes(1), (Long) rs.getObject(2))).optional();
        if (row.isEmpty()) return Optional.empty();
        OptionalLong step = Totp.match(box.open(row.get().secret()), submitted, Instant.now(),
                row.get().lastStep() == null ? -1 : row.get().lastStep());
        if (step.isPresent()) {
            jdbc.sql("UPDATE admin_user SET totp_last_step = :step WHERE id = :id").param("step", step.getAsLong()).param("id", adminId).update();
            return Optional.of(Proof.AUTHENTICATOR);
        }
        if (submitted == null) return Optional.empty();
        String normalised = submitted.strip().toUpperCase(Locale.ROOT).replace(" ", "");
        int used = jdbc.sql("UPDATE admin_recovery_code SET used_at = :now WHERE admin_id = :admin AND code_hash = :hash AND used_at IS NULL")
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).param("admin", adminId).param("hash", digest(normalised)).update();
        return used == 1 ? Optional.of(Proof.RECOVERY_CODE) : Optional.empty();
    }

    private boolean isEnrolled(String adminId) {
        return jdbc.sql("SELECT COUNT(*) FROM admin_user WHERE id = :id AND totp_confirmed_at IS NOT NULL").param("id", adminId)
                .query(Long.class).single() > 0;
    }

    /** Two groups of five characters, such as K3M9P-X2QAT. About 50 bits: enough that a fast hash is safe. */
    private static String recoveryCode() {
        StringBuilder code = new StringBuilder();
        for (int i = 0; i < 10; i++) {
            if (i == 5) code.append('-');
            code.append(CODE_ALPHABET.charAt(RANDOM.nextInt(CODE_ALPHABET.length())));
        }
        return code.toString();
    }

    /** Four groups of five characters, such as K3M9P-X2QAT-7HRWB-4DNEC: 100 random bits, no look-alike characters. */
    private static String temporaryPassword() {
        StringBuilder password = new StringBuilder();
        for (int i = 0; i < 20; i++) {
            if (i > 0 && i % 5 == 0) password.append('-');
            password.append(CODE_ALPHABET.charAt(RANDOM.nextInt(CODE_ALPHABET.length())));
        }
        return password.toString();
    }

    private static String digest(String value) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8)));
        } catch (java.security.NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }
}
