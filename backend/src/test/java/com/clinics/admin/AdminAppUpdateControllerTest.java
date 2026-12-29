package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import tools.jackson.databind.ObjectMapper;

class AdminAppUpdateControllerTest {
    @TempDir
    Path folder;

    private final ObjectMapper json = new ObjectMapper();

    @Test
    void answersNothingWithoutAFileOrWithOneItCannotUse() throws IOException {
        assertThat(new AdminAppUpdateController("", json).latest().getStatusCode().value()).isEqualTo(204);
        Path file = folder.resolve("latest.json");
        var controller = new AdminAppUpdateController(file.toString(), json);
        assertThat(controller.latest().getStatusCode().value()).isEqualTo(204);
        for (String unusable : new String[] {"not json", "null", "{}",
                description(7, "http://host.example/a.apk", "ab".repeat(32)),
                description(7, "https://host.example/a.apk", "short")}) {
            Files.writeString(file, unusable);
            assertThat(controller.latest().getStatusCode().value()).as(unusable).isEqualTo(204);
        }
    }

    @Test
    void answersTheDescriptionAndReadsItAgainEachTime() throws IOException {
        Path file = folder.resolve("latest.json");
        var controller = new AdminAppUpdateController(file.toString(), json);
        Files.writeString(file, description(7, "https://host.example/a.apk", "ab".repeat(32)));
        assertThat(controller.latest().getBody().build()).isEqualTo(7);
        Files.writeString(file, description(8, "https://host.example/a.apk", "cd".repeat(32)));
        assertThat(controller.latest().getBody().build()).isEqualTo(8);
    }

    private static String description(int build, String url, String sha256) {
        return "{\"build\":" + build + ",\"versionName\":\"0.1.0\",\"apkUrl\":\"" + url + "\",\"sha256\":\"" + sha256
                + "\",\"sizeBytes\":1024}";
    }
}
