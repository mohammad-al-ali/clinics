package com.clinics.admin;

import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.legal.LegalDocuments;
import com.clinics.shared.ApiException;

/**
 * The terms of use and the privacy policy, written by the owner (D103). Every route needs a FULL administrator token,
 * and, like the settings, no second factor proven again: a publication deletes nothing and an older version stays.
 */
@RestController
@RequestMapping("/admin/api/legal")
class AdminLegalController {
    /** The length is checked after trimming by {@link LegalDocuments#publish}, so the text itself is never echoed. */
    record PublishRequest(String body) {
        @Override
        public String toString() {
            return "PublishRequest[]";
        }
    }

    private final AdminLegal legal;

    AdminLegalController(AdminLegal legal) {
        this.legal = legal;
    }

    @GetMapping
    LegalDocuments.Pair current() {
        return legal.current();
    }

    /** {@code kind} is {@code terms} or {@code privacy} in lower case; anything else is no route at all (404). */
    @PutMapping("/{kind}")
    LegalDocuments.Doc publish(Authentication authentication, @PathVariable String kind, @RequestBody PublishRequest request) {
        LegalDocuments.Kind document = LegalDocuments.Kind.ofPath(kind).orElseThrow(ApiException::notFound);
        return legal.publish(((AdminTokenFilter.AdminAuthentication) authentication).getPrincipal(), document, request.body());
    }
}
