package com.clinics.admin;

import java.nio.charset.StandardCharsets;
import java.security.AlgorithmParameters;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.KeyPairGenerator;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.PublicKey;
import java.security.SecureRandom;
import java.security.Signature;
import java.security.interfaces.ECPublicKey;
import java.security.spec.ECFieldFp;
import java.security.spec.ECGenParameterSpec;
import java.security.spec.ECParameterSpec;
import java.security.spec.ECPoint;
import java.security.spec.EllipticCurve;
import java.security.spec.X509EncodedKeySpec;
import java.math.BigInteger;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.Base64;
import java.util.HexFormat;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.shared.ApiException;

/**
 * The trusted phones of an administrator (D92, docs/ADMIN_ACCESS.md). A phone keeps an ECDSA P-256 key that works only
 * after a biometric check; the server keeps its PUBLIC half. A sign-in, or a step-up for a sensitive action, is the phone's
 * signature over a one-use challenge of ours, so nothing reusable is stored on the phone and nothing secret on the server.
 *
 * <p><b>What the phone signs</b> (UTF-8 bytes, no trailing newline), five lines joined by a line feed (0x0A):
 * <pre>
 * clinics-admin-device-v1
 * login            (or step-up)
 * the device id    (lower-case, as returned when the phone was enrolled)
 * the admin id     (lower-case, as returned by GET /admin/api/me)
 * the challenge    (exactly the text the server returned)
 * </pre>
 * with {@code SHA256withECDSA} (the signature in ASN.1 DER, which is what the Android Keystore produces), sent as base64.
 * The purpose line stops a signature made for one use from being replayed for the other.
 *
 * <p>A challenge lives 60 seconds and is consumed by the first attempt to use it, right or wrong. It is issued with the
 * same answer, and the same work, whether or not the device exists, so the route cannot be used to find out which devices
 * exist. A refused proof never says why: an unknown device, a revoked one, one unused for 90 days, a disabled administrator,
 * a used or expired challenge and a wrong signature all cost the same work and look the same. Challenges, signatures, and
 * keys are never logged and never put into the audit.
 */
@Service
public class AdminDevices {
    /** Trusted phones one administrator may hold at a time. */
    static final int MAX_ACTIVE = 5;
    static final Duration CHALLENGE_LIFE = Duration.ofSeconds(60);
    /** A phone not used for this long stops being trusted. */
    static final Duration UNUSED_LIMIT = Duration.ofDays(90);
    /** Live challenges one client address may hold; every real sign-in needs one at a time. */
    static final int MAX_LIVE_CHALLENGES_PER_ADDRESS = 20;
    static final int MAX_LABEL = 60;
    static final String CONTEXT = "clinics-admin-device-v1";

    public enum Purpose {
        LOGIN("login"), STEP_UP("step-up");

        private final String line;

        Purpose(String line) {
            this.line = line;
        }
    }

    /** What an administrator sees of a phone: never the key. */
    public record Device(String id, String label, Instant createdAt, Instant lastUsedAt) {}

    public record Challenge(String challenge, long expiresInSeconds) {}

    public enum Revocation { NOT_FOUND, REVOKED, ALREADY_REVOKED }

    /** Who a verified proof belongs to. */
    public record Proven(String adminId, String deviceId) {}

    private static final SecureRandom RANDOM = new SecureRandom();
    private static final ECParameterSpec P256 = p256();

    private final JdbcClient jdbc;
    private final AdminAuditLog audit;
    /** Verified against when the device does not exist, so an unknown device costs the same as a wrong signature. */
    private final PublicKey dummyKey;

    public AdminDevices(JdbcClient jdbc, AdminAuditLog audit) {
        this.jdbc = jdbc;
        this.audit = audit;
        try {
            KeyPairGenerator generator = KeyPairGenerator.getInstance("EC");
            generator.initialize(new ECGenParameterSpec("secp256r1"));
            this.dummyKey = generator.generateKeyPair().getPublic();
        } catch (GeneralSecurityException impossible) {
            throw new IllegalStateException(impossible);
        }
    }

    // ---- the administrator's own phones ----

    /**
     * Keeps the public key of a new phone and audits it (ADMIN_DEVICE_ENROLLED, the label as the detail). The caller has already shown the second factor. At most {@value #MAX_ACTIVE}
     * phones are trusted at once; the administrator's row is locked so two requests cannot both take the last place.
     */
    @Transactional
    public Device enrol(String adminId, String rawLabel, String publicKey) {
        String label = rawLabel == null ? "" : rawLabel.strip();
        if (label.isEmpty() || label.codePointCount(0, label.length()) > MAX_LABEL || label.chars().anyMatch(Character::isISOControl)) {
            throw ApiException.invalid("The label is 1 to 60 characters.");
        }
        ECPublicKey key = parsePublicKey(publicKey);
        jdbc.sql("SELECT id FROM admin_user WHERE id = :id FOR UPDATE").param("id", adminId).query(String.class).optional()
                .orElseThrow(ApiException::unauthenticated);
        if (activeCount(adminId) >= MAX_ACTIVE) {
            throw ApiException.conflict("DEVICE_LIMIT_REACHED", "At most " + MAX_ACTIVE + " phones can be trusted. Remove one first.");
        }
        String id = UUID.randomUUID().toString();
        LocalDateTime now = now();
        jdbc.sql("INSERT INTO admin_device (id, admin_id, label, public_key, created_at) VALUES (:id, :admin, :label, :key, :now)")
                .param("id", id).param("admin", adminId).param("label", label)
                .param("key", Base64.getEncoder().encodeToString(key.getEncoded())).param("now", now).update();
        audit.record(adminId, AdminAuditLog.Action.ADMIN_DEVICE_ENROLLED, "admin_device", id, label);
        return new Device(id, label, now.toInstant(ZoneOffset.UTC), null);
    }

    /** The administrator's phones that are not revoked, newest first. A phone unused for 90 days is still listed, so it can be removed. */
    public List<Device> list(String adminId) {
        return jdbc.sql("SELECT id, label, created_at, last_used_at FROM admin_device WHERE admin_id = :admin AND revoked_at IS NULL "
                        + "ORDER BY created_at DESC, id").param("admin", adminId)
                .query((rs, n) -> new Device(rs.getString("id"), rs.getString("label"),
                        rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC),
                        instant(rs.getObject("last_used_at", LocalDateTime.class)))).list();
    }

    /** The phones that can sign in now: not revoked and used (or enrolled) within the last 90 days. */
    public int activeCount(String adminId) {
        return jdbc.sql("SELECT COUNT(*) FROM admin_device WHERE admin_id = :admin AND revoked_at IS NULL "
                        + "AND COALESCE(last_used_at, created_at) > :cutoff")
                .param("admin", adminId).param("cutoff", now().minus(UNUSED_LIMIT)).query(Long.class).single().intValue();
    }

    /** Revokes one phone of this administrator and audits it (ADMIN_DEVICE_REVOKED). Another administrator's phone is {@link Revocation#NOT_FOUND}, like one that never existed. */
    @Transactional
    public Revocation revoke(String adminId, String deviceId) {
        Optional<Boolean> revoked = jdbc.sql("SELECT revoked_at IS NOT NULL FROM admin_device WHERE id = :id AND admin_id = :admin FOR UPDATE")
                .param("id", normaliseId(deviceId)).param("admin", adminId).query(Boolean.class).optional();
        if (revoked.isEmpty()) return Revocation.NOT_FOUND;
        if (revoked.get()) return Revocation.ALREADY_REVOKED;
        jdbc.sql("UPDATE admin_device SET revoked_at = :now WHERE id = :id").param("now", now()).param("id", normaliseId(deviceId)).update();
        audit.record(adminId, AdminAuditLog.Action.ADMIN_DEVICE_REVOKED, "admin_device", normaliseId(deviceId), null);
        return Revocation.REVOKED;
    }

    /** Revokes every phone of the administrator: a password change, new recovery codes, disabling. Returns how many were still trusted. */
    public int revokeAll(String adminId) {
        return jdbc.sql("UPDATE admin_device SET revoked_at = :now WHERE admin_id = :admin AND revoked_at IS NULL")
                .param("now", now()).param("admin", adminId).update();
    }

    // ---- the proof ----

    /**
     * A one-use challenge for a device, valid 60 seconds. The same answer and the same work whether or not the device
     * exists. One client address may hold {@value #MAX_LIVE_CHALLENGES_PER_ADDRESS} live challenges, so the table cannot be flooded.
     */
    @Transactional
    public Challenge issueChallenge(String deviceId, String address) {
        LocalDateTime now = now();
        jdbc.sql("DELETE FROM admin_device_challenge WHERE expires_at < :now LIMIT 200").param("now", now).update();
        String addressHash = digest(address);
        long live = jdbc.sql("SELECT COUNT(*) FROM admin_device_challenge WHERE address_hash = :address AND expires_at > :now")
                .param("address", addressHash).param("now", now).query(Long.class).single();
        if (live >= MAX_LIVE_CHALLENGES_PER_ADDRESS) throw ApiException.tooManyAttempts(CHALLENGE_LIFE.toSeconds());
        byte[] raw = new byte[32];
        RANDOM.nextBytes(raw);
        String challenge = Base64.getUrlEncoder().withoutPadding().encodeToString(raw);
        jdbc.sql("INSERT INTO admin_device_challenge (challenge_hash, device_id, address_hash, expires_at) VALUES (:hash, :device, :address, :expires)")
                .param("hash", digest(challenge)).param("device", normaliseId(deviceId)).param("address", addressHash)
                .param("expires", now.plus(CHALLENGE_LIFE)).update();
        return new Challenge(challenge, CHALLENGE_LIFE.toSeconds());
    }

    /**
     * Checks a phone's signature over the challenge it was given. The challenge is consumed first, whatever follows, so a
     * guess cannot be repeated. Succeeds only when the challenge was issued for this device and is still live, the device
     * is not revoked and was used within 90 days, its administrator is ACTIVE and has no temporary password pending
     * ({@code onlyAdminId}, when given, must be that administrator), and the signature is valid for {@code purpose}. Every
     * step runs whatever an earlier one found, so the time taken says nothing about which one failed. On success the
     * device's last use is recorded.
     */
    @Transactional
    public Optional<Proven> verify(Purpose purpose, String deviceId, String challenge, String signature, String onlyAdminId) {
        String id = normaliseId(deviceId);
        boolean fresh = jdbc.sql("DELETE FROM admin_device_challenge WHERE challenge_hash = :hash AND device_id = :device AND expires_at > :now")
                .param("hash", digest(challenge)).param("device", id).param("now", now()).update() == 1;
        record Row(String adminId, String publicKey) {}
        Optional<Row> row = jdbc.sql("""
                SELECT d.admin_id, d.public_key FROM admin_device d
                JOIN admin_user u ON u.id = d.admin_id AND u.status = 'ACTIVE' AND u.must_change_password = 0
                WHERE d.id = :id AND d.revoked_at IS NULL AND COALESCE(d.last_used_at, d.created_at) > :cutoff
                """ + (onlyAdminId == null ? "" : " AND d.admin_id = :only"))
                .param("id", id).param("cutoff", now().minus(UNUSED_LIMIT))
                .params(onlyAdminId == null ? java.util.Map.<String, Object>of() : java.util.Map.<String, Object>of("only", onlyAdminId))
                .query((rs, n) -> new Row(rs.getString(1), rs.getString(2))).optional();
        PublicKey key = dummyKey;
        if (row.isPresent()) {
            try {
                key = parsePublicKey(row.get().publicKey());
            } catch (ApiException damaged) {
                key = dummyKey; // A stored key that cannot be read never proves anything.
            }
        }
        String adminLine = row.map(Row::adminId).orElse("");
        boolean signed = verifies(key, message(purpose, id, adminLine, challenge == null ? "" : challenge), signature);
        if (!(fresh && row.isPresent() && signed && key != dummyKey)) return Optional.empty();
        jdbc.sql("UPDATE admin_device SET last_used_at = :now WHERE id = :id").param("now", now()).param("id", id).update();
        return Optional.of(new Proven(row.get().adminId(), id));
    }

    /** The exact bytes a phone signs; see the class comment. */
    static byte[] message(Purpose purpose, String deviceId, String adminId, String challenge) {
        return String.join("\n", CONTEXT, purpose.line, deviceId, adminId, challenge).getBytes(StandardCharsets.UTF_8);
    }

    private static boolean verifies(PublicKey key, byte[] message, String signature) {
        try {
            Signature verifier = Signature.getInstance("SHA256withECDSA");
            verifier.initVerify(key);
            verifier.update(message);
            return verifier.verify(decodeBase64(signature == null ? "" : signature));
        } catch (GeneralSecurityException | IllegalArgumentException refused) {
            return false;
        }
    }

    // ---- keys ----

    /** A P-256 public key in X.509 SubjectPublicKeyInfo form, base64 (standard or URL-safe); anything else is a 400. */
    static ECPublicKey parsePublicKey(String encoded) {
        try {
            PublicKey key = KeyFactory.getInstance("EC").generatePublic(new X509EncodedKeySpec(decodeBase64(encoded == null ? "" : encoded)));
            if (key instanceof ECPublicKey ec && onP256(ec)) return ec;
        } catch (GeneralSecurityException | IllegalArgumentException notAKey) {
            // Falls through to the one answer below.
        }
        throw ApiException.invalid("The public key must be an ECDSA P-256 key in X.509 form, in base64.");
    }

    private static boolean onP256(ECPublicKey key) {
        ECParameterSpec spec = key.getParams();
        EllipticCurve curve = P256.getCurve();
        if (!(spec.getCurve().equals(curve) && spec.getGenerator().equals(P256.getGenerator())
                && spec.getOrder().equals(P256.getOrder()) && spec.getCofactor() == P256.getCofactor())) {
            return false;
        }
        ECPoint point = key.getW();
        if (ECPoint.POINT_INFINITY.equals(point)) return false;
        BigInteger p = ((ECFieldFp) curve.getField()).getP();
        BigInteger x = point.getAffineX();
        BigInteger y = point.getAffineY();
        if (x.signum() < 0 || y.signum() < 0 || x.compareTo(p) >= 0 || y.compareTo(p) >= 0) return false;
        BigInteger left = y.multiply(y).mod(p);
        BigInteger right = x.multiply(x).multiply(x).add(curve.getA().multiply(x)).add(curve.getB()).mod(p);
        return left.equals(right);
    }

    private static ECParameterSpec p256() {
        try {
            AlgorithmParameters parameters = AlgorithmParameters.getInstance("EC");
            parameters.init(new ECGenParameterSpec("secp256r1"));
            return parameters.getParameterSpec(ECParameterSpec.class);
        } catch (GeneralSecurityException impossible) {
            throw new IllegalStateException(impossible);
        }
    }

    /** Standard or URL-safe base64, with or without padding. */
    static byte[] decodeBase64(String text) {
        String standard = text.strip().replace('-', '+').replace('_', '/');
        return Base64.getDecoder().decode(standard + "=".repeat((4 - standard.length() % 4) % 4));
    }

    private static final java.util.regex.Pattern ID = java.util.regex.Pattern.compile("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}");

    /** Whether the text has the shape of an id (a UUID, either case); anything else cannot name a device or an administrator. */
    static boolean isId(String text) {
        return text != null && ID.matcher(text.strip().toLowerCase(java.util.Locale.ROOT)).matches();
    }

    /** Device ids are lower-case UUIDs; any other text is kept as typed (lower-cased) and simply never matches a device. */
    static String normaliseId(String deviceId) {
        return deviceId == null ? "" : deviceId.strip().toLowerCase(java.util.Locale.ROOT);
    }

    private static Instant instant(LocalDateTime time) {
        return time == null ? null : time.toInstant(ZoneOffset.UTC);
    }

    private static LocalDateTime now() {
        return LocalDateTime.now(ZoneOffset.UTC);
    }

    private static String digest(String value) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest((value == null ? "" : value).getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }
}
