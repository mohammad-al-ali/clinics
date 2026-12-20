package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MvcResult;

/** Without CLINICS_RELEASE_TOKEN_SHA256 (the default) the CI route does not exist, whatever is sent. */
class ReleaseRegistrationDisabledIntegrationTest extends ReleaseTestBase {
    @Test
    void theRouteIsAbsentWhenNoTokenHashIsConfigured() throws Exception {
        Map<String, Object> release = Map.of("app", "DOCTOR", "build", 60, "versionName", "1.4.0",
                "apkUrl", "https://github.com/example/clinics/releases/download/v60/clinics.apk", "sha256", "ab".repeat(32), "sizeBytes", 1000);
        for (String token : new String[] {ReleaseTokenGateTest.TOKEN, ReleaseTokenGateTest.HASH, "wrong", ""}) {
            MvcResult result = mvc.perform(jsonBody(post("/api/app/releases").header("X-Release-Token", token), release).with(from())).andReturn();
            assertThat(result.getResponse().getStatus()).as("token %s", token.isEmpty() ? "empty" : "given").isEqualTo(404);
            assertThat(codeOf(result)).isEqualTo("NOT_FOUND");
        }
        MvcResult noHeader = mvc.perform(jsonBody(post("/api/app/releases"), release).with(from())).andReturn();
        assertThat(noHeader.getResponse().getStatus()).isEqualTo(404);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM app_release", Integer.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_audit WHERE action = 'RELEASE_REGISTERED'", Integer.class)).isZero();
    }
}
