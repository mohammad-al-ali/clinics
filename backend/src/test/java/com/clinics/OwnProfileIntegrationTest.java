package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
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
import com.clinics.identity.ClinicContext;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * «حسابي» on real MySQL: PATCH /api/auth/me. Everyone changes their own display name; the clinic's name is the
 * clinic's doctor's to change; nothing of another account or another clinic moves.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class OwnProfileIntegrationTest {
    private static final String ZONE = "Asia/Damascus";
    private static final String SECRETARY_NAME = "سكرتيرة تجريبية";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired StaffService staff;
    @Autowired ClinicContext clinics;

    private record Team(String clinicId, MockHttpSession doctor, MockHttpSession secretary) {}

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("ledger_entries", "appointments", "audit_events", "patient_attachments",
                "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts", "login_throttle", "legal_acceptances", "legal_documents")) {
            jdbc.update("DELETE FROM " + table);
        }
    }

    @Test
    void theDoctorRenamesHimselfAndTheClinicAndASecretaryOnlyHerself() throws Exception {
        Team ours = team("own", "الدكتور سامر", "عيادة الشام");
        Team theirs = team("other", "الدكتورة هدى", "عيادة الجوار");

        // The doctor: both at once, trimmed, and the answer is what GET /me says afterwards.
        JsonNode changed = body(expect(200, write(ours.doctor(), Map.of("name", "  د. سامر الأحمد ", "clinicName", " عيادة الياسمين  "))));
        assertThat(changed.path("accountName").asString()).isEqualTo("د. سامر الأحمد");
        assertThat(changed.path("name").asString()).isEqualTo("عيادة الياسمين");
        assertThat(changed.path("id").asString()).isEqualTo(ours.clinicId());
        assertThat(changed.path("role").asString()).isEqualTo("DOCTOR");
        JsonNode me = me(ours.doctor());
        for (String field : List.of("id", "doctorId", "name", "timezone", "accountId", "accountName", "hasPhoto", "role",
                "permissions")) {
            assertThat(me.path(field)).as(field).isEqualTo(changed.path(field));
        }
        assertThat(changed.path("license").path("status").asString()).isEqualTo(me.path("license").path("status").asString());

        // The secretary: her own name; the clinic's new name reaches her, the doctor's name is not hers to see or touch.
        JsonNode hers = body(expect(200, write(ours.secretary(), Map.of("name", "ريم"))));
        assertThat(hers.path("accountName").asString()).isEqualTo("ريم");
        assertThat(hers.path("name").asString()).isEqualTo("عيادة الياسمين");
        assertThat(hers.path("role").asString()).isEqualTo("SECRETARY");
        assertThat(me(ours.doctor()).path("accountName").asString()).as("the doctor keeps his name").isEqualTo("د. سامر الأحمد");

        // The clinic's name is refused to her, alone or together with her own name, and then nothing is changed at all.
        for (Map<String, String> refused : List.of(Map.of("clinicName", "عيادة ريم"),
                Map.of("name", "ريم الثانية", "clinicName", "عيادة ريم"))) {
            MvcResult result = expect(403, write(ours.secretary(), refused));
            assertThat(body(result).path("code").asString()).isEqualTo("ACCESS_DENIED");
        }
        assertThat(me(ours.secretary()).path("accountName").asString()).isEqualTo("ريم");
        assertThat(me(ours.secretary()).path("name").asString()).isEqualTo("عيادة الياسمين");

        // The trail says who changed what kind of thing, by id, and never a name. Sending the same name again is no event.
        expect(200, write(ours.doctor(), Map.of("name", "د. سامر الأحمد", "clinicName", "عيادة الياسمين")));
        assertThat(count("audit_events WHERE action = 'ACCOUNT_PROFILE_CHANGED' AND clinic_id = '" + ours.clinicId() + "'"))
                .isEqualTo(2);
        assertThat(count("audit_events WHERE action = 'CLINIC_RENAMED' AND target_id = '" + ours.clinicId() + "'")).isEqualTo(1);

        // The other clinic: its name, its people and its trail are as they were.
        JsonNode other = me(theirs.doctor());
        assertThat(other.path("name").asString()).isEqualTo("عيادة الجوار");
        assertThat(other.path("accountName").asString()).isEqualTo("الدكتورة هدى");
        assertThat(me(theirs.secretary()).path("accountName").asString()).isEqualTo(SECRETARY_NAME);
        assertThat(count("audit_events WHERE clinic_id = '" + theirs.clinicId()
                + "' AND action IN ('ACCOUNT_PROFILE_CHANGED', 'CLINIC_RENAMED')")).isZero();
        assertThat(count("clinics WHERE name = 'عيادة الياسمين'")).isEqualTo(1);
    }

    @Test
    void aBlankOrOverlongOrMissingOrForeignFieldIsRefusedAndNothingChanges() throws Exception {
        Team ours = team("rules", "الدكتور سامر", "عيادة الشام");
        var noName = new HashMap<String, Object>();
        noName.put("name", null);
        List<Map<String, ?>> invalid = List.of(Map.of(), Map.of("name", ""), Map.of("name", "   "),
                Map.of("name", "س".repeat(81)), Map.of("clinicName", " "), Map.of("clinicName", "ع".repeat(161)),
                Map.of("name", "سامر", "clinicName", ""), Map.of("name", 5), noName,
                // The sign-in identifiers and everything else of the account are not changed here.
                Map.of("name", "سامر", "phone", "0933456789"), Map.of("accountPhone", "0933456789"),
                Map.of("email", "new@example.test"), Map.of("jobTitle", "مدير"), Map.of("role", "DOCTOR"));
        for (Map<String, ?> content : invalid) {
            MvcResult result = mvc.perform(write(ours.doctor(), content)).andReturn();
            assertThat(result.getResponse().getStatus()).as(String.valueOf(content.keySet())).isEqualTo(400);
            assertThat(body(result).path("code").asString()).isEqualTo("VALIDATION_FAILED");
        }
        // The limits themselves are accepted.
        expect(200, write(ours.doctor(), Map.of("name", "س".repeat(80), "clinicName", "ع".repeat(160))));
        expect(200, write(ours.doctor(), Map.of("name", "الدكتور سامر", "clinicName", "عيادة الشام")));

        // A session and the CSRF token are asked like on every write.
        expect(401, patch("/api/auth/me").with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("name", "أحد"))));
        expect(403, patch("/api/auth/me").session(ours.secretary()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("name", "أحد"))));
        assertThat(me(ours.secretary()).path("accountName").asString()).isEqualTo(SECRETARY_NAME);
        assertThat(me(ours.doctor()).path("accountName").asString()).isEqualTo("الدكتور سامر");
        assertThat(me(ours.doctor()).path("name").asString()).isEqualTo("عيادة الشام");
    }

    private Team team(String tag, String doctorName, String clinicName) throws Exception {
        String email = tag + "-profile@example.test";
        String phone = TestAccounts.phone(tag + "-profile-secretary");
        var registered = registrations.register(new RegistrationService.Registration(email, TestAccounts.DOCTOR_PIN,
                clinicName, ZONE, doctorName));
        staff.addMember(TestAccounts.find(clinics, jdbc, email).orElseThrow(), TestAccounts.secretary(tag + "-profile-secretary"));
        return new Team(registered.clinic().id(), login(email, TestAccounts.DOCTOR_PIN), login(phone, TestAccounts.PIN));
    }

    private MockHttpSession login(String identifier, String pin) throws Exception {
        MvcResult result = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", identifier)
                .param("password", pin)).andReturn();
        assertThat(result.getResponse().getStatus()).as("login of " + identifier).isEqualTo(204);
        return (MockHttpSession) result.getRequest().getSession(false);
    }

    private MockHttpServletRequestBuilder write(MockHttpSession session, Map<String, ?> content) throws Exception {
        return patch("/api/auth/me").session(session).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(content));
    }

    private JsonNode me(MockHttpSession session) throws Exception {
        return body(expect(200, get("/api/auth/me").session(session)));
    }

    private MvcResult expect(int status, MockHttpServletRequestBuilder request) throws Exception {
        MvcResult result = mvc.perform(request).andReturn();
        assertThat(result.getResponse().getStatus())
                .as(result.getRequest().getMethod() + " " + result.getRequest().getRequestURI()).isEqualTo(status);
        return result;
    }

    private JsonNode body(MvcResult result) throws Exception {
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }

    private long count(String tableAndFilter) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + tableAndFilter, Long.class);
    }
}
