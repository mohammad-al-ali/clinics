package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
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
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.RequestBuilder;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import com.clinics.identity.RegistrationService;
import com.clinics.shared.ApiException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * D61 on real MySQL: the clinic's doctor has an eight-digit PIN like the secretary. She registers by
 * email, by phone, or by both, and signs in with either; what is not an acceptable PIN is refused with
 * the same reasons as a secretary's; a doctor who still has a long password from before D61 keeps
 * signing in and must choose a PIN at her next change; and the sign-in lock counts her phone. D63: the
 * doctor's name is required, so a new doctor is listed by it and never by her phone.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class DoctorPinIntegrationTest {
    private static final String PIN = TestAccounts.DOCTOR_PIN;
    private static final String NEW_PIN = "48291736";
    /** What a doctor registered before D61 still has. */
    private static final String OLD_PASSWORD = "Synthetic-test-only-123!";
    private static final String ZONE = "Asia/Damascus";
    /** The name every doctor of these tests registers with; it is required since D63. */
    private static final String DOCTOR_NAME = "الدكتورة تجريبية";
    private static final String PHONE = "+963933456789";
    /** The last eight digits of {@link #PHONE}. */
    private static final String PHONE_AS_PIN = "33456789";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired PasswordEncoder encoder;
    @Autowired RegistrationService registrations;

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

    // ---- Registration ----

    @Test
    void aDoctorRegistersWithAPinByEmailByPhoneOrByBothAndSignsInWithEither() throws Exception {
        // By email, as before D61, with a PIN in place of the long password.
        MvcResult byEmail = register(Map.of("email", "By-Email@Example.Test", "password", PIN));
        assertThat(byEmail.getResponse().getStatus()).isEqualTo(201);
        assertThat(json.readTree(text(byEmail)).path("email").asString()).isEqualTo("by-email@example.test");
        assertThat(json.readTree(text(byEmail)).path("phone").isNull()).isTrue();
        assertThat(text(byEmail)).doesNotContain(PIN, "password", "$2");
        JsonNode emailMe = me(signIn("by-email@example.test", PIN, "10.11.0.1"));
        assertThat(emailMe.path("role").asString()).isEqualTo("DOCTOR");

        // By phone alone, in any spelling, the PIN typed in Arabic-Indic digits; no email.
        MvcResult byPhone = register(Map.of("phone", "٠٩٣٣ ٤٥٦ ٧٨٩", "password", "٦٠٤٨٢٧١٥", "name", "الدكتورة هالة"));
        assertThat(byPhone.getResponse().getStatus()).isEqualTo(201);
        assertThat(json.readTree(text(byPhone)).path("phone").asString()).isEqualTo(PHONE);
        assertThat(json.readTree(text(byPhone)).path("email").isNull()).isTrue();
        String phoneAccount = json.readTree(text(byPhone)).path("doctorId").asString();
        String hash = jdbc.queryForObject("SELECT password_hash FROM accounts WHERE phone = ?", String.class, PHONE);
        assertThat(encoder.matches(PIN, hash)).as("stored as the Western digits").isTrue();
        assertThat(hash).startsWith("$2").doesNotContain(PIN);
        for (String spelling : List.of("0933456789", "933456789", "+963 933 456 789", "00963933456789", "٠٩٣٣٤٥٦٧٨٩")) {
            JsonNode phoneMe = me(signIn(spelling, PIN, "10.11.0.2"));
            assertThat(phoneMe.path("accountId").asString()).as(spelling).isEqualTo(phoneAccount);
            assertThat(phoneMe.path("role").asString()).isEqualTo("DOCTOR");
            assertThat(names(phoneMe.path("permissions"))).contains("STAFF_MANAGE", "FINANCE_READ", "FINANCE_WRITE");
        }
        // She holds every permission and is shown by her name, not by her phone (D63).
        MockHttpSession phoneSession = signIn("0933456789", PIN, "10.11.0.2");
        JsonNode staff = json.readTree(text(expect(200, get("/api/staff").session(phoneSession))));
        assertThat(staff).hasSize(1);
        assertThat(staff.get(0).path("name").asString()).isEqualTo("الدكتورة هالة");
        assertThat(staff.get(0).path("phone").asString()).isEqualTo(PHONE);
        assertThat(staff.get(0).path("email").isNull()).isTrue();
        assertThat(staff.get(0).path("isClinicDoctor").asBoolean()).isTrue();
        JsonNode trail = json.readTree(text(expect(200, get("/api/audit").session(phoneSession))));
        assertThat(trail.get(0).path("actorName").asString()).isEqualTo("الدكتورة هالة");
        // A phone-only account from before D63 has no name; it is still shown by its phone.
        jdbc.update("UPDATE accounts SET display_name = NULL WHERE id = ?", phoneAccount);
        assertThat(json.readTree(text(expect(200, get("/api/staff").session(phoneSession)))).get(0).path("name").asString())
                .isEqualTo(PHONE);
        assertThat(json.readTree(text(expect(200, get("/api/audit").session(phoneSession)))).get(0).path("actorName").asString())
                .isEqualTo(PHONE);

        // By both: one account, reached by its email and by its phone, with the name it gave.
        MvcResult byBoth = register(Map.of("email", "by-both@example.test", "phone", "0944000101", "password", PIN,
                "name", "الدكتورة ليلى"));
        assertThat(byBoth.getResponse().getStatus()).isEqualTo(201);
        assertThat(json.readTree(text(byBoth)).path("email").asString()).isEqualTo("by-both@example.test");
        assertThat(json.readTree(text(byBoth)).path("phone").asString()).isEqualTo("+963944000101");
        String bothAccount = json.readTree(text(byBoth)).path("doctorId").asString();
        assertThat(me(signIn("by-both@example.test", PIN, "10.11.0.3")).path("accountId").asString()).isEqualTo(bothAccount);
        MockHttpSession bothSession = signIn("0944000101", PIN, "10.11.0.3");
        assertThat(me(bothSession).path("accountId").asString()).isEqualTo(bothAccount);
        assertThat(json.readTree(text(expect(200, get("/api/staff").session(bothSession)))).get(0).path("name").asString())
                .isEqualTo("الدكتورة ليلى");

        // Three accounts, three clinics, and each doctor is in her own.
        assertThat(count("accounts")).isEqualTo(3);
        assertThat(count("clinics")).isEqualTo(3);
        assertThat(List.of(emailMe.path("id").asString(), me(phoneSession).path("id").asString(),
                me(bothSession).path("id").asString())).doesNotHaveDuplicates();
    }

    @Test
    void registrationRefusesWhatIsNotAnAcceptablePinAndCreatesNothing() throws Exception {
        var refusals = new LinkedHashMap<String, String>();
        refusals.put("Correct-horse-battery-staple", "PIN_FORMAT");
        refusals.put(OLD_PASSWORD, "PIN_FORMAT");
        refusals.put("1234567", "PIN_FORMAT");
        refusals.put("604827150", "PIN_FORMAT");
        refusals.put("6048 2715", "PIN_FORMAT");
        refusals.put("6048271a", "PIN_FORMAT");
        refusals.put("00000000", "PIN_OBVIOUS");
        refusals.put("12345678", "PIN_OBVIOUS");
        refusals.put("87654321", "PIN_OBVIOUS");
        refusals.put("٥٥٥٥٥٥٥٥", "PIN_OBVIOUS");
        for (var refusal : refusals.entrySet()) {
            for (Map<String, String> identity : List.of(Map.of("email", "refused@example.test"), Map.of("phone", "0933456789"),
                    Map.of("email", "refused@example.test", "phone", "0933456789"))) {
                var body = new LinkedHashMap<String, Object>(identity);
                body.put("password", refusal.getKey());
                MvcResult refused = register(body);
                String label = refusal.getKey() + " with " + identity.keySet();
                assertThat(refused.getResponse().getStatus()).as(label).isEqualTo(400);
                JsonNode problem = json.readTree(text(refused));
                assertThat(problem.path("code").asString()).as(label).isEqualTo("WEAK_PASSWORD");
                assertThat(problem.path("reason").asString()).as(label).isEqualTo(refusal.getValue());
                assertThat(text(refused)).doesNotContain(refusal.getKey());
            }
        }

        // The last eight digits of her own phone are refused, in any spelling of the phone and with an email too.
        for (Map<String, String> identity : List.of(Map.of("phone", "0933456789"), Map.of("phone", "+963 933 456 789"),
                Map.of("email", "own-number@example.test", "phone", "٠٩٣٣٤٥٦٧٨٩"))) {
            var body = new LinkedHashMap<String, Object>(identity);
            body.put("password", PHONE_AS_PIN);
            MvcResult refused = register(body);
            assertThat(refused.getResponse().getStatus()).as(identity.toString()).isEqualTo(400);
            assertThat(json.readTree(text(refused)).path("code").asString()).isEqualTo("WEAK_PASSWORD");
            assertThat(json.readTree(text(refused)).path("reason").asString()).isEqualTo("PIN_OBVIOUS");
        }

        // An email or a phone is required; a blank one is no identity, and an unreadable phone is not dropped.
        for (Map<String, Object> body : List.<Map<String, Object>>of(Map.of("password", PIN),
                Map.of("email", "", "phone", " ", "password", PIN), Map.of("name", "بلا هوية", "password", PIN),
                Map.of("email", "not-an-email", "password", PIN), Map.of("email", "no-pin@example.test"),
                Map.of("email", "no-pin@example.test", "password", ""),
                Map.of("email", "long-pin@example.test", "password", "6".repeat(73)))) {
            MvcResult invalid = register(body);
            assertThat(invalid.getResponse().getStatus()).as(body.keySet().toString()).isEqualTo(400);
            assertThat(json.readTree(text(invalid)).path("code").asString()).as(body.keySet().toString())
                    .isEqualTo("VALIDATION_FAILED");
        }
        for (String phone : List.of("0112345678", "+966512345678", "12345", "abc")) {
            for (Map<String, Object> body : List.<Map<String, Object>>of(Map.of("phone", phone, "password", PIN),
                    Map.of("email", "bad-phone@example.test", "phone", phone, "password", PIN))) {
                MvcResult invalid = register(body);
                assertThat(invalid.getResponse().getStatus()).as(phone).isEqualTo(400);
                assertThat(json.readTree(text(invalid)).path("code").asString()).as(phone).isEqualTo("INVALID_PHONE");
            }
        }
        assertThat(count("accounts")).as("a refused registration creates nothing").isZero();
        assertThat(count("clinics")).isZero();
        assertThat(count("clinic_memberships")).isZero();

        // The same digits are an acceptable PIN for an account with another phone, or with none.
        assertThat(register(Map.of("phone", "0944000101", "password", PHONE_AS_PIN)).getResponse().getStatus()).isEqualTo(201);
        assertThat(register(Map.of("email", "other@example.test", "password", PHONE_AS_PIN)).getResponse().getStatus())
                .isEqualTo(201);
        // Nothing that could be logged carries the PIN.
        assertThat(new RegistrationService.Registration("a@example.test", "0933456789", PIN, "عيادة", ZONE, DOCTOR_NAME).toString())
                .doesNotContain(PIN);
    }

    /** D63: nobody new is listed by a phone number or an email, so registration needs the doctor's name. */
    @Test
    void registrationNeedsTheDoctorsNameAndListsHerByIt() throws Exception {
        var refused = new LinkedHashMap<String, Map<String, Object>>();
        for (Map<String, Object> identity : List.<Map<String, Object>>of(Map.of("phone", "0933456789"),
                Map.of("email", "nameless@example.test"), Map.of("email", "nameless@example.test", "phone", "0933456789"))) {
            var body = new LinkedHashMap<String, Object>(identity);
            body.put("password", PIN);
            body.put("clinicName", "عيادة تجريبية");
            body.put("timezone", ZONE);
            refused.put("no name with " + identity.keySet(), new LinkedHashMap<>(body));
            for (var name : Map.of("a null name", "null", "an empty name", "", "a name of spaces", "   ",
                    "a name of 81 characters", "ن".repeat(81)).entrySet()) {
                var named = new LinkedHashMap<String, Object>(body);
                named.put("name", "null".equals(name.getValue()) ? null : name.getValue());
                refused.put(name.getKey() + " with " + identity.keySet(), named);
            }
        }
        for (var entry : refused.entrySet()) {
            MvcResult result = send(entry.getValue());
            assertThat(result.getResponse().getStatus()).as(entry.getKey()).isEqualTo(400);
            assertThat(json.readTree(text(result)).path("code").asString()).as(entry.getKey()).isEqualTo("VALIDATION_FAILED");
        }
        // The service is what the super admin will call; it does not rely on the request validation.
        for (String name : new String[] {null, "", " \t "}) {
            assertThatThrownBy(() -> registrations.register(new RegistrationService.Registration(
                    "service@example.test", PIN, "عيادة", ZONE, name))).as("service with name [" + name + "]")
                    .isInstanceOfSatisfying(ApiException.class, e -> assertThat(e.code()).isEqualTo("VALIDATION_FAILED"));
        }
        assertThat(count("accounts")).as("a refused registration creates nothing").isZero();
        assertThat(count("clinics")).isZero();
        assertThat(count("clinic_memberships")).isZero();

        // With a name she is listed by it, trimmed, in the staff list and the audit trail; 80 characters fit.
        assertThat(register(Map.of("phone", "0933456789", "password", PIN, "name", "  الدكتورة سلمى  "))
                .getResponse().getStatus()).isEqualTo(201);
        MockHttpSession session = signIn("0933456789", PIN, "10.15.0.1");
        JsonNode listed = json.readTree(text(expect(200, get("/api/staff").session(session)))).get(0);
        assertThat(listed.path("name").asString()).isEqualTo("الدكتورة سلمى");
        assertThat(listed.path("phone").asString()).isEqualTo(PHONE);
        assertThat(listed.path("isClinicDoctor").asBoolean()).isTrue();
        assertThat(json.readTree(text(expect(200, get("/api/audit").session(session)))).get(0).path("actorName").asString())
                .isEqualTo("الدكتورة سلمى");
        assertThat(jdbc.queryForObject("SELECT display_name FROM accounts WHERE phone = ?", String.class, PHONE))
                .isEqualTo("الدكتورة سلمى");
        String longest = "ن".repeat(80);
        assertThat(register(Map.of("email", "longest@example.test", "password", PIN, "name", longest))
                .getResponse().getStatus()).isEqualTo(201);
        assertThat(jdbc.queryForObject("SELECT display_name FROM accounts WHERE email = 'longest@example.test'", String.class))
                .isEqualTo(longest);
    }

    @Test
    void aTakenPhoneAnswersPhoneTakenAndATakenEmailStaysADataConflict() throws Exception {
        assertThat(register(Map.of("email", "first@example.test", "phone", "0933456789", "password", PIN))
                .getResponse().getStatus()).isEqualTo(201);
        MockHttpSession first = signIn("0933456789", PIN, "10.12.0.1");
        expect(201, write(post("/api/staff"), first, Map.of("name", "سكرتيرة", "phone", "0933456780", "pin", TestAccounts.PIN)));
        long accounts = count("accounts");

        // A doctor's phone and a secretary's phone are one namespace, in any spelling, whichever email comes with it.
        for (Map<String, Object> body : List.<Map<String, Object>>of(Map.of("phone", "+963 933 456 789", "password", NEW_PIN),
                Map.of("phone", "٠٩٣٣٤٥٦٧٨٠", "password", NEW_PIN),
                Map.of("email", "second@example.test", "phone", "0933456789", "password", NEW_PIN),
                Map.of("email", "first@example.test", "phone", "0933456789", "password", NEW_PIN))) {
            MvcResult taken = register(body);
            assertThat(taken.getResponse().getStatus()).as(body.toString()).isEqualTo(409);
            assertThat(json.readTree(text(taken)).path("code").asString()).isEqualTo("PHONE_TAKEN");
            assertThat(text(taken)).doesNotContain(PHONE, "first@example.test", "933456780");
        }
        // A taken email with a free phone, or with none, is the data conflict it was.
        for (Map<String, Object> body : List.<Map<String, Object>>of(Map.of("email", "FIRST@example.test", "password", NEW_PIN),
                Map.of("email", "first@example.test", "phone", "0944000101", "password", NEW_PIN))) {
            MvcResult taken = register(body);
            assertThat(taken.getResponse().getStatus()).as(body.toString()).isEqualTo(409);
            assertThat(json.readTree(text(taken)).path("code").asString()).isEqualTo("DATA_CONFLICT");
        }
        // And the doctor's phone cannot be given to a secretary, in her own clinic either.
        MvcResult staffTaken = expect(409, write(post("/api/staff"), first,
                Map.of("name", "أخرى", "phone", "0933456789", "pin", TestAccounts.PIN)));
        assertThat(json.readTree(text(staffTaken)).path("code").asString()).isEqualTo("PHONE_TAKEN");

        assertThat(count("accounts")).as("a refused registration leaves no account").isEqualTo(accounts);
        assertThat(count("clinics")).as("and no clinic without a doctor").isEqualTo(1);
        assertThat(status(login("0933456789", PIN, "10.12.0.2"))).as("the first doctor's PIN is untouched").isEqualTo(204);
        assertThat(status(login("0933456789", NEW_PIN, "10.12.0.2"))).isEqualTo(401);
    }

    // ---- Changing the PIN, and the accounts from before D61 ----

    @Test
    void aDoctorWithAnOldLongPasswordStillSignsInAndMustChooseAPinAtHerNextChange() throws Exception {
        String account = UUID.randomUUID().toString();
        String clinic = UUID.randomUUID().toString();
        jdbc.update("INSERT INTO accounts (id, email, password_hash, created_at) VALUES (?, 'old-doctor@example.test', ?, NOW(6))",
                account, encoder.encode(OLD_PASSWORD));
        jdbc.update("INSERT INTO clinics (id, doctor_id, name, timezone) VALUES (?, ?, 'عيادة قديمة', ?)", clinic, account, ZONE);
        jdbc.update("INSERT INTO clinic_memberships (id, clinic_id, account_id, role, treats_patients, status, created_at) "
                + "VALUES (?, ?, ?, 'DOCTOR', TRUE, 'ACTIVE', NOW(6))", UUID.randomUUID().toString(), clinic, account);
        // A clinic written by hand has no licence; the migration gave every older clinic one, so this one gets the same.
        jdbc.update("INSERT INTO clinic_license (clinic_id, status, version, updated_at) VALUES (?, 'ACTIVE', 0, NOW(6))", clinic);

        // The old password signs in as it is; nothing about its shape is asked at sign-in.
        assertThat(status(login("old-doctor@example.test", PIN, "10.13.0.3"))).as("a PIN she never chose").isEqualTo(401);
        MockHttpSession session = signIn("old-doctor@example.test", OLD_PASSWORD, "10.13.0.1");
        MockHttpSession other = signIn("OLD-DOCTOR@example.test", OLD_PASSWORD, "10.13.0.2");
        assertThat(me(session).path("role").asString()).isEqualTo("DOCTOR");
        // She has no name (it became required with D63, for new accounts only): the local part of her email stands in.
        assertThat(json.readTree(text(expect(200, get("/api/staff").session(session)))).get(0).path("name").asString())
                .isEqualTo("old-doctor");
        assertThat(json.readTree(text(expect(200, get("/api/audit").session(session)))).get(0).path("actorName").asString())
                .isEqualTo("old-doctor");
        String hash = jdbc.queryForObject("SELECT password_hash FROM accounts WHERE id = ?", String.class, account);

        // Her next password must be a PIN: another long password is refused, and so is an obvious PIN.
        var refusals = new LinkedHashMap<String, String>();
        refusals.put("Another-long-password-9", "PIN_FORMAT");
        refusals.put(OLD_PASSWORD, "PIN_FORMAT");
        refusals.put("1234567", "PIN_FORMAT");
        refusals.put("12345678", "PIN_OBVIOUS");
        refusals.put("99999999", "PIN_OBVIOUS");
        for (var refusal : refusals.entrySet()) {
            MvcResult refused = mvc.perform(passwordChange(session, OLD_PASSWORD, refusal.getKey(), "10.13.0.1")).andReturn();
            assertThat(refused.getResponse().getStatus()).as(refusal.getKey()).isEqualTo(400);
            assertThat(json.readTree(text(refused)).path("code").asString()).isEqualTo("WEAK_PASSWORD");
            assertThat(json.readTree(text(refused)).path("reason").asString()).as(refusal.getKey()).isEqualTo(refusal.getValue());
            assertThat(text(refused)).doesNotContain(refusal.getKey());
        }
        assertThat(jdbc.queryForObject("SELECT password_hash FROM accounts WHERE id = ?", String.class, account))
                .as("a refused change changes nothing").isEqualTo(hash);
        expect(200, get("/api/auth/me").session(other));
        assertThat(failures("old-doctor@example.test")).as("a refused new password is not a failed sign-in").isZero();

        // Choosing a PIN ends her other sessions, as a password change always did, and the long password is gone.
        assertThat(status(passwordChange(session, OLD_PASSWORD, NEW_PIN, "10.13.0.1"))).isEqualTo(204);
        expect(200, get("/api/auth/me").session(session));
        MvcResult ended = expect(401, get("/api/auth/me").session(other));
        assertThat(json.readTree(text(ended)).path("code").asString()).isEqualTo("AUTHENTICATION_REQUIRED");
        assertThat(other.isInvalid()).isTrue();
        assertThat(status(login("old-doctor@example.test", OLD_PASSWORD, "10.13.0.4"))).isEqualTo(401);
        assertThat(status(login("old-doctor@example.test", NEW_PIN, "10.13.0.4"))).isEqualTo(204);
        assertThat(jdbc.queryForList("SELECT target_id FROM audit_events WHERE action = 'PASSWORD_CHANGED'", String.class))
                .containsExactly(account);
        assertThat(String.join("\n", jdbc.queryForList("SELECT CONCAT_WS('|', actor_account_id, action, target_id) "
                + "FROM audit_events", String.class))).doesNotContain(NEW_PIN, OLD_PASSWORD);
    }

    @Test
    void aDoctorWhoSignsInByPhoneChangesHerPinAndFiveFailuresLockHerPhone() throws Exception {
        assertThat(register(Map.of("phone", "0933456789", "password", PIN)).getResponse().getStatus()).isEqualTo(201);
        MockHttpSession session = signIn("0933456789", PIN, "10.14.0.1");
        MockHttpSession other = signIn("+963933456789", PIN, "10.14.0.2");

        // Her own number is refused at the change too, and a wrong current PIN is a failed sign-in of her phone.
        MvcResult own = mvc.perform(passwordChange(session, PIN, PHONE_AS_PIN, "10.14.0.1")).andReturn();
        assertThat(own.getResponse().getStatus()).isEqualTo(400);
        assertThat(json.readTree(text(own)).path("reason").asString()).isEqualTo("PIN_OBVIOUS");
        MvcResult wrong = mvc.perform(passwordChange(session, "11223344", NEW_PIN, "10.14.0.1")).andReturn();
        assertThat(wrong.getResponse().getStatus()).isEqualTo(400);
        assertThat(json.readTree(text(wrong)).path("code").asString()).isEqualTo("INVALID_CURRENT_PASSWORD");
        assertThat(failures(PHONE)).isEqualTo(1);
        expect(200, get("/api/auth/me").session(other));

        // The current PIN typed in Arabic-Indic digits is the same PIN.
        assertThat(status(passwordChange(session, "٦٠٤٨٢٧١٥", NEW_PIN, "10.14.0.1"))).isEqualTo(204);
        assertThat(failures(PHONE)).as("the change cleared the count").isZero();
        expect(200, get("/api/auth/me").session(session));
        expect(401, get("/api/auth/me").session(other));
        assertThat(status(login("0933456789", PIN, "10.14.0.3"))).isEqualTo(401);
        assertThat(status(login("0933456789", NEW_PIN, "10.14.0.3"))).isEqualTo(204);

        // The lock is what protects her PIN online: five failures, in any spelling, lock the phone for the right PIN too.
        List<String> spellings = List.of("0933456789", "933456789", "٠٩٣٣٤٥٦٧٨٩", "+963 933 456 789", "00963933456789");
        for (int attempt = 0; attempt < 5; attempt++) {
            assertThat(status(login(spellings.get(attempt), "1111" + attempt + "222", "10.14.1." + attempt))).isEqualTo(401);
        }
        assertThat(failures(PHONE)).isEqualTo(5);
        MvcResult locked = mvc.perform(login("0933456789", NEW_PIN, "10.14.2.1")).andReturn();
        assertThat(locked.getResponse().getStatus()).isEqualTo(429);
        assertThat(json.readTree(text(locked)).path("code").asString()).isEqualTo("TOO_MANY_ATTEMPTS");
        assertThat(Long.parseLong(locked.getResponse().getHeader("Retry-After"))).isBetween(800L, 900L);
        MvcResult lockedChange = mvc.perform(passwordChange(session, NEW_PIN, PIN, "10.14.2.2")).andReturn();
        assertThat(lockedChange.getResponse().getStatus()).as("the change obeys the same lock").isEqualTo(429);
        assertThat(failures(PHONE)).as("a locked attempt adds nothing").isEqualTo(5);
    }

    // ---- Helpers ----

    /** Registers through the public route; the body gets a name, a clinic name, and a timezone when it has none. */
    private MvcResult register(Map<String, ?> fields) throws Exception {
        var body = new LinkedHashMap<String, Object>(fields);
        body.putIfAbsent("name", DOCTOR_NAME);
        body.putIfAbsent("clinicName", "عيادة تجريبية");
        body.putIfAbsent("timezone", ZONE);
        return send(body);
    }

    /** Posts the body to the public route exactly as it is. */
    private MvcResult send(Map<String, Object> body) throws Exception {
        return mvc.perform(post("/api/auth/register").with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(body))).andReturn();
    }

    private JsonNode me(MockHttpSession session) throws Exception {
        return json.readTree(text(expect(200, get("/api/auth/me").session(session))));
    }

    private static List<String> names(JsonNode array) {
        var names = new ArrayList<String>();
        array.forEach(item -> names.add(item.asString()));
        return names;
    }

    private MockHttpSession signIn(String identifier, String password, String address) throws Exception {
        MvcResult result = mvc.perform(login(identifier, password, address)).andReturn();
        assertThat(result.getResponse().getStatus()).as("sign-in of " + identifier).isEqualTo(204);
        return (MockHttpSession) result.getRequest().getSession(false);
    }

    private RequestBuilder login(String identifier, String password, String address) {
        return post("/api/auth/login").with(csrf()).with(from(address)).param("identifier", identifier)
                .param("password", password);
    }

    private RequestBuilder passwordChange(MockHttpSession session, String current, String next, String address) throws Exception {
        return write(post("/api/auth/password"), session, Map.of("currentPassword", current, "newPassword", next))
                .with(from(address));
    }

    private MockHttpServletRequestBuilder write(MockHttpServletRequestBuilder request, MockHttpSession session,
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

    private long count(String table) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + table, Long.class);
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
