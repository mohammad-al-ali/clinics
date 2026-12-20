package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.RequestBuilder;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import com.clinics.identity.RegistrationService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * D60 on real MySQL: a secretary signs in by phone with an eight-digit PIN, a doctor by email or phone,
 * the sign-in lock counts phone identifiers without revealing whether a phone has an account, a
 * secretary's password is a PIN whoever sets it, and the templates, names, and phones the staff
 * endpoints and the audit trail show. The doctor's own PIN (D61) is in DoctorPinIntegrationTest.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class PhoneSignInIntegrationTest {
    private static final String PASSWORD = TestAccounts.DOCTOR_PIN;
    /** What an account created before D60 still has: a long password, which only signs in. */
    private static final String OLD_PASSWORD = "Synthetic-test-only-123!";
    private static final String ZONE = "Asia/Damascus";
    private static final String PHONE = "+963933456789";
    private static final String PIN = TestAccounts.PIN;
    private static final String NEW_PIN = "48291736";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired PasswordEncoder encoder;

    private record Doctor(String email, MockHttpSession session) {}

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("login_throttle", "ledger_entries", "appointments", "audit_events", "patient_attachments",
                "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts")) {
            jdbc.update("DELETE FROM " + table);
        }
    }

    // ---- Signing in ----

    @Test
    void aSecretarySignsInByPhoneInAnySpellingAndADoctorByEmailOrByTheOldField() throws Exception {
        Doctor doctor = doctor("sign-in", "الدكتور سامر");
        addSecretary(doctor, "0933 456 789", PIN);

        for (String spelling : List.of("0933456789", "933456789", "+963933456789", "00963933456789", " 0933 456 789 ",
                "0933-456-789", "+963 933 456 789", "٠٩٣٣٤٥٦٧٨٩", "۰۹۳۳۴۵۶۷۸۹", "٩٣٣ ٤٥٦ ٧٨٩")) {
            MockHttpSession session = signIn(spelling, PIN, "10.7.0.1");
            JsonNode me = json.readTree(text(mvc.perform(get("/api/auth/me").session(session)).andReturn()));
            assertThat(me.path("role").asString()).as(spelling).isEqualTo("SECRETARY");
            assertThat(me.path("jobTitle").asString()).isEqualTo("سكرتيرة");
        }
        // The old field means the same as identifier, for a phone as for an email; identifier wins when both come.
        assertThat(status(login("identifier", "0933456789", PIN, "10.7.0.1"))).isEqualTo(204);
        assertThat(status(login("email", "0933456789", PIN, "10.7.0.1"))).isEqualTo(204);
        assertThat(status(login("email", " " + doctor.email().toUpperCase() + " ", PASSWORD, "10.7.0.1"))).isEqualTo(204);
        assertThat(status(login("identifier", doctor.email(), PASSWORD, "10.7.0.1"))).isEqualTo(204);
        assertThat(status(post("/api/auth/login").with(csrf()).with(from("10.7.0.1")).param("identifier", doctor.email())
                .param("email", "nobody@example.test").param("password", PASSWORD))).isEqualTo(204);
        // A PIN typed in Arabic-Indic digits is the same PIN.
        assertThat(status(login("identifier", "0933456789", "٧٣٩١٨٢٦٤", "10.7.0.1"))).isEqualTo(204);

        // A wrong PIN, an unknown phone, a landline, and text that is neither answer alike.
        String wrong = text(mvc.perform(login("identifier", "0933456789", "11223344", "10.7.1.1")).andReturn());
        for (String identifier : List.of("0955000111", "0112345678", "not a phone", "", "+966512345678")) {
            MvcResult refused = mvc.perform(login("identifier", identifier, PIN, "10.7.1.2")).andReturn();
            assertThat(refused.getResponse().getStatus()).as("[" + identifier + "]").isEqualTo(401);
            assertThat(text(refused)).isEqualTo(wrong);
        }
        assertThat(json.readTree(wrong).path("code").asString()).isEqualTo("INVALID_CREDENTIALS");
        // An email is not a phone and a phone is not an email.
        assertThat(status(login("identifier", "sign-in@example.test", PIN, "10.7.1.3"))).isEqualTo(401);
        assertThat(status(login("identifier", "0933456789", PASSWORD, "10.7.1.3"))).isEqualTo(401);
    }

    @Test
    void aDisabledSecretaryAndAnAccountWithTwoClinicsCannotSignInByPhoneEither() throws Exception {
        Doctor doctor = doctor("disabled", "الدكتورة تجريبية");
        String member = addSecretary(doctor, "0933456789", PIN);
        MockHttpSession session = signIn("0933456789", PIN, "10.7.2.1");
        expect(200, get("/api/patients").session(session));

        expect(200, write(patch("/api/staff/" + member), doctor.session(), Map.of("status", "DISABLED")));
        expect(401, get("/api/patients").session(session));
        assertThat(status(login("identifier", "0933456789", PIN, "10.7.2.2"))).isEqualTo(401);
        expect(200, write(patch("/api/staff/" + member), doctor.session(), Map.of("status", "ACTIVE")));
        signIn("0933456789", PIN, "10.7.2.3");
    }

    // ---- «حسابي»: the caller's own name and photo (D65) ----

    @Test
    void eachAccountSeesItsOwnNameAndPhotoAndNeverAnothers() throws Exception {
        Doctor doctor = doctor("photo", "الدكتور سامر");
        addSecretary(doctor, "0933456789", PIN);
        MockHttpSession secretary = signIn("0933456789", PIN, "10.7.9.1");

        JsonNode me = json.readTree(text(expect(200, get("/api/auth/me").session(doctor.session()))));
        assertThat(me.path("accountName").asString()).isEqualTo("الدكتور سامر");
        assertThat(me.path("hasPhoto").asBoolean()).isFalse();
        JsonNode hers = json.readTree(text(expect(200, get("/api/auth/me").session(secretary))));
        assertThat(hers.path("accountPhone").asString()).isEqualTo(PHONE);
        assertThat(hers.path("accountName").asString()).isNotEqualTo("الدكتور سامر").isNotBlank();

        byte[] first = picture(64, 0xff, 0xd8, 0xff);
        byte[] second = picture(80, 0x89, 'P', 'N', 'G', 13, 10, 26, 10);
        expect(404, get("/api/auth/photo").session(doctor.session()));
        expect(204, photo(first).session(doctor.session()).with(csrf()));
        expect(204, photo(second).session(doctor.session()).with(csrf()));
        MvcResult stored = expect(200, get("/api/auth/photo").session(doctor.session()));
        assertThat(stored.getResponse().getContentAsByteArray()).as("replaced in place").isEqualTo(second);
        assertThat(stored.getResponse().getHeader("Cache-Control")).contains("no-store");
        assertThat(json.readTree(text(expect(200, get("/api/auth/me").session(doctor.session())))).path("hasPhoto").asBoolean())
                .isTrue();

        // A colleague in the same clinic has a photo of her own only.
        expect(404, get("/api/auth/photo").session(secretary));
        expect(204, delete("/api/auth/photo").session(secretary).with(csrf()));
        expect(200, get("/api/auth/photo").session(doctor.session()));
        assertThat(count("audit_events WHERE action = 'ACCOUNT_PHOTO_CHANGED'")).isEqualTo(2);
        assertThat(count("audit_events WHERE action = 'ACCOUNT_PHOTO_REMOVED'")).as("nothing was there to remove").isZero();

        expect(204, delete("/api/auth/photo").session(doctor.session()).with(csrf()));
        expect(404, get("/api/auth/photo").session(doctor.session()));
        assertThat(count("audit_events WHERE action = 'ACCOUNT_PHOTO_REMOVED'")).isEqualTo(1);
    }

    @Test
    void aPhotoMustBeASmallPictureSentByASignedInCaller() throws Exception {
        Doctor doctor = doctor("photo-rules", "الدكتورة تجريبية");
        MockHttpSession session = doctor.session();
        expect(401, get("/api/auth/photo"));
        expect(401, photo(picture(64, 0xff, 0xd8, 0xff)).with(csrf()));
        expect(403, photo(picture(64, 0xff, 0xd8, 0xff)).session(session));
        expect(400, photo(new byte[0]).session(session).with(csrf()));
        expect(415, photo("<svg onload=alert(1)>".getBytes(StandardCharsets.UTF_8)).session(session).with(csrf()));
        expect(415, photo(picture(64, '%', 'P', 'D', 'F', '-')).session(session).with(csrf()));
        MvcResult large = expect(413, photo(picture(1024 * 1024 + 1, 0xff, 0xd8, 0xff)).session(session).with(csrf()));
        assertThat(json.readTree(text(large)).path("code").asString()).isEqualTo("PHOTO_TOO_LARGE");
        expect(204, photo(picture(1024 * 1024, 0xff, 0xd8, 0xff)).session(session).with(csrf()));
        expect(204, photo(picture(64, 'R', 'I', 'F', 'F', 0, 0, 0, 0, 'W', 'E', 'B', 'P')).session(session).with(csrf()));
        assertThat(count("account_photos")).isEqualTo(1);
    }

    private static org.springframework.test.web.servlet.request.MockMultipartHttpServletRequestBuilder photo(byte[] content) {
        return multipart("/api/auth/photo").file(new MockMultipartFile("file", "me.jpg", "image/jpeg", content));
    }

    private static byte[] picture(int size, int... signature) {
        byte[] bytes = new byte[size];
        for (int i = 0; i < signature.length; i++) bytes[i] = (byte) signature[i];
        return bytes;
    }

    // ---- The sign-in lock ----

    @Test
    void fiveFailuresLockAPhoneInEverySpellingAndAnUnknownPhoneIsLockedAndAnsweredTheSame() throws Exception {
        Doctor doctor = doctor("lock", "الدكتورة تجريبية");
        addSecretary(doctor, "0933456789", PIN);
        String known = PHONE;
        String unknown = "+963955000111";
        List<String> knownSpellings = List.of("0933456789", "933456789", "٠٩٣٣٤٥٦٧٨٩", "+963 933 456 789", "00963933456789");
        List<String> unknownSpellings = List.of("0955000111", "955000111", "٠٩٥٥٠٠٠١١١", "+963 955 000 111", "00963955000111");

        for (int attempt = 0; attempt < 5; attempt++) {
            MvcResult wrongKnown = mvc.perform(login("identifier", knownSpellings.get(attempt), "1111" + attempt + "222",
                    "10.8.0." + attempt)).andReturn();
            MvcResult wrongUnknown = mvc.perform(login("identifier", unknownSpellings.get(attempt), "1111" + attempt + "222",
                    "10.8.1." + attempt)).andReturn();
            assertThat(wrongKnown.getResponse().getStatus()).isEqualTo(401);
            assertThat(text(wrongUnknown)).isEqualTo(text(wrongKnown));
        }
        // One count per phone, however it was written, keyed by a digest of the normalised number.
        assertThat(failures(known)).isEqualTo(5);
        assertThat(failures(unknown)).isEqualTo(5);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM login_throttle WHERE kind = 'EMAIL'", Long.class)).isEqualTo(2);

        // Locked: the right PIN is refused with 429 in any spelling, from any address, for both alike.
        MvcResult lockedKnown = mvc.perform(login("identifier", "+963933456789", PIN, "10.8.2.1")).andReturn();
        MvcResult lockedUnknown = mvc.perform(login("identifier", "+963955000111", PIN, "10.8.2.2")).andReturn();
        for (MvcResult locked : List.of(lockedKnown, lockedUnknown)) {
            assertThat(locked.getResponse().getStatus()).isEqualTo(429);
            assertThat(Long.parseLong(locked.getResponse().getHeader("Retry-After"))).isBetween(800L, 900L);
        }
        assertThat(text(lockedUnknown)).isEqualTo(text(lockedKnown));
        for (String spelling : knownSpellings) {
            assertThat(status(login("identifier", spelling, PIN, "10.8.2.3"))).as(spelling).isEqualTo(429);
        }
        assertThat(status(login("email", "0933456789", PIN, "10.8.2.4"))).as("the old field is counted the same").isEqualTo(429);
        assertThat(failures(known)).as("a locked sign-in adds nothing").isEqualTo(5);

        // Another phone and the doctor's email are separate keys.
        addSecretary(doctor, "0933456780", PIN);
        assertThat(status(login("identifier", "0933456780", PIN, "10.8.2.5"))).isEqualTo(204);
        assertThat(status(login("identifier", doctor.email(), PASSWORD, "10.8.2.5"))).isEqualTo(204);

        // When the lock ends, the right PIN signs in and clears the count.
        jdbc.update("UPDATE login_throttle SET locked_until = ?", LocalDateTime.now(ZoneOffset.UTC).minusMinutes(1));
        assertThat(status(login("identifier", "0933456789", PIN, "10.8.2.6"))).isEqualTo(204);
        assertThat(failures(known)).isZero();
    }

    @Test
    void textThatIsNeitherAPhoneNorAnEmailIsCountedAndLockedAsTyped() throws Exception {
        for (int attempt = 0; attempt < 5; attempt++) {
            assertThat(status(login("identifier", " Not A Phone ", PIN, "10.8.3." + attempt))).isEqualTo(401);
        }
        MvcResult locked = mvc.perform(login("identifier", "not a phone", PIN, "10.8.3.9")).andReturn();
        assertThat(locked.getResponse().getStatus()).isEqualTo(429);
    }

    // ---- A secretary's password is a PIN ----

    @Test
    void aSecretarysPasswordIsAnEightDigitPinWhoeverSetsIt() throws Exception {
        Doctor doctor = doctor("policy", "الدكتورة تجريبية");
        long accounts = count("accounts");
        // Creating her: the format, the obvious ones, her own number, and a strong password that is no PIN.
        var refusals = new LinkedHashMap<String, String>();
        refusals.put("1234567", "PIN_FORMAT");
        refusals.put("123456789", "PIN_FORMAT");
        refusals.put("Correct-horse-battery-staple", "PIN_FORMAT");
        refusals.put("7391 8264", "PIN_FORMAT");
        refusals.put("00000000", "PIN_OBVIOUS");
        refusals.put("12345678", "PIN_OBVIOUS");
        refusals.put("87654321", "PIN_OBVIOUS");
        refusals.put("23456789", "PIN_OBVIOUS");
        refusals.put("٥٥٥٥٥٥٥٥", "PIN_OBVIOUS");
        refusals.put("33456789", "PIN_OBVIOUS");
        for (var refusal : refusals.entrySet()) {
            MvcResult refused = mvc.perform(write(post("/api/staff"), doctor.session(), Map.of("name", "سكرتيرة",
                    "phone", "0933456789", "pin", refusal.getKey()))).andReturn();
            assertThat(refused.getResponse().getStatus()).as(refusal.getKey()).isEqualTo(400);
            JsonNode problem = json.readTree(text(refused));
            assertThat(problem.path("code").asString()).isEqualTo("WEAK_PASSWORD");
            assertThat(problem.path("reason").asString()).as(refusal.getKey()).isEqualTo(refusal.getValue());
            assertThat(text(refused)).doesNotContain(refusal.getKey());
        }
        assertThat(count("accounts")).as("a refused PIN creates nothing").isEqualTo(accounts);

        // Eight digits in Arabic-Indic digits are accepted and stored as the Western ones.
        String member = addSecretary(doctor, "0933456789", "٧٣٩١٨٢٦٤");
        String hash = jdbc.queryForObject("SELECT password_hash FROM accounts WHERE phone = ?", String.class, PHONE);
        assertThat(encoder.matches("73918264", hash)).isTrue();
        assertThat(hash).startsWith("$2").doesNotContain("73918264", "٧٣٩١٨٢٦٤");

        // The doctor setting a new one: the same policy, and the same reasons.
        for (var refusal : List.of(Map.entry("1234567", "PIN_FORMAT"), Map.entry("11111111", "PIN_OBVIOUS"),
                Map.entry("33456789", "PIN_OBVIOUS"))) {
            MvcResult refused = mvc.perform(write(post("/api/staff/" + member + "/password"), doctor.session(),
                    Map.of("pin", refusal.getKey()))).andReturn();
            assertThat(refused.getResponse().getStatus()).isEqualTo(400);
            assertThat(json.readTree(text(refused)).path("reason").asString()).isEqualTo(refusal.getValue());
        }
        assertThat(jdbc.queryForObject("SELECT password_hash FROM accounts WHERE phone = ?", String.class, PHONE))
                .as("a refused PIN changes nothing").isEqualTo(hash);
    }

    @Test
    void aSecretaryChangingHerOwnPinEndsHerOtherSessionsAndMustChooseAPin() throws Exception {
        Doctor doctor = doctor("own-pin", "الدكتورة تجريبية");
        addSecretary(doctor, "0933456789", PIN);
        MockHttpSession phoneSession = signIn("0933456789", PIN, "10.9.1.1");
        MockHttpSession otherSession = signIn("00963933456789", PIN, "10.9.1.2");
        String hash = jdbc.queryForObject("SELECT password_hash FROM accounts WHERE phone = ?", String.class, PHONE);

        // A password that is long and strong is no PIN; the obvious and her own number are refused too.
        var refusals = new LinkedHashMap<String, String>();
        refusals.put("Correct-horse-battery-staple", "PIN_FORMAT");
        refusals.put("1234567", "PIN_FORMAT");
        refusals.put("12345678", "PIN_OBVIOUS");
        refusals.put("33456789", "PIN_OBVIOUS");
        for (var refusal : refusals.entrySet()) {
            MvcResult refused = mvc.perform(passwordChange(phoneSession, PIN, refusal.getKey(), "10.9.1.1")).andReturn();
            assertThat(refused.getResponse().getStatus()).as(refusal.getKey()).isEqualTo(400);
            assertThat(json.readTree(text(refused)).path("code").asString()).isEqualTo("WEAK_PASSWORD");
            assertThat(json.readTree(text(refused)).path("reason").asString()).isEqualTo(refusal.getValue());
        }
        assertThat(jdbc.queryForObject("SELECT password_hash FROM accounts WHERE phone = ?", String.class, PHONE))
                .isEqualTo(hash);
        expect(200, get("/api/patients").session(otherSession));
        // A wrong current PIN is a failed sign-in of her phone, and a PIN typed in Arabic-Indic digits is read as typed.
        assertThat(status(passwordChange(phoneSession, "99887766", NEW_PIN, "10.9.1.1"))).isEqualTo(400);
        assertThat(failures(PHONE)).isEqualTo(1);

        assertThat(status(passwordChange(phoneSession, "٧٣٩١٨٢٦٤", NEW_PIN, "10.9.1.1"))).isEqualTo(204);
        expect(200, get("/api/patients").session(phoneSession));
        MvcResult ended = expect(401, get("/api/patients").session(otherSession));
        assertThat(json.readTree(text(ended)).path("code").asString()).isEqualTo("AUTHENTICATION_REQUIRED");
        assertThat(otherSession.isInvalid()).isTrue();
        assertThat(status(login("identifier", "0933456789", PIN, "10.9.1.3"))).isEqualTo(401);
        assertThat(status(login("identifier", "0933456789", NEW_PIN, "10.9.1.3"))).isEqualTo(204);
        assertThat(failures(PHONE)).as("signing in cleared the count").isZero();
        assertThat(jdbc.queryForList("SELECT action FROM audit_events WHERE action = 'PASSWORD_CHANGED'", String.class))
                .hasSize(1);
        assertThat(String.join("\n", jdbc.queryForList("SELECT CONCAT_WS('|', actor_account_id, action, target_id) "
                + "FROM audit_events", String.class))).doesNotContain(PIN, NEW_PIN);
    }

    /** An account created before D60 has an email and a long password; it is a secretary all the same. */
    @Test
    void aSecretaryWhoSignsInByEmailIsStillAskedForAPinWhenShePicksANewPassword() throws Exception {
        Doctor doctor = doctor("legacy", "الدكتورة تجريبية");
        String clinic = jdbc.queryForObject("SELECT id FROM clinics", String.class);
        String account = UUID.randomUUID().toString();
        jdbc.update("INSERT INTO accounts (id, email, password_hash, created_at) VALUES (?, 'legacy-secretary@example.test', ?, NOW(6))",
                account, encoder.encode(OLD_PASSWORD));
        String membership = UUID.randomUUID().toString();
        jdbc.update("INSERT INTO clinic_memberships (id, clinic_id, account_id, role, status, created_at) "
                + "VALUES (?, ?, ?, 'SECRETARY', 'ACTIVE', NOW(6))", membership, clinic, account);
        jdbc.update("INSERT INTO membership_permissions (clinic_id, membership_id, permission) VALUES (?, ?, 'PATIENTS_READ')",
                clinic, membership);

        MockHttpSession session = signIn("legacy-secretary@example.test", OLD_PASSWORD, "10.9.2.1");
        expect(200, get("/api/patients").session(session));
        MvcResult list = expect(200, get("/api/staff").session(doctor.session()));
        JsonNode legacy = json.readTree(text(list)).get(1);
        assertThat(legacy.path("name").asString()).isEqualTo("legacy-secretary");
        assertThat(legacy.path("email").asString()).isEqualTo("legacy-secretary@example.test");
        assertThat(legacy.path("phone").isNull()).isTrue();

        assertThat(status(passwordChange(session, OLD_PASSWORD, "Another-long-password-9", "10.9.2.1"))).isEqualTo(400);
        assertThat(status(passwordChange(session, OLD_PASSWORD, NEW_PIN, "10.9.2.1"))).isEqualTo(204);
        assertThat(status(login("identifier", "legacy-secretary@example.test", NEW_PIN, "10.9.2.2"))).isEqualTo(204);
        assertThat(status(login("identifier", "legacy-secretary@example.test", OLD_PASSWORD, "10.9.2.2"))).isEqualTo(401);
    }

    // ---- Phones belong to one account ----

    @Test
    void aPhoneAnswersPhoneTakenInAnySpellingAcrossClinicsWithoutSayingWhoHasIt() throws Exception {
        Doctor first = doctor("taken-a", "الدكتورة تجريبية");
        Doctor second = doctor("taken-b", "الدكتورة تجريبية");
        addSecretary(first, "0933456789", PIN);
        long accounts = count("accounts");

        for (String spelling : List.of("0933456789", "+963 933 456 789", "٠٩٣٣٤٥٦٧٨٩", "00963-933-456-789")) {
            for (Doctor doctor : List.of(first, second)) {
                MvcResult taken = mvc.perform(write(post("/api/staff"), doctor.session(), Map.of("name", "أخرى",
                        "phone", spelling, "pin", PIN))).andReturn();
                assertThat(taken.getResponse().getStatus()).as(spelling).isEqualTo(409);
                assertThat(json.readTree(text(taken)).path("code").asString()).isEqualTo("PHONE_TAKEN");
                assertThat(text(taken)).doesNotContain(PHONE, "taken-a", "taken-b");
            }
        }
        assertThat(count("accounts")).isEqualTo(accounts);
        // A different number is fine, in the other clinic too.
        addSecretary(second, "0933456788", PIN);
    }

    // ---- Templates, names, and phones ----

    @Test
    void theTemplatesAreServedByTheServerAndAMemberStoresExactlyTheKeysOfTheOneChosen() throws Exception {
        Doctor doctor = doctor("templates", "الدكتورة ليلى");
        JsonNode templates = json.readTree(text(expect(200, get("/api/staff/templates").session(doctor.session()))));
        assertThat(templates).hasSize(3);
        assertThat(templates.get(0).path("id").asString()).isEqualTo("SECRETARY");
        assertThat(templates.get(1).path("id").asString()).isEqualTo("NURSE");
        assertThat(templates.get(2).path("id").asString()).isEqualTo("ACCOUNTANT");
        assertThat(templates.get(0).path("label").asString()).isEqualTo("سكرتيرة");
        assertThat(templates.get(1).path("label").asString()).isEqualTo("ممرضة");
        assertThat(templates.get(2).path("label").asString()).isEqualTo("محاسب");
        assertThat(keys(templates.get(0))).containsExactly("PATIENTS_READ", "PATIENTS_WRITE", "APPOINTMENTS_READ",
                "APPOINTMENTS_WRITE", "MEDICAL_READ", "VISITS_READ", "FILES_READ", "STATISTICS_READ", "ASSISTANT_USE");
        assertThat(keys(templates.get(1))).containsExactly("PATIENTS_READ", "APPOINTMENTS_READ", "MEDICAL_READ",
                "MEDICAL_WRITE", "VISITS_READ", "VISITS_WRITE", "PRESCRIPTIONS_READ", "FILES_READ", "FILES_WRITE",
                "ASSISTANT_USE");
        assertThat(keys(templates.get(2))).containsExactly("PATIENTS_READ", "APPOINTMENTS_READ", "FINANCE_READ",
                "FINANCE_WRITE", "STATISTICS_READ");
        for (JsonNode template : templates) {
            assertThat(template.path("description").asString()).matches(".*[\\u0600-\\u06FF].*").endsWith(".");
            assertThat(keys(template)).doesNotContain("STAFF_MANAGE");
            var fields = new ArrayList<String>();
            template.properties().forEach(field -> fields.add(field.getKey()));
            assertThat(fields).containsExactly("id", "label", "description", "permissions");
        }
        expect(401, get("/api/staff/templates"));

        // Each template stores exactly its keys, and the job title defaults to its label.
        String nurse = addWith(doctor, "0933456701", Map.of("template", "NURSE"));
        String accountant = addWith(doctor, "0933456702", Map.of("template", "ACCOUNTANT"));
        String secretary = addWith(doctor, "0933456703", Map.of("template", "SECRETARY"));
        String neither = addWith(doctor, "0933456704", Map.of());
        String custom = addWith(doctor, "0933456705", Map.of("permissions", List.of("PATIENTS_READ", "FILES_READ")));
        String both = addWith(doctor, "0933456706", Map.of("template", "NURSE", "permissions", List.of("FINANCE_READ")));
        String titled = addWith(doctor, "0933456707", Map.of("template", "ACCOUNTANT", "jobTitle", "محاسبة العيادة"));
        assertThat(stored(nurse)).containsExactlyInAnyOrderElementsOf(keys(templates.get(1)));
        assertThat(stored(accountant)).containsExactlyInAnyOrderElementsOf(keys(templates.get(2)));
        assertThat(stored(secretary)).containsExactlyInAnyOrderElementsOf(keys(templates.get(0)));
        assertThat(stored(neither)).as("no template and no keys: the SECRETARY template").containsExactlyInAnyOrderElementsOf(keys(templates.get(0)));
        assertThat(stored(custom)).as("custom keys").containsExactlyInAnyOrder("PATIENTS_READ", "FILES_READ");
        assertThat(stored(both)).as("permissions win over the template").containsExactly("FINANCE_READ");
        assertThat(title(nurse)).isEqualTo("ممرضة");
        assertThat(title(accountant)).isEqualTo("محاسب");
        assertThat(title(secretary)).isEqualTo("سكرتيرة");
        assertThat(title(neither)).isEqualTo("سكرتيرة");
        assertThat(title(custom)).isNull();
        assertThat(title(both)).isEqualTo("ممرضة");
        assertThat(title(titled)).isEqualTo("محاسبة العيادة");

        // The accountant reaches the money and not the medical record; the nurse the reverse.
        MockHttpSession accountantSession = signIn("0933456702", PIN, "10.10.0.1");
        MockHttpSession nurseSession = signIn("0933456701", PIN, "10.10.0.2");
        String patient = json.readTree(text(expect(201, write(post("/api/patients"), doctor.session(), Map.of("name", "مريضة",
                "phone", "0944000111", "sex", "FEMALE", "birthDate", "1990-01-15"))))).path("id").asString();
        expect(200, get("/api/patients/" + patient + "/balance").session(accountantSession));
        expect(403, get("/api/patients/" + patient + "/medical-history").session(accountantSession));
        expect(403, get("/api/patients/" + patient + "/balance").session(nurseSession));
        expect(200, get("/api/patients/" + patient + "/medical-history").session(nurseSession));
        expect(403, get("/api/staff/templates").session(nurseSession));
    }

    @Test
    void theStaffListShowsNamesAndPhonesAndTheAuditTrailNamesWhoActed() throws Exception {
        Doctor doctor = doctor("names", "الدكتورة ليلى");
        String member = json.readTree(text(expect(201, write(post("/api/staff"), doctor.session(),
                Map.of("name", "  هدى الأحمد ", "phone", "0933456789", "pin", PIN))))).path("id").asString();
        JsonNode list = json.readTree(text(expect(200, get("/api/staff").session(doctor.session()))));
        assertThat(list).hasSize(2);
        assertThat(list.get(0).path("name").asString()).isEqualTo("الدكتورة ليلى");
        assertThat(list.get(0).path("email").asString()).isEqualTo(doctor.email());
        assertThat(list.get(0).path("phone").isNull()).isTrue();
        assertThat(list.get(1).path("name").asString()).isEqualTo("هدى الأحمد");
        assertThat(list.get(1).path("phone").asString()).isEqualTo(PHONE);
        assertThat(list.get(1).path("email").isNull()).isTrue();

        // The doctor renames her; only a changed name is an update; she shows the new name at once.
        JsonNode renamed = json.readTree(text(expect(200, write(patch("/api/staff/" + member), doctor.session(),
                Map.of("name", "هدى الخطيب")))));
        assertThat(renamed.path("name").asString()).isEqualTo("هدى الخطيب");
        assertThat(renamed.path("phone").asString()).isEqualTo(PHONE);
        expect(200, write(patch("/api/staff/" + member), doctor.session(), Map.of("name", "هدى الخطيب")));
        assertThat(count("audit_events WHERE action = 'STAFF_UPDATED'")).isEqualTo(1);

        // Her own actions are named in the trail, by name and phone and with no email; the doctor's by name and email.
        MockHttpSession secretary = signIn("0933456789", PIN, "10.10.1.1");
        expect(201, write(post("/api/patients"), secretary, Map.of("name", "مريض", "phone", "0944000222",
                "sex", "MALE", "birthDate", "1990-01-15")));
        JsonNode events = json.readTree(text(expect(200, get("/api/audit").param("limit", "100").session(doctor.session()))));
        JsonNode created = null;
        JsonNode added = null;
        for (JsonNode event : events) {
            if (event.path("action").asString().equals("PATIENT_CREATED")) created = event;
            if (event.path("action").asString().equals("STAFF_ADDED")) added = event;
        }
        assertThat(created).isNotNull();
        assertThat(created.path("actorName").asString()).isEqualTo("هدى الخطيب");
        assertThat(created.path("actorPhone").asString()).isEqualTo(PHONE);
        assertThat(created.path("actorEmail").isNull()).isTrue();
        assertThat(added).isNotNull();
        assertThat(added.path("actorName").asString()).isEqualTo("الدكتورة ليلى");
        assertThat(added.path("actorPhone").isNull()).isTrue();
        assertThat(added.path("actorEmail").asString()).isEqualTo(doctor.email());
        assertThat(text(expect(200, get("/api/audit").session(doctor.session())))).doesNotContain(PIN, "pin");
    }

    // ---- Helpers ----

    private Doctor doctor(String tag, String name) throws Exception {
        String email = tag + "@example.test";
        registrations.register(new RegistrationService.Registration(email, PASSWORD, "عيادة " + tag, ZONE, name));
        return new Doctor(email, signIn(email, PASSWORD, "127.0.0.1"));
    }

    /** Adds a secretary on the SECRETARY template through the endpoint and returns her membership id. */
    private String addSecretary(Doctor doctor, String phone, String pin) throws Exception {
        MvcResult created = mvc.perform(write(post("/api/staff"), doctor.session(), Map.of("name", "سكرتيرة",
                "phone", phone, "pin", pin))).andReturn();
        assertThat(created.getResponse().getStatus()).as("adding " + phone).isEqualTo(201);
        return json.readTree(text(created)).path("id").asString();
    }

    private String addWith(Doctor doctor, String phone, Map<String, Object> extra) throws Exception {
        var body = new LinkedHashMap<String, Object>(Map.of("name", "موظفة " + phone, "phone", phone, "pin", PIN));
        body.putAll(extra);
        return json.readTree(text(expect(201, write(post("/api/staff"), doctor.session(), body)))).path("id").asString();
    }

    private List<String> stored(String membership) {
        return jdbc.queryForList("SELECT permission FROM membership_permissions WHERE membership_id = ?", String.class, membership);
    }

    private String title(String membership) {
        return jdbc.queryForObject("SELECT job_title FROM clinic_memberships WHERE id = ?", String.class, membership);
    }

    private static List<String> keys(JsonNode template) {
        var keys = new ArrayList<String>();
        template.path("permissions").forEach(key -> keys.add(key.asString()));
        return keys;
    }

    private MockHttpSession signIn(String identifier, String password, String address) throws Exception {
        MvcResult result = mvc.perform(login("identifier", identifier, password, address)).andReturn();
        assertThat(result.getResponse().getStatus()).as("sign-in of " + identifier).isEqualTo(204);
        return (MockHttpSession) result.getRequest().getSession(false);
    }

    private RequestBuilder login(String field, String identifier, String password, String address) {
        return post("/api/auth/login").with(csrf()).with(from(address)).param(field, identifier).param("password", password);
    }

    private RequestBuilder passwordChange(MockHttpSession session, String current, String next, String address) throws Exception {
        return write(post("/api/auth/password"), session, Map.of("currentPassword", current, "newPassword", next))
                .with(from(address));
    }

    private org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder write(
            org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder request, MockHttpSession session,
            Map<String, ?> content) throws Exception {
        return request.session(session).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(content));
    }

    private static RequestPostProcessor from(String address) {
        return request -> {
            request.setRemoteAddr(address);
            return request;
        };
    }

    private MvcResult expect(int status, RequestBuilder request) throws Exception {
        MvcResult result = mvc.perform(request).andReturn();
        assertThat(result.getResponse().getStatus())
                .as(result.getRequest().getMethod() + " " + result.getRequest().getRequestURI()).isEqualTo(status);
        return result;
    }

    private int status(RequestBuilder request) throws Exception {
        return mvc.perform(request).andReturn().getResponse().getStatus();
    }

    private static String text(MvcResult result) throws Exception {
        return result.getResponse().getContentAsString(StandardCharsets.UTF_8);
    }

    private long count(String tableAndFilter) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + tableAndFilter, Long.class);
    }

    /** The failures counted for a normalised identifier, found by its digest. */
    private long failures(String identifier) throws Exception {
        String key = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                .digest(identifier.getBytes(StandardCharsets.UTF_8)));
        List<Long> rows = jdbc.queryForList("SELECT failures FROM login_throttle WHERE kind = 'EMAIL' AND key_hash = ?",
                Long.class, key);
        return rows.isEmpty() ? 0 : rows.get(0);
    }
}
