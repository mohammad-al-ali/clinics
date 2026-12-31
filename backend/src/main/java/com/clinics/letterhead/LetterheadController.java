package com.clinics.letterhead;

import java.io.IOException;
import com.clinics.identity.Actor;
import com.clinics.identity.ClinicContext;
import jakarta.validation.Valid;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

/** The clinic's logo and details on prescriptions, receipts, and statements (D112). */
@RestController
@RequestMapping("/api/letterhead")
public class LetterheadController {
    private final ClinicContext clinics;
    private final LetterheadService letterheads;

    public LetterheadController(ClinicContext clinics, LetterheadService letterheads) {
        this.clinics = clinics;
        this.letterheads = letterheads;
    }

    @GetMapping
    public LetterheadService.Letterhead get(Authentication auth) {
        return letterheads.get(clinics.current(auth));
    }

    @PutMapping
    public LetterheadService.Letterhead save(Authentication auth, @Valid @RequestBody LetterheadService.Input request) {
        return letterheads.save(clinics.current(auth), request);
    }

    /** Served as plain bytes that no browser or proxy keeps, like an account's photo. */
    @GetMapping("/logo")
    public ResponseEntity<byte[]> logo(Authentication auth) {
        byte[] content = letterheads.logo(clinics.current(auth));
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .contentType(MediaType.APPLICATION_OCTET_STREAM).contentLength(content.length).body(content);
    }

    @PostMapping(path = "/logo", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public LetterheadService.Letterhead setLogo(Authentication auth, @RequestPart("file") MultipartFile file)
            throws IOException {
        Actor actor = clinics.current(auth);
        try (var stream = file.getInputStream()) {
            return letterheads.setLogo(actor, stream);
        }
    }

    @DeleteMapping("/logo")
    public ResponseEntity<Void> removeLogo(Authentication auth) {
        letterheads.removeLogo(clinics.current(auth));
        return ResponseEntity.status(HttpStatus.NO_CONTENT).build();
    }
}
