package com.clinics.admin;

import java.io.IOException;
import java.io.InputStream;
import java.util.LinkedHashMap;
import java.util.Map;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.shared.ApiException;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.ObjectMapper;

/**
 * CI registers a build it has just uploaded, as STAGED only (docs/RELEASES.md, "Registering a release from CI"). It cannot
 * publish, pause, revoke, make anything mandatory or change a release that exists, so a leaked token can add staged rows and
 * nothing more. No cookie and no CSRF token: it is a machine call, guarded by {@code X-Release-Token}, in a security chain of
 * its own that matches this one route and method ({@link ReleaseTokenSecurityConfiguration}). It reads the body itself so
 * that it can stop at {@link #MAX_BODY} bytes, and it answers nothing about clinics or patients.
 */
@RestController
@RequestMapping("/api/app")
class ReleaseRegistrationController {
    static final String TOKEN_HEADER = "X-Release-Token";
    static final int MAX_BODY = 16 * 1024;

    record Body(String app, Integer build, String versionName, String apkUrl, String sha256, Long sizeBytes, String notesAr) {}

    private final ReleaseTokenGate gate;
    private final AdminReleases releases;
    private final ObjectMapper json;

    ReleaseRegistrationController(ReleaseTokenGate gate, AdminReleases releases, ObjectMapper json) {
        this.gate = gate;
        this.releases = releases;
        this.json = json;
    }

    @PostMapping("/releases")
    ResponseEntity<Map<String, Object>> register(HttpServletRequest request) throws IOException {
        if (!gate.enabled()) throw ApiException.notFound();
        String address = request.getRemoteAddr();
        if (!gate.allow(address) || gate.locked(address)) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "RATE_LIMITED", "Too many requests. Try again shortly.", Map.of(), 60L);
        }
        if (!gate.matches(request.getHeader(TOKEN_HEADER))) {
            gate.failed(address);
            return unauthorized();
        }
        AdminReleases.CiOutcome outcome = releases.registerFromCi(read(request));
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("app", outcome.app());
        body.put("build", outcome.build());
        body.put("status", outcome.status());
        return ResponseEntity.status(outcome.created() ? HttpStatus.CREATED : HttpStatus.OK).contentType(MediaType.APPLICATION_JSON)
                .header("Cache-Control", "no-store").body(body);
    }

    /** The body, refused beyond {@link #MAX_BODY} bytes whatever the headers say, and read as a release. */
    private AdminReleases.NewRelease read(HttpServletRequest request) throws IOException {
        if (request.getContentLengthLong() > MAX_BODY) throw tooLarge();
        byte[] bytes;
        try (InputStream input = request.getInputStream()) {
            bytes = input.readNBytes(MAX_BODY + 1);
        }
        if (bytes.length > MAX_BODY) throw tooLarge();
        Body body;
        try {
            body = json.readValue(bytes, Body.class);
        } catch (JacksonException unreadable) {
            throw ApiException.invalid("Check the request fields and formats.");
        }
        if (body == null || body.app() == null || body.build() == null || body.sizeBytes() == null) {
            throw ApiException.invalid("The app, build, version name, APK address, SHA-256 and size are required.");
        }
        return new AdminReleases.NewRelease(body.app(), body.build(), body.versionName(), body.apkUrl(), body.sha256(),
                body.sizeBytes(), body.notesAr());
    }

    private static ApiException tooLarge() {
        return new ApiException(HttpStatus.CONTENT_TOO_LARGE, "PAYLOAD_TOO_LARGE", "The request is too large.");
    }

    /** No detail: a caller learns nothing about why. */
    private static ResponseEntity<Map<String, Object>> unauthorized() {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("type", "about:blank");
        body.put("status", 401);
        body.put("code", "UNAUTHORIZED");
        return ResponseEntity.status(HttpStatus.UNAUTHORIZED).contentType(MediaType.APPLICATION_PROBLEM_JSON)
                .header("Cache-Control", "no-store").body(body);
    }
}
