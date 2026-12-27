package com.clinics.identity;

import java.io.IOException;
import java.io.InputStream;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.audit.AuditService;
import com.clinics.shared.ApiException;

/**
 * What «حسابي» shows of the caller's own account: the name, the phone, and the photo (D65). Everything
 * here is the caller's own, named by the session, so no operation takes an account id or needs a permission.
 */
@Service
public class AccountProfileService {
    static final int MAX_PHOTO_BYTES = 1024 * 1024;
    /** The same limit as at registration. */
    static final int CLINIC_NAME_MAX = 160;

    private final JdbcClient jdbc;
    private final AuditService audit;

    public AccountProfileService(JdbcClient jdbc, AuditService audit) {
        this.jdbc = jdbc;
        this.audit = audit;
    }

    /** {@code name} falls back as in {@link StaffService.Member}; {@code phone} is null when the account has none. */
    public record Profile(String name, String phone, boolean hasPhoto) {}

    public Profile profile(Actor actor) {
        return jdbc.sql("""
                SELECT COALESCE(a.display_name, SUBSTRING_INDEX(a.email, '@', 1), a.phone) AS name, a.phone,
                       EXISTS (SELECT 1 FROM account_photos p WHERE p.account_id = a.id) AS has_photo
                FROM accounts a WHERE a.id = :account
                """).param("account", actor.accountId())
                .query((rs, row) -> new Profile(rs.getString("name"), rs.getString("phone"), rs.getBoolean("has_photo")))
                .single();
    }

    /**
     * The caller changes their own display name and, when they are the clinic's doctor, the clinic's name. A null
     * field stays as it is; at least one is needed. {@code name} is trimmed to 1..{@value Accounts#NAME_MAX}
     * characters like every account name, {@code clinicName} to 1..{@value #CLINIC_NAME_MAX} as at registration.
     * Anyone but the clinic's doctor who names the clinic is refused (403) before anything is written. The phone
     * and the e-mail are sign-in identifiers and are not changed here. Each change is audited only when it changes
     * something, with ids only: ACCOUNT_PROFILE_CHANGED on the account, CLINIC_RENAMED on the clinic.
     */
    @Transactional
    public void update(Actor actor, String name, String clinicName) {
        if (name == null && clinicName == null) throw ApiException.invalid("Send at least one field to change.");
        if (clinicName != null && !actor.clinicDoctor()) throw ApiException.denied();
        String shown = name == null ? null : Accounts.displayName(name);
        String clinic = clinicName == null ? null : clinicName.strip();
        if (clinic != null && clinic.isEmpty()) throw ApiException.invalid("The clinic's name is required.");
        if (clinic != null && clinic.length() > CLINIC_NAME_MAX) throw ApiException.invalid("The clinic's name is too long.");
        if (shown != null) {
            String stored = jdbc.sql("SELECT display_name FROM accounts WHERE id = :account FOR UPDATE")
                    .param("account", actor.accountId()).query((rs, row) -> rs.getString(1)).single();
            if (!shown.equals(stored)) {
                jdbc.sql("UPDATE accounts SET display_name = :name WHERE id = :account")
                        .param("name", shown).param("account", actor.accountId()).update();
                audit.record(actor, AuditService.Action.ACCOUNT_PROFILE_CHANGED, actor.accountId(), 0);
            }
        }
        if (clinic != null) {
            String stored = jdbc.sql("SELECT name FROM clinics WHERE id = :clinic FOR UPDATE")
                    .param("clinic", actor.clinicId()).query((rs, row) -> rs.getString(1)).single();
            if (!clinic.equals(stored)) {
                // The doctor's own clinic, by both ids: no other clinic's row can match.
                jdbc.sql("UPDATE clinics SET name = :name WHERE id = :clinic AND doctor_id = :doctor")
                        .param("name", clinic).param("clinic", actor.clinicId()).param("doctor", actor.accountId()).update();
                audit.record(actor, AuditService.Action.CLINIC_RENAMED, actor.clinicId(), 0);
            }
        }
    }

    /** The stored bytes, or 404 when the caller has no photo. */
    public byte[] photo(Actor actor) {
        return jdbc.sql("SELECT content FROM account_photos WHERE account_id = :account")
                .param("account", actor.accountId()).query((rs, row) -> rs.getBytes("content"))
                .optional().orElseThrow(ApiException::notFound);
    }

    /** Sets or replaces the caller's photo. The type comes from the bytes, not from what the client claims. */
    @Transactional
    public void setPhoto(Actor actor, InputStream stream) throws IOException {
        byte[] content = stream.readNBytes(MAX_PHOTO_BYTES + 1);
        if (content.length == 0) throw ApiException.invalid("Choose a non-empty file.");
        if (content.length > MAX_PHOTO_BYTES) {
            throw new ApiException(HttpStatus.CONTENT_TOO_LARGE, "PHOTO_TOO_LARGE", "Photo exceeds 1 MiB.");
        }
        String type = mediaType(content);
        jdbc.sql("""
                INSERT INTO account_photos (account_id, media_type, size_bytes, content, updated_at)
                VALUES (:account, :type, :size, :content, :at) AS fresh
                ON DUPLICATE KEY UPDATE media_type = fresh.media_type, size_bytes = fresh.size_bytes,
                    content = fresh.content, updated_at = fresh.updated_at
                """)
                .param("account", actor.accountId()).param("type", type).param("size", content.length)
                .param("content", content).param("at", LocalDateTime.now(ZoneOffset.UTC)).update();
        audit.record(actor, AuditService.Action.ACCOUNT_PHOTO_CHANGED, actor.accountId(), 0);
    }

    /** Removing a photo that is not there succeeds and records nothing, so a repeated request is safe. */
    @Transactional
    public void removePhoto(Actor actor) {
        int removed = jdbc.sql("DELETE FROM account_photos WHERE account_id = :account")
                .param("account", actor.accountId()).update();
        if (removed > 0) audit.record(actor, AuditService.Action.ACCOUNT_PHOTO_REMOVED, actor.accountId(), 0);
    }

    private static String mediaType(byte[] bytes) {
        if (has(bytes, 0, 0xff, 0xd8, 0xff)) return "image/jpeg";
        if (has(bytes, 0, 0x89, 'P', 'N', 'G', 13, 10, 26, 10)) return "image/png";
        if (has(bytes, 0, 'R', 'I', 'F', 'F') && has(bytes, 8, 'W', 'E', 'B', 'P')) return "image/webp";
        throw new ApiException(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "UNSUPPORTED_PHOTO_TYPE",
                "Choose a JPEG, PNG, or WebP picture.");
    }

    private static boolean has(byte[] bytes, int from, int... signature) {
        if (bytes.length < from + signature.length) return false;
        for (int i = 0; i < signature.length; i++) {
            if (Byte.toUnsignedInt(bytes[from + i]) != signature[i]) return false;
        }
        return true;
    }
}
