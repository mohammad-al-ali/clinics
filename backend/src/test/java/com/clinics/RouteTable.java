package com.clinics;

import static com.clinics.RouteWorld.DENTAL;
import static com.clinics.RouteWorld.MARK;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.EnumSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.function.Supplier;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.request.AbstractMockHttpServletRequestBuilder;
import tools.jackson.databind.JsonNode;

/**
 * The one table that says who may call each route of the application. It is written by hand on purpose: it is what the
 * product decided (D33, D60, D81, D86), not what the code does, and {@link RouteIsolationIntegrationTest} fails when the
 * application or openapi.yaml has a route that is not here, when a row here names a route that does not exist, and when
 * the server answers a caller differently from the row. A new route is added here, with its audience, or the build fails.
 */
final class RouteTable {
    private RouteTable() {}

    /** The callers of one clinic. All but DOCTOR and NO_KEYS are the templates of {@code PermissionTemplate}. */
    enum Who { DOCTOR, SECRETARY, NURSE, ACCOUNTANT, NO_KEYS }

    enum Kind {
        /** Anyone, signed in or not. */
        PUBLIC,
        /** A route of a clinic account: a session, and the permission the row's callers stand for. */
        MEMBER,
        /** The owner's sign-in: public by necessity, and no clinic session counts. */
        ADMIN_LOGIN,
        /** The owner's routes, with an administrator token. */
        ADMIN,
        /** CI's one machine route, with its own token. */
        RELEASE_TOKEN
    }

    /** What another clinic gets from the route. */
    enum Reach {
        /** The route names an object of a clinic: another clinic gets 404 and nothing changes. */
        OBJECT,
        /** A list or a feed: another clinic gets its own, never an id or a word of ours. It shows clinic data. */
        OWN_DATA,
        /** The same, for a route that holds no clinic record at all (fixed catalogues). */
        NO_RECORD,
        /** Nothing of a clinic to reach: the caller's own account, or a create in the caller's own clinic. */
        NONE
    }

    /** Why a route answers whatever the clinic's licence says; null when the licence applies. */
    private static final String PERSON = "a person must always be able to sign in, read why, and sign out";
    private static final String OWN_ACCOUNT = "the person's own name, password and photo, not a clinic record";
    private static final String ACTIVATE = "it is how a stopped clinic is revived";
    private static final String NO_CLINIC = "no clinic and no record: health and the update policy";
    private static final String LEGAL_TEXT = "no clinic and no record: the owner's published terms and privacy policy (D103)";
    private static final String LEGAL_OWN = "the person's own acceptance of the terms, asked right after sign-in, not a clinic record";
    private static final String OWNER = "the owner's own routes; he must reach a stopped clinic";
    private static final String CI = "a machine call that names no clinic";

    interface Fixture {
        /** Makes what the call needs and returns the call, without session or token. {@code who} is null for anonymous. */
        Supplier<AbstractMockHttpServletRequestBuilder<?>> prepare(RouteWorld world, Who who) throws Exception;
    }

    record Route(String method, String path, String variant, Kind kind, String licenceExemption, int status,
                 String code, Set<Who> allowed, Reach reach, boolean endsSession, Fixture fixture) {
        String operation() {
            return method + " " + path;
        }

        String label() {
            return operation() + (variant == null ? "" : " [" + variant + "]");
        }

        boolean read() {
            return method.equals("GET");
        }
    }

    private static final Set<Who> ALL = Set.copyOf(EnumSet.allOf(Who.class));
    private static final Set<Who> DOCTOR = Set.of(Who.DOCTOR);
    private static final Set<Who> D_SEC = Set.of(Who.DOCTOR, Who.SECRETARY);
    private static final Set<Who> D_NUR = Set.of(Who.DOCTOR, Who.NURSE);
    private static final Set<Who> D_ACC = Set.of(Who.DOCTOR, Who.ACCOUNTANT);
    private static final Set<Who> D_SEC_NUR = Set.of(Who.DOCTOR, Who.SECRETARY, Who.NURSE);
    private static final Set<Who> D_SEC_ACC = Set.of(Who.DOCTOR, Who.SECRETARY, Who.ACCOUNTANT);
    private static final Set<Who> D_SEC_NUR_ACC = Set.of(Who.DOCTOR, Who.SECRETARY, Who.NURSE, Who.ACCOUNTANT);

    static List<Route> routes() {
        var routes = new ArrayList<Route>();

        // ---- Public ----
        routes.add(open("GET", "/api/auth/csrf", PERSON, 200, (w, a) -> () -> RouteTable.request("GET", "/api/auth/csrf")));
        routes.add(open("POST", "/api/auth/register", PERSON, 400,
                (w, a) -> () -> w.json(post("/api/auth/register"), Map.of())));
        routes.add(open("POST", "/api/auth/login", PERSON, 401, (w, a) -> () -> {
            var login = post("/api/auth/login");
            login.param("identifier", w.phone());
            login.param("password", "00000000");
            return login;
        }));
        routes.add(new Route("POST", "/api/auth/logout", null, Kind.PUBLIC, PERSON, 204, null, ALL, Reach.NONE, true,
                (w, a) -> () -> post("/api/auth/logout")));
        routes.add(open("GET", "/api/health", NO_CLINIC, 200, (w, a) -> () -> RouteTable.request("GET", "/api/health")));
        routes.add(open("GET", "/api/app/policy", NO_CLINIC, 200,
                (w, a) -> () -> RouteTable.request("GET", "/api/app/policy?app=DOCTOR&build=1")));
        routes.add(new Route("POST", "/api/app/releases", null, Kind.RELEASE_TOKEN, CI, 401, "UNAUTHORIZED", Set.of(),
                Reach.NONE, false, (w, a) -> () -> w.json(post("/api/app/releases"), Map.of())));
        routes.add(open("GET", "/api/app/legal", LEGAL_TEXT, 200, (w, a) -> () -> RouteTable.request("GET", "/api/app/legal")));

        // ---- The person's own account ----
        routes.add(account("GET", "/api/auth/me", PERSON, 200, null, (w, a) -> () -> RouteTable.request("GET", "/api/auth/me")));
        // Everyone renames themself; the clinic's name, which only the doctor changes, is in OwnProfileIntegrationTest.
        // The new name keeps the mark, so the lists that show the staff still show the clinic's own words.
        routes.add(account("PATCH", "/api/auth/me", OWN_ACCOUNT, 200, null,
                (w, a) -> () -> w.json(patch("/api/auth/me"), Map.of("name", MARK + " renamed"))));
        // Remembering a device and coming back on it (D106); without the cookie nobody comes back.
        routes.add(account("POST", "/api/auth/remember", PERSON, 204, null,
                (w, a) -> () -> w.json(post("/api/auth/remember"), Map.of("idleMinutes", 15))));
        routes.add(open("DELETE", "/api/auth/remember", PERSON, 204, (w, a) -> () -> RouteTable.request("DELETE", "/api/auth/remember")));
        routes.add(open("POST", "/api/auth/resume", PERSON, 401, (w, a) -> () -> post("/api/auth/resume")));
        // A wrong current password, so the accounts of the test keep their PINs.
        routes.add(account("POST", "/api/auth/password", OWN_ACCOUNT, 400, "INVALID_CURRENT_PASSWORD",
                (w, a) -> () -> w.json(post("/api/auth/password"),
                        Map.of("currentPassword", "00000000", "newPassword", "57204681"))));
        routes.add(account("GET", "/api/auth/photo", OWN_ACCOUNT, 200, null, (w, a) -> {
            if (a != null) w.setPhoto(a);
            return () -> RouteTable.request("GET", "/api/auth/photo");
        }));
        routes.add(account("POST", "/api/auth/photo", OWN_ACCOUNT, 204, null, (w, a) -> () -> {
            var upload = multipart("/api/auth/photo");
            upload.file(RouteWorld.photo());
            return upload;
        }));
        routes.add(account("DELETE", "/api/auth/photo", OWN_ACCOUNT, 204, null, (w, a) -> () -> delete("/api/auth/photo")));
        routes.add(new Route("POST", "/api/auth/license/activate", null, Kind.MEMBER, ACTIVATE, 400,
                "INVALID_ACTIVATION_CODE", DOCTOR, Reach.NONE, false,
                (w, a) -> () -> w.json(post("/api/auth/license/activate"), Map.of("code", "AAAA-BBBB-CCCC"))));
        // The terms and the privacy policy (D103): every member, for their own account, whatever the licence.
        routes.add(account("GET", "/api/legal/pending", LEGAL_OWN, 200, null,
                (w, a) -> () -> RouteTable.request("GET", "/api/legal/pending")));
        // Nothing is published in this test, so no version is the current one: refused, and nothing is recorded.
        routes.add(account("POST", "/api/legal/acceptances", LEGAL_OWN, 409, "LEGAL_VERSION_STALE",
                (w, a) -> () -> w.json(post("/api/legal/acceptances"), Map.of("terms", 1))));

        // ---- Patients and the medical history ----
        routes.add(member("GET", "/api/patients", 200, D_SEC_NUR_ACC, Reach.OWN_DATA, (w, a) -> get_("/api/patients")));
        routes.add(member("POST", "/api/patients", 201, D_SEC, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/patients"), RouteWorld.patientBody("جديد " + MARK))));
        routes.add(member("GET", "/api/patients/{id}", 200, D_SEC_NUR_ACC, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient)));
        routes.add(member("PUT", "/api/patients/{id}", 200, D_SEC, Reach.OBJECT, (w, a) -> {
            long version = w.read("/api/patients/" + w.patient).path("version").asLong();
            var body = new java.util.HashMap<String, Object>(RouteWorld.patientBody("مريض " + MARK));
            body.put("version", version);
            return () -> w.json(put("/api/patients/" + w.patient), body);
        }));
        routes.add(member("GET", "/api/patients/{id}/medical-history", 200, D_SEC_NUR, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/medical-history")));
        routes.add(member("PUT", "/api/patients/{id}/medical-history", 200, D_NUR, Reach.OBJECT, (w, a) -> {
            long version = w.read("/api/patients/" + w.patient + "/medical-history").path("version").asLong();
            return () -> w.json(put("/api/patients/" + w.patient + "/medical-history"),
                    Map.of("conditions", List.of("DIABETES"), "details", MARK + " history", "version", version));
        }));

        // ---- Appointments ----
        routes.add(member("GET", "/api/appointments", 200, D_SEC_NUR_ACC, Reach.OWN_DATA,
                (w, a) -> get_("/api/appointments?date=" + w.day)));
        routes.add(member("POST", "/api/appointments", 201, D_SEC, Reach.OBJECT, (w, a) -> {
            String key = UUID.randomUUID().toString();
            String at = Instant.now().plus(3, ChronoUnit.DAYS).toString();
            return () -> {
                var booking = w.json(post("/api/appointments"), Map.of("patientId", w.patient, "arrivalAt", at));
                booking.header("Idempotency-Key", key);
                return booking;
            };
        }));
        routes.add(member("GET", "/api/appointments/reasons", 200, D_SEC_NUR_ACC, Reach.OWN_DATA,
                (w, a) -> get_("/api/appointments/reasons")));
        routes.add(member("GET", "/api/appointments/{id}", 200, D_SEC_NUR_ACC, Reach.OBJECT,
                (w, a) -> get_("/api/appointments/" + w.appointment)));
        routes.add(member("GET", "/api/patients/{id}/appointments", 200, D_SEC_NUR_ACC, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/appointments")));
        routes.add(member("PUT", "/api/appointments/{id}/schedule", 200, D_SEC, Reach.OBJECT, (w, a) -> {
            String booked = w.book();
            String at = Instant.now().plus(4, ChronoUnit.DAYS).toString();
            return () -> w.json(put("/api/appointments/" + booked + "/schedule"), Map.of("arrivalAt", at, "version", 0));
        }));
        routes.add(member("PATCH", "/api/appointments/{id}/status", 200, D_SEC, Reach.OBJECT, (w, a) -> {
            String booked = w.book();
            return () -> w.json(patch("/api/appointments/" + booked + "/status"), Map.of("status", "CANCELLED", "version", 0));
        }));

        // ---- Files, visits, teeth ----
        routes.add(member("POST", "/api/patients/{id}/attachments", 201, D_NUR, Reach.OBJECT, (w, a) -> () -> {
            var upload = multipart("/api/patients/" + w.patient + "/attachments");
            upload.file(new MockMultipartFile("file", "x.pdf", "application/pdf",
                    RouteWorld.PDF.getBytes(StandardCharsets.US_ASCII)));
            return upload;
        }));
        routes.add(member("GET", "/api/patients/{id}/attachments", 200, D_SEC_NUR, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/attachments")));
        routes.add(member("GET", "/api/patients/{id}/attachments/{attachmentId}", 200, D_SEC_NUR, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/attachments/" + w.attachment)));
        routes.add(member("POST", "/api/patients/{id}/visits", 201, D_NUR, Reach.OBJECT,
                (w, a) -> () -> w.json(post("/api/patients/" + w.patient + "/visits"),
                        Map.of("occurredAt", Instant.now().minusSeconds(60).toString(), "notes", MARK + " visit"))));
        routes.add(member("GET", "/api/patients/{id}/visits", 200, D_SEC_NUR, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/visits")));
        routes.add(member("GET", "/api/patients/{id}/tooth-chart", 200, D_SEC_NUR, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/tooth-chart")));
        routes.add(member("PUT", "/api/patients/{id}/tooth-chart/{tooth}", 200, D_NUR, Reach.OBJECT, (w, a) -> {
            long version = 0;
            for (JsonNode tooth : w.read("/api/patients/" + w.patient + "/tooth-chart").path("teeth")) {
                if (tooth.path("tooth").asString().equals("46")) version = tooth.path("version").asLong();
            }
            long current = version;
            return () -> w.json(put("/api/patients/" + w.patient + "/tooth-chart/46"),
                    Map.of("state", "FILLED", "surfaces", List.of(), "version", current));
        }));
        routes.add(member("GET", "/api/patients/{id}/tooth-chart/{tooth}/history", 200, D_SEC_NUR, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/tooth-chart/36/history")));

        // ---- Diagnosis and treatment plan ----
        routes.add(member("GET", "/api/diagnosis/templates", 200, D_SEC_NUR, Reach.NO_RECORD,
                (w, a) -> get_("/api/diagnosis/templates")));
        routes.add(member("GET", "/api/patients/{id}/diagnosis-forms", 200, D_SEC_NUR, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/diagnosis-forms")));
        routes.add(member("GET", "/api/patients/{id}/diagnosis-forms/{formId}", 200, D_SEC_NUR, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/diagnosis-forms/" + w.form)));
        routes.add(member("PUT", "/api/patients/{id}/diagnosis-forms/{formId}", 200, D_NUR, Reach.OBJECT, (w, a) -> {
            String form = UUID.randomUUID().toString();
            return () -> w.json(put("/api/patients/" + w.patient + "/diagnosis-forms/" + form),
                    Map.of("templateId", DENTAL, "answers", Map.of("chiefComplaint", MARK + " new"),
                            "version", 0, "complete", false));
        }));
        routes.add(member("GET", "/api/patients/{id}/treatment-plan", 200, D_SEC_NUR, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/treatment-plan")));
        routes.add(member("PUT", "/api/patients/{id}/treatment-plan/items/{itemId}", 200, D_NUR, Reach.OBJECT, (w, a) -> {
            String item = UUID.randomUUID().toString();
            return () -> w.json(put("/api/patients/" + w.patient + "/treatment-plan/items/" + item),
                    Map.of("description", MARK + " item", "status", "PROPOSED", "sortOrder", 1, "version", 0));
        }));

        // ---- Prescriptions ----
        routes.add(member("POST", "/api/patients/{id}/prescriptions", 201, DOCTOR, Reach.OBJECT, (w, a) -> {
            String key = UUID.randomUUID().toString();
            return () -> {
                var issue = w.json(post("/api/patients/" + w.patient + "/prescriptions"),
                        Map.of("lines", List.of(Map.of("medicine", MARK + " medicine"))));
                issue.header("Idempotency-Key", key);
                return issue;
            };
        }));
        routes.add(member("GET", "/api/patients/{id}/prescriptions", 200, D_NUR, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/prescriptions")));
        routes.add(member("POST", "/api/patients/{id}/prescriptions/check", 200, DOCTOR, Reach.OBJECT,
                (w, a) -> () -> w.json(post("/api/patients/" + w.patient + "/prescriptions/check"),
                        Map.of("lines", List.of(Map.of("medicine", "Amoxicillin"))))));
        routes.add(member("GET", "/api/patients/{id}/prescriptions/{prescriptionId}", 200, D_NUR, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/prescriptions/" + w.prescription)));
        routes.add(member("POST", "/api/patients/{id}/prescriptions/{prescriptionId}/cancel", 200, DOCTOR, Reach.OBJECT,
                (w, a) -> {
                    String issued = w.prescribe();
                    return () -> w.json(post("/api/patients/" + w.patient + "/prescriptions/" + issued + "/cancel"),
                            Map.of("reason", MARK + " reason"));
                }));
        routes.add(member("POST", "/api/phones", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/phones"), Map.of("deviceId", UUID.randomUUID().toString()))));
        routes.add(member("GET", "/api/prescriptions/medicines", 200, DOCTOR, Reach.OWN_DATA,
                (w, a) -> get_("/api/prescriptions/medicines")));

        // ---- The clinic's own list entries (D99) ----
        routes.add(member("GET", "/api/clinic-lists/procedures", 200, D_NUR, Reach.OWN_DATA,
                (w, a) -> get_("/api/clinic-lists/procedures")));
        routes.add(member("POST", "/api/clinic-lists/procedures", 200, D_NUR, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/clinic-lists/procedures"), Map.of("name", MARK + " item"))));
        routes.add(member("DELETE", "/api/clinic-lists/procedures", 200, D_NUR, Reach.NONE,
                (w, a) -> () -> delete("/api/clinic-lists/procedures").param("name", MARK + " item")));
        routes.add(member("GET", "/api/clinic-lists/diseases", 200, D_NUR, Reach.OWN_DATA,
                (w, a) -> get_("/api/clinic-lists/diseases")));
        routes.add(member("POST", "/api/clinic-lists/diseases", 200, D_NUR, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/clinic-lists/diseases"), Map.of("name", MARK + " item"))));
        routes.add(member("PUT", "/api/clinic-lists/diseases/settings", 200, D_NUR, Reach.NONE, (w, a) -> () ->
                w.json(put("/api/clinic-lists/diseases/settings"), Map.of("name", MARK + " item", "level", "HIGH"))));
        routes.add(member("DELETE", "/api/clinic-lists/diseases", 200, D_NUR, Reach.NONE,
                (w, a) -> () -> delete("/api/clinic-lists/diseases").param("name", MARK + " item")));
        routes.add(member("GET", "/api/clinic-lists/allergies", 200, D_NUR, Reach.OWN_DATA,
                (w, a) -> get_("/api/clinic-lists/allergies")));
        routes.add(member("POST", "/api/clinic-lists/allergies", 200, D_NUR, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/clinic-lists/allergies"), Map.of("name", MARK + " item"))));
        routes.add(member("PUT", "/api/clinic-lists/allergies/settings", 200, D_NUR, Reach.NONE, (w, a) -> () ->
                w.json(put("/api/clinic-lists/allergies/settings"), Map.of("name", MARK + " item", "level", "HIGH"))));
        routes.add(member("DELETE", "/api/clinic-lists/allergies", 200, D_NUR, Reach.NONE,
                (w, a) -> () -> delete("/api/clinic-lists/allergies").param("name", MARK + " item")));
        // The patient and booking forms' lists: whoever registers and books, so the secretary and not the nurse.
        routes.add(member("GET", "/api/clinic-lists/areas", 200, D_SEC, Reach.OWN_DATA,
                (w, a) -> get_("/api/clinic-lists/areas")));
        routes.add(member("POST", "/api/clinic-lists/areas", 200, D_SEC, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/clinic-lists/areas"), Map.of("name", MARK + " item"))));
        routes.add(member("DELETE", "/api/clinic-lists/areas", 200, D_SEC, Reach.NONE,
                (w, a) -> () -> delete("/api/clinic-lists/areas").param("name", MARK + " item")));
        routes.add(member("GET", "/api/clinic-lists/occupations", 200, D_SEC, Reach.OWN_DATA,
                (w, a) -> get_("/api/clinic-lists/occupations")));
        routes.add(member("POST", "/api/clinic-lists/occupations", 200, D_SEC, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/clinic-lists/occupations"), Map.of("name", MARK + " item"))));
        routes.add(member("DELETE", "/api/clinic-lists/occupations", 200, D_SEC, Reach.NONE,
                (w, a) -> () -> delete("/api/clinic-lists/occupations").param("name", MARK + " item")));
        routes.add(member("GET", "/api/clinic-lists/visit-reasons", 200, D_SEC, Reach.OWN_DATA,
                (w, a) -> get_("/api/clinic-lists/visit-reasons")));
        routes.add(member("POST", "/api/clinic-lists/visit-reasons", 200, D_SEC, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/clinic-lists/visit-reasons"), Map.of("name", MARK + " item"))));
        routes.add(member("DELETE", "/api/clinic-lists/visit-reasons", 200, D_SEC, Reach.NONE,
                (w, a) -> () -> delete("/api/clinic-lists/visit-reasons").param("name", MARK + " item")));
        // The prescription form's lists.
        routes.add(member("GET", "/api/clinic-lists/medicines", 200, DOCTOR, Reach.OWN_DATA,
                (w, a) -> get_("/api/clinic-lists/medicines")));
        routes.add(member("POST", "/api/clinic-lists/medicines", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/clinic-lists/medicines"), Map.of("name", MARK + " item"))));
        routes.add(member("DELETE", "/api/clinic-lists/medicines", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> delete("/api/clinic-lists/medicines").param("name", MARK + " item")));
        routes.add(member("GET", "/api/clinic-lists/doses", 200, DOCTOR, Reach.OWN_DATA,
                (w, a) -> get_("/api/clinic-lists/doses")));
        routes.add(member("POST", "/api/clinic-lists/doses", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/clinic-lists/doses"), Map.of("name", MARK + " item"))));
        routes.add(member("DELETE", "/api/clinic-lists/doses", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> delete("/api/clinic-lists/doses").param("name", MARK + " item")));
        routes.add(member("GET", "/api/clinic-lists/frequencies", 200, DOCTOR, Reach.OWN_DATA,
                (w, a) -> get_("/api/clinic-lists/frequencies")));
        routes.add(member("POST", "/api/clinic-lists/frequencies", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/clinic-lists/frequencies"), Map.of("name", MARK + " item"))));
        routes.add(member("DELETE", "/api/clinic-lists/frequencies", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> delete("/api/clinic-lists/frequencies").param("name", MARK + " item")));
        routes.add(member("GET", "/api/clinic-lists/durations", 200, DOCTOR, Reach.OWN_DATA,
                (w, a) -> get_("/api/clinic-lists/durations")));
        routes.add(member("POST", "/api/clinic-lists/durations", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/clinic-lists/durations"), Map.of("name", MARK + " item"))));
        routes.add(member("DELETE", "/api/clinic-lists/durations", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> delete("/api/clinic-lists/durations").param("name", MARK + " item")));

        // ---- Money (D33: never a secretary) ----
        routes.add(member("POST", "/api/patients/{id}/refunds", 201, DOCTOR, Reach.OBJECT, (w, a) -> {
            String key = UUID.randomUUID().toString();
            return () -> {
                var call = w.json(post("/api/patients/" + w.patient + "/refunds"), Map.of(
                        "amount", "1", "currency", "USD", "reason", MARK + " reason"));
                call.header("Idempotency-Key", key);
                return call;
            };
        }));
        routes.add(member("GET", "/api/finance/balances", 200, D_ACC, Reach.OWN_DATA,
                (w, a) -> get_("/api/finance/balances")));
        routes.add(member("POST", "/api/patients/{id}/payments", 201, D_ACC, Reach.OBJECT, (w, a) -> money(w, "payments")));
        routes.add(member("POST", "/api/patients/{id}/charges", 201, D_ACC, Reach.OBJECT, (w, a) -> money(w, "charges")));
        routes.add(member("GET", "/api/patients/{id}/ledger", 200, D_ACC, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/ledger")));
        routes.add(member("POST", "/api/patients/{id}/ledger/{entryId}/reversal", 201, D_ACC, Reach.OBJECT, (w, a) -> {
            String paid = w.pay();
            return () -> post("/api/patients/" + w.patient + "/ledger/" + paid + "/reversal");
        }));
        routes.add(member("GET", "/api/patients/{id}/balance", 200, D_ACC, Reach.OBJECT,
                (w, a) -> get_("/api/patients/" + w.patient + "/balance")));
        routes.add(member("GET", "/api/statistics/activity", 200, D_SEC_ACC, Reach.OWN_DATA,
                (w, a) -> get_("/api/statistics/activity?from=" + w.day.minusDays(1) + "&to=" + w.day)));

        routes.add(member("GET", "/api/finance/payments", 200, D_ACC, Reach.OWN_DATA,
                (w, a) -> get_("/api/finance/payments?from=" + w.day.minusDays(1) + "&to=" + w.day)));

        // ---- Expenses (D107: the doctor, and whoever the doctor grants; in no template) ----
        routes.add(member("GET", "/api/expenses", 200, DOCTOR, Reach.OWN_DATA,
                (w, a) -> get_("/api/expenses?from=" + w.day.minusDays(1) + "&to=" + w.day)));
        routes.add(member("GET", "/api/expenses/summary", 200, DOCTOR, Reach.OWN_DATA,
                (w, a) -> get_("/api/expenses/summary?from=" + w.day.minusDays(1) + "&to=" + w.day)));
        routes.add(member("POST", "/api/expenses", 201, DOCTOR, Reach.NONE,
                (w, a) -> expense(w, "/api/expenses")));
        routes.add(member("POST", "/api/expenses/{id}/correction", 201, DOCTOR, Reach.OBJECT, (w, a) ->
                expense(w, "/api/expenses/" + w.spend("5") + "/correction")));
        routes.add(member("POST", "/api/expenses/{id}/cancel", 200, DOCTOR, Reach.OBJECT, (w, a) -> {
            String spent = w.spend("5");
            return () -> post("/api/expenses/" + spent + "/cancel");
        }));
        routes.add(member("GET", "/api/expenses/categories", 200, DOCTOR, Reach.OWN_DATA,
                (w, a) -> get_("/api/expenses/categories")));
        routes.add(member("POST", "/api/expenses/categories", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> w.json(post("/api/expenses/categories"), Map.of("name", MARK + " item"))));
        routes.add(member("DELETE", "/api/expenses/categories", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> delete("/api/expenses/categories").param("name", MARK + " item")));

        // ---- Price list (D109: financial data, so the finance keys open it) ----
        // The world saved one list, so its version is 1; the same list sent again changes nothing.
        routes.add(member("GET", "/api/price-list", 200, D_ACC, Reach.OWN_DATA, (w, a) -> get_("/api/price-list")));
        routes.add(member("PUT", "/api/price-list", 200, D_ACC, Reach.NONE,
                (w, a) -> () -> w.json(put("/api/price-list"), Map.of("currency", "USD", "version", 1,
                        "items", List.of(Map.of("name", MARK + " item", "price", "5"))))));

        // ---- Letterhead (D112: printed for patients, so every member reads it; only the clinic's doctor changes it) ----
        // The world saved these very words, so sending them again changes nothing.
        routes.add(member("GET", "/api/letterhead", 200, ALL, Reach.OWN_DATA, (w, a) -> get_("/api/letterhead")));
        routes.add(member("PUT", "/api/letterhead", 200, DOCTOR, Reach.NONE,
                (w, a) -> () -> w.json(put("/api/letterhead"), RouteWorld.letterhead())));
        routes.add(member("GET", "/api/letterhead/logo", 200, ALL, Reach.OBJECT, (w, a) -> {
            w.setLogo();
            return get_("/api/letterhead/logo");
        }));
        routes.add(member("POST", "/api/letterhead/logo", 200, DOCTOR, Reach.NONE, (w, a) -> () -> {
            var upload = multipart("/api/letterhead/logo");
            upload.file(RouteWorld.photo());
            return upload;
        }));
        routes.add(member("DELETE", "/api/letterhead/logo", 204, DOCTOR, Reach.NONE,
                (w, a) -> () -> delete("/api/letterhead/logo")));

        // ---- Assistant (switched off in this test: a permitted draft answers 503) ----
        routes.add(member("GET", "/api/assistant/capabilities", 200, D_SEC_NUR, Reach.NO_RECORD,
                (w, a) -> get_("/api/assistant/capabilities")));
        routes.add(new Route("POST", "/api/assistant/drafts", null, Kind.MEMBER, null, 503, "ASSISTANT_UNAVAILABLE",
                D_SEC_NUR, Reach.NONE, false, (w, a) -> () -> w.json(post("/api/assistant/drafts"), Map.of(
                        "requestId", UUID.randomUUID().toString(), "transcript", "مرحبا",
                        "context", Map.of("screen", "TODAY")))));
        routes.add(new Route("POST", "/api/assistant/drafts/audio", null, Kind.MEMBER, null, 503, "ASSISTANT_UNAVAILABLE",
                D_SEC_NUR, Reach.NONE, false, (w, a) -> () -> {
                    var audio = multipart("/api/assistant/drafts/audio");
                    audio.file(new MockMultipartFile("audio", "a.wav", "audio/wav", new byte[] {'R', 'I', 'F', 'F'}));
                    audio.file(new MockMultipartFile("request", "", "application/json", w.json.writeValueAsBytes(
                            Map.of("requestId", UUID.randomUUID().toString(), "context", Map.of("screen", "TODAY")))));
                    return audio;
                }));
        routes.add(member("POST", "/api/assistant/answers", 200, D_SEC_NUR, Reach.OBJECT,
                (w, a) -> () -> w.json(post("/api/assistant/answers"), Map.of("requestId", UUID.randomUUID().toString(),
                        "patientId", w.patient, "question", Map.of("metric", "PATIENT_BALANCE")))));

        // ---- Staff and audit (the clinic's doctor only) ----
        routes.add(member("GET", "/api/staff/templates", 200, DOCTOR, Reach.NO_RECORD, (w, a) -> get_("/api/staff/templates")));
        routes.add(member("GET", "/api/staff", 200, DOCTOR, Reach.OWN_DATA, (w, a) -> get_("/api/staff")));
        routes.add(member("POST", "/api/staff", 201, DOCTOR, Reach.NONE, (w, a) -> {
            String phone = w.phone();
            return () -> w.json(post("/api/staff"), Map.of("name", "موظفة " + MARK, "phone", phone, "pin", "57204681",
                    "template", "SECRETARY"));
        }));
        routes.add(member("PATCH", "/api/staff/{id}", 200, DOCTOR, Reach.OBJECT,
                (w, a) -> () -> w.json(patch("/api/staff/" + w.member), Map.of("jobTitle", MARK + " title"))));
        routes.add(member("POST", "/api/staff/{id}/password", 204, DOCTOR, Reach.OBJECT,
                (w, a) -> () -> w.json(post("/api/staff/" + w.member + "/password"), Map.of("pin", "57204681"))));
        routes.add(member("GET", "/api/audit", 200, DOCTOR, Reach.OWN_DATA, (w, a) -> get_("/api/audit")));

        // ---- Sync: one row per kind of data, and the change feed, which filters by kind instead of refusing ----
        routes.add(snapshot("PATIENT", D_SEC_NUR_ACC));
        routes.add(snapshot("APPOINTMENT", D_SEC_NUR_ACC));
        routes.add(snapshot("MEDICAL_HISTORY", D_SEC_NUR));
        routes.add(snapshot("VISIT", D_SEC_NUR));
        routes.add(snapshot("LEDGER_ENTRY", D_ACC));
        routes.add(snapshot("TOOTH_CHART", D_SEC_NUR));
        routes.add(snapshot("DIAGNOSIS_FORM", D_SEC_NUR));
        routes.add(snapshot("PRESCRIPTION", D_NUR));
        routes.add(snapshot("TREATMENT_PLAN", D_SEC_NUR));
        routes.add(snapshot("EXPENSE", DOCTOR));
        routes.add(snapshot("EXPENSE_CATEGORY", DOCTOR));
        routes.add(snapshot("CLINIC_LIST", D_SEC_NUR));
        routes.add(snapshot("PRICE_LIST", D_ACC));
        routes.add(snapshot("LETTERHEAD", ALL));
        routes.add(member("GET", "/api/sync/changes", 200, ALL, Reach.OWN_DATA, (w, a) -> get_("/api/sync/changes")));

        // ---- The owner's routes ----
        routes.add(new Route("POST", "/admin/api/auth/login", null, Kind.ADMIN_LOGIN, OWNER, 401, "INVALID_CREDENTIALS",
                Set.of(), Reach.NONE, false, (w, a) -> () -> w.json(post("/admin/api/auth/login"),
                        Map.of("username", "nobody", "password", "not-the-password-1"))));
        // Signing in with a trusted phone (D92): a phone nobody enrolled gets a challenge like any other, and no session.
        routes.add(new Route("POST", "/admin/api/auth/device/challenge", null, Kind.ADMIN_LOGIN, OWNER, 200, null,
                Set.of(), Reach.NONE, false, (w, a) -> {
            String phone = UUID.randomUUID().toString();
            return () -> w.json(post("/admin/api/auth/device/challenge"), Map.of("deviceId", phone));
        }));
        routes.add(new Route("POST", "/admin/api/auth/device/login", null, Kind.ADMIN_LOGIN, OWNER, 401, "DEVICE_PROOF_REFUSED",
                Set.of(), Reach.NONE, false, (w, a) -> {
            String phone = UUID.randomUUID().toString();
            return () -> w.json(post("/admin/api/auth/device/login"),
                    Map.of("deviceId", phone, "challenge", "A".repeat(43), "signature", "AAAA"));
        }));
        String id = "00000000-0000-4000-8000-000000000001";
        for (String[] route : new String[][] {
                {"POST", "/admin/api/auth/mfa"}, {"POST", "/admin/api/auth/enrol/start"},
                {"POST", "/admin/api/auth/enrol/confirm"}, {"POST", "/admin/api/auth/step-up"},
                {"POST", "/admin/api/auth/password"}, {"POST", "/admin/api/auth/recovery-codes"},
                {"POST", "/admin/api/auth/logout"}, {"GET", "/admin/api/me"}, {"GET", "/admin/api/audit"},
                {"GET", "/admin/api/settings"}, {"PUT", "/admin/api/settings"}, {"GET", "/admin/api/plans"},
                {"POST", "/admin/api/plans"}, {"PUT", "/admin/api/plans/{id}"},
                {"POST", "/admin/api/clinics/{id}/activation"}, {"POST", "/admin/api/clinics/{id}/activation-codes"},
                {"DELETE", "/admin/api/clinics/{id}/activation-codes/{codeId}"}, {"POST", "/admin/api/payments/{id}/void"},
                {"GET", "/admin/api/clinics"}, {"GET", "/admin/api/clinics/{id}"}, {"POST", "/admin/api/clinics"},
                {"PUT", "/admin/api/clinics/{id}/license"}, {"POST", "/admin/api/clinics/{id}/extension"},
                {"PUT", "/admin/api/clinics/{id}/doctor-pin"}, {"GET", "/admin/api/dashboard"},
                {"GET", "/admin/api/payments"}, {"GET", "/admin/api/releases"}, {"POST", "/admin/api/releases"},
                {"POST", "/admin/api/releases/{app}/{build}/publish"}, {"POST", "/admin/api/releases/{app}/{build}/pause"},
                {"POST", "/admin/api/releases/{app}/{build}/resume"}, {"POST", "/admin/api/releases/{app}/{build}/revoke"},
                {"PUT", "/admin/api/releases/{app}/{build}/requirement"}, {"GET", "/admin/api/policy/{app}"},
                {"PUT", "/admin/api/policy/{app}"}, {"GET", "/admin/api/legal"}, {"PUT", "/admin/api/legal/{kind}"},
                {"POST", "/admin/api/auth/password/initial"}, {"POST", "/admin/api/auth/device/step-up"},
                {"GET", "/admin/api/devices"}, {"POST", "/admin/api/devices"}, {"DELETE", "/admin/api/devices/{id}"},
                {"GET", "/admin/api/admins"}, {"POST", "/admin/api/admins"}, {"POST", "/admin/api/admins/{id}/disable"},
                {"POST", "/admin/api/admins/{id}/enable"}, {"GET", "/admin/api/app-update"}}) {
            String url = route[1].replace("{id}", id).replace("{codeId}", id).replace("{app}", "DOCTOR").replace("{build}", "1")
                    .replace("{kind}", "terms");
            routes.add(new Route(route[0], route[1], null, Kind.ADMIN, OWNER, 401, "AUTHENTICATION_REQUIRED", Set.of(),
                    Reach.NONE, false, (w, a) -> () -> w.json(RouteTable.request(route[0], url), Map.of())));
        }
        return List.copyOf(routes);
    }

    // ---- Row shapes ----

    private static Route open(String method, String path, String exemption, int status, Fixture fixture) {
        return new Route(method, path, null, Kind.PUBLIC, exemption, status, null, ALL, Reach.NONE, false, fixture);
    }

    /** A route of the caller's own account: every member, whatever permissions, and whatever the licence. */
    private static Route account(String method, String path, String exemption, int status, String code, Fixture fixture) {
        return new Route(method, path, null, Kind.MEMBER, exemption, status, code, ALL, Reach.NONE, false, fixture);
    }

    /** A clinic route: the licence applies. */
    private static Route member(String method, String path, int status, Set<Who> allowed, Reach reach, Fixture fixture) {
        return new Route(method, path, null, Kind.MEMBER, null, status, null, allowed, reach, false, fixture);
    }

    private static Route snapshot(String kind, Set<Who> allowed) {
        return new Route("GET", "/api/sync/snapshot", kind, Kind.MEMBER, null, 200, null, allowed, Reach.OWN_DATA, false,
                (w, a) -> get_("/api/sync/snapshot?kind=" + kind));
    }

    // ---- Calls ----

    private static AbstractMockHttpServletRequestBuilder<?> request(String method, String url) {
        return org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                .request(org.springframework.http.HttpMethod.valueOf(method), java.net.URI.create(url));
    }

    private static Supplier<AbstractMockHttpServletRequestBuilder<?>> get_(String url) {
        return () -> request("GET", url);
    }

    private static Supplier<AbstractMockHttpServletRequestBuilder<?>> expense(RouteWorld world, String url) {
        String key = UUID.randomUUID().toString();
        return () -> {
            var call = world.json(post(url), Map.of("amount", "10", "currency", "USD", "category", "إيجار"));
            call.header("Idempotency-Key", key);
            return call;
        };
    }

    private static Supplier<AbstractMockHttpServletRequestBuilder<?>> money(RouteWorld world, String kind) {
        String key = UUID.randomUUID().toString();
        return () -> {
            var call = world.json(post("/api/patients/" + world.patient + "/" + kind), Map.of("amount", "10", "currency", "USD"));
            call.header("Idempotency-Key", key);
            return call;
        };
    }
}
