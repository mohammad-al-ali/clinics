package com.clinics.admin;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.ObjectMapper;

/**
 * The newest build of the administration app (D108), so that the app can offer to update itself. The admin-release
 * workflow writes the description to a file the server only reads; the APK's private address (D105) is in it, so only a
 * signed-in administrator is told. No file, or one that cannot be used, means there is no update to offer.
 */
@RestController
class AdminAppUpdateController {
    record Latest(Integer build, String versionName, String apkUrl, String sha256, Long sizeBytes) {}

    private static final int MAX_FILE = 16 * 1024;

    private final Path file;
    private final ObjectMapper json;

    AdminAppUpdateController(@Value("${clinics.admin.release-file:}") String file, ObjectMapper json) {
        this.file = file.isBlank() ? null : Path.of(file);
        this.json = json;
    }

    @GetMapping("/admin/api/app-update")
    ResponseEntity<Latest> latest() {
        Latest latest = read();
        if (latest == null) return ResponseEntity.noContent().cacheControl(CacheControl.noStore()).build();
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(latest);
    }

    private Latest read() {
        if (file == null) return null;
        try {
            if (!Files.isRegularFile(file) || Files.size(file) > MAX_FILE) return null;
            Latest latest = json.readValue(Files.readAllBytes(file), Latest.class);
            boolean usable = latest != null && latest.build() != null && latest.build() > 0 && latest.versionName() != null
                    && latest.apkUrl() != null && latest.apkUrl().startsWith("https://")
                    && latest.sha256() != null && latest.sha256().matches("[0-9a-f]{64}")
                    && latest.sizeBytes() != null && latest.sizeBytes() > 0;
            return usable ? latest : null;
        } catch (IOException | JacksonException unreadable) {
            return null;
        }
    }
}
