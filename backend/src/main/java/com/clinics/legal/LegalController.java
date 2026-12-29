package com.clinics.legal;

import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.identity.ClinicContext;

/**
 * The terms of use and the privacy policy as the clinic app meets them (D103): the public current text, what the
 * signed-in person still has to accept, and their acceptance. None of them touches a clinic record, and the two
 * signed-in routes need no permission: every member accepts for their own account.
 */
@RestController
class LegalController {
    /** The version numbers the app showed; a kind left out (null) is not accepted by this call. */
    record AcceptanceRequest(Integer terms, Integer privacy) {}

    private final LegalDocuments documents;
    private final ClinicContext clinics;

    LegalController(LegalDocuments documents, ClinicContext clinics) {
        this.documents = documents;
        this.clinics = clinics;
    }

    /** Public: the registration screen shows the text before any account exists. Only what the owner published. */
    @GetMapping("/api/app/legal")
    ResponseEntity<LegalDocuments.Pair> current() {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(documents.current());
    }

    @GetMapping("/api/legal/pending")
    ResponseEntity<LegalDocuments.Pair> pending(Authentication authentication) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(documents.pending(clinics.current(authentication).accountId()));
    }

    @PostMapping("/api/legal/acceptances")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void accept(Authentication authentication, @RequestBody AcceptanceRequest request) {
        documents.accept(clinics.current(authentication).accountId(), request.terms(), request.privacy());
    }
}
