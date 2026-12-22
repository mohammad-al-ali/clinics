package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.spec.ECGenParameterSpec;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MvcResult;
import tools.jackson.databind.JsonNode;

/**
 * Trusted phones (D92, docs/ADMIN_ACCESS.md) on real MySQL, with a REAL P-256 key pair and real signatures made here with
 * java.security: enrolling, listing and revoking; signing in with a signature, once; every kind of refusal answering alike;
 * a signature as the recent second factor; revocation by a password change, new recovery codes, and disabling; and a
 * throttle that does not let an outsider lock the real administrator out.
 */
class AdminDevicesIntegrationTest extends AdminAccessTestBase {
    // ---- enrol, list, revoke ----

    @Test
    void aPhoneIsEnrolledListedAndRevokedAndTheKeyNeverComesBack() throws Exception {
        KeyPair keys = newKeys();
        JsonNode created = body(expect(201, authedBody(post("/admin/api/devices"), ownerToken,
                Map.of("label", "هاتف الدكتور", "publicKey", publicKeyOf(keys))).with(from())));
        String id = created.path("id").asString();
        assertThat(created.path("adminId").asString()).isEqualTo(owner.id);
        assertThat(created.path("label").asString()).isEqualTo("هاتف الدكتور");

        // The server keeps the public key as sent, canonical, and nothing else of the phone.
        assertThat(jdbc.queryForObject("SELECT public_key FROM admin_device WHERE id = ?", String.class, id)).isEqualTo(publicKeyOf(keys));

        MvcResult list = expect(200, authed(get("/admin/api/devices"), ownerToken));
        JsonNode phones = body(list);
        assertThat(phones).hasSize(1);
        assertThat(phones.get(0).path("id").asString()).isEqualTo(id);
        assertThat(phones.get(0).path("label").asString()).isEqualTo("هاتف الدكتور");
        assertThat(phones.get(0).path("lastUsedAt").isNull()).isTrue();
        assertThat(text(list)).as("the key is never returned").doesNotContain(publicKeyOf(keys)).doesNotContain("publicKey");

        // Another administrator cannot see it or revoke it.
        accounts.create("second", PASSWORD);
        Person second = enrolAuthenticator("second", PASSWORD);
        String secondToken = signIn(second);
        assertThat(body(expect(200, authed(get("/admin/api/devices"), secondToken)))).isEmpty();
        assertThat(status(delete("/admin/api/devices/" + id), secondToken)).isEqualTo(404);
        assertThat(jdbc.queryForObject("SELECT revoked_at IS NULL FROM admin_device WHERE id = ?", Boolean.class, id)).isTrue();

        assertThat(status(delete("/admin/api/devices/" + id), ownerToken)).isEqualTo(204);
        assertThat(body(expect(200, authed(get("/admin/api/devices"), ownerToken)))).isEmpty();
        assertThat(status(delete("/admin/api/devices/" + id), ownerToken)).as("revoking again changes nothing").isEqualTo(204);
        assertThat(status(delete("/admin/api/devices/" + UUID.randomUUID()), ownerToken)).isEqualTo(404);
        assertThat(status(delete("/admin/api/devices/not-an-id"), ownerToken)).isEqualTo(404);

        List<String> actions = actions(ownerToken);
        assertThat(actions).contains("ADMIN_DEVICE_ENROLLED", "ADMIN_DEVICE_REVOKED");
        assertThat(actions.stream().filter("ADMIN_DEVICE_REVOKED"::equals).count()).as("one revocation, one audit row").isOne();
        assertThat(auditText()).doesNotContain(publicKeyOf(keys));
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void onlyAP256KeyIsAcceptedAfterARecentSecondFactorAndAtMostFivePhonesAreTrusted() throws Exception {
        KeyPairGenerator larger = KeyPairGenerator.getInstance("EC");
        larger.initialize(new ECGenParameterSpec("secp384r1"));
        String otherCurve = Base64.getEncoder().encodeToString(larger.generateKeyPair().getPublic().getEncoded());
        KeyPairGenerator rsa = KeyPairGenerator.getInstance("RSA");
        rsa.initialize(2048);
        String notEc = Base64.getEncoder().encodeToString(rsa.generateKeyPair().getPublic().getEncoded());
        for (String bad : List.of(otherCurve, notEc, "not a key at all", "AAAA", "")) {
            assertThat(mvc.perform(authedBody(post("/admin/api/devices"), ownerToken, Map.of("label", "x", "publicKey", bad)).with(from()))
                    .andReturn().getResponse().getStatus()).as("a key that is not ECDSA P-256").isEqualTo(400);
        }
        for (String label : List.of("", "   ", "x".repeat(61))) {
            assertThat(mvc.perform(authedBody(post("/admin/api/devices"), ownerToken, Map.of("label", label, "publicKey", publicKeyOf(newKeys()))).with(from()))
                    .andReturn().getResponse().getStatus()).as("a label of 1 to 60 characters").isEqualTo(400);
        }
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_device", Long.class)).isZero();

        staleSecondFactor(ownerToken);
        MvcResult stale = mvc.perform(authedBody(post("/admin/api/devices"), ownerToken,
                Map.of("label", "x", "publicKey", publicKeyOf(newKeys()))).with(from())).andReturn();
        assertThat(stale.getResponse().getStatus()).isEqualTo(401);
        assertThat(body(stale).path("code").asString()).isEqualTo("STEP_UP_REQUIRED");

        String fresh = signIn(owner);
        for (int phone = 0; phone < AdminDevices.MAX_ACTIVE; phone++) enrolPhone(fresh, "phone " + phone);
        MvcResult sixth = mvc.perform(authedBody(post("/admin/api/devices"), fresh,
                Map.of("label", "sixth", "publicKey", publicKeyOf(newKeys()))).with(from())).andReturn();
        assertThat(sixth.getResponse().getStatus()).isEqualTo(409);
        assertThat(body(sixth).path("code").asString()).isEqualTo("DEVICE_LIMIT_REACHED");

        // Removing one makes room.
        String firstId = body(expect(200, authed(get("/admin/api/devices"), fresh))).get(0).path("id").asString();
        expect(204, authed(delete("/admin/api/devices/" + firstId), fresh));
        enrolPhone(fresh, "replacement");
    }

    // ---- signing in with a signature ----

    @Test
    void aRealSignatureSignsInOnceAndTheChallengeCannotBeUsedAgain() throws Exception {
        Phone phone = enrolPhone(ownerToken, "هاتفي");
        JsonNode issued = body(expect(200, json(post("/admin/api/auth/device/challenge"), Map.of("deviceId", phone.id())).with(from())));
        String challenge = issued.path("challenge").asString();
        assertThat(issued.path("expiresInSeconds").asLong()).isEqualTo(60);
        assertThat(challenge).matches("[A-Za-z0-9_-]{43}");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_device_challenge WHERE challenge_hash = ?", Long.class, sha256(challenge)))
                .as("kept as a hash, one use").isOne();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_device_challenge WHERE challenge_hash = ?", Long.class, challenge)).isZero();

        String signature = sign(phone.keys(), "login", phone.id(), phone.adminId(), challenge);
        MvcResult signedIn = expect(200, proof("/admin/api/auth/device/login", phone.id(), challenge, signature).with(from()));
        String token = body(signedIn).path("token").asString();
        assertThat(body(signedIn).path("expiresInSeconds").asLong()).isEqualTo(900);
        assertThat(body(expect(200, authed(get("/admin/api/me"), token))).path("username").asString()).isEqualTo("owner");
        assertThat(jdbc.queryForObject("SELECT mfa_at IS NOT NULL FROM admin_session WHERE token_hash = ?", Boolean.class, AdminSessions.hash(token)))
                .as("the second factor counts as proven").isTrue();
        assertThat(jdbc.queryForObject("SELECT last_used_at IS NOT NULL FROM admin_device WHERE id = ?", Boolean.class, phone.id())).isTrue();
        assertThat(body(expect(200, authed(get("/admin/api/devices"), token))).get(0).path("lastUsedAt").isNull()).isFalse();

        // The same challenge with the same, valid signature is spent.
        MvcResult replay = mvc.perform(proof("/admin/api/auth/device/login", phone.id(), challenge, signature).with(from())).andReturn();
        assertThat(replay.getResponse().getStatus()).isEqualTo(401);
        assertThat(body(replay).path("code").asString()).isEqualTo("DEVICE_PROOF_REFUSED");

        assertThat(actions(token)).contains("ADMIN_DEVICE_LOGIN");
        assertThat(audit.verify()).isTrue();
        // Neither the challenge, the signature, nor the key reaches the audit.
        assertThat(auditText()).doesNotContain(challenge).doesNotContain(signature).doesNotContain(publicKeyOf(phone.keys()));
    }

    @Test
    void everyKindOfRefusalAnswersTheSameAndAGoodProofStillWorks() throws Exception {
        Phone phone = enrolPhone(ownerToken, "phone");
        List<MvcResult> refusals = new ArrayList<>();
        KeyPair stranger = newKeys();

        // A signature by another key.
        String challenge = challengeFor(phone.id());
        refusals.add(attempt(phone.id(), challenge, sign(stranger, "login", phone.id(), phone.adminId(), challenge)));
        // A signature meant for the other use (step-up), and one that names another administrator.
        challenge = challengeFor(phone.id());
        refusals.add(attempt(phone.id(), challenge, sign(phone.keys(), "step-up", phone.id(), phone.adminId(), challenge)));
        challenge = challengeFor(phone.id());
        refusals.add(attempt(phone.id(), challenge, sign(phone.keys(), "login", phone.id(), UUID.randomUUID().toString(), challenge)));
        // Garbage in place of a signature.
        challenge = challengeFor(phone.id());
        refusals.add(attempt(phone.id(), challenge, "AAAA"));
        challenge = challengeFor(phone.id());
        refusals.add(attempt(phone.id(), challenge, "!!!not base64!!!"));
        // A challenge the server never issued, validly signed.
        String invented = Base64.getUrlEncoder().withoutPadding().encodeToString(new byte[32]);
        refusals.add(attempt(phone.id(), invented, sign(phone.keys(), "login", phone.id(), phone.adminId(), invented)));
        // An expired challenge, validly signed.
        challenge = challengeFor(phone.id());
        jdbc.update("UPDATE admin_device_challenge SET expires_at = UTC_TIMESTAMP(6) - INTERVAL 1 SECOND WHERE challenge_hash = ?", sha256(challenge));
        refusals.add(attempt(phone.id(), challenge, sign(phone.keys(), "login", phone.id(), phone.adminId(), challenge)));
        // A challenge issued for another device.
        Phone other = enrolPhone(ownerToken, "other");
        challenge = challengeFor(other.id());
        refusals.add(attempt(phone.id(), challenge, sign(phone.keys(), "login", phone.id(), phone.adminId(), challenge)));
        // A device that does not exist.
        String ghost = UUID.randomUUID().toString();
        challenge = challengeFor(ghost);
        refusals.add(attempt(ghost, challenge, sign(stranger, "login", ghost, phone.adminId(), challenge)));
        // A revoked device.
        Phone revoked = enrolPhone(ownerToken, "revoked");
        expect(204, authed(delete("/admin/api/devices/" + revoked.id()), ownerToken));
        challenge = challengeFor(revoked.id());
        refusals.add(attempt(revoked.id(), challenge, sign(revoked.keys(), "login", revoked.id(), revoked.adminId(), challenge)));
        // A device last used 91 days ago, and one never used that was enrolled 91 days ago.
        Phone dormant = enrolPhone(ownerToken, "dormant");
        jdbc.update("UPDATE admin_device SET last_used_at = UTC_TIMESTAMP(6) - INTERVAL 91 DAY WHERE id = ?", dormant.id());
        challenge = challengeFor(dormant.id());
        refusals.add(attempt(dormant.id(), challenge, sign(dormant.keys(), "login", dormant.id(), dormant.adminId(), challenge)));
        Phone forgotten = enrolPhone(ownerToken, "forgotten");
        jdbc.update("UPDATE admin_device SET created_at = UTC_TIMESTAMP(6) - INTERVAL 91 DAY WHERE id = ?", forgotten.id());
        challenge = challengeFor(forgotten.id());
        refusals.add(attempt(forgotten.id(), challenge, sign(forgotten.keys(), "login", forgotten.id(), forgotten.adminId(), challenge)));
        // A disabled administrator's device.
        accounts.create("second", PASSWORD);
        Person second = enrolAuthenticator("second", PASSWORD);
        Phone seconds = enrolPhone(signIn(second), "second's phone");
        jdbc.update("UPDATE admin_user SET status = 'DISABLED' WHERE username = 'second'");
        challenge = challengeFor(seconds.id());
        refusals.add(attempt(seconds.id(), challenge, sign(seconds.keys(), "login", seconds.id(), seconds.adminId(), challenge)));

        String first = text(refusals.get(0));
        for (MvcResult refusal : refusals) {
            assertThat(refusal.getResponse().getStatus()).isEqualTo(401);
            assertThat(body(refusal).path("code").asString()).isEqualTo("DEVICE_PROOF_REFUSED");
            assertThat(text(refusal)).as("one answer for every reason").isEqualTo(first);
        }
        // None of them signed anyone in: the only full sessions are the two the test opened with passwords and codes.
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_session WHERE kind = 'FULL'", Long.class)).isEqualTo(2);
        assertThat(jdbc.queryForObject("SELECT last_used_at IS NULL FROM admin_device WHERE id = ?", Boolean.class, phone.id())).isTrue();

        // The same phone, with a good proof, still signs in.
        assertThat(deviceLogin(phone).getResponse().getStatus()).isEqualTo(200);
        // The disabled administrator's device works again once enabled, because disabling by hand here did not revoke it.
        jdbc.update("UPDATE admin_user SET status = 'ACTIVE' WHERE username = 'second'");
        assertThat(deviceLogin(seconds).getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void theChallengeAnswersAlikeForADeviceThatExistsAndOneThatDoesNot() throws Exception {
        Phone phone = enrolPhone(ownerToken, "phone");
        String ghost = UUID.randomUUID().toString();
        MvcResult real = expect(200, json(post("/admin/api/auth/device/challenge"), Map.of("deviceId", phone.id())).with(from()));
        MvcResult unknown = expect(200, json(post("/admin/api/auth/device/challenge"), Map.of("deviceId", ghost)).with(from()));
        assertThat(body(real).size()).as("the same two fields").isEqualTo(2).isEqualTo(body(unknown).size());
        assertThat(body(real).path("expiresInSeconds").asLong()).isEqualTo(body(unknown).path("expiresInSeconds").asLong()).isEqualTo(60);
        assertThat(body(real).path("challenge").asString()).hasSize(body(unknown).path("challenge").asString().length());
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_device_challenge WHERE device_id = ?", Long.class, ghost))
                .as("kept for an unknown device too, so the route tells nothing").isOne();

        // A text that is not an id is a plain 400 for everyone.
        assertThat(mvc.perform(json(post("/admin/api/auth/device/challenge"), Map.of("deviceId", "nope")).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(400);
    }

    @Test
    void oneAddressCannotFloodTheChallengeTable() throws Exception {
        String ghost = UUID.randomUUID().toString();
        for (int issued = 0; issued < AdminDevices.MAX_LIVE_CHALLENGES_PER_ADDRESS; issued++) {
            challengeFor(ghost, at(OUTSIDER));
        }
        MvcResult more = mvc.perform(json(post("/admin/api/auth/device/challenge"), Map.of("deviceId", ghost)).with(at(OUTSIDER))).andReturn();
        assertThat(more.getResponse().getStatus()).isEqualTo(429);
        assertThat(more.getResponse().getHeader("Retry-After")).isNotNull();
        challengeFor(ghost, at(OWNER_ADDRESS)); // Another address is not affected.
    }

    // ---- the second factor ----

    @Test
    void aFreshSignatureCountsAsTheRecentSecondFactorForASensitiveAction() throws Exception {
        Phone phone = enrolPhone(ownerToken, "phone");
        Person second = enrolSecondAdministrator();
        Phone seconds = enrolPhone(signIn(second), "second's phone");

        String token = signIn(owner);
        staleSecondFactor(token);
        MvcResult needed = mvc.perform(authedBody(post("/admin/api/admins"), token, Map.of("username", "added.by.step.up")).with(from())).andReturn();
        assertThat(needed.getResponse().getStatus()).isEqualTo(401);
        assertThat(body(needed).path("code").asString()).isEqualTo("STEP_UP_REQUIRED");

        // A phone of another administrator proves nothing for this session.
        MvcResult foreign = deviceStepUp(token, seconds);
        assertThat(foreign.getResponse().getStatus()).isEqualTo(401);
        assertThat(body(foreign).path("code").asString()).isEqualTo("DEVICE_PROOF_REFUSED");
        assertThat(mvc.perform(authedBody(post("/admin/api/admins"), token, Map.of("username", "added.by.step.up")).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(401);

        // One of this administrator's own phones does.
        assertThat(deviceStepUp(token, phone).getResponse().getStatus()).isEqualTo(204);
        expect(201, authedBody(post("/admin/api/admins"), token, Map.of("username", "added.by.step.up")).with(from()));
        assertThat(actions(token)).contains("ADMIN_DEVICE_STEP_UP", "ADMIN_CREATED");

        // The proof is one use: the same challenge and signature again is refused, and so is a sign-in signature used as a step-up.
        String challenge = challengeFor(phone.id());
        String loginSignature = sign(phone.keys(), "login", phone.id(), phone.adminId(), challenge);
        MvcResult wrongUse = mvc.perform(authed(proof("/admin/api/auth/device/step-up", phone.id(), challenge, loginSignature), token).with(from())).andReturn();
        assertThat(wrongUse.getResponse().getStatus()).isEqualTo(401);
        String stepSignature = sign(phone.keys(), "step-up", phone.id(), phone.adminId(), challenge);
        MvcResult spent = mvc.perform(authed(proof("/admin/api/auth/device/step-up", phone.id(), challenge, stepSignature), token).with(from())).andReturn();
        assertThat(spent.getResponse().getStatus()).as("the failed attempt used the challenge up").isEqualTo(401);
        // Without a token the route is closed.
        assertThat(mvc.perform(proof("/admin/api/auth/device/step-up", phone.id(), challenge, stepSignature).with(from()))
                .andReturn().getResponse().getStatus()).isEqualTo(401);
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void aPhoneSignedInSessionDoesTheSensitiveThingsWithoutAnyCode() throws Exception {
        Phone phone = enrolPhone(ownerToken, "phone");
        String token = deviceToken(phone);
        MvcResult created = expect(201, authedBody(post("/admin/api/admins"), token, Map.of("username", "by.fingerprint")).with(from()));
        assertThat(body(created).path("temporaryPassword").asString()).isNotEmpty();
        // A phone can make another phone trusted, as the owner decided: the fingerprint is enough for everything.
        enrolPhone(token, "second phone");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_device WHERE revoked_at IS NULL", Long.class)).isEqualTo(2);
    }

    // ---- revocation ----

    @Test
    void aPasswordChangeNewRecoveryCodesAndDisablingEachRevokeEveryPhone() throws Exception {
        // Password change.
        Phone first = enrolPhone(ownerToken, "first");
        enrolPhone(ownerToken, "again");
        expect(204, authedBody(post("/admin/api/auth/password"), ownerToken,
                Map.of("currentPassword", PASSWORD, "newPassword", "Another-synthetic-pass-456!")).with(from()));
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_device WHERE revoked_at IS NULL", Long.class)).isZero();
        assertThat(deviceLogin(first).getResponse().getStatus()).isEqualTo(401);

        // New recovery codes (the password is new now).
        Person changed = new Person(owner.id, "owner", "Another-synthetic-pass-456!", new ArrayList<>(owner.codes));
        String token = signIn(changed);
        Phone second = enrolPhone(token, "second");
        expect(200, authed(post("/admin/api/auth/recovery-codes"), token));
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_device WHERE revoked_at IS NULL", Long.class)).isZero();
        assertThat(deviceLogin(second).getResponse().getStatus()).isEqualTo(401);

        assertThat(actions(signInAfterRenewal(changed))).contains("ADMIN_PASSWORD_CHANGED", "ADMIN_RECOVERY_CODES_RENEWED");
    }

    /** The recovery codes were renewed and their new values were not kept, so this signs in with the authenticator's next step. */
    private String signInAfterRenewal(Person person) throws Exception {
        byte[] secret = box.open(jdbc.queryForObject("SELECT totp_secret FROM admin_user WHERE id = ?", byte[].class, person.id));
        String challenge = body(expect(200, json(post("/admin/api/auth/login"), Map.of("username", person.username,
                "password", person.password)).with(from()))).path("token").asString();
        String code = String.format("%06d", Totp.code(secret, Totp.stepAt(java.time.Instant.now()) + 1, 6));
        return body(expect(200, authedBody(post("/admin/api/auth/mfa"), challenge, Map.of("code", code)).with(from()))).path("token").asString();
    }

    // ---- the throttle ----

    @Test
    void anOutsidersFailedProofsLockOnlyHisAddressAndNeverTheRealAdministrator() throws Exception {
        Phone phone = enrolPhone(ownerToken, "phone");
        KeyPair outsiderKeys = newKeys();
        for (int attempt = 0; attempt < 5; attempt++) {
            String challenge = challengeFor(phone.id(), at(OUTSIDER));
            MvcResult refused = mvc.perform(proof("/admin/api/auth/device/login", phone.id(), challenge,
                    sign(outsiderKeys, "login", phone.id(), phone.adminId(), challenge)).with(at(OUTSIDER))).andReturn();
            assertThat(refused.getResponse().getStatus()).isEqualTo(401);
        }
        MvcResult locked = mvc.perform(json(post("/admin/api/auth/device/challenge"), Map.of("deviceId", phone.id())).with(at(OUTSIDER))).andReturn();
        assertThat(locked.getResponse().getStatus()).as("the outsider's address is locked for this device").isEqualTo(429);
        assertThat(locked.getResponse().getHeader("Retry-After")).isNotNull();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM login_throttle WHERE kind = 'EMAIL' AND key_hash = ?", Long.class,
                sha256("admin:device:" + phone.id()))).as("the key of the device alone is never written").isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM login_throttle WHERE kind = 'EMAIL' AND locked_until IS NOT NULL", Long.class)).isOne();

        // The real administrator, from another address, signs in with the fingerprint.
        String challenge = challengeFor(phone.id(), at(OWNER_ADDRESS));
        MvcResult signedIn = mvc.perform(proof("/admin/api/auth/device/login", phone.id(), challenge,
                sign(phone.keys(), "login", phone.id(), phone.adminId(), challenge)).with(at(OWNER_ADDRESS))).andReturn();
        assertThat(signedIn.getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void aSuccessfulProofClearsOnlyThatAddressesCount() throws Exception {
        Phone phone = enrolPhone(ownerToken, "phone");
        KeyPair outsiderKeys = newKeys();
        for (int attempt = 0; attempt < 2; attempt++) {
            String challenge = challengeFor(phone.id(), at(OWNER_ADDRESS));
            mvc.perform(proof("/admin/api/auth/device/login", phone.id(), challenge,
                    sign(outsiderKeys, "login", phone.id(), phone.adminId(), challenge)).with(at(OWNER_ADDRESS))).andReturn();
            challenge = challengeFor(phone.id(), at(OUTSIDER));
            mvc.perform(proof("/admin/api/auth/device/login", phone.id(), challenge,
                    sign(outsiderKeys, "login", phone.id(), phone.adminId(), challenge)).with(at(OUTSIDER))).andReturn();
        }
        assertThat(pairFailures(phone.id(), OWNER_ADDRESS)).isEqualTo(2);
        assertThat(pairFailures(phone.id(), OUTSIDER)).isEqualTo(2);
        String challenge = challengeFor(phone.id(), at(OWNER_ADDRESS));
        expect(200, proof("/admin/api/auth/device/login", phone.id(), challenge,
                sign(phone.keys(), "login", phone.id(), phone.adminId(), challenge)).with(at(OWNER_ADDRESS)));
        assertThat(pairFailures(phone.id(), OWNER_ADDRESS)).isZero();
        assertThat(pairFailures(phone.id(), OUTSIDER)).as("the outsider's count is not erased").isEqualTo(2);
    }

    // ---- helpers ----

    private MvcResult attempt(String deviceId, String challenge, String signature) throws Exception {
        return mvc.perform(proof("/admin/api/auth/device/login", deviceId, challenge, signature).with(from())).andReturn();
    }

    private Person enrolSecondAdministrator() throws Exception {
        accounts.create("second", PASSWORD);
        return enrolAuthenticator("second", PASSWORD);
    }

    private long pairFailures(String deviceId, String ip) {
        return jdbc.queryForList("SELECT failures FROM login_throttle WHERE kind = 'EMAIL' AND key_hash = ?", Long.class,
                sha256("admin:device:" + deviceId + "|" + ip)).stream().findFirst().orElse(0L);
    }
}
