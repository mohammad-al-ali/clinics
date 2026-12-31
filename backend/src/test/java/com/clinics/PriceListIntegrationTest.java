package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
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
import org.springframework.test.web.servlet.RequestBuilder;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.PermissionTemplate;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/** The price list on real MySQL (D109): exact prices, one per procedure, no lost change, and who may see it. */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class PriceListIntegrationTest {
    private static final String URL = "/api/price-list";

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
        for (String table : List.of("price_list_items", "price_lists", "login_throttle")) {
            jdbc.update("DELETE FROM " + table);
        }
    }

    @Test
    void theListIsReplacedWholeAndARetryChangesNothing() throws Exception {
        Clinic clinic = clinic();
        JsonNode none = read(get(URL).session(clinic.doctor), 200);
        assertThat(none.path("version").asLong()).isZero();
        assertThat(none.path("items")).isEmpty();
        assertThat(none.hasNonNull("currency")).isFalse();

        var first = input(0, "USD", item("حشوة", "25"), item("تاج", "90.5"));
        JsonNode saved = save(clinic.doctor, first, 200);
        assertThat(saved.path("version").asLong()).isEqualTo(1);
        assertThat(price(saved, "حشوة")).isEqualTo("25.00");
        assertThat(price(saved, "تاج")).isEqualTo("90.50");
        assertThat(save(clinic.doctor, first, 200)).as("sent again after a lost answer").isEqualTo(saved);

        assertThat(save(clinic.doctor, input(0, "USD", item("حشوة", "30")), 409).path("code").asString())
                .isEqualTo("STALE_VERSION");
        JsonNode changed = save(clinic.doctor, input(1, "SYP", item("حشوة", "300000")), 200);
        assertThat(changed.path("currency").asString()).isEqualTo("SYP");
        assertThat(changed.path("items")).as("تاج has no price now").hasSize(1);
        assertThat(read(get(URL).session(clinic.doctor), 200)).isEqualTo(changed);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM audit_events WHERE action = 'PRICE_LIST_SAVED' "
                + "AND actor_account_id = (SELECT id FROM accounts WHERE email = ?)", Long.class, clinic.email))
                .as("the retry is not a change").isEqualTo(2);
        assertThat(read(get(URL).session(clinic().doctor), 200).path("items")).as("another clinic's is its own").isEmpty();
    }

    @Test
    void aProcedureHasOneRealPrice() throws Exception {
        Clinic clinic = clinic();
        for (Map<String, Object> bad : List.of(input(0, "USD", item("حشوة", "0")), input(0, "USD", item("حشوة", "-5")),
                input(0, "USD", item("حشوة", "1.234")), input(0, "EUR", item("حشوة", "5")),
                input(0, "USD", item("  ", "5")), input(0, "USD", item("x".repeat(81), "5")),
                input(0, "USD", item("حشوة", "5"), item("حشوه", "6")))) {
            save(clinic.doctor, bad, 400);
        }
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM price_lists", Long.class)).isZero();
    }

    @Test
    void onlyWhoHandlesMoneySeesPrices() throws Exception {
        Clinic clinic = clinic();
        save(clinic.doctor, input(0, "USD", item("حشوة", "25")), 200);
        for (PermissionTemplate template : List.of(PermissionTemplate.SECRETARY, PermissionTemplate.NURSE)) {
            MockHttpSession member = member(clinic, template);
            read(get(URL).session(member), 403);
            save(member, input(1, "USD", item("حشوة", "1")), 403);
        }
        assertThat(price(read(get(URL).session(member(clinic, PermissionTemplate.ACCOUNTANT)), 200), "حشوة"))
                .isEqualTo("25.00");
    }

    // ---- Helpers ----

    private static Map<String, Object> item(String name, String price) {
        return Map.of("name", name, "price", price);
    }

    @SafeVarargs
    private static Map<String, Object> input(long version, String currency, Map<String, Object>... items) {
        return Map.of("version", version, "currency", currency, "items", List.of(items));
    }

    private static String price(JsonNode list, String name) {
        for (JsonNode item : list.path("items")) {
            if (item.path("name").asString().equals(name)) return item.path("price").asString();
        }
        return null;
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
        String email = "prices" + (seed++) + "-" + System.nanoTime() + "@example.test";
        registrations.register(new RegistrationService.Registration(email, TestAccounts.DOCTOR_PIN, "عيادة تجريبية",
                "Asia/Damascus", "طبيب تجريبي"));
        return new Clinic(email, login(email, TestAccounts.DOCTOR_PIN));
    }

    private MockHttpSession member(Clinic clinic, PermissionTemplate template) throws Exception {
        String phone = TestAccounts.phone("price-member" + System.nanoTime());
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
