package com.clinics.attachments;

import java.io.IOException;
import java.io.InputStream;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;

import com.clinics.audit.AuditService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AttachmentService {
    private static final int MAX_BYTES = 5 * 1024 * 1024;
    private static final String METADATA = "id, filename, media_type, size_bytes, created_at";
    private static final String SCOPED = " FROM patient_attachments WHERE clinic_id = :clinic AND patient_id = :patient";
    private static final RowMapper<Metadata> MAPPER = (rs, row) -> new Metadata(
            rs.getString("id"), rs.getString("filename"), rs.getString("media_type"), rs.getInt("size_bytes"),
            rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC));

    private final JdbcClient jdbc;
    private final PatientService patients;
    private final AuditService audit;

    public AttachmentService(JdbcClient jdbc, PatientService patients, AuditService audit) {
        this.jdbc = jdbc;
        this.patients = patients;
        this.audit = audit;
    }

    public record Metadata(String id, String filename, String mediaType, int sizeBytes, Instant createdAt) {}
    public record Download(String filename, byte[] content) {}

    @Transactional
    public Metadata upload(Actor actor, UUID patient, String suppliedName, InputStream stream) throws IOException {
        actor.require(Permission.FILES_WRITE);
        String clinic = actor.clinicId();
        patients.requireExists(clinic, patient.toString());
        String filename = safeFilename(suppliedName);
        byte[] content = stream.readNBytes(MAX_BYTES + 1);
        if (content.length == 0) throw ApiException.invalid("Choose a non-empty file.");
        if (content.length > MAX_BYTES) {
            throw new ApiException(HttpStatus.CONTENT_TOO_LARGE, "ATTACHMENT_TOO_LARGE", "File exceeds 5 MiB.");
        }
        String type = mediaType(content);
        String id = UUID.randomUUID().toString();
        LocalDateTime created = LocalDateTime.now(ZoneOffset.UTC).truncatedTo(ChronoUnit.MICROS);
        jdbc.sql("""
                INSERT INTO patient_attachments (id, clinic_id, patient_id, filename, media_type, size_bytes, content, created_at)
                VALUES (:id, :clinic, :patient, :name, :type, :size, :content, :created)
                """)
                .param("id", id).param("clinic", clinic).param("patient", patient.toString())
                .param("name", filename).param("type", type).param("size", content.length)
                .param("content", content).param("created", created).update();
        audit.record(actor, AuditService.Action.ATTACHMENT_UPLOADED, id, 0);
        return new Metadata(id, filename, type, content.length, created.toInstant(ZoneOffset.UTC));
    }

    public List<Metadata> list(Actor actor, UUID patient, int page, int size) {
        actor.require(Permission.FILES_READ);
        String clinic = actor.clinicId();
        patients.requireExists(clinic, patient.toString());
        return jdbc.sql("SELECT " + METADATA + SCOPED + " ORDER BY created_at DESC, id DESC LIMIT :size OFFSET :offset")
                .param("clinic", clinic).param("patient", patient.toString()).param("size", size)
                .param("offset", (long) page * size).query(MAPPER).list();
    }

    /** Opening a file is audited, so this transaction can write; the event holds the attachment's id only. */
    @Transactional
    public Download download(Actor actor, UUID patient, UUID id) {
        actor.require(Permission.FILES_READ);
        Download file = jdbc.sql("SELECT filename, content" + SCOPED + " AND id = :id")
                .param("clinic", actor.clinicId()).param("patient", patient.toString()).param("id", id.toString())
                .query((rs, row) -> new Download(rs.getString("filename"), rs.getBytes("content")))
                .optional().orElseThrow(ApiException::notFound);
        audit.record(actor, AuditService.Action.ATTACHMENT_DOWNLOADED, id.toString(), 0);
        return file;
    }

    private static String safeFilename(String supplied) {
        if (supplied == null) throw ApiException.invalid("File name is required.");
        String name = supplied.replace('\\', '/');
        name = name.substring(name.lastIndexOf('/') + 1).replaceAll("\\p{C}", "").strip();
        if (name.isEmpty() || name.equals(".") || name.equals("..") || name.length() > 160) {
            throw ApiException.invalid("Invalid file name.");
        }
        return name;
    }

    private static String mediaType(byte[] bytes) {
        if (startsWith(bytes, '%', 'P', 'D', 'F', '-')) return "application/pdf";
        if (startsWith(bytes, 0xff, 0xd8, 0xff)) return "image/jpeg";
        if (startsWith(bytes, 0x89, 'P', 'N', 'G', 13, 10, 26, 10)) return "image/png";
        throw new ApiException(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "UNSUPPORTED_ATTACHMENT_TYPE",
                "Choose a PDF, JPEG, or PNG file.");
    }

    private static boolean startsWith(byte[] bytes, int... signature) {
        if (bytes.length < signature.length) return false;
        for (int i = 0; i < signature.length; i++) {
            if (Byte.toUnsignedInt(bytes[i]) != signature[i]) return false;
        }
        return true;
    }
}
