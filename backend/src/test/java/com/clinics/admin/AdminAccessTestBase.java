package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.nio.charset.StandardCharsets;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.Signature;
import java.security.spec.ECGenParameterSpec;
import java.time.Instant;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * What the tests of several administrators and trusted phones (D92) share, on real MySQL: a clean set of administrator
 * tables, the owner from the bootstrap with the authenticator set up, and helpers for the HTTP calls and for a phone's key.
 * A phone is a REAL P-256 key pair made here with java.security; what it signs is written out again in {@link #sign}, on
 * purpose, so a change to the canonical message in the server breaks these tests instead of the Android app.
 * Each unauthenticated request comes from an address of its own ({@link #from()}), so one step's throttle never reaches another.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false",
        "clinics.admin.bootstrap-username=Owner", "clinics.admin.bootstrap-password=Synthetic-test-only-123!",
        "clinics.admin.secret-key=MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY="})
@AutoConfigureMockMvc
abstract class AdminAccessTestBase {
    static final String PASSWORD = "Synthetic-test-only-123!";
    static final String OUTSIDER = "10.89.0.1";
    static final String OWNER_ADDRESS = "10.89.0.2";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired AdminBootstrap bootstrap;
    @Autowired AdminAccounts accounts;
    @Autowired AdminSessions sessions;
    @Autowired AdminAuditLog audit;
    @Autowired AdminDevices devices;
    @Autowired AdminUsers users;
    @Autowired SecretBox box;

    int address;
    Person owner;
    /** A full token of the owner whose second factor was just proven. */
    String ownerToken;

    /** An administrator whose authenticator is set up. Each sign-in uses up one recovery code (a code of the app cannot be reused within its step). */
    static final class Person {
        final String id;
        final String username;
        final String password;
        final ArrayDeque<String> codes;

        Person(String id, String username, String password, List<String> codes) {
            this.id = id;
            this.username = username;
            this.password = password;
            this.codes = new ArrayDeque<>(codes);
        }
    }

    /** A trusted phone as the test plays it: the ids the server gave and the key pair that never leaves the test. */
    record Phone(String id, String adminId, KeyPair keys) {}

    @BeforeEach
    void freshAdministrators() throws Exception {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        for (String table : List.of("login_throttle", "admin_device_challenge", "admin_session", "admin_recovery_code", "admin_audit",
                "admin_user")) {
            jdbc.update("DELETE FROM " + table); // admin_device goes with admin_user
        }
        jdbc.update("UPDATE admin_audit_head SET hash = ?", "0".repeat(64));
        bootstrap.run(null);
        owner = enrolAuthenticator("owner", PASSWORD);
        ownerToken = signIn(owner);
    }

    // ---- administrators ----

    /** Signs in with the password, sets the authenticator up, and keeps the recovery codes. The administrator must already exist and have no temporary password. */
    Person enrolAuthenticator(String username, String password) throws Exception {
        String enrolling = body(expect(200, json(post("/admin/api/auth/login"), Map.of("username", username, "password", password)).with(from())))
                .path("token").asString();
        return enrolFromToken(username, password, enrolling);
    }

    /** From an ENROLLING token. */
    Person enrolFromToken(String username, String password, String enrolling) throws Exception {
        expect(200, authed(post("/admin/api/auth/enrol/start"), enrolling));
        byte[] secret = box.open(jdbc.queryForObject("SELECT totp_pending FROM admin_user WHERE username = ?", byte[].class, username));
        String code = String.format("%06d", Totp.code(secret, Totp.stepAt(Instant.now()), 6));
        JsonNode codes = body(expect(200, authedBody(post("/admin/api/auth/enrol/confirm"), enrolling, Map.of("code", code)).with(from())));
        List<String> list = new ArrayList<>();
        codes.forEach(recovery -> list.add(recovery.asString()));
        String id = jdbc.queryForObject("SELECT id FROM admin_user WHERE username = ?", String.class, username);
        return new Person(id, username, password, list);
    }

    /** Password, then a recovery code: a full token whose second factor was just proven. */
    String signIn(Person person) throws Exception {
        String challenge = body(expect(200, json(post("/admin/api/auth/login"), Map.of("username", person.username, "password", person.password)).with(from())))
                .path("token").asString();
        return body(expect(200, authedBody(post("/admin/api/auth/mfa"), challenge, Map.of("code", person.codes.removeFirst())).with(from())))
                .path("token").asString();
    }

    /** The second factor was proven too long ago for a sensitive action. */
    void staleSecondFactor(String token) {
        jdbc.update("UPDATE admin_session SET mfa_at = UTC_TIMESTAMP(6) - INTERVAL 10 MINUTE WHERE token_hash = ?", AdminSessions.hash(token));
    }

    // ---- a phone ----

    static KeyPair newKeys() throws Exception {
        KeyPairGenerator generator = KeyPairGenerator.getInstance("EC");
        generator.initialize(new ECGenParameterSpec("secp256r1"));
        return generator.generateKeyPair();
    }

    static String publicKeyOf(KeyPair keys) {
        return Base64.getEncoder().encodeToString(keys.getPublic().getEncoded());
    }

    /** Makes a new key pair a trusted phone of the administrator whose full token this is. */
    Phone enrolPhone(String token, String label) throws Exception {
        KeyPair keys = newKeys();
        JsonNode created = body(expect(201, authedBody(post("/admin/api/devices"), token, Map.of("label", label, "publicKey", publicKeyOf(keys))).with(from())));
        return new Phone(created.path("id").asString(), created.path("adminId").asString(), keys);
    }

    /** What the phone signs: five lines joined by a line feed, SHA256withECDSA, DER, base64 (docs/ADMIN_ACCESS.md, AdminDevices). */
    static String sign(KeyPair keys, String purpose, String deviceId, String adminId, String challenge) throws Exception {
        Signature signer = Signature.getInstance("SHA256withECDSA");
        signer.initSign(keys.getPrivate());
        signer.update(String.join("\n", "clinics-admin-device-v1", purpose, deviceId, adminId, challenge).getBytes(StandardCharsets.UTF_8));
        return Base64.getEncoder().encodeToString(signer.sign());
    }

    String challengeFor(String deviceId) throws Exception {
        return challengeFor(deviceId, from());
    }

    String challengeFor(String deviceId, RequestPostProcessor origin) throws Exception {
        return body(expect(200, json(post("/admin/api/auth/device/challenge"), Map.of("deviceId", deviceId)).with(origin))).path("challenge").asString();
    }

    MockHttpServletRequestBuilder proof(String path, String deviceId, String challenge, String signature) {
        return json(post(path), Map.of("deviceId", deviceId, "challenge", challenge, "signature", signature));
    }

    /** A challenge, the phone's signature over it, and the sign-in. */
    MvcResult deviceLogin(Phone phone) throws Exception {
        String challenge = challengeFor(phone.id());
        return mvc.perform(proof("/admin/api/auth/device/login", phone.id(), challenge,
                sign(phone.keys(), "login", phone.id(), phone.adminId(), challenge)).with(from())).andReturn();
    }

    String deviceToken(Phone phone) throws Exception {
        MvcResult result = deviceLogin(phone);
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString(StandardCharsets.UTF_8)).isEqualTo(200);
        return body(result).path("token").asString();
    }

    /** A challenge, the signature of one of the caller's phones, and the step-up. */
    MvcResult deviceStepUp(String token, Phone phone) throws Exception {
        String challenge = challengeFor(phone.id());
        return mvc.perform(authed(proof("/admin/api/auth/device/step-up", phone.id(), challenge,
                sign(phone.keys(), "step-up", phone.id(), phone.adminId(), challenge)), token).with(from())).andReturn();
    }

    // ---- requests ----

    /** Each request comes from its own address, so the address lock of one step never reaches another. */
    RequestPostProcessor from() {
        String ip = "10.78." + (address / 250) + "." + (address++ % 250 + 1);
        return request -> {
            request.setRemoteAddr(ip);
            return request;
        };
    }

    static RequestPostProcessor at(String ip) {
        return request -> {
            request.setRemoteAddr(ip);
            return request;
        };
    }

    MockHttpServletRequestBuilder json(MockHttpServletRequestBuilder builder, Object value) {
        return builder.contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(value));
    }

    MockHttpServletRequestBuilder authed(MockHttpServletRequestBuilder builder, String token) {
        return builder.header("Authorization", "Bearer " + token);
    }

    MockHttpServletRequestBuilder authedBody(MockHttpServletRequestBuilder builder, String token, Object value) {
        return json(authed(builder, token), value);
    }

    int status(MockHttpServletRequestBuilder builder, String token) throws Exception {
        return mvc.perform(authed(builder, token)).andReturn().getResponse().getStatus();
    }

    MvcResult expect(int expected, MockHttpServletRequestBuilder builder) throws Exception {
        MvcResult result = mvc.perform(builder).andReturn();
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString(StandardCharsets.UTF_8)).isEqualTo(expected);
        return result;
    }

    JsonNode body(MvcResult result) throws Exception {
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }

    String text(MvcResult result) throws Exception {
        return result.getResponse().getContentAsString(StandardCharsets.UTF_8);
    }

    /** The audit actions the token's owner can read, newest first. */
    List<String> actions(String token) throws Exception {
        List<String> names = new ArrayList<>();
        body(expect(200, authed(get("/admin/api/audit?limit=200"), token))).forEach(entry -> names.add(entry.path("action").asString()));
        return names;
    }

    /** The audit rows as one string, to check that no secret ever reached them. */
    String auditText() {
        return String.join("\n", jdbc.queryForList(
                "SELECT CONCAT_WS('|', admin_id, action, target_type, target_id, COALESCE(details, '')) FROM admin_audit ORDER BY seq", String.class));
    }

    static String sha256(String value) {
        try {
            return java.util.HexFormat.of().formatHex(java.security.MessageDigest.getInstance("SHA-256")
                    .digest(value.getBytes(StandardCharsets.UTF_8)));
        } catch (java.security.NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }
}
