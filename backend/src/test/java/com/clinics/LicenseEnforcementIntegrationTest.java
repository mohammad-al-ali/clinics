package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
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
import com.clinics.admin.AdminClinics;
import com.clinics.admin.AdminSessions;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.StaffService;
import com.clinics.licensing.Enforcement;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.LicenseStatus;
import com.clinics.licensing.PlatformSettings;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * What a stopped clinic can still reach, route by route, on real MySQL. Every record route of the contract that matters
 * for data (sync, files, the assistant, statistics, staff, audit, tooth chart, money) is called by the clinic's doctor and
 * by a secretary under each licence state that must stop it, and the answer must be the licence's, not the route's. An
 * expired clinic is read-only for the owner's number of days and blocked after them; the owner can revive it.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class LicenseEnforcementIntegrationTest {
    private static final String PIN = TestAccounts.DOCTOR_PIN;
    private static final String ZONE = "Asia/Damascus";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired StaffService staff;
    @Autowired ClinicContext clinics;
    @Autowired LicenseService licenses;
    @Autowired PlatformSettings settings;
    @Autowired AdminClinics adminClinics;

    private record Person(String label, MockHttpSession session) {}

    private record Team(String clinicId, Person doctor, Person secretary, String patient, String attachment) {}

    /** What a route needs to build its request. */
    private record Ctx(Person who, String patient, String attachment) {}

    private record Route(String label, boolean read, Function<Ctx, RequestBuilder> request) {}

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("sync_log", "login_throttle", "tooth_state_history", "tooth_states", "ledger_entries",
                "appointments", "audit_events", "patient_attachments", "dental_visit_procedures", "dental_visits",
                "patient_medical_history_revisions", "patient_medical_histories", "patients", "membership_permissions",
                "clinic_memberships", "clinics", "accounts")) {
            jdbc.update("DELETE FROM " + table);
        }
        jdbc.update("UPDATE platform_settings SET trial_days = 14, expired_read_only_days = 30");
    }

    @AfterEach
    void restoreDefaults() {
        jdbc.update("UPDATE platform_settings SET trial_days = 14, expired_read_only_days = 30");
        jdbc.update("DELETE FROM admin_audit");
        jdbc.update("UPDATE admin_audit_head SET hash = ?", "0".repeat(64));
    }

    // ---- The routes ----

    private List<Route> routes() {
        String day = LocalDate.now(ZoneId.of(ZONE)).toString();
        var routes = new ArrayList<Route>();
        routes.add(new Route("GET sync snapshot", true, c -> get("/api/sync/snapshot").param("kind", "PATIENT").session(c.who().session())));
        routes.add(new Route("GET sync changes", true, c -> get("/api/sync/changes").session(c.who().session())));
        routes.add(new Route("GET patients", true, c -> get("/api/patients").session(c.who().session())));
        routes.add(new Route("GET one patient", true, c -> get("/api/patients/" + c.patient()).session(c.who().session())));
        routes.add(new Route("GET attachments", true, c -> get("/api/patients/" + c.patient() + "/attachments").session(c.who().session())));
        routes.add(new Route("GET attachment download", true,
                c -> get("/api/patients/" + c.patient() + "/attachments/" + c.attachment()).session(c.who().session())));
        routes.add(new Route("GET statistics", true, c -> get("/api/statistics/activity").param("from", day).param("to", day)
                .session(c.who().session())));
        routes.add(new Route("GET staff", true, c -> get("/api/staff").session(c.who().session())));
        routes.add(new Route("GET audit", true, c -> get("/api/audit").session(c.who().session())));
        routes.add(new Route("GET tooth chart", true, c -> get("/api/patients/" + c.patient() + "/tooth-chart").session(c.who().session())));
        routes.add(new Route("GET prescriptions", true, c -> get("/api/patients/" + c.patient() + "/prescriptions").session(c.who().session())));
        routes.add(new Route("GET ledger", true, c -> get("/api/patients/" + c.patient() + "/ledger").session(c.who().session())));
        routes.add(new Route("GET balance", true, c -> get("/api/patients/" + c.patient() + "/balance").session(c.who().session())));
        routes.add(new Route("GET medical history", true,
                c -> get("/api/patients/" + c.patient() + "/medical-history").session(c.who().session())));
        routes.add(new Route("GET visits", true, c -> get("/api/patients/" + c.patient() + "/visits").session(c.who().session())));
        routes.add(new Route("GET appointments", true, c -> get("/api/appointments").session(c.who().session())));
        routes.add(new Route("GET assistant capabilities", true, c -> get("/api/assistant/capabilities").session(c.who().session())));

        routes.add(new Route("POST patient", false, c -> jsonRequest(post("/api/patients"), c,
                Map.of("name", "مريض جديد", "phone", "0933456789", "sex", "MALE", "birthDate", "1990-01-15"))));
        routes.add(new Route("POST attachment", false, c -> multipart("/api/patients/" + c.patient() + "/attachments")
                .file(pdf()).session(c.who().session()).with(csrf())));
        routes.add(new Route("POST assistant draft (a read, but a POST)", false, c -> jsonRequest(post("/api/assistant/drafts"), c,
                Map.of("requestId", UUID.randomUUID().toString(), "transcript", "مرحبا", "context", Map.of("screen", "TODAY")))));
        routes.add(new Route("POST assistant answer (a read, but a POST)", false, c -> jsonRequest(post("/api/assistant/answers"), c,
                Map.of("requestId", UUID.randomUUID().toString(), "patientId", c.patient(),
                        "question", Map.of("kind", "BALANCE")))));
        routes.add(new Route("POST prescription", false, c -> jsonRequest(post("/api/patients/" + c.patient() + "/prescriptions"), c,
                Map.of("lines", List.of(Map.of("medicine", "Amoxicillin 500 mg")))).header("Idempotency-Key", UUID.randomUUID().toString())));
        routes.add(new Route("PUT tooth", false, c -> jsonRequest(put("/api/patients/" + c.patient() + "/tooth-chart/46"), c,
                Map.of("state", "FILLED", "surfaces", List.of(), "version", 0))));
        routes.add(new Route("POST payment", false, c -> jsonRequest(post("/api/patients/" + c.patient() + "/payments"), c,
                Map.of("amount", "10", "currency", "USD")).header("Idempotency-Key", UUID.randomUUID().toString())));
        routes.add(new Route("POST staff", false, c -> jsonRequest(post("/api/staff"), c,
                Map.of("name", "موظفة", "phone", TestAccounts.phone("new-" + UUID.randomUUID()), "pin", "57204681",
                        "template", "SECRETARY"))));
        routes.add(new Route("POST appointment", false, c -> jsonRequest(post("/api/appointments"), c,
                Map.of("patientId", c.patient(), "arrivalAt", Instant.now().plus(Duration.ofDays(3)).toString()))
                .header("Idempotency-Key", UUID.randomUUID().toString())));
        return routes;
    }

    private org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder jsonRequest(
            org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder request, Ctx c, Map<String, ?> body) {
        return request.session(c.who().session()).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(body));
    }

    // ---- Blocked states: nothing is reachable ----

    @ParameterizedTest(name = "{0}: every route of the doctor and of a secretary answers LICENSE_BLOCKED")
    @ValueSource(strings = {"SUSPENDED", "REVOKED", "EXPIRED_AFTER_THE_GRACE", "EXPIRED_WITH_ZERO_GRACE_DAYS"})
    void aStoppedClinicReachesNoRouteAndItsStaffAreStoppedToo(String state) throws Exception {
        Team team = team(state.toLowerCase());
        assertThat(failures(team, team.doctor(), null)).as("control: with a usable licence no route answers with a licence error").isEmpty();
        assertThat(failures(team, team.secretary(), null)).isEmpty();

        stop(team.clinicId(), state);
        assertThat(licenses.effective(team.clinicId()).enforcement()).isEqualTo(Enforcement.BLOCK);

        List<String> notStopped = new ArrayList<>();
        notStopped.addAll(failures(team, team.doctor(), "LICENSE_BLOCKED"));
        notStopped.addAll(failures(team, team.secretary(), "LICENSE_BLOCKED"));
        assertThat(notStopped).as("routes that were not refused by the licence").isEmpty();

        // The account routes stay open, so the person can read what happened, enter a code, and sign out.
        assertThat(status(get("/api/auth/me").session(team.doctor().session()))).isEqualTo(200);
        assertThat(status(get("/api/auth/me").session(team.secretary().session()))).isEqualTo(200);
        assertThat(code(mvc.perform(get("/api/auth/anything-else").session(team.doctor().session())).andReturn()))
                .as("an /api/auth route that is not on the open list is checked like any other").isEqualTo("LICENSE_BLOCKED");
        assertThat(status(post("/api/auth/logout").with(csrf()).session(team.secretary().session()))).isEqualTo(204);
    }

    // ---- The read-only period ----

    @Test
    void insideTheGraceAnExpiredClinicReadsEverythingAndWritesNothingAndTheAssistantPostIsRefused() throws Exception {
        Team team = team("grace");
        licenses.apply(team.clinicId(), new LicenseService.Change(LicenseStatus.ACTIVE, null, null,
                Instant.now().minus(Duration.ofDays(10)), null, "ended"), "test");
        var effective = licenses.effective(team.clinicId());
        assertThat(effective.status()).isEqualTo(LicenseStatus.EXPIRED);
        assertThat(effective.enforcement()).isEqualTo(Enforcement.READ_ONLY);

        for (Person person : List.of(team.doctor(), team.secretary())) {
            for (Route route : routes()) {
                MvcResult result = mvc.perform(route.request().apply(new Ctx(person, team.patient(), team.attachment()))).andReturn();
                if (route.read()) {
                    assertThat(code(result)).as(person.label() + " " + route.label()).isNotIn("LICENSE_READ_ONLY", "LICENSE_BLOCKED");
                    if (person == team.doctor()) assertThat(result.getResponse().getStatus()).as(route.label()).isEqualTo(200);
                } else {
                    assertThat(result.getResponse().getStatus()).as(person.label() + " " + route.label()).isEqualTo(403);
                    assertThat(code(result)).as(person.label() + " " + route.label()).isEqualTo("LICENSE_READ_ONLY");
                }
            }
        }
        JsonNode license = me(team.doctor().session()).path("license");
        assertThat(license.path("enforcement").asString()).isEqualTo("READ_ONLY");
        assertThat(Instant.parse(license.path("blocksAt").asString())).as("the app can say how long is left")
                .isCloseTo(Instant.now().plus(Duration.ofDays(20)), org.assertj.core.api.Assertions.within(2, java.time.temporal.ChronoUnit.MINUTES));
    }

    @Test
    void afterTheGraceTheSameClinicIsBlockedAndTheAccountRouteSaysNoMoreDaysAreLeft() throws Exception {
        Team team = team("after");
        licenses.apply(team.clinicId(), new LicenseService.Change(LicenseStatus.ACTIVE, null, null,
                Instant.now().minus(Duration.ofDays(31)), null, "ended"), "test");
        assertThat(status(get("/api/patients").session(team.doctor().session()))).isEqualTo(403);
        JsonNode license = me(team.doctor().session()).path("license");
        assertThat(license.path("status").asString()).isEqualTo("EXPIRED");
        assertThat(license.path("enforcement").asString()).isEqualTo("BLOCK");
        assertThat(license.has("blocksAt")).isFalse();
    }

    @Test
    void theOwnerChangesTheGraceCentrallyAndItAppliesToTheNextRequestOfClinicsAlreadyExpired() throws Exception {
        Team team = team("setting");
        licenses.apply(team.clinicId(), new LicenseService.Change(LicenseStatus.ACTIVE, null, null,
                Instant.now().minus(Duration.ofDays(31)), null, "ended"), "test");
        assertThat(status(get("/api/patients").session(team.doctor().session()))).as("30 days: over").isEqualTo(403);

        settings.update(14, "+963935200536", 60);
        assertThat(status(get("/api/patients").session(team.doctor().session()))).as("raised to 60 days: reads again").isEqualTo(200);
        assertThat(code(mvc.perform(createPatient(team.doctor())).andReturn())).isEqualTo("LICENSE_READ_ONLY");

        settings.update(14, "+963935200536", 0);
        assertThat(code(mvc.perform(get("/api/patients").session(team.doctor().session())).andReturn())).as("0 blocks at once")
                .isEqualTo("LICENSE_BLOCKED");
        assertThat(settings.get().expiredReadOnlyDays()).isZero();

        settings.update(14, "+963935200536", null);
        assertThat(settings.get().expiredReadOnlyDays()).as("leaving it out keeps it").isZero();
    }

    @Test
    void anExplicitEnforcementOfTheClinicIsNeverChangedByTheGrace() throws Exception {
        Team team = team("override");
        licenses.apply(team.clinicId(), new LicenseService.Change(LicenseStatus.EXPIRED, null, null,
                Instant.now().minus(Duration.ofDays(500)), Enforcement.READ_ONLY, "kept readable"), "test");
        assertThat(status(get("/api/patients").session(team.doctor().session()))).isEqualTo(200);
        assertThat(code(mvc.perform(createPatient(team.doctor())).andReturn())).isEqualTo("LICENSE_READ_ONLY");
        assertThat(me(team.doctor().session()).path("license").has("blocksAt")).isFalse();
    }

    @Test
    void anExtensionByTheOwnerRevivesAClinicThatTheGraceHadBlocked() throws Exception {
        Team team = team("extension");
        licenses.apply(team.clinicId(), new LicenseService.Change(LicenseStatus.TRIAL, null, Instant.now().plus(Duration.ofDays(1)), null,
                null, "short"), "test");
        jdbc.update("UPDATE clinic_license SET trial_ends_at = UTC_TIMESTAMP(6) - INTERVAL 45 DAY WHERE clinic_id = ?", team.clinicId());
        assertThat(code(mvc.perform(get("/api/patients").session(team.doctor().session())).andReturn())).isEqualTo("LICENSE_BLOCKED");

        var owner = new AdminSessions.Principal(UUID.randomUUID().toString(), "owner", AdminSessions.Kind.FULL, Instant.now(), "hash");
        adminClinics.extend(owner, team.clinicId(), 10, "asked for time");

        assertThat(licenses.effective(team.clinicId()).usable()).isTrue();
        assertThat(status(get("/api/patients").session(team.doctor().session()))).isEqualTo(200);
        assertThat(status(createPatient(team.doctor()))).as("and it writes again").isEqualTo(201);
        assertThat(status(get("/api/patients").session(team.secretary().session()))).isEqualTo(200);
    }

    // ---- helpers ----

    /** Routes whose answer is not the expected licence error, or, with null, whose answer is a licence error at all. */
    private List<String> failures(Team team, Person who, String expectedCode) throws Exception {
        var failures = new ArrayList<String>();
        for (Route route : routes()) {
            MvcResult result = mvc.perform(route.request().apply(new Ctx(who, team.patient(), team.attachment()))).andReturn();
            String code = code(result);
            boolean licenceError = code.equals("LICENSE_BLOCKED") || code.equals("LICENSE_READ_ONLY");
            if (expectedCode == null ? licenceError : !(result.getResponse().getStatus() == 403 && code.equals(expectedCode))) {
                failures.add(who.label() + " " + route.label() + " -> " + result.getResponse().getStatus() + " " + code);
            }
        }
        return failures;
    }

    private void stop(String clinicId, String state) {
        switch (state) {
            case "SUSPENDED" -> licenses.apply(clinicId, new LicenseService.Change(LicenseStatus.SUSPENDED, null, null, null, null, "unpaid"), "test");
            case "REVOKED" -> licenses.apply(clinicId, new LicenseService.Change(LicenseStatus.REVOKED, null, null, null, null, "revoked"), "test");
            case "EXPIRED_AFTER_THE_GRACE" -> licenses.apply(clinicId, new LicenseService.Change(LicenseStatus.ACTIVE, null, null,
                    Instant.now().minus(Duration.ofDays(31)), null, "ended long ago"), "test");
            case "EXPIRED_WITH_ZERO_GRACE_DAYS" -> {
                jdbc.update("UPDATE platform_settings SET expired_read_only_days = 0");
                licenses.apply(clinicId, new LicenseService.Change(LicenseStatus.ACTIVE, null, null,
                        Instant.now().minusSeconds(60), null, "ended a minute ago"), "test");
            }
            default -> throw new IllegalArgumentException(state);
        }
    }

    private int seed;

    /** A clinic with its doctor and a secretary on the preset, a patient, and an attachment, all made while usable. */
    private Team team(String tag) throws Exception {
        String email = tag + (seed++) + "@example.test";
        var registered = registrations.register(new RegistrationService.Registration(email, PIN, "عيادة " + tag, ZONE, "الدكتورة تجريبية"));
        String phone = TestAccounts.phone(tag + seed);
        staff.addMember(TestAccounts.find(clinics, jdbc, email).orElseThrow(),
                new StaffService.NewMember("سكرتيرة تجريبية", phone, TestAccounts.PIN, com.clinics.identity.Role.SECRETARY, "سكرتيرة", false));
        Person doctor = new Person("doctor", login(email, PIN));
        Person secretary = new Person("secretary", login(phone, TestAccounts.PIN));
        MvcResult created = mvc.perform(createPatient(doctor)).andReturn();
        assertThat(created.getResponse().getStatus()).isEqualTo(201);
        String patient = json.readTree(created.getResponse().getContentAsString(StandardCharsets.UTF_8)).path("id").asString();
        MvcResult upload = mvc.perform(multipart("/api/patients/" + patient + "/attachments").file(pdf())
                .session(doctor.session()).with(csrf())).andReturn();
        assertThat(upload.getResponse().getStatus()).isEqualTo(201);
        String attachment = json.readTree(upload.getResponse().getContentAsString(StandardCharsets.UTF_8)).path("id").asString();
        return new Team(registered.clinic().id(), doctor, secretary, patient, attachment);
    }

    private RequestBuilder createPatient(Person person) {
        return post("/api/patients").with(csrf()).session(person.session()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("name", "فلان", "phone", "0933456789", "sex", "FEMALE", "birthDate", "1990-01-15")));
    }

    private MockHttpSession login(String identifier, String pin) throws Exception {
        MvcResult result = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", identifier).param("password", pin)).andReturn();
        assertThat(result.getResponse().getStatus()).as("login of " + identifier).isEqualTo(204);
        return (MockHttpSession) result.getRequest().getSession(false);
    }

    private int status(RequestBuilder request) throws Exception {
        return mvc.perform(request).andReturn().getResponse().getStatus();
    }

    private String code(MvcResult result) throws Exception {
        String body = result.getResponse().getContentAsString(StandardCharsets.UTF_8);
        if (body.isEmpty() || body.charAt(0) != '{') return "";
        return json.readTree(body).path("code").asString("");
    }

    private JsonNode me(MockHttpSession session) throws Exception {
        MvcResult result = mvc.perform(get("/api/auth/me").session(session)).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }

    private static MockMultipartFile pdf() {
        return new MockMultipartFile("file", "تقرير.pdf", "application/pdf", "%PDF-1.7\nSynthetic fixture".getBytes(StandardCharsets.US_ASCII));
    }
}
