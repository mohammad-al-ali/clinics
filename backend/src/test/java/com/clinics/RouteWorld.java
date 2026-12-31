package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.EnumMap;
import java.util.EnumSet;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.AbstractMockHttpServletRequestBuilder;
import com.clinics.RouteTable.Who;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.Permission;
import com.clinics.identity.PermissionTemplate;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * One clinic with one real object behind every id of the contract, made through the API by its doctor, and one signed-in
 * member for each {@link Who}. Everything a person typed carries {@link #MARK} and every amount of money is
 * {@link #AMOUNT}, so a response that shows another clinic's data, or money to somebody who may not see it, can be told
 * by its text.
 */
final class RouteWorld {
    /** The tilde is in no base64 or hexadecimal text, so no token or id can look like the mark. */
    static final String MARK = "ZZ~A";
    static final String AMOUNT = "739418";
    /** The amount as the JSON amounts write it and as the assistant's sentences write it. */
    static final List<String> MONEY = List.of(AMOUNT, "739,418");
    static final String ZONE = "Asia/Damascus";
    static final String DENTAL = "8b0f6c3e-5a1d-4e7b-9c24-d1a9e0000001";
    static final String PDF = "%PDF-1.7\nSynthetic fixture ZZ~A";
    private static final byte[] PNG = {(byte) 0x89, 'P', 'N', 'G', 13, 10, 26, 10, 0, 0, 0, 0};

    final MockMvc mvc;
    final ObjectMapper json;

    String clinic;
    String doctorEmail;
    String patient;
    String appointment;
    String attachment;
    String visit;
    String form;
    String item;
    String prescription;
    String entry;
    String expense;
    /** The membership of a secretary nobody signs in as: the object of the staff routes. */
    String member;
    LocalDate day;
    private final Map<Who, MockHttpSession> sessions = new EnumMap<>(Who.class);
    private final Map<Who, String> identifiers = new EnumMap<>(Who.class);
    private final String tag;
    private int sequence;

    private RouteWorld(MockMvc mvc, ObjectMapper json, String tag) {
        this.mvc = mvc;
        this.json = json;
        this.tag = tag;
    }

    /** A clinic with a doctor and one patient, and nothing else: the other clinic. */
    static RouteWorld bare(MockMvc mvc, ObjectMapper json, RegistrationService registrations, String tag) throws Exception {
        var world = new RouteWorld(mvc, json, tag);
        world.doctorEmail = tag + "@example.test";
        world.clinic = registrations.register(new RegistrationService.Registration(world.doctorEmail,
                TestAccounts.DOCTOR_PIN, "عيادة " + tag, ZONE, "طبيب " + tag)).clinic().id();
        world.identifiers.put(Who.DOCTOR, world.doctorEmail);
        world.sessions.put(Who.DOCTOR, world.login(world.doctorEmail, TestAccounts.DOCTOR_PIN));
        world.patient = world.created(world.json(post("/api/patients"), patientBody("مريض " + tag))).path("id").asString();
        return world;
    }

    /** The full clinic: a member of every template, one with no permission at all, and one object of every kind. */
    static RouteWorld seeded(MockMvc mvc, ObjectMapper json, RegistrationService registrations, StaffService staff,
                             ClinicContext clinics, JdbcTemplate jdbc) throws Exception {
        var world = new RouteWorld(mvc, json, MARK);
        world.doctorEmail = "owner-route@example.test";
        world.clinic = registrations.register(new RegistrationService.Registration(world.doctorEmail,
                TestAccounts.DOCTOR_PIN, "عيادة " + MARK, ZONE, "طبيبة " + MARK)).clinic().id();
        var doctor = TestAccounts.find(clinics, jdbc, world.doctorEmail).orElseThrow();
        world.identifiers.put(Who.DOCTOR, world.doctorEmail);
        for (Who who : Who.values()) {
            if (who == Who.DOCTOR) continue;
            String phone = TestAccounts.phone("route-" + who.name());
            staff.addMember(doctor, new StaffService.NewMember(MARK + " " + who.name(), phone, TestAccounts.PIN,
                    Role.SECRETARY, null, false,
                    who == Who.NO_KEYS ? EnumSet.noneOf(Permission.class) : null,
                    who == Who.NO_KEYS ? null : PermissionTemplate.valueOf(who.name())));
            world.identifiers.put(who, phone);
        }
        world.member = staff.addMember(doctor, TestAccounts.secretary("route-target")).id();
        for (Who who : Who.values()) {
            world.sessions.put(who, world.login(world.identifiers.get(who), world.pin(who)));
        }
        world.seed();
        return world;
    }

    private void seed() throws Exception {
        patient = created(json(post("/api/patients"), patientBody("مريض " + MARK))).path("id").asString();
        ok(json(put("/api/patients/" + patient + "/medical-history"),
                Map.of("conditions", List.of("DIABETES"), "details", MARK + " history", "version", 0)));
        attachment = created(multipart("/api/patients/" + patient + "/attachments")
                .file(new MockMultipartFile("file", MARK + ".pdf", "application/pdf",
                        PDF.getBytes(StandardCharsets.US_ASCII)))).path("id").asString();
        visit = created(json(post("/api/patients/" + patient + "/visits"), Map.of(
                "occurredAt", java.time.Instant.now().minusSeconds(120).toString(), "notes", MARK + " visit",
                "fee", Map.of("amount", AMOUNT, "currency", "SYP")))).path("id").asString();
        entry = created(json(post("/api/patients/" + patient + "/payments"), Map.of("amount", AMOUNT, "currency", "USD"))
                .header("Idempotency-Key", UUID.randomUUID().toString())).path("id").asString();
        day = LocalDate.now(ZoneId.of(ZONE));
        appointment = book();
        ok(json(put("/api/patients/" + patient + "/tooth-chart/36"),
                Map.of("state", "FILLED", "surfaces", List.of(), "note", MARK + " tooth", "version", 0)));
        form = UUID.randomUUID().toString();
        ok(json(put("/api/patients/" + patient + "/diagnosis-forms/" + form), Map.of("templateId", DENTAL,
                "answers", Map.of("chiefComplaint", MARK + " complaint"), "visitId", visit, "version", 0,
                "complete", false)));
        item = UUID.randomUUID().toString();
        ok(json(put("/api/patients/" + patient + "/treatment-plan/items/" + item), Map.of("description", MARK + " plan",
                "status", "PROPOSED", "sortOrder", 0, "version", 0, "visitId", visit,
                "estimate", Map.of("amount", AMOUNT, "currency", "SYP"))));
        prescription = prescribe();
        ok(json(post("/api/expenses/categories"), Map.of("name", MARK + " category")));
        expense = spend(AMOUNT);
        ok(json(put("/api/price-list"), Map.of("currency", "SYP", "version", 0,
                "items", List.of(Map.of("name", MARK + " price", "price", AMOUNT)))));
        ok(json(put("/api/letterhead"), letterhead()));
        for (String list : List.of("procedures", "diseases", "allergies", "areas", "occupations", "visit-reasons",
                "medicines", "doses", "frequencies", "durations")) {
            ok(json(post("/api/clinic-lists/" + list), Map.of("name", MARK + " " + list)));
        }
    }

    static Map<String, Object> patientBody(String name) {
        return Map.of("name", name, "phone", "0933111222", "sex", "MALE", "birthDate", "1990-01-15");
    }

    // ---- Fresh objects, for the routes that use one up ----

    String book() throws Exception {
        String at = ZonedDateTime.of(day, LocalTime.NOON, ZoneId.of(ZONE)).toOffsetDateTime().toString();
        return created(json(post("/api/appointments"),
                Map.of("patientId", patient, "arrivalAt", at, "reason", MARK + " reason", "note", MARK + " booking"))
                .header("Idempotency-Key", UUID.randomUUID().toString())).path("id").asString();
    }

    String pay() throws Exception {
        return created(json(post("/api/patients/" + patient + "/payments"), Map.of("amount", "5", "currency", "USD"))
                .header("Idempotency-Key", UUID.randomUUID().toString())).path("id").asString();
    }

    String spend(String amount) throws Exception {
        return created(json(post("/api/expenses"), Map.of("amount", amount, "currency", "USD",
                "category", MARK + " category", "note", MARK + " expense"))
                .header("Idempotency-Key", UUID.randomUUID().toString())).path("id").asString();
    }

    String prescribe() throws Exception {
        return created(json(post("/api/patients/" + patient + "/prescriptions"),
                Map.of("lines", List.of(Map.of("medicine", MARK + " medicine")), "note", MARK + " advice"))
                .header("Idempotency-Key", UUID.randomUUID().toString())).path("id").asString();
    }

    String phone() {
        return TestAccounts.phone(tag + "-new-" + (sequence++) + "-" + UUID.randomUUID());
    }

    void setPhoto(Who who) throws Exception {
        MvcResult result = mvc.perform(multipart("/api/auth/photo").file(photo()).session(session(who)).with(csrf())).andReturn();
        assertThat(result.getResponse().getStatus()).as("photo of " + who).isEqualTo(204);
    }

    void setLogo() throws Exception {
        MvcResult result = mvc.perform(multipart("/api/letterhead/logo").file(photo()).session(session(Who.DOCTOR)).with(csrf()))
                .andReturn();
        assertThat(result.getResponse().getStatus()).as("logo").isEqualTo(200);
    }

    static Map<String, Object> letterhead() {
        return Map.of("doctorName", MARK + " doctor", "footer", MARK + " footer", "version", 0);
    }

    static MockMultipartFile photo() {
        return new MockMultipartFile("file", "me.png", "image/png", PNG);
    }

    // ---- Requests ----

    /** A builder with a JSON body and no session: the caller of the route adds both the session and the token. */
    AbstractMockHttpServletRequestBuilder<?> json(AbstractMockHttpServletRequestBuilder<?> request, Object body) {
        request.contentType(MediaType.APPLICATION_JSON);
        request.content(json.writeValueAsBytes(body));
        return request;
    }

    JsonNode read(String url) throws Exception {
        return ok(get(url));
    }

    private JsonNode ok(AbstractMockHttpServletRequestBuilder<?> request) throws Exception {
        return asDoctor(request, 200);
    }

    private JsonNode created(AbstractMockHttpServletRequestBuilder<?> request) throws Exception {
        return asDoctor(request, 201);
    }

    private JsonNode asDoctor(AbstractMockHttpServletRequestBuilder<?> request, int expected) throws Exception {
        request.session(session(Who.DOCTOR));
        request.with(csrf());
        MvcResult result = mvc.perform(request).andReturn();
        String body = result.getResponse().getContentAsString(StandardCharsets.UTF_8);
        assertThat(result.getResponse().getStatus())
                .as("fixture " + result.getRequest().getMethod() + " " + result.getRequest().getRequestURI() + " " + body)
                .isEqualTo(expected);
        return json.readTree(body);
    }

    // ---- People ----

    MockHttpSession session(Who who) {
        return sessions.get(who);
    }

    /** A second session, for a route that ends the one it is given. */
    MockHttpSession freshSession(Who who) throws Exception {
        return login(identifiers.get(who), pin(who));
    }

    private String pin(Who who) {
        return who == Who.DOCTOR ? TestAccounts.DOCTOR_PIN : TestAccounts.PIN;
    }

    private MockHttpSession login(String identifier, String pin) throws Exception {
        MvcResult result = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", identifier)
                .param("password", pin)).andReturn();
        assertThat(result.getResponse().getStatus()).as("login of " + identifier).isEqualTo(204);
        return (MockHttpSession) result.getRequest().getSession(false);
    }

    /** Every id that belongs to this clinic alone. */
    List<String> ids() {
        return List.of(clinic, patient, appointment, attachment, visit, form, item, prescription, entry, expense, member);
    }
}
