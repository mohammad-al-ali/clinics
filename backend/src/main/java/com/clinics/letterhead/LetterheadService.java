package com.clinics.letterhead;

import java.io.IOException;
import java.io.InputStream;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.UUID;
import com.clinics.audit.AuditService;
import com.clinics.identity.Actor;
import com.clinics.shared.ApiException;
import com.clinics.shared.ArabicText;
import com.clinics.shared.Picture;
import com.clinics.sync.SyncLog;
import com.fasterxml.jackson.annotation.JsonInclude;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * What the clinic prints around a prescription, a receipt, and a statement (D112): its logo, the doctor's name and
 * credentials, and how to reach it. Patients are meant to read all of it, so every member of the clinic may; only the
 * clinic's doctor changes it. The clinic's own name stays in {@code clinics}.
 */
@Service
public class LetterheadService {
    public record Input(@Size(max = 120) String doctorName, @Size(max = 160) String credentials,
            @Size(max = 40) String licenseNumber, @Size(max = 60) String phone, @Size(max = 160) String address,
            @Size(max = 120) String workingHours, @Size(max = 200) String footer, @NotNull @Min(0) Long version) {}

    /** Version 0 before the first save. {@code logoId} is absent without a logo and new for every picture. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Letterhead(String doctorName, String credentials, String licenseNumber, String phone, String address,
            String workingHours, String footer, String logoId, long version) {}

    private final JdbcClient jdbc;
    private final AuditService audit;
    private final SyncLog sync;

    public LetterheadService(JdbcClient jdbc, AuditService audit, SyncLog sync) {
        this.jdbc = jdbc;
        this.sync = sync;
        this.audit = audit;
    }

    @Transactional(readOnly = true)
    public Letterhead get(Actor actor) {
        return load(actor.clinicId());
    }

    /** Replaces every field. Sending the stored ones again changes nothing, so a retry after a lost answer is safe. */
    @Transactional
    public Letterhead save(Actor actor, Input input) {
        if (!actor.clinicDoctor()) throw ApiException.denied();
        String clinic = actor.clinicId();
        lock(clinic);
        Letterhead stored = load(clinic);
        var wanted = new Letterhead(text(input.doctorName()), text(input.credentials()), text(input.licenseNumber()),
                text(input.phone()), text(input.address()), text(input.workingHours()), text(input.footer()),
                stored.logoId(), stored.version());
        if (wanted.equals(stored)) return stored;
        if (stored.version() != input.version()) {
            throw ApiException.conflict("STALE_VERSION", "Reload the letterhead before saving.");
        }
        long version = stored.version() + 1;
        jdbc.sql("""
                INSERT INTO clinic_letterheads (clinic_id, doctor_name, credentials, license_number, phone, address,
                    working_hours, footer, version, updated_at)
                VALUES (:clinic, :doctor, :credentials, :license, :phone, :address, :hours, :footer, :version, :now)
                ON DUPLICATE KEY UPDATE doctor_name = :doctor, credentials = :credentials, license_number = :license,
                    phone = :phone, address = :address, working_hours = :hours, footer = :footer, version = :version,
                    updated_at = :now
                """).param("clinic", clinic).param("doctor", wanted.doctorName()).param("credentials", wanted.credentials())
                .param("license", wanted.licenseNumber()).param("phone", wanted.phone()).param("address", wanted.address())
                .param("hours", wanted.workingHours()).param("footer", wanted.footer()).param("version", version)
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        sync.record(actor, SyncLog.Kind.LETTERHEAD);
        audit.record(actor, AuditService.Action.LETTERHEAD_SAVED, clinic, version);
        return load(clinic);
    }

    /** The stored bytes, or 404 when the clinic has no logo. */
    @Transactional(readOnly = true)
    public byte[] logo(Actor actor) {
        return jdbc.sql("SELECT content FROM clinic_logos WHERE clinic_id = :clinic").param("clinic", actor.clinicId())
                .query((rs, row) -> rs.getBytes("content")).optional().orElseThrow(ApiException::notFound);
    }

    @Transactional
    public Letterhead setLogo(Actor actor, InputStream stream) throws IOException {
        if (!actor.clinicDoctor()) throw ApiException.denied();
        Picture picture = Picture.read(stream);
        String clinic = actor.clinicId();
        jdbc.sql("""
                INSERT INTO clinic_logos (clinic_id, logo_id, media_type, size_bytes, content, updated_at)
                VALUES (:clinic, :id, :type, :size, :content, :now)
                ON DUPLICATE KEY UPDATE logo_id = :id, media_type = :type, size_bytes = :size, content = :content,
                    updated_at = :now
                """).param("clinic", clinic).param("id", UUID.randomUUID().toString()).param("type", picture.mediaType())
                .param("size", picture.content().length).param("content", picture.content())
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        sync.record(actor, SyncLog.Kind.LETTERHEAD);
        audit.record(actor, AuditService.Action.CLINIC_LOGO_CHANGED, clinic, 0);
        return load(clinic);
    }

    /** Removing a logo that is not there succeeds and records nothing, so a repeated request is safe. */
    @Transactional
    public void removeLogo(Actor actor) {
        if (!actor.clinicDoctor()) throw ApiException.denied();
        int removed = jdbc.sql("DELETE FROM clinic_logos WHERE clinic_id = :clinic").param("clinic", actor.clinicId())
                .update();
        if (removed == 0) return;
        sync.record(actor, SyncLog.Kind.LETTERHEAD);
        audit.record(actor, AuditService.Action.CLINIC_LOGO_REMOVED, actor.clinicId(), 0);
    }

    /** Two saves of one clinic wait for each other. */
    private void lock(String clinic) {
        jdbc.sql("SELECT id FROM clinics WHERE id = :clinic FOR UPDATE").param("clinic", clinic).query(String.class).single();
    }

    private Letterhead load(String clinic) {
        return jdbc.sql("""
                SELECT h.doctor_name, h.credentials, h.license_number, h.phone, h.address, h.working_hours, h.footer,
                       COALESCE(h.version, 0) AS version, l.logo_id
                FROM clinics c LEFT JOIN clinic_letterheads h ON h.clinic_id = c.id
                    LEFT JOIN clinic_logos l ON l.clinic_id = c.id
                WHERE c.id = :clinic
                """).param("clinic", clinic).query((rs, row) -> new Letterhead(rs.getString("doctor_name"),
                        rs.getString("credentials"), rs.getString("license_number"), rs.getString("phone"),
                        rs.getString("address"), rs.getString("working_hours"), rs.getString("footer"),
                        rs.getString("logo_id"), rs.getLong("version"))).single();
    }

    private static String text(String value) {
        String clean = ArabicText.clean(value);
        return clean.isEmpty() ? null : clean;
    }
}
