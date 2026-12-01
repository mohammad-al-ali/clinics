package com.clinics.attachments;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.UUID;

import com.clinics.identity.Actor;
import com.clinics.identity.ClinicContext;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import org.springframework.http.CacheControl;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

@RestController
@RequestMapping("/api/patients/{id}/attachments")
public class AttachmentController {
    private final ClinicContext clinics;
    private final AttachmentService attachments;

    public AttachmentController(ClinicContext clinics, AttachmentService attachments) {
        this.clinics = clinics;
        this.attachments = attachments;
    }

    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    public AttachmentService.Metadata upload(Authentication auth, @PathVariable UUID id,
            @RequestPart("file") MultipartFile file) throws IOException {
        Actor actor = clinics.current(auth);
        try (var stream = file.getInputStream()) {
            return attachments.upload(actor, id, file.getOriginalFilename(), stream);
        }
    }

    @GetMapping
    public List<AttachmentService.Metadata> list(Authentication auth, @PathVariable UUID id,
            @RequestParam(defaultValue = "0") @Min(0) int page,
            @RequestParam(defaultValue = "20") @Min(1) @Max(100) int size) {
        return attachments.list(clinics.current(auth), id, page, size);
    }

    @GetMapping("/{attachmentId}")
    public ResponseEntity<byte[]> download(Authentication auth, @PathVariable UUID id, @PathVariable UUID attachmentId) {
        var file = attachments.download(clinics.current(auth), id, attachmentId);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .contentType(MediaType.APPLICATION_OCTET_STREAM).contentLength(file.content().length)
                .header(HttpHeaders.CONTENT_DISPOSITION, ContentDisposition.attachment()
                        .filename(file.filename(), StandardCharsets.UTF_8).build().toString())
                .body(file.content());
    }
}
