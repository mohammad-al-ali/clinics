package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.util.Arrays;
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
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.RequestBuilder;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.PermissionTemplate;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/** The letterhead on real MySQL (D112): one for each clinic, no lost change, and only the doctor changes it. */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class LetterheadIntegrationTest {
    private static final String URL = "/api/letterhead";
    private static final String LOGO = URL + "/logo";
    private static final byte[] PNG = {(byte) 0x89, 'P', 'N', 'G', 13, 10, 26, 10, 1, 2, 3};

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired StaffService staff;
    @Autowired ClinicContext clinics;

    private int seed;

    private record Clinic(String email, MockHttpSession doctor) {}

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        for (String table : List.of("clinic_letterheads", "clinic_logos", "login_throttle")) {
            jdbc.update("DELETE FROM " + table);
        }
    }

    @Test
    void theDetailsAreReplacedWholeAndARetryChangesNothing() throws Exception {
        Clinic clinic = clinic();
        JsonNode none = read(get(URL).session(clinic.doctor), 200);
        assertThat(none.path("version").asLong()).isZero();
        assertThat(none.hasNonNull("doctorName") || none.hasNonNull("logoId")).isFalse();

        var first = Map.<String, Object>of("doctorName", "  د. تجربة   أولى ", "credentials", "اختصاص تجريبي",
                "phone", "0933000111", "footer", " ", "version", 0);
        JsonNode saved = save(clinic.doctor, first, 200);
        assertThat(saved.path("doctorName").asString()).isEqualTo("د. تجربة أولى");
        assertThat(saved.hasNonNull("footer")).as("blank is not printed").isFalse();
        assertThat(saved.path("version").asLong()).isEqualTo(1);
        assertThat(save(clinic.doctor, first, 200)).as("sent again after a lost answer").isEqualTo(saved);

        assertThat(save(clinic.doctor, Map.of("address", "دمشق", "version", 0), 409).path("code").asString())
                .isEqualTo("STALE_VERSION");
        JsonNode changed = save(clinic.doctor, Map.of("address", "دمشق", "version", 1), 200);
        assertThat(changed.hasNonNull("doctorName")).as("left out, so removed").isFalse();
        save(clinic.doctor, Map.of("footer", "x".repeat(201), "version", 2), 400);
        assertThat(read(get(URL).session(clinic.doctor), 200)).isEqualTo(changed);
        assertThat(audited(clinic, "LETTERHEAD_SAVED")).as("the retry is not a change").isEqualTo(2);
        assertThat(read(get(URL).session(clinic().doctor), 200).hasNonNull("address")).as("another clinic's").isFalse();
    }

    @Test
    void theLogoIsReplacedInPlaceAndOnlyAPictureIsTaken() throws Exception {
        Clinic clinic = clinic();
        read(get(LOGO).session(clinic.doctor), 404);
        String first = upload(clinic.doctor, PNG, 200).path("logoId").asString();
        assertThat(read(get(URL).session(clinic.doctor), 200).path("logoId").asString()).isEqualTo(first);
        assertThat(mvc.perform(get(LOGO).session(clinic.doctor)).andReturn().getResponse().getContentAsByteArray())
                .isEqualTo(PNG);
        assertThat(upload(clinic.doctor, PNG, 200).path("logoId").asString()).as("a new picture").isNotEqualTo(first);

        assertThat(upload(clinic.doctor, "<svg/>".getBytes(StandardCharsets.US_ASCII), 415).path("code").asString())
                .isEqualTo("UNSUPPORTED_PHOTO_TYPE");
        byte[] large = Arrays.copyOf(PNG, 1024 * 1024 + 1);
        assertThat(upload(clinic.doctor, large, 413).path("code").asString()).isEqualTo("PHOTO_TOO_LARGE");
        read(get(LOGO).session(clinic().doctor), 404);

        // The details are saved apart from the logo and do not remove it.
        assertThat(save(clinic.doctor, Map.of("phone", "0933000111", "version", 0), 200).hasNonNull("logoId")).isTrue();
        read(delete(LOGO).session(clinic.doctor).with(csrf()), 204);
        read(delete(LOGO).session(clinic.doctor).with(csrf()), 204);
        read(get(LOGO).session(clinic.doctor), 404);
        assertThat(audited(clinic, "CLINIC_LOGO_REMOVED")).as("the second removed nothing").isEqualTo(1);
    }

    @Test
    void everyMemberReadsItAndOnlyTheDoctorChangesIt() throws Exception {
        Clinic clinic = clinic();
        save(clinic.doctor, Map.of("phone", "0933000111", "version", 0), 200);
        upload(clinic.doctor, PNG, 200);
        for (PermissionTemplate template : List.of(PermissionTemplate.SECRETARY, PermissionTemplate.ACCOUNTANT)) {
            MockHttpSession member = member(clinic, template);
            assertThat(read(get(URL).session(member), 200).path("phone").asString()).isEqualTo("0933000111");
            assertThat(mvc.perform(get(LOGO).session(member)).andReturn().getResponse().getStatus()).isEqualTo(200);
            save(member, Map.of("phone", "0", "version", 1), 403);
            upload(member, PNG, 403);
            read(delete(LOGO).session(member).with(csrf()), 403);
        }
    }

    // ---- Helpers ----

    private JsonNode upload(MockHttpSession who, byte[] content, int expected) throws Exception {
        return read(multipart(LOGO).file(new MockMultipartFile("file", "logo", "image/png", content)).session(who)
                .with(csrf()), expected);
    }

    private long audited(Clinic clinic, String action) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = ? AND actor_account_id = "
                + "(SELECT id FROM accounts WHERE email = ?)", Long.class, action, clinic.email);
    }

    private JsonNode save(MockHttpSession who, Map<String, Object> input, int expected) throws Exception {
        return read(put(URL).session(who).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(input)), expected);
    }

    private JsonNode read(RequestBuilder request, int expected) throws Exception {
        MvcResult result = mvc.perform(request).andReturn();
        String body = result.getResponse().getContentAsString(StandardCharsets.UTF_8);
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(expected);
        return json.readTree(body.isBlank() ? "{}" : body);
    }

    private Clinic clinic() throws Exception {
        // The test leaves other tests' accounts alone, so its own names never repeat between runs of one database.
        String email = "letterhead" + (seed++) + "-" + System.nanoTime() + "@example.test";
        registrations.register(new RegistrationService.Registration(email, TestAccounts.DOCTOR_PIN, "عيادة تجريبية",
                "Asia/Damascus", "طبيب تجريبي"));
        return new Clinic(email, login(email, TestAccounts.DOCTOR_PIN));
    }

    private MockHttpSession member(Clinic clinic, PermissionTemplate template) throws Exception {
        String phone = TestAccounts.phone("letterhead-member" + System.nanoTime());
        staff.addMember(TestAccounts.find(clinics, jdbc, clinic.email()).orElseThrow(), new StaffService.NewMember(
                "موظف تجريبي", phone, TestAccounts.PIN, Role.SECRETARY, null, false, null, template));
        return login(phone, TestAccounts.PIN);
    }

    private MockHttpSession login(String identifier, String pin) throws Exception {
        MvcResult result = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", identifier)
                .param("password", pin)).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(204);
        return (MockHttpSession) result.getRequest().getSession(false);
    }
}
