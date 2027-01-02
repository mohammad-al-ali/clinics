package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.EnumSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.UUID;
import java.util.function.Supplier;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import java.util.stream.StreamSupport;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.ApplicationContext;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.AbstractMockHttpServletRequestBuilder;
import org.springframework.web.servlet.function.RouterFunction;
import org.springframework.web.servlet.mvc.method.annotation.RequestMappingHandlerMapping;
import org.yaml.snakeyaml.LoaderOptions;
import org.yaml.snakeyaml.Yaml;
import org.yaml.snakeyaml.constructor.SafeConstructor;
import com.clinics.RouteTable.Kind;
import com.clinics.RouteTable.Reach;
import com.clinics.RouteTable.Route;
import com.clinics.RouteTable.Who;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.PermissionTemplate;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import com.clinics.licensing.Enforcement;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.LicenseStatus;
import com.clinics.sync.SyncLog;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * Isolation, permissions and suspension of every route, on real MySQL (criterion 8 of LAUNCH_READINESS). The routes are
 * those of {@link RouteTable}, and the first test proves that the table, the application's own request mappings, and
 * openapi.yaml name the same ones, so a new route cannot arrive untested. Then every row is called: without a session, by
 * each member of the clinic, while the clinic is suspended or expired, and by another clinic's doctor against real objects
 * that the owner of those objects can reach with the very same request.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true",
        "assistant.enabled=false", "clinics.updates.release-token-failures-per-minute=1000",
        "clinics.updates.release-token-sha256=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"})
@AutoConfigureMockMvc
class RouteIsolationIntegrationTest {
    /** Served by the security chain's filters, so no request mapping names them. */
    private static final Set<String> FILTER_ROUTES = Set.of("POST /api/auth/login", "POST /api/auth/logout");
    /** Every table a refused request must leave as it was (the audit trail and the sign-in counters aside). */
    private static final String RECORDS = "accounts, account_photos, clinics, clinic_memberships, membership_permissions, "
            + "clinic_license, patients, patient_medical_histories, patient_medical_history_revisions, appointments, "
            + "patient_attachments, dental_visits, dental_visit_procedures, tooth_states, tooth_state_history, "
            + "diagnosis_templates, diagnosis_forms, diagnosis_form_history, treatment_plan_items, "
            + "treatment_plan_item_history, prescriptions, prescription_lines, prescription_counters, clinic_phones, clinic_list_settings, ledger_entries, "
            + "sync_log, legal_documents, legal_acceptances, expenses, expense_categories, "
            + "clinic_letterheads, clinic_logos";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired ApplicationContext context;
    @Autowired @Qualifier("requestMappingHandlerMapping") RequestMappingHandlerMapping mappings;
    @Autowired RegistrationService registrations;
    @Autowired StaffService staff;
    @Autowired ClinicContext clinics;
    @Autowired LicenseService licenses;

    private final List<Route> routes = RouteTable.routes();

    /** A call made ready while the clinic was usable. */
    private record Prepared(Route route, Who who, Supplier<AbstractMockHttpServletRequestBuilder<?>> call) {
        String label() {
            return who + " " + route.label();
        }
    }

    @BeforeEach
    @AfterEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        // The rows hanging from a patient, a clinic, or an account go with it.
        for (String table : List.of("sync_log", "login_throttle", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                // No terms are published here (D103), so registering asks no acceptance and no version is current.
                "accounts", "legal_acceptances", "legal_documents", "admin_audit")) {
            jdbc.update("DELETE FROM " + table);
        }
        jdbc.update("UPDATE admin_audit_head SET hash = ?", "0".repeat(64));
        jdbc.update("UPDATE platform_settings SET trial_days = 14, expired_read_only_days = 30");
    }

    // ---- The table is complete ----

    @Test
    void theTableNamesExactlyTheRoutesOfTheApplicationAndOfTheContract() throws Exception {
        var application = new TreeSet<String>();
        mappings.getHandlerMethods().forEach((info, handler) -> info.getPatternValues().forEach(pattern -> {
            // Spring Boot's error page: it answers for a failed request and is no route of the product.
            if (pattern.equals("/error")) return;
            assertThat(info.getMethodsCondition().getMethods()).as("%s names its methods", pattern).isNotEmpty();
            info.getMethodsCondition().getMethods().forEach(method -> application.add(shape(method.name() + " " + pattern)));
        }));
        FILTER_ROUTES.forEach(route -> application.add(shape(route)));
        assertThat(context.getBeansOfType(RouterFunction.class)).as("a functional route would escape the mappings").isEmpty();

        var table = routes.stream().map(route -> shape(route.operation())).collect(Collectors.toCollection(TreeSet::new));
        assertThat(minus(application, table)).as("routes of the application that RouteTable does not classify").isEmpty();
        assertThat(minus(table, application)).as("routes RouteTable names that the application does not have").isEmpty();

        Map<String, Map<String, Object>> paths = contract();
        var contract = new TreeSet<String>();
        var open = new TreeSet<String>();
        paths.forEach((path, operations) -> operations.forEach((method, value) -> {
            if (!Set.of("get", "post", "put", "patch", "delete").contains(method)) return;
            String operation = shape(method.toUpperCase(java.util.Locale.ROOT) + " " + path);
            contract.add(operation);
            if (((Map<?, ?>) value).get("security") instanceof List<?> security && security.isEmpty()) open.add(operation);
        }));
        assertThat(minus(application, contract)).as("routes of the application that openapi.yaml lacks").isEmpty();
        assertThat(minus(contract, application)).as("routes of openapi.yaml the application does not have").isEmpty();

        var publicRows = routes.stream()
                .filter(route -> route.kind() == Kind.PUBLIC || route.kind() == Kind.ADMIN_LOGIN)
                // The contract asks a session of logout; the server answers 204 to anybody, having nothing to end.
                .filter(route -> !route.path().equals("/api/auth/logout"))
                .map(route -> shape(route.operation())).collect(Collectors.toCollection(TreeSet::new));
        assertThat(open).as("what the contract marks as needing no security").isEqualTo(publicRows);

        assertThat(routes.stream().map(Route::label).distinct().count()).as("no row twice").isEqualTo(routes.size());
        assertThat(routes).filteredOn(route -> route.kind() != Kind.MEMBER)
                .allSatisfy(route -> assertThat(route.licenceExemption()).as(route.label()).isNotBlank());
        assertThat(PermissionTemplate.values()).extracting(Enum::name)
                .as("a new template needs a column in RouteTable.Who")
                .containsExactlyInAnyOrder(Who.SECRETARY.name(), Who.NURSE.name(), Who.ACCOUNTANT.name());
        assertThat(Role.values()).as("a new role needs a caller in RouteTable.Who").containsExactly(Role.DOCTOR, Role.SECRETARY);
        assertThat(routes.stream().map(Route::variant).filter(java.util.Objects::nonNull))
                .as("a new kind of synced data needs its row")
                .containsExactlyInAnyOrderElementsOf(Arrays.stream(SyncLog.Kind.values()).map(Enum::name).toList());
    }

    // ---- Without a session ----

    @Test
    void anonymousCallersReachOnlyThePublicRoutesAndThoseShowNoClinicData() throws Exception {
        RouteWorld ours = seeded();
        var prepared = new ArrayList<Prepared>();
        for (Route route : routes) prepared.add(new Prepared(route, null, route.fixture().prepare(ours, null)));
        String before = records();
        var failures = new ArrayList<String>();

        for (Prepared item : prepared) {
            Route route = item.route();
            MvcResult withToken = send(item, null);
            if (route.kind() == Kind.MEMBER) {
                check(failures, item.label(), withToken, 401, "AUTHENTICATION_REQUIRED");
            } else {
                check(failures, item.label(), withToken, route.status(), route.code());
            }
            shownNothingOfOurs(failures, item.label(), withToken, ours);

            // Without the CSRF token a write is refused before the session is looked at; the owner's and CI's chains ask none.
            MvcResult bare = mvc.perform(item.call().get()).andReturn();
            boolean tokenAsked = !route.read() && route.path().startsWith("/api/") && route.kind() != Kind.RELEASE_TOKEN;
            if (tokenAsked) {
                check(failures, item.label() + " without CSRF token", bare, 403, "ACCESS_DENIED");
            } else if (route.kind() == Kind.MEMBER) {
                check(failures, item.label() + " without CSRF token", bare, 401, "AUTHENTICATION_REQUIRED");
            } else {
                check(failures, item.label() + " without CSRF token", bare, route.status(), route.code());
            }
            shownNothingOfOurs(failures, item.label(), bare, ours);
        }

        assertThat(failures).isEmpty();
        assertThat(records()).as("nobody without a session changed anything").isEqualTo(before);
    }

    // ---- Permissions, template by template ----

    @Test
    void eachMemberIsAllowedOrRefusedExactlyAsTheTableSaysAndMoneyReachesOnlyThoseWhoMayReadIt() throws Exception {
        RouteWorld ours = seeded();
        var failures = new ArrayList<String>();
        var sawMoney = EnumSet.noneOf(Who.class);

        for (Route route : routes) {
            if (route.kind() != Kind.MEMBER) continue;
            for (Who who : Who.values()) {
                var item = new Prepared(route, who, route.fixture().prepare(ours, who));
                boolean allowed = route.allowed().contains(who);
                String before = allowed ? null : records();
                MvcResult result = send(item, session(ours, item));
                String body = body(result);
                if (allowed) {
                    check(failures, item.label(), result, route.status(), route.code());
                } else {
                    check(failures, item.label(), result, 403, "ACCESS_DENIED");
                    if (!records().equals(before)) failures.add(item.label() + " changed records although refused");
                }
                if (RouteWorld.MONEY.stream().anyMatch(body::contains)) {
                    sawMoney.add(who);
                    if (who != Who.DOCTOR && who != Who.ACCOUNTANT) failures.add(item.label() + " was shown money (D33)");
                }
                if (route.path().equals("/api/sync/changes") && result.getResponse().getStatus() == 200) {
                    var expected = routes.stream().filter(row -> row.variant() != null && row.allowed().contains(who))
                            .map(Route::variant).collect(Collectors.toCollection(TreeSet::new));
                    var actual = StreamSupport.stream(json.readTree(body).path("kinds").spliterator(), false)
                            .map(JsonNode::asString).collect(Collectors.toCollection(TreeSet::new));
                    if (!actual.equals(expected)) failures.add(item.label() + " was fed " + actual + ", not " + expected);
                }
            }
        }

        assertThat(failures).isEmpty();
        assertThat(sawMoney).as("control: the money check can tell money when it is there")
                .containsExactlyInAnyOrder(Who.DOCTOR, Who.ACCOUNTANT);
    }

    // ---- The licence ----

    @Test
    void aSuspendedClinicIsRefusedOnEveryRouteTheLicenceCoversAndOnNoOther() throws Exception {
        RouteWorld ours = seeded();
        List<Prepared> prepared = prepareForEveryCaller(ours);
        licenses.apply(ours.clinic, new LicenseService.Change(LicenseStatus.SUSPENDED, null, null, null, null, "unpaid"), "test");
        assertThat(licenses.effective(ours.clinic).enforcement()).isEqualTo(Enforcement.BLOCK);

        var failures = new ArrayList<String>();
        for (Prepared item : prepared) {
            if (item.route().licenceExemption() == null) {
                String before = records();
                check(failures, item.label(), send(item, session(ours, item)), 403, "LICENSE_BLOCKED");
                if (!records().equals(before)) failures.add(item.label() + " changed records although blocked");
            } else {
                asUsual(failures, item, send(item, session(ours, item)));
            }
        }
        assertThat(failures).isEmpty();
    }

    @Test
    void anExpiredClinicInsideItsReadOnlyPeriodReadsAsBeforeAndWritesNothing() throws Exception {
        RouteWorld ours = seeded();
        List<Prepared> prepared = prepareForEveryCaller(ours);
        licenses.apply(ours.clinic, new LicenseService.Change(LicenseStatus.ACTIVE, null, null,
                Instant.now().minus(Duration.ofDays(10)), null, "ended"), "test");
        assertThat(licenses.effective(ours.clinic).enforcement()).isEqualTo(Enforcement.READ_ONLY);

        var failures = new ArrayList<String>();
        for (Prepared item : prepared) {
            if (item.route().licenceExemption() == null && !item.route().read()) {
                String before = records();
                check(failures, item.label(), send(item, session(ours, item)), 403, "LICENSE_READ_ONLY");
                if (!records().equals(before)) failures.add(item.label() + " changed records although read-only");
            } else {
                asUsual(failures, item, send(item, session(ours, item)));
            }
        }
        assertThat(failures).isEmpty();
    }

    // ---- Another clinic ----

    @Test
    void anotherClinicsDoctorCannotReadOrWriteAnyObjectAndNoListShowsItThem() throws Exception {
        RouteWorld ours = seeded();
        RouteWorld theirs = RouteWorld.bare(mvc, json, registrations, "other");
        var failures = new ArrayList<String>();

        for (Route route : routes) {
            if (route.reach() == Reach.NONE) continue;
            var item = new Prepared(route, Who.DOCTOR, route.fixture().prepare(ours, Who.DOCTOR));
            if (route.reach() == Reach.OBJECT) {
                String before = records();
                MvcResult foreign = send(item, theirs.session(Who.DOCTOR));
                check(failures, "other clinic " + route.label(), foreign, 404, "NOT_FOUND");
                shownNothingOfOurs(failures, "other clinic " + route.label(), foreign, ours);
                if (!records().equals(before)) failures.add("other clinic " + route.label() + " changed records");
                // Control: the very same request is good in the owner's hands, so the 404 was about whose object it is.
                check(failures, "owner " + route.label(), send(item, ours.session(Who.DOCTOR)), route.status(), route.code());
            } else {
                MvcResult own = send(item, ours.session(Who.DOCTOR));
                check(failures, "owner " + route.label(), own, route.status(), route.code());
                // The statistics hold no words and no ids: there the control is that the owner counts its visits.
                boolean statistics = route.path().equals("/api/statistics/activity");
                boolean shows = statistics ? json.readTree(body(own)).path("completedVisits").asLong() > 0
                        : showsClinicData(body(own), ours);
                if (route.reach() == Reach.OWN_DATA && !shows) {
                    failures.add("control: " + route.label() + " shows the owner nothing, so it proves nothing");
                }
                MvcResult foreign = send(item, theirs.session(Who.DOCTOR));
                check(failures, "other clinic " + route.label(), foreign, route.status(), route.code());
                shownNothingOfOurs(failures, "other clinic " + route.label(), foreign, ours);
                for (String id : ours.ids()) {
                    if (body(foreign).contains(id)) failures.add("other clinic " + route.label() + " was shown an id of ours");
                }
                if (statistics) {
                    JsonNode activity = json.readTree(body(foreign));
                    assertThat(activity.path("appointments").path("booked").asLong()).isZero();
                    assertThat(activity.path("completedVisits").asLong()).isZero();
                    assertThat(activity.path("newPatients").asLong()).as("its own one patient").isEqualTo(1);
                }
            }
        }
        assertThat(failures).isEmpty();
    }

    /** One of another clinic's ids placed where the caller's own patient, or the caller's own new record, is named. */
    private record Borrowed(String route, int status, String code, AbstractMockHttpServletRequestBuilder<?> call) {}

    @Test
    void anotherClinicsIdsUnderTheCallersOwnPatientOrAsItsOwnNewIdsAreRefusedAndChangeNothing() throws Exception {
        RouteWorld ours = seeded();
        RouteWorld theirs = RouteWorld.bare(mvc, json, registrations, "other");
        String mine = "/api/patients/" + theirs.patient;
        String ownPayment = theirs.pay();
        List<Borrowed> children = List.of(
                new Borrowed("GET /api/patients/{id}/attachments/{attachmentId}", 404, "NOT_FOUND",
                        get(mine + "/attachments/" + ours.attachment)),
                new Borrowed("GET /api/patients/{id}/diagnosis-forms/{formId}", 404, "NOT_FOUND",
                        get(mine + "/diagnosis-forms/" + ours.form)),
                new Borrowed("PUT /api/patients/{id}/diagnosis-forms/{formId}", 409, "IDEMPOTENCY_CONFLICT",
                        theirs.json(put(mine + "/diagnosis-forms/" + ours.form),
                                Map.of("templateId", RouteWorld.DENTAL, "answers", Map.of(), "version", 0,
                                        "complete", false))),
                new Borrowed("PUT /api/patients/{id}/treatment-plan/items/{itemId}", 409, "IDEMPOTENCY_CONFLICT",
                        theirs.json(put(mine + "/treatment-plan/items/" + ours.item),
                                Map.of("description", "x", "status", "PROPOSED", "sortOrder", 0, "version", 0))),
                new Borrowed("GET /api/patients/{id}/prescriptions/{prescriptionId}", 404, "NOT_FOUND",
                        get(mine + "/prescriptions/" + ours.prescription)),
                new Borrowed("POST /api/patients/{id}/prescriptions/{prescriptionId}/cancel", 404, "NOT_FOUND",
                        theirs.json(post(mine + "/prescriptions/" + ours.prescription + "/cancel"), Map.of("reason", "x"))),
                new Borrowed("POST /api/patients/{id}/ledger/{entryId}/reversal", 404, "NOT_FOUND",
                        post(mine + "/ledger/" + ours.entry + "/reversal")));
        assertThat(children).extracting(Borrowed::route)
                .as("every route with a second id is tried under the caller's own patient")
                .containsAll(routes.stream().filter(route -> route.reach() == Reach.OBJECT
                        && Pattern.compile("\\{\\w+Id\\}").matcher(route.path()).find()).map(Route::operation).toList());

        var borrowed = new ArrayList<>(children);
        // A visit of another clinic named in the body.
        borrowed.add(new Borrowed("diagnosis form with a foreign visit", 404, "NOT_FOUND",
                theirs.json(put(mine + "/diagnosis-forms/" + UUID.randomUUID()), Map.of("templateId", RouteWorld.DENTAL,
                        "answers", Map.of(), "visitId", ours.visit, "version", 0, "complete", false))));
        borrowed.add(new Borrowed("plan item with a foreign visit", 404, "NOT_FOUND",
                theirs.json(put(mine + "/treatment-plan/items/" + UUID.randomUUID()), Map.of("description", "x",
                        "status", "PROPOSED", "sortOrder", 0, "version", 0, "visitId", ours.visit))));
        borrowed.add(new Borrowed("prescription with a foreign visit", 404, "NOT_FOUND",
                theirs.json(post(mine + "/prescriptions").header("Idempotency-Key", UUID.randomUUID().toString()),
                        Map.of("visitId", ours.visit, "lines", List.of(Map.of("medicine", "x"))))));
        // A client-chosen id (OFFLINE_SYNC) that another clinic already uses.
        borrowed.add(new Borrowed("patient under a foreign id", 409, "IDEMPOTENCY_CONFLICT",
                theirs.json(post("/api/patients").header("Idempotency-Key", ours.patient), RouteWorld.patientBody("x"))));
        borrowed.add(new Borrowed("booking under a foreign id", 409, "IDEMPOTENCY_CONFLICT",
                theirs.json(post("/api/appointments").header("Idempotency-Key", ours.appointment),
                        Map.of("patientId", theirs.patient, "arrivalAt", Instant.now().toString()))));
        borrowed.add(new Borrowed("visit under a foreign id", 409, "IDEMPOTENCY_CONFLICT",
                theirs.json(post(mine + "/visits").header("Idempotency-Key", ours.visit),
                        Map.of("occurredAt", Instant.now().minusSeconds(60).toString(), "notes", "x"))));
        borrowed.add(new Borrowed("visit fee under a foreign id", 409, "IDEMPOTENCY_CONFLICT",
                theirs.json(post(mine + "/visits"), Map.of("occurredAt", Instant.now().minusSeconds(60).toString(),
                        "notes", "x", "fee", Map.of("amount", "1", "currency", "USD"), "feeEntryId", ours.entry))));
        borrowed.add(new Borrowed("payment under a foreign id", 409, "IDEMPOTENCY_CONFLICT",
                theirs.json(post(mine + "/payments").header("Idempotency-Key", ours.entry),
                        Map.of("amount", "1", "currency", "USD"))));
        borrowed.add(new Borrowed("reversal under a foreign id", 409, "IDEMPOTENCY_CONFLICT",
                post(mine + "/ledger/" + ownPayment + "/reversal").header("Idempotency-Key", ours.entry)));
        borrowed.add(new Borrowed("prescription under a foreign id", 409, "IDEMPOTENCY_CONFLICT",
                theirs.json(post(mine + "/prescriptions").header("Idempotency-Key", ours.prescription),
                        Map.of("lines", List.of(Map.of("medicine", "x"))))));

        var failures = new ArrayList<String>();
        for (Borrowed item : borrowed) {
            String before = records();
            item.call().session(theirs.session(Who.DOCTOR));
            item.call().with(csrf());
            MvcResult result = mvc.perform(item.call()).andReturn();
            check(failures, item.route(), result, item.status(), item.code());
            shownNothingOfOurs(failures, item.route(), result, ours);
            if (!records().equals(before)) failures.add(item.route() + " changed records");
        }
        assertThat(failures).isEmpty();
    }

    // ---- Helpers ----

    private RouteWorld seeded() throws Exception {
        return RouteWorld.seeded(mvc, json, registrations, staff, clinics, jdbc);
    }

    /** Every clinic route for every member; the public and the owner's routes once, signed in as the doctor. */
    private List<Prepared> prepareForEveryCaller(RouteWorld world) throws Exception {
        var prepared = new ArrayList<Prepared>();
        for (Route route : routes) {
            for (Who who : route.kind() == Kind.MEMBER ? Who.values() : new Who[] {Who.DOCTOR}) {
                prepared.add(new Prepared(route, who, route.fixture().prepare(world, who)));
            }
        }
        return prepared;
    }

    /** The answer of a usable clinic: the row's, or 403 for a member the row leaves out. */
    private void asUsual(List<String> failures, Prepared item, MvcResult result) throws Exception {
        Route route = item.route();
        if (route.kind() != Kind.MEMBER || route.allowed().contains(item.who())) {
            check(failures, item.label(), result, route.status(), route.code());
        } else {
            check(failures, item.label(), result, 403, "ACCESS_DENIED");
        }
    }

    private MockHttpSession session(RouteWorld world, Prepared item) throws Exception {
        return item.route().endsSession() ? world.freshSession(item.who()) : world.session(item.who());
    }

    private MvcResult send(Prepared item, MockHttpSession session) throws Exception {
        AbstractMockHttpServletRequestBuilder<?> request = item.call().get();
        if (session != null) request.session(session);
        request.with(csrf());
        return mvc.perform(request).andReturn();
    }

    /** A null code means a success whose body is not an error: only the status is compared. */
    private void check(List<String> failures, String label, MvcResult result, int status, String code) throws Exception {
        String body = body(result);
        String actual = body.startsWith("{") ? json.readTree(body).path("code").asString("") : "";
        if (result.getResponse().getStatus() != status || (code != null && !code.equals(actual))) {
            failures.add(label + " -> " + result.getResponse().getStatus() + " " + actual
                    + ", expected " + status + (code == null ? "" : " " + code));
        }
    }

    /** By the words and the amounts: an error may repeat the path the caller itself sent. */
    private void shownNothingOfOurs(List<String> failures, String label, MvcResult result, RouteWorld ours) throws Exception {
        String body = body(result);
        if (body.contains(RouteWorld.MARK) || RouteWorld.MONEY.stream().anyMatch(body::contains)) {
            failures.add(label + " was shown data of clinic " + ours.clinic);
        }
    }

    private static boolean showsClinicData(String body, RouteWorld world) {
        return body.contains(RouteWorld.MARK) || RouteWorld.MONEY.stream().anyMatch(body::contains)
                || world.ids().stream().anyMatch(body::contains);
    }

    private static String body(MvcResult result) throws Exception {
        return result.getResponse().getContentAsString(StandardCharsets.UTF_8);
    }

    private String records() {
        return jdbc.queryForList("CHECKSUM TABLE " + RECORDS).toString();
    }

    /** A route without its parameter names, which the code and the contract may choose differently. */
    private static String shape(String operation) {
        return operation.replaceAll("\\{[^}]*}", "{}");
    }

    private static Set<String> minus(Set<String> from, Set<String> what) {
        var left = new TreeSet<>(from);
        left.removeAll(what);
        return left;
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Map<String, Object>> contract() throws Exception {
        try (InputStream input = Files.newInputStream(Path.of("openapi.yaml"))) {
            Map<String, Object> specification = new Yaml(new SafeConstructor(new LoaderOptions())).load(input);
            return (Map<String, Map<String, Object>>) specification.get("paths");
        }
    }
}
