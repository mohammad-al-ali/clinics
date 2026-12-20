package com.clinics.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.time.ZoneOffset;
import java.util.ArrayList;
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
import com.clinics.TestAccounts;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * The owner's overview (D81) on real MySQL: clinics counted by what applies now, the ones that end soon with their
 * days left, and revenue summed per currency by the owner's calendar month and by plan, from the recorded activations.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false",
        "clinics.admin.bootstrap-username=Owner", "clinics.admin.bootstrap-password=Synthetic-test-only-123!",
        "clinics.admin.secret-key=MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY="})
@AutoConfigureMockMvc
class AdminDashboardIntegrationTest {
    private static final String PASSWORD = "Synthetic-test-only-123!";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired AdminBootstrap bootstrap;
    @Autowired SecretBox box;

    private int address;
    private int seed;
    private String token;

    @BeforeEach
    void freshDatabaseAndASignedInAdministrator() throws Exception {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("sync_log", "login_throttle", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts", "subscription_plan", "admin_session", "admin_recovery_code", "admin_audit", "admin_user")) {
            jdbc.update("DELETE FROM " + table);
        }
        jdbc.update("UPDATE admin_audit_head SET hash = ?", "0".repeat(64));
        jdbc.update("UPDATE platform_settings SET trial_days = 14, support_whatsapp = '+963935200536', expired_read_only_days = 30");
        bootstrap.run(null);

        String enrolling = login().path("token").asString();
        expect(200, authed(post("/admin/api/auth/enrol/start"), enrolling));
        byte[] secret = box.open(jdbc.queryForObject("SELECT totp_pending FROM admin_user", byte[].class));
        long step = Totp.stepAt(Instant.now());
        expect(200, code("/admin/api/auth/enrol/confirm", enrolling, secret, step));
        token = body(expect(200, code("/admin/api/auth/mfa", login().path("token").asString(), secret, step + 1)))
                .path("token").asString();
    }

    @Test
    void theOverviewCountsClinicsByWhatAppliesNowListsTheOnesEndingSoonAndSumsRevenuePerCurrency() throws Exception {
        String endingTrial = register("تجربة تنتهي قريبًا");
        String endingPaid = register("اشتراك ينتهي قريبًا");
        String renewedLastMonth = register("دفع الشهر الماضي");
        String yearlyClinic = register("سنوي بالليرة");
        String suspended = register("موقوفة");
        String lapsed = register("تجربة انتهت");
        String monthly = plan("شهري", 30, "25", "USD");
        String yearly = plan("سنوي", 365, "2000000", "SYP");

        expect(200, admin(post("/admin/api/clinics/" + endingPaid + "/activation"), Map.of("planId", monthly)));
        expect(200, admin(post("/admin/api/clinics/" + renewedLastMonth + "/activation"), Map.of("planId", monthly, "amount", "20")));
        expect(200, admin(post("/admin/api/clinics/" + yearlyClinic + "/activation"), Map.of("planId", yearly)));
        expect(200, admin(put("/admin/api/clinics/" + suspended + "/license"), Map.of("status", "SUSPENDED")));
        jdbc.update("UPDATE clinic_license SET trial_ends_at = UTC_TIMESTAMP(6) - INTERVAL 1 MINUTE WHERE clinic_id = ?", lapsed);
        jdbc.update("UPDATE clinic_license SET trial_ends_at = UTC_TIMESTAMP(6) + INTERVAL 71 HOUR WHERE clinic_id = ?", endingTrial);
        jdbc.update("UPDATE clinic_license SET valid_until = UTC_TIMESTAMP(6) + INTERVAL 119 HOUR WHERE clinic_id = ?", endingPaid);

        // The owner's months are Damascus months. A payment one minute into this month there is still last month
        // in UTC, and it belongs to this month; one a minute before belongs to last month.
        Instant monthStart = YearMonth.now(AdminDashboard.OWNER_ZONE).atDay(1).atStartOfDay(AdminDashboard.OWNER_ZONE).toInstant();
        jdbc.update("UPDATE subscription_payment SET created_at = ? WHERE clinic_id = ?",
                LocalDateTime.ofInstant(monthStart.plusSeconds(60), ZoneOffset.UTC), yearlyClinic);
        jdbc.update("UPDATE subscription_payment SET created_at = ? WHERE clinic_id = ?",
                LocalDateTime.ofInstant(monthStart.minusSeconds(60), ZoneOffset.UTC), renewedLastMonth);

        JsonNode dashboard = body(expect(200, authed(get("/admin/api/dashboard").param("endingWithinDays", "7"), token)));

        JsonNode clinics = dashboard.path("clinics");
        assertThat(clinics.path("total").asInt()).isEqualTo(6);
        assertThat(clinics.path("trial").asInt()).isEqualTo(1);
        assertThat(clinics.path("active").asInt()).isEqualTo(3);
        assertThat(clinics.path("expired").asInt()).as("a trial past its date counts as expired").isEqualTo(1);
        assertThat(clinics.path("suspended").asInt()).isEqualTo(1);
        assertThat(clinics.path("revoked").asInt()).isZero();
        assertThat(clinics.path("newLast30Days").asInt()).isEqualTo(6);
        assertThat(clinics.path("activeAccounts").asInt()).as("accounts of clinics that may work").isEqualTo(4);

        // Soonest first, with whole days left rounded up; the ones further out, stopped, or ended are not listed.
        JsonNode ending = dashboard.path("endingSoon");
        assertThat(ending).hasSize(2);
        assertThat(ending.get(0).path("clinicId").asString()).isEqualTo(endingTrial);
        assertThat(ending.get(0).path("status").asString()).isEqualTo("TRIAL");
        assertThat(ending.get(0).path("daysLeft").asInt()).isEqualTo(3);
        assertThat(ending.get(1).path("clinicId").asString()).isEqualTo(endingPaid);
        assertThat(ending.get(1).path("daysLeft").asInt()).isEqualTo(5);
        assertThat(ending.get(1).path("name").asString()).isEqualTo("اشتراك ينتهي قريبًا");
        assertThat(body(expect(200, authed(get("/admin/api/dashboard").param("endingWithinDays", "400"), token)))
                .path("endingSoon")).as("every usable clinic with an end date").hasSize(4);

        // Revenue: per currency, never converted.
        JsonNode revenue = dashboard.path("revenue");
        assertThat(money(revenue.path("thisMonth"))).containsExactlyInAnyOrder("USD 25.00 x1", "SYP 2000000.00 x1");
        assertThat(money(revenue.path("lastMonth"))).containsExactly("USD 20.00 x1");
        assertThat(money(revenue.path("allTime"))).containsExactlyInAnyOrder("USD 45.00 x2", "SYP 2000000.00 x1");
        assertThat(revenue.path("months")).hasSize(12);
        assertThat(revenue.path("months").get(11).path("month").asString()).isEqualTo(YearMonth.now(AdminDashboard.OWNER_ZONE).toString());
        assertThat(money(revenue.path("months").get(11).path("totals"))).hasSize(2);
        assertThat(money(revenue.path("months").get(10).path("totals"))).containsExactly("USD 20.00 x1");
        assertThat(revenue.path("months").get(0).path("totals")).isEmpty();
        var byPlan = new ArrayList<String>();
        revenue.path("byPlan").forEach(row -> byPlan.add(row.path("planName").asString() + " " + row.path("currency").asString() + " "
                + row.path("amount").decimalValue().setScale(2) + " x" + row.path("payments").asLong()));
        assertThat(byPlan).containsExactlyInAnyOrder("شهري USD 45.00 x2", "سنوي SYP 2000000.00 x1");

        // Each clinic in the list says how long it has left.
        JsonNode list = body(expect(200, authed(get("/admin/api/clinics"), token)));
        for (JsonNode clinic : list) {
            String id = clinic.path("id").asString();
            if (id.equals(endingTrial)) assertThat(clinic.path("daysLeft").asInt()).isEqualTo(3);
            if (id.equals(yearlyClinic)) assertThat(clinic.path("daysLeft").asInt()).isEqualTo(365);
            if (id.equals(suspended) || id.equals(lapsed)) assertThat(clinic.has("daysLeft")).isFalse();
        }

        // The payments under the totals, newest first, each with its clinic.
        JsonNode payments = body(expect(200, authed(get("/admin/api/payments"), token)));
        assertThat(payments).hasSize(3);
        assertThat(payments.get(0).path("clinicName").asString()).isEqualTo("اشتراك ينتهي قريبًا");
        assertThat(payments.get(2).path("clinicName").asString()).isEqualTo("دفع الشهر الماضي");
        assertThat(payments.get(2).path("payment").path("amount").decimalValue()).isEqualByComparingTo("20");
        assertThat(body(expect(200, authed(get("/admin/api/payments").param("limit", "1"), token)))).hasSize(1);
    }

    @Test
    void anEmptyProductHasAnEmptyOverviewAndOnlyTheAdministratorReadsIt() throws Exception {
        JsonNode dashboard = body(expect(200, authed(get("/admin/api/dashboard"), token)));
        assertThat(dashboard.path("clinics").path("total").asInt()).isZero();
        assertThat(dashboard.path("endingWithinDays").asInt()).isEqualTo(14);
        assertThat(dashboard.path("endingSoon")).isEmpty();
        assertThat(dashboard.path("revenue").path("allTime")).isEmpty();
        assertThat(dashboard.path("revenue").path("months")).hasSize(12);

        register("عيادة");
        MvcResult signedIn = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", lastPhone)
                .param("password", TestAccounts.DOCTOR_PIN)).andReturn();
        MockHttpSession doctor = (MockHttpSession) signedIn.getRequest().getSession(false);
        for (String path : List.of("/admin/api/dashboard", "/admin/api/payments")) {
            assertThat(mvc.perform(get(path)).andReturn().getResponse().getStatus()).isEqualTo(401);
            assertThat(mvc.perform(get(path).session(doctor)).andReturn().getResponse().getStatus()).isEqualTo(401);
        }
    }

    // ---- helpers ----

    private String lastPhone;

    private List<String> money(JsonNode totals) {
        var found = new ArrayList<String>();
        totals.forEach(row -> found.add(row.path("currency").asString() + " " + row.path("amount").decimalValue().setScale(2)
                + " x" + row.path("payments").asLong()));
        return found;
    }

    /** A clinic its doctor registered himself, from an address of its own; returns the clinic id. */
    private String register(String name) throws Exception {
        lastPhone = "09440" + String.format("%05d", 20000 + seed);
        String ip = "10.7.0." + (++seed);
        MvcResult registered = expect(201, post("/api/auth/register").with(csrf()).with(request -> {
            request.setRemoteAddr(ip);
            return request;
        }).contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("phone", lastPhone,
                "password", TestAccounts.DOCTOR_PIN, "clinicName", name, "timezone", "Asia/Damascus", "name", "طبيب"))));
        return body(registered).path("clinic").path("id").asString();
    }

    private String plan(String name, int days, String price, String currency) throws Exception {
        return body(expect(201, admin(post("/admin/api/plans"), Map.of("name", name, "durationDays", days, "price", price,
                "currency", currency)))).path("id").asString();
    }

    private JsonNode login() throws Exception {
        return body(expect(200, jsonBody(post("/admin/api/auth/login"), Map.of("username", "owner", "password", PASSWORD)).with(from())));
    }

    private MockHttpServletRequestBuilder code(String path, String bearer, byte[] secret, long step) {
        return jsonBody(authed(post(path), bearer), Map.of("code", String.format("%06d", Totp.code(secret, step, 6)))).with(from());
    }

    private org.springframework.test.web.servlet.request.RequestPostProcessor from() {
        String ip = "10.76." + (address / 250) + "." + (address++ % 250 + 1);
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
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString(StandardCharsets.UTF_8)).isEqualTo(expected);
        return result;
    }

    private JsonNode body(MvcResult result) throws Exception {
        return json.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }
}
