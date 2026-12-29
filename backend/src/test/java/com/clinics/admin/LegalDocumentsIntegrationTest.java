package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.within;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import com.clinics.TestAccounts;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.LicenseStatus;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * Terms of use and privacy policy (D103) on real MySQL: the owner publishes numbered versions; a doctor cannot register
 * a clinic without accepting the current ones; each account, the doctor's and each of the staff's, is asked again when
 * a text changes and accepts for itself; an acceptance names the version that was shown or is refused.
 *
 * <p>The documents are platform-wide, so this class removes them again after each test: every other test registers
 * clinics on a server with nothing published.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true",
        "clinics.registration.max-per-address-per-day=1000",
        "clinics.admin.bootstrap-username=Owner", "clinics.admin.bootstrap-password=Synthetic-test-only-123!",
        "clinics.admin.secret-key=MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY="})
@AutoConfigureMockMvc
class LegalDocumentsIntegrationTest {
    private static final String PASSWORD = "Synthetic-test-only-123!";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired AdminBootstrap bootstrap;
    @Autowired AdminAuditLog audit;
    @Autowired SecretBox box;
    @Autowired LicenseService licenses;

    private int address;
    private int seed;
    private String token;

    @BeforeEach
    void freshDatabaseAndASignedInAdministrator() throws Exception {
        clear();
        bootstrap.run(null);
        String enrolling = login().path("token").asString();
        expect(200, authed(post("/admin/api/auth/enrol/start"), enrolling));
        byte[] secret = box.open(jdbc.queryForObject("SELECT totp_pending FROM admin_user", byte[].class));
        long step = Totp.stepAt(Instant.now());
        expect(200, code("/admin/api/auth/enrol/confirm", enrolling, secret, step));
        token = body(expect(200, code("/admin/api/auth/mfa", login().path("token").asString(), secret, step + 1)))
                .path("token").asString();
    }

    @AfterEach
    void leaveNothingPublished() {
        clear();
    }

    private void clear() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("sync_log", "login_throttle", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts", "legal_acceptances", "legal_documents", "admin_session", "admin_recovery_code", "admin_audit",
                "admin_user")) {
            jdbc.update("DELETE FROM " + table);
        }
        jdbc.update("UPDATE admin_audit_head SET hash = ?", "0".repeat(64));
        jdbc.update("UPDATE platform_settings SET trial_days = 14, expired_read_only_days = 30");
    }

    @Test
    void withNothingPublishedADoctorRegistersWithoutAcceptingAndNobodyHasAnythingPending() throws Exception {
        JsonNode open = body(expect(200, get("/api/app/legal")));
        assertThat(open.has("terms") && open.path("terms").isNull()).as("terms: null, not a missing field").isTrue();
        assertThat(open.has("privacy") && open.path("privacy").isNull()).isTrue();

        MockHttpSession doctor = signIn(body(expect(201, registration(Map.of()))).path("phone").asString(), TestAccounts.DOCTOR_PIN);
        // A number sent for a kind that has no document is ignored, not refused.
        expect(201, registration(Map.of("acceptedTerms", 4, "acceptedPrivacy", 9)));
        JsonNode pending = body(expect(200, get("/api/legal/pending").session(doctor)));
        assertThat(pending.path("terms").isNull()).isTrue();
        assertThat(pending.path("privacy").isNull()).isTrue();

        // There is no version to accept, and an empty acceptance is not one.
        assertThat(codeOf(expect(409, accept(doctor, Map.of("terms", 1))))).isEqualTo("LEGAL_VERSION_STALE");
        assertThat(codeOf(expect(400, accept(doctor, Map.of())))).isEqualTo("VALIDATION_FAILED");
        assertThat(count("legal_acceptances")).isZero();
        expect(401, get("/api/legal/pending"));
    }

    @Test
    void theOwnerPublishesNumberedVersionsOfEachDocumentAndAnybodyReadsTheCurrentOnes() throws Exception {
        JsonNode first = body(expect(200, publish("terms", "  شروط الاستخدام، النسخة الأولى \n")));
        assertThat(first.path("version").asInt()).isEqualTo(1);
        assertThat(first.path("body").asString()).as("trimmed").isEqualTo("شروط الاستخدام، النسخة الأولى");
        assertThat(Instant.parse(first.path("publishedAt").asString())).isCloseTo(Instant.now(), within(2, ChronoUnit.MINUTES));
        JsonNode current = body(expect(200, authed(get("/admin/api/legal"), token)));
        assertThat(current.path("terms").path("version").asInt()).isEqualTo(1);
        assertThat(current.path("privacy").isNull()).isTrue();

        // The same words again, however they are padded, are not a new version: nobody is asked to accept them twice.
        assertThat(codeOf(expect(409, publish("terms", "شروط الاستخدام، النسخة الأولى  ")))).isEqualTo("DATA_CONFLICT");
        assertThat(count("legal_documents")).isOne();

        assertThat(body(expect(200, publish("terms", "شروط الاستخدام، النسخة الثانية"))).path("version").asInt()).isEqualTo(2);
        // Each document counts its own versions.
        assertThat(body(expect(200, publish("privacy", "سياسة الخصوصية"))).path("version").asInt()).isEqualTo(1);

        // Without a session: the current version of each, and the older text is no longer shown.
        JsonNode open = body(expect(200, get("/api/app/legal")));
        assertThat(open.path("terms").path("version").asInt()).isEqualTo(2);
        assertThat(open.path("terms").path("body").asString()).isEqualTo("شروط الاستخدام، النسخة الثانية");
        assertThat(open.path("privacy").path("version").asInt()).isEqualTo(1);
        assertThat(open.path("privacy").path("body").asString()).isEqualTo("سياسة الخصوصية");
        assertThat(open.toString()).doesNotContain("النسخة الأولى");

        // What is refused makes no version: no text, too long a text, a kind that does not exist, and nobody but the owner.
        assertThat(codeOf(expect(400, publish("privacy", "   ")))).isEqualTo("VALIDATION_FAILED");
        assertThat(codeOf(expect(400, admin(put("/admin/api/legal/privacy"), Map.of())))).isEqualTo("VALIDATION_FAILED");
        assertThat(codeOf(expect(400, publish("privacy", "ن".repeat(60_001))))).isEqualTo("VALIDATION_FAILED");
        expect(404, publish("cookies", "نص"));
        expect(404, publish("TERMS", "نص"));
        MockHttpSession doctor = signIn(body(expect(201, registration(Map.of("acceptedTerms", 2, "acceptedPrivacy", 1))))
                .path("phone").asString(), TestAccounts.DOCTOR_PIN);
        expect(401, jsonBody(put("/admin/api/legal/terms"), Map.of("body", "نص")));
        expect(401, jsonBody(put("/admin/api/legal/terms"), Map.of("body", "نص")).session(doctor).with(csrf()));
        expect(401, get("/admin/api/legal").session(doctor));
        assertThat(count("legal_documents")).isEqualTo(3);
        // The longest text allowed is stored whole.
        assertThat(body(expect(200, publish("privacy", " " + "ن".repeat(60_000) + " "))).path("version").asInt()).isEqualTo(2);
        assertThat(jdbc.queryForObject("SELECT CHAR_LENGTH(body) FROM legal_documents WHERE kind = 'PRIVACY' AND version = 2",
                Integer.class)).isEqualTo(60_000);

        // One audit row for each publication, naming the kind and the version and none of the words.
        assertThat(jdbc.queryForList("SELECT details FROM admin_audit WHERE action = 'LEGAL_PUBLISHED' ORDER BY seq", String.class))
                .containsExactly("TERMS version 1", "TERMS version 2", "PRIVACY version 1", "PRIVACY version 2");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM admin_audit WHERE action = 'LEGAL_PUBLISHED' AND admin_id = "
                + "(SELECT id FROM admin_user)", Long.class)).isEqualTo(4);
        assertThat(audit.verify()).isTrue();
    }

    @Test
    void registeringNeedsTheCurrentVersionsAndAChangedTextIsPendingUntilThatAccountAcceptsIt() throws Exception {
        expect(200, publish("terms", "شروط ١"));
        expect(200, publish("privacy", "خصوصية ١"));
        expect(200, publish("privacy", "خصوصية ٢"));

        // Not accepted, accepted in part, or an older version than the one shown now: no account and no clinic.
        for (Map<String, Object> accepted : List.<Map<String, Object>>of(Map.of(), Map.of("acceptedTerms", 1),
                Map.of("acceptedPrivacy", 2), Map.of("acceptedTerms", 1, "acceptedPrivacy", 1),
                Map.of("acceptedTerms", 2, "acceptedPrivacy", 2))) {
            assertThat(codeOf(expect(400, registration(accepted)))).as(accepted.toString()).isEqualTo("LEGAL_ACCEPTANCE_REQUIRED");
        }
        assertThat(count("accounts")).isZero();
        assertThat(count("clinics")).isZero();

        JsonNode registered = body(expect(201, registration(Map.of("acceptedTerms", 1, "acceptedPrivacy", 2))));
        String doctorId = registered.path("doctorId").asString();
        assertThat(jdbc.queryForList("SELECT CONCAT(kind, ' ', version) FROM legal_acceptances WHERE account_id = ? ORDER BY kind",
                String.class, doctorId)).containsExactly("PRIVACY 2", "TERMS 1");
        MockHttpSession doctor = signIn(registered.path("phone").asString(), TestAccounts.DOCTOR_PIN);
        JsonNode pending = body(expect(200, get("/api/legal/pending").session(doctor)));
        assertThat(pending.path("terms").isNull()).isTrue();
        assertThat(pending.path("privacy").isNull()).isTrue();

        // The owner changes the terms: that document, and only that one, is pending again, with its new text.
        expect(200, publish("terms", "شروط ٢"));
        pending = body(expect(200, get("/api/legal/pending").session(doctor)));
        assertThat(pending.path("terms").path("version").asInt()).isEqualTo(2);
        assertThat(pending.path("terms").path("body").asString()).isEqualTo("شروط ٢");
        assertThat(pending.path("privacy").isNull()).isTrue();

        // The version that was current when the app last looked is not accepted, and a call that is wrong about one
        // document records nothing for the other either.
        assertThat(codeOf(expect(409, accept(doctor, Map.of("terms", 1))))).isEqualTo("LEGAL_VERSION_STALE");
        assertThat(codeOf(expect(409, accept(doctor, Map.of("terms", 2, "privacy", 1))))).isEqualTo("LEGAL_VERSION_STALE");
        assertThat(codeOf(expect(409, accept(doctor, Map.of("terms", 3))))).isEqualTo("LEGAL_VERSION_STALE");
        assertThat(count("legal_acceptances")).isEqualTo(2);
        assertThat(body(expect(200, get("/api/legal/pending").session(doctor))).path("terms").path("version").asInt()).isEqualTo(2);
        // A write: it needs the CSRF token, and a session.
        expect(403, jsonBody(post("/api/legal/acceptances"), Map.of("terms", 2)).session(doctor));
        expect(401, jsonBody(post("/api/legal/acceptances"), Map.of("terms", 2)).with(csrf()));
        assertThat(count("legal_acceptances")).isEqualTo(2);

        expect(204, accept(doctor, Map.of("terms", 2)));
        assertThat(body(expect(200, get("/api/legal/pending").session(doctor))).path("terms").isNull()).isTrue();
        // Accepting again is harmless and keeps the first time; the earlier acceptance of version 1 stays on record.
        String firstTime = jdbc.queryForObject("SELECT CAST(accepted_at AS CHAR) FROM legal_acceptances WHERE account_id = ? "
                + "AND kind = 'TERMS' AND version = 2", String.class, doctorId);
        expect(204, accept(doctor, Map.of("terms", 2, "privacy", 2)));
        assertThat(jdbc.queryForObject("SELECT CAST(accepted_at AS CHAR) FROM legal_acceptances WHERE account_id = ? "
                + "AND kind = 'TERMS' AND version = 2", String.class, doctorId)).isEqualTo(firstTime);
        assertThat(jdbc.queryForList("SELECT CONCAT(kind, ' ', version) FROM legal_acceptances WHERE account_id = ? "
                + "ORDER BY kind, version", String.class, doctorId)).containsExactly("PRIVACY 2", "TERMS 1", "TERMS 2");
    }

    @Test
    void aClinicTheOwnerCreatedAndEachOfItsStaffAcceptForThemselvesAtSignInWhateverTheLicenceSays() throws Exception {
        expect(200, publish("terms", "شروط"));
        expect(200, publish("privacy", "خصوصية"));

        // The owner creates the clinic without accepting anything on the doctor's behalf.
        String phone = phone();
        JsonNode created = body(expect(201, admin(post("/admin/api/clinics"), Map.of("clinicName", "عيادة", "timezone", "Asia/Damascus",
                "doctorName", "طبيب", "phone", phone, "pin", TestAccounts.DOCTOR_PIN, "license", Map.of("status", "ACTIVE")))));
        String clinicId = created.path("clinic").path("id").asString();
        assertThat(count("legal_acceptances")).isZero();
        MockHttpSession doctor = signIn(phone, TestAccounts.DOCTOR_PIN);
        JsonNode asked = body(expect(200, get("/api/legal/pending").session(doctor)));
        assertThat(asked.path("terms").path("version").asInt()).isEqualTo(1);
        assertThat(asked.path("privacy").path("body").asString()).isEqualTo("خصوصية");
        expect(204, accept(doctor, Map.of("terms", 1, "privacy", 1)));

        // The secretary the doctor adds has accepted nothing: the doctor's acceptance is not hers.
        String staffPhone = phone();
        expect(201, jsonBody(post("/api/staff"), Map.of("name", "سكرتيرة", "phone", staffPhone, "pin", TestAccounts.PIN,
                "template", "SECRETARY")).session(doctor).with(csrf()));
        MockHttpSession secretary = signIn(staffPhone, TestAccounts.PIN);
        JsonNode hers = body(expect(200, get("/api/legal/pending").session(secretary)));
        assertThat(hers.path("terms").path("version").asInt()).isEqualTo(1);
        assertThat(hers.path("privacy").path("version").asInt()).isEqualTo(1);
        assertThat(body(expect(200, get("/api/legal/pending").session(doctor))).path("terms").isNull()).isTrue();

        // She accepts one of the two; the other stays pending for her, and nothing changes for the doctor.
        expect(204, accept(secretary, Map.of("terms", 1)));
        hers = body(expect(200, get("/api/legal/pending").session(secretary)));
        assertThat(hers.path("terms").isNull()).isTrue();
        assertThat(hers.path("privacy").path("version").asInt()).isEqualTo(1);

        // A stopped clinic: the records are closed, and the person can still read and accept the documents.
        expect(200, publish("privacy", "خصوصية معدّلة"));
        licenses.apply(clinicId, new LicenseService.Change(LicenseStatus.SUSPENDED, null, null, null, null, "unpaid"), "test");
        assertThat(codeOf(expect(403, get("/api/patients").session(doctor)))).as("control: the clinic is blocked")
                .isEqualTo("LICENSE_BLOCKED");
        assertThat(body(expect(200, get("/api/legal/pending").session(doctor))).path("privacy").path("version").asInt()).isEqualTo(2);
        expect(204, accept(doctor, Map.of("privacy", 2)));
        assertThat(body(expect(200, get("/api/legal/pending").session(doctor))).path("privacy").isNull()).isTrue();
        assertThat(body(expect(200, get("/api/legal/pending").session(secretary))).path("privacy").path("version").asInt())
                .as("still hers to accept").isEqualTo(2);
        expect(200, get("/api/app/legal").session(doctor));
    }

    // ---- helpers ----

    private String phone() {
        return "09441" + String.format("%05d", 20000 + seed++);
    }

    /** A doctor registering a clinic himself, from an address of his own, with these acceptance fields. */
    private MockHttpServletRequestBuilder registration(Map<String, Object> accepted) {
        var fields = new HashMap<String, Object>(Map.of("phone", phone(), "password", TestAccounts.DOCTOR_PIN,
                "clinicName", "عيادة", "timezone", "Asia/Damascus", "name", "طبيب"));
        fields.putAll(accepted);
        return jsonBody(post("/api/auth/register"), fields).with(csrf()).with(from());
    }

    private MockHttpSession signIn(String phone, String pin) throws Exception {
        MvcResult signedIn = expect(204, post("/api/auth/login").with(csrf()).with(from()).param("identifier", phone)
                .param("password", pin));
        return (MockHttpSession) signedIn.getRequest().getSession(false);
    }

    private MockHttpServletRequestBuilder accept(MockHttpSession session, Map<String, Object> versions) {
        return jsonBody(post("/api/legal/acceptances"), versions).session(session).with(csrf());
    }

    private MockHttpServletRequestBuilder publish(String kind, String text) {
        return admin(put("/admin/api/legal/" + kind), Map.of("body", text));
    }

    private long count(String table) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + table, Long.class);
    }

    private JsonNode login() throws Exception {
        return body(expect(200, jsonBody(post("/admin/api/auth/login"), Map.of("username", "owner", "password", PASSWORD)).with(from())));
    }

    private MockHttpServletRequestBuilder code(String path, String bearer, byte[] secret, long step) {
        return jsonBody(authed(post(path), bearer), Map.of("code", String.format("%06d", Totp.code(secret, step, 6)))).with(from());
    }

    /** Each request comes from its own address, so the address lock of one step never reaches another. */
    private org.springframework.test.web.servlet.request.RequestPostProcessor from() {
        String ip = "10.81." + (address / 250) + "." + (address++ % 250 + 1);
        return request -> {
            request.setRemoteAddr(ip);
            return request;
        };
    }

    private MockHttpServletRequestBuilder jsonBody(MockHttpServletRequestBuilder builder, Object value) {
        return builder.contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(value));
    }

    private MockHttpServletRequestBuilder authed(MockHttpServletRequestBuilder builder, String bearer) {
        return builder.header("Authorization", "Bearer " + bearer);
    }

    private MockHttpServletRequestBuilder admin(MockHttpServletRequestBuilder builder, Object value) {
        return jsonBody(authed(builder, token), value);
    }

    private MvcResult expect(int expected, MockHttpServletRequestBuilder builder) throws Exception {
        MvcResult result = mvc.perform(builder).andReturn();
        assertThat(result.getResponse().getStatus()).as(result.getRequest().getMethod() + " " + result.getRequest().getRequestURI())
                .isEqualTo(expected);
        return result;
    }

    private JsonNode body(MvcResult result) throws Exception {
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }

    private String codeOf(MvcResult result) throws Exception {
        return body(result).path("code").asString();
    }
}
