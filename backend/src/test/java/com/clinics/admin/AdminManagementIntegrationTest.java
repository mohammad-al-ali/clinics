package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MvcResult;
import com.clinics.shared.ApiException;
import tools.jackson.databind.JsonNode;

/**
 * Several administrators (D92, docs/ADMIN_ACCESS.md) on real MySQL: adding one with a one-time temporary password, the
 * forced first password change, the list that never shows a secret, and disabling and enabling with their guards.
 * Every administrator has the same powers.
 */
class AdminManagementIntegrationTest extends AdminAccessTestBase {
    private static final String NEW_PASSWORD = "Another-synthetic-pass-456!";

    // ---- adding and listing ----

    @Test
    void anAdministratorIsAddedWithATemporaryPasswordShownOnceAndNeverListed() throws Exception {
        MvcResult created = expect(201, authedBody(post("/admin/api/admins"), ownerToken, Map.of("username", "Second.Admin")).with(from()));
        JsonNode added = body(created);
        String temporary = added.path("temporaryPassword").asString();
        assertThat(temporary).matches("[A-HJ-NP-Z2-9]{5}(-[A-HJ-NP-Z2-9]{5}){3}");
        assertThat(added.path("username").asString()).as("names are not case sensitive").isEqualTo("second.admin");
        assertThat(added.path("status").asString()).isEqualTo("ACTIVE");
        assertThat(added.path("enrolled").asBoolean()).isFalse();
        assertThat(added.path("deviceCount").asInt()).isZero();
        assertThat(created.getResponse().getHeader("Cache-Control")).contains("no-store");

        // Only a hash is kept, and the audit names the creator and never the password.
        String id = added.path("id").asString();
        assertThat(jdbc.queryForObject("SELECT password_hash FROM admin_user WHERE id = ?", String.class, id)).isNotEqualTo(temporary).startsWith("$2");
        assertThat(jdbc.queryForObject("SELECT must_change_password FROM admin_user WHERE id = ?", Boolean.class, id)).isTrue();
        assertThat(jdbc.queryForObject("SELECT admin_id FROM admin_audit WHERE action = 'ADMIN_CREATED' AND target_id = ?", String.class, id))
                .isEqualTo(owner.id);
        assertThat(auditText()).doesNotContain(temporary);

        MvcResult list = expect(200, authed(get("/admin/api/admins"), ownerToken));
        JsonNode admins = body(list);
        assertThat(admins).hasSize(2);
        assertThat(admins.get(0).path("username").asString()).isEqualTo("owner");
        assertThat(admins.get(0).path("enrolled").asBoolean()).isTrue();
        assertThat(admins.get(1).path("username").asString()).isEqualTo("second.admin");
        assertThat(admins.get(1).path("status").asString()).isEqualTo("ACTIVE");
        String listed = text(list);
        assertThat(listed).doesNotContain(temporary).doesNotContain("$2").doesNotContainIgnoringCase("password")
                .doesNotContainIgnoringCase("secret").doesNotContainIgnoringCase("hash").doesNotContainIgnoringCase("code");
        assertThat(actions(ownerToken)).contains("ADMIN_CREATED");
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void addingNeedsARecentSecondFactorAndAValidFreeUsername() throws Exception {
        String token = signIn(owner);
        staleSecondFactor(token);
        MvcResult stale = mvc.perform(authedBody(post("/admin/api/admins"), token, Map.of("username", "third.admin")).with(from())).andReturn();
        assertThat(stale.getResponse().getStatus()).isEqualTo(401);
        assertThat(body(stale).path("code").asString()).isEqualTo("STEP_UP_REQUIRED");
        assertThat(accounts.find("third.admin")).isEmpty();

        for (String bad : List.of("ab", "has space", "UPPER and lower!", "x".repeat(41))) {
            assertThat(mvc.perform(authedBody(post("/admin/api/admins"), ownerToken, Map.of("username", bad)).with(from()))
                    .andReturn().getResponse().getStatus()).as("username " + bad.length() + " characters").isEqualTo(400);
        }
        expect(201, authedBody(post("/admin/api/admins"), ownerToken, Map.of("username", "third.admin")).with(from()));
        MvcResult taken = mvc.perform(authedBody(post("/admin/api/admins"), ownerToken, Map.of("username", "THIRD.ADMIN")).with(from())).andReturn();
        assertThat(taken.getResponse().getStatus()).isEqualTo(409);
        assertThat(mvc.perform(post("/admin/api/admins").with(from())).andReturn().getResponse().getStatus()).as("no token").isEqualTo(401);
    }

    // ---- the first sign-in of a new administrator ----

    @Test
    void aNewAdministratorMustReplaceTheTemporaryPasswordBeforeAnythingElse() throws Exception {
        JsonNode added = body(expect(201, authedBody(post("/admin/api/admins"), ownerToken, Map.of("username", "newcomer")).with(from())));
        String temporary = added.path("temporaryPassword").asString();

        JsonNode login = body(expect(200, json(post("/admin/api/auth/login"), Map.of("username", "newcomer", "password", temporary)).with(from())));
        assertThat(login.path("state").asString()).isEqualTo("PASSWORD_CHANGE_REQUIRED");
        String restricted = login.path("token").asString();
        // That token can do nothing but replace the password.
        for (String path : List.of("/admin/api/me", "/admin/api/admins", "/admin/api/clinics", "/admin/api/devices", "/admin/api/audit")) {
            assertThat(status(get(path), restricted)).as(path).isEqualTo(401);
        }
        assertThat(status(post("/admin/api/auth/enrol/start"), restricted)).isEqualTo(401);
        assertThat(mvc.perform(authedBody(post("/admin/api/auth/mfa"), restricted, Map.of("code", "123456")).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(401);
        assertThat(mvc.perform(authedBody(post("/admin/api/auth/password"), restricted,
                Map.of("currentPassword", temporary, "newPassword", NEW_PASSWORD)).with(from())).andReturn().getResponse().getStatus())
                .as("the ordinary password change is not the way in").isEqualTo(401);

        // A wrong temporary password, a weak new one, and the same one again are all refused.
        MvcResult wrong = mvc.perform(authedBody(post("/admin/api/auth/password/initial"), restricted,
                Map.of("currentPassword", "not-the-temporary-1", "newPassword", NEW_PASSWORD)).with(from())).andReturn();
        assertThat(wrong.getResponse().getStatus()).isEqualTo(400);
        assertThat(body(wrong).path("code").asString()).isEqualTo("INVALID_CURRENT_PASSWORD");
        MvcResult weak = mvc.perform(authedBody(post("/admin/api/auth/password/initial"), restricted,
                Map.of("currentPassword", temporary, "newPassword", "short")).with(from())).andReturn();
        assertThat(weak.getResponse().getStatus()).isEqualTo(400);
        assertThat(body(weak).path("code").asString()).isEqualTo("WEAK_PASSWORD");
        assertThat(mvc.perform(authedBody(post("/admin/api/auth/password/initial"), restricted,
                Map.of("currentPassword", temporary, "newPassword", temporary)).with(from())).andReturn().getResponse().getStatus()).isEqualTo(400);
        assertThat(jdbc.queryForObject("SELECT must_change_password FROM admin_user WHERE username = 'newcomer'", Boolean.class)).isTrue();

        // A token of another kind cannot use the route.
        assertThat(mvc.perform(authedBody(post("/admin/api/auth/password/initial"), ownerToken,
                Map.of("currentPassword", PASSWORD, "newPassword", NEW_PASSWORD)).with(from())).andReturn().getResponse().getStatus()).isEqualTo(401);

        JsonNode next = body(expect(200, authedBody(post("/admin/api/auth/password/initial"), restricted,
                Map.of("currentPassword", temporary, "newPassword", NEW_PASSWORD)).with(from())));
        assertThat(next.path("state").asString()).as("then the authenticator").isEqualTo("ENROLMENT_REQUIRED");
        assertThat(jdbc.queryForObject("SELECT must_change_password FROM admin_user WHERE username = 'newcomer'", Boolean.class)).isFalse();
        assertThat(status(get("/admin/api/me"), restricted)).as("the restricted token is spent").isEqualTo(401);
        assertThat(mvc.perform(json(post("/admin/api/auth/login"), Map.of("username", "newcomer", "password", temporary)).with(from()))
                .andReturn().getResponse().getStatus()).as("the temporary password is dead").isEqualTo(401);
        assertThat(actions(ownerToken)).contains("ADMIN_PASSWORD_CHANGED");
        assertThat(auditText()).doesNotContain(temporary).doesNotContain(NEW_PASSWORD);

        // The existing enrolment follows, and then the newcomer can do what every administrator can.
        Person newcomer = enrolFromToken("newcomer", NEW_PASSWORD, next.path("token").asString());
        String token = signIn(newcomer);
        assertThat(body(expect(200, authed(get("/admin/api/me"), token))).path("username").asString()).isEqualTo("newcomer");
        assertThat(body(expect(200, authed(get("/admin/api/admins"), token)))).hasSize(2);
        expect(200, authed(get("/admin/api/clinics"), token));
        expect(201, authedBody(post("/admin/api/admins"), token, Map.of("username", "added.by.newcomer")).with(from()));
        assertThat(body(expect(200, authed(get("/admin/api/admins"), ownerToken))).get(1).path("enrolled").asBoolean()).isTrue();
    }

    // ---- disabling and enabling ----

    @Test
    void disablingEndsEverySessionAndPhoneAndBlocksSignInUntilEnabled() throws Exception {
        accounts.create("second", PASSWORD);
        Person second = enrolAuthenticator("second", PASSWORD);
        String secondToken = signIn(second);
        Phone phone = enrolPhone(secondToken, "second's phone");
        assertThat(deviceLogin(phone).getResponse().getStatus()).isEqualTo(200);
        String deviceSession = deviceToken(phone);
        String secondId = second.id;

        staleSecondFactor(ownerToken);
        MvcResult stale = mvc.perform(authed(post("/admin/api/admins/" + secondId + "/disable"), ownerToken).with(from())).andReturn();
        assertThat(stale.getResponse().getStatus()).isEqualTo(401);
        assertThat(body(stale).path("code").asString()).isEqualTo("STEP_UP_REQUIRED");

        String token = signIn(owner);
        JsonNode disabled = body(expect(200, authed(post("/admin/api/admins/" + secondId + "/disable"), token).with(from())));
        assertThat(disabled.path("status").asString()).isEqualTo("DISABLED");
        assertThat(disabled.path("deviceCount").asInt()).isZero();

        assertThat(status(get("/admin/api/me"), secondToken)).as("the password session").isEqualTo(401);
        assertThat(status(get("/admin/api/me"), deviceSession)).as("the fingerprint session").isEqualTo(401);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_session WHERE admin_id = ?", Long.class, secondId)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_device WHERE admin_id = ? AND revoked_at IS NULL", Long.class, secondId)).isZero();
        assertThat(mvc.perform(json(post("/admin/api/auth/login"), Map.of("username", "second", "password", PASSWORD)).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(401);
        assertThat(deviceLogin(phone).getResponse().getStatus()).isEqualTo(401);
        assertThat(body(expect(200, authed(get("/admin/api/admins"), token))).get(1).path("status").asString()).isEqualTo("DISABLED");

        // Disabling again changes nothing and is not audited twice.
        expect(200, authed(post("/admin/api/admins/" + secondId + "/disable"), token).with(from()));
        assertThat(actions(token).stream().filter("ADMIN_DISABLED"::equals).count()).isOne();

        // Enabling lets the password and the authenticator work again; the phone stays revoked.
        JsonNode enabled = body(expect(200, authed(post("/admin/api/admins/" + secondId + "/enable"), token).with(from())));
        assertThat(enabled.path("status").asString()).isEqualTo("ACTIVE");
        assertThat(status(get("/admin/api/me"), signIn(second))).isEqualTo(200);
        assertThat(deviceLogin(phone).getResponse().getStatus()).isEqualTo(401);
        assertThat(actions(token)).contains("ADMIN_DISABLED", "ADMIN_ENABLED");
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void nobodyDisablesThemselvesAndTheLastActiveAdministratorStays() throws Exception {
        MvcResult self = mvc.perform(authed(post("/admin/api/admins/" + owner.id + "/disable"), ownerToken).with(from())).andReturn();
        assertThat(self.getResponse().getStatus()).isEqualTo(409);
        assertThat(body(self).path("code").asString()).isEqualTo("CANNOT_DISABLE_SELF");
        assertThat(status(get("/admin/api/me"), ownerToken)).isEqualTo(200);

        // The last active administrator: someone who is not active themselves (so they could never reach this route)
        // still cannot disable the only one that is.
        accounts.create("second", PASSWORD);
        String secondId = jdbc.queryForObject("SELECT id FROM admin_user WHERE username = 'second'", String.class);
        jdbc.update("UPDATE admin_user SET status = 'DISABLED' WHERE id = ?", secondId);
        var asSecond = new AdminSessions.Principal(secondId, "second", AdminSessions.Kind.FULL, Instant.now(), "unused");
        assertThatThrownBy(() -> users.disable(asSecond, owner.id)).isInstanceOfSatisfying(ApiException.class,
                refused -> assertThat(refused.code()).isEqualTo("LAST_ADMINISTRATOR"));
        assertThat(jdbc.queryForObject("SELECT status FROM admin_user WHERE id = ?", String.class, owner.id)).isEqualTo("ACTIVE");
        assertThat(actions(ownerToken)).doesNotContain("ADMIN_DISABLED");

        // An unknown or malformed id is a plain 404.
        assertThat(mvc.perform(authed(post("/admin/api/admins/" + UUID.randomUUID() + "/disable"), ownerToken).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(404);
        assertThat(mvc.perform(authed(post("/admin/api/admins/not-an-id/enable"), ownerToken).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(404);
    }

    @Test
    void aDisabledAdministratorCannotBeBroughtBackWithoutASecondFactor() throws Exception {
        accounts.create("second", PASSWORD);
        jdbc.update("UPDATE admin_user SET status = 'DISABLED' WHERE username = 'second'");
        String secondId = jdbc.queryForObject("SELECT id FROM admin_user WHERE username = 'second'", String.class);
        String token = signIn(owner);
        staleSecondFactor(token);
        MvcResult stale = mvc.perform(authed(post("/admin/api/admins/" + secondId + "/enable"), token).with(from())).andReturn();
        assertThat(stale.getResponse().getStatus()).isEqualTo(401);
        assertThat(body(stale).path("code").asString()).isEqualTo("STEP_UP_REQUIRED");
        assertThat(jdbc.queryForObject("SELECT status FROM admin_user WHERE id = ?", String.class, secondId)).isEqualTo("DISABLED");
    }
}
