package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.EnumSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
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
import com.clinics.identity.Actor;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.Permission;
import com.clinics.identity.PermissionTemplate;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * The treatment plan on real MySQL (D90, C3): versions and replays, the history of every save, what the server refuses,
 * statuses that move freely, the link to a visit, the order and the exact totals per currency, and above all the money
 * rule of D33: an estimate and the totals reach only an account that may read money, and only an account that may write
 * money sets or changes an estimate, on the screens' own calls and in the sync feed alike. Also who may read and who may
 * write, clinic isolation, and the audit event.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "clinics.registration.enabled=true"})
@AutoConfigureMockMvc
class TreatmentPlanIntegrationTest {
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired StaffService staff;
    @Autowired ClinicContext clinics;

    private record Clinic(String id, String email, MockHttpSession doctor) {}

    private int seed;

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("sync_log", "login_throttle", "treatment_plan_item_history", "treatment_plan_items",
                "tooth_state_history", "tooth_states", "ledger_entries", "appointments", "audit_events",
                "patient_attachments", "dental_visit_procedures", "dental_visits", "patient_medical_history_revisions",
                "patient_medical_histories", "patients", "membership_permissions", "clinic_memberships", "clinics",
                "accounts")) {
            jdbc.update("DELETE FROM " + table);
        }
    }

    @Test
    void anItemIsCreatedUpdatedAndRepeatedWithVersionsStatusesMoveFreelyAndEverySaveIsKept() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String id = UUID.randomUUID().toString();

        JsonNode created = save(clinic.doctor, patient, id, item("  معالجة جذور  ", "PROPOSED", 0, 0, "tooth", "36",
                "procedure", "ROOT_CANAL", "estimate", estimate("250000", "SYP"), "note", "   "), 200);
        assertThat(created.path("id").asString()).isEqualTo(id);
        assertThat(created.path("version").asLong()).isEqualTo(1);
        assertThat(created.path("description").asString()).as("stripped").isEqualTo("معالجة جذور");
        assertThat(created.path("tooth").asString()).isEqualTo("36");
        assertThat(created.path("procedure").asString()).isEqualTo("ROOT_CANAL");
        assertThat(created.path("status").asString()).isEqualTo("PROPOSED");
        assertThat(created.path("estimate").path("amount").asString()).as("two decimals, as text").isEqualTo("250000.00");
        assertThat(created.path("estimate").path("currency").asString()).isEqualTo("SYP");
        assertThat(created.has("note")).as("a blank note is none").isFalse();
        assertThat(created.has("visitId")).isFalse();
        assertThat(created.path("sortOrder").asInt()).isZero();

        // The device lost the answer and sends the same request again: the stored item, no second version.
        assertThat(save(clinic.doctor, patient, id, item("معالجة جذور", "PROPOSED", 0, 0, "tooth", "36",
                "procedure", "ROOT_CANAL", "estimate", estimate("250000.00", "SYP")), 200).path("version").asLong())
                .isEqualTo(1);
        // Another request with the old version is a conflict, and a new item cannot start above version 0.
        assertThat(save(clinic.doctor, patient, id, item("شيء آخر", "ACCEPTED", 0, 0), 409).path("code").asString())
                .isEqualTo("STALE_VERSION");
        save(clinic.doctor, patient, UUID.randomUUID().toString(), item("حشوة", "PROPOSED", 0, 4), 409);
        assertThat(count("treatment_plan_item_history WHERE item_id = '" + id + "'")).isEqualTo(1);

        // An update replaces the item; a repeat of it is answered with what is stored.
        Map<String, Object> accepted = item("معالجة جذور", "ACCEPTED", 0, 1, "tooth", "36", "procedure", "ROOT_CANAL",
                "estimate", estimate("300000", "SYP"));
        JsonNode updated = save(clinic.doctor, patient, id, accepted, 200);
        assertThat(updated.path("version").asLong()).isEqualTo(2);
        assertThat(updated.path("estimate").path("amount").asString()).isEqualTo("300000.00");
        assertThat(save(clinic.doctor, patient, id, accepted, 200).path("version").asLong()).isEqualTo(2);
        save(clinic.doctor, patient, id, item("معالجة جذور", "PROPOSED", 0, 0, "tooth", "36", "procedure", "ROOT_CANAL",
                "estimate", estimate("250000", "SYP")), 409);

        // Statuses move in any direction, backwards too, and a refused item stays in the plan.
        List<String> moves = List.of("DONE", "PROPOSED", "IN_PROGRESS", "DECLINED", "ACCEPTED");
        for (String status : moves) {
            long version = versionOf(clinic.doctor, patient, id);
            JsonNode moved = save(clinic.doctor, patient, id, item("معالجة جذور", status, 0, version, "tooth", "36",
                    "procedure", "ROOT_CANAL", "estimate", estimate("300000", "SYP")), 200);
            assertThat(moved.path("status").asString()).isEqualTo(status);
            assertThat(moved.path("version").asLong()).isEqualTo(version + 1);
            assertThat(read(get(plan(patient)).session(clinic.doctor), 200).path("items")).as("never deleted").hasSize(1);
        }

        // Every save is kept with every field, so what was changed is not lost; the audit names the patient and the
        // version and nothing else.
        assertThat(jdbc.queryForList("SELECT status FROM treatment_plan_item_history WHERE item_id = ? ORDER BY version",
                String.class, id)).containsExactly("PROPOSED", "ACCEPTED", "DONE", "PROPOSED", "IN_PROGRESS", "DECLINED",
                "ACCEPTED");
        assertThat(jdbc.queryForObject("SELECT CAST(estimate_amount AS CHAR) FROM treatment_plan_item_history "
                + "WHERE item_id = ? AND version = 1", String.class, id)).isEqualTo("250000.00");
        assertThat(jdbc.queryForObject("SELECT CAST(estimate_amount AS CHAR) FROM treatment_plan_item_history "
                + "WHERE item_id = ? AND version = 2", String.class, id)).isEqualTo("300000.00");
        List<Map<String, Object>> events = jdbc.queryForList(
                "SELECT target_id, target_version FROM audit_events WHERE action = 'TREATMENT_PLAN_SAVED' "
                        + "ORDER BY target_version");
        assertThat(events).hasSize(7);
        assertThat(events).allSatisfy(event -> assertThat(event.get("target_id")).isEqualTo(patient));
        assertThat(events.get(6).get("target_version")).isEqualTo(7L);
        assertThat(count("sync_log WHERE entity = 'TREATMENT_PLAN'")).isEqualTo(7);
    }

    @Test
    void whatIsNotAValidItemIsRefusedAndNothingIsStored() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        List<Map<String, Object>> refused = new ArrayList<>();
        for (String tooth : List.of("19", "56", "8", "36a", "")) refused.add(item("حشوة", "PROPOSED", 0, 0, "tooth", tooth));
        refused.add(item("حشوة", "PROPOSED", 0, 0, "procedure", "SURGERY"));
        refused.add(item("   ", "PROPOSED", 0, 0));
        refused.add(item("ن".repeat(121), "PROPOSED", 0, 0));
        refused.add(without(item("x", "PROPOSED", 0, 0), "description"));
        refused.add(item("حشوة", "FINISHED", 0, 0));
        refused.add(without(item("حشوة", "PROPOSED", 0, 0), "status"));
        refused.add(item("حشوة", "PROPOSED", 0, 0, "note", "ن".repeat(301)));
        refused.add(item("حشوة", "PROPOSED", -1, 0));
        refused.add(item("حشوة", "PROPOSED", 1_000_001, 0));
        refused.add(without(item("حشوة", "PROPOSED", 0, 0), "sortOrder"));
        refused.add(item("حشوة", "PROPOSED", 0, -1));
        refused.add(without(item("حشوة", "PROPOSED", 0, 0), "version"));
        refused.add(item("حشوة", "PROPOSED", 0, 0, "visitId", "not-a-uuid"));
        for (String amount : List.of("0", "0.00", "-5", "1.234", "1234567890123", "abc", "", "1,5")) {
            refused.add(item("حشوة", "PROPOSED", 0, 0, "estimate", estimate(amount, "SYP")));
        }
        refused.add(item("حشوة", "PROPOSED", 0, 0, "estimate", estimate("5", "EUR")));
        refused.add(item("حشوة", "PROPOSED", 0, 0, "estimate", Map.of("amount", "5")));
        refused.add(item("حشوة", "PROPOSED", 0, 0, "estimate", Map.of("currency", "SYP")));
        for (Map<String, Object> body : refused) {
            assertThat(putStatus(clinic.doctor, patient, UUID.randomUUID().toString(), body)).as(body.toString()).isEqualTo(400);
        }
        assertThat(putStatus(clinic.doctor, patient, "not-a-uuid", item("حشوة", "PROPOSED", 0, 0))).isEqualTo(400);
        assertThat(count("treatment_plan_items")).isZero();
        assertThat(count("treatment_plan_item_history")).isZero();
        assertThat(count("audit_events WHERE action = 'TREATMENT_PLAN_SAVED'")).isZero();

        // The edges that are valid: a general item with no tooth, the largest amount, and the longest wording.
        save(clinic.doctor, patient, UUID.randomUUID().toString(), item("ن".repeat(120), "PROPOSED", 0, 0, "note",
                "ن".repeat(300)), 200);
        JsonNode large = save(clinic.doctor, patient, UUID.randomUUID().toString(), item("خطة كبيرة", "PROPOSED", 1_000_000, 0,
                "tooth", "85", "estimate", estimate("999999999999.99", "USD")), 200);
        assertThat(large.path("estimate").path("amount").asString()).isEqualTo("999999999999.99");
        assertThat(count("treatment_plan_items")).isEqualTo(2);
    }

    @Test
    void aVisitOfThePatientIsLinkedAndAnotherPatientsOrAnotherClinicsIsRefused() throws Exception {
        Clinic clinic = clinic();
        Clinic other = clinic();
        String patient = patient(clinic);
        String neighbour = patient(clinic);
        String visit = visit(clinic.doctor, patient);
        String neighbourVisit = visit(clinic.doctor, neighbour);
        String foreignVisit = visit(other.doctor, patient(other));
        String id = UUID.randomUUID().toString();

        JsonNode linked = save(clinic.doctor, patient, id, item("حشوة", "DONE", 0, 0, "visitId", visit), 200);
        assertThat(linked.path("visitId").asString()).isEqualTo(visit);
        save(clinic.doctor, patient, UUID.randomUUID().toString(), item("حشوة", "DONE", 0, 0, "visitId", neighbourVisit), 404);
        save(clinic.doctor, patient, UUID.randomUUID().toString(), item("حشوة", "DONE", 0, 0, "visitId", foreignVisit), 404);
        save(clinic.doctor, patient, UUID.randomUUID().toString(), item("حشوة", "DONE", 0, 0, "visitId",
                UUID.randomUUID().toString()), 404);
        save(clinic.doctor, patient, id, item("حشوة", "DONE", 0, 1, "visitId", neighbourVisit), 404);
        assertThat(count("treatment_plan_items")).isEqualTo(1);
        assertThat(read(get(plan(patient)).session(clinic.doctor), 200).path("items").get(0).path("visitId").asString())
                .isEqualTo(visit);

        // The request replaces the item, so one without a link clears it.
        JsonNode cleared = save(clinic.doctor, patient, id, item("حشوة", "DONE", 0, 1), 200);
        assertThat(cleared.has("visitId")).isFalse();
        assertThat(cleared.path("version").asLong()).isEqualTo(2);
    }

    @Test
    void theItemsComeInOrderAndTheTotalsAreExactPerCurrencyForRemainingAndDoneWork() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String proposed = create(clinic, patient, item("أولى", "PROPOSED", 2, 0, "tooth", "11", "estimate", estimate("100000", "SYP")));
        String accepted = create(clinic, patient, item("ثانية", "ACCEPTED", 0, 0, "estimate", estimate("50000.50", "SYP")));
        String progress = create(clinic, patient, item("ثالثة", "IN_PROGRESS", 1, 0, "estimate", estimate("20", "USD")));
        String doneSyp = create(clinic, patient, item("رابعة", "DONE", 3, 0, "estimate", estimate("70000", "SYP")));
        String doneUsd = create(clinic, patient, item("خامسة", "DONE", 4, 0, "estimate", estimate("15.25", "USD")));
        String declined = create(clinic, patient, item("سادسة", "DECLINED", 5, 0, "estimate", estimate("999999", "SYP")));
        String plain = create(clinic, patient, item("سابعة", "PROPOSED", 6, 0));
        String same = create(clinic, patient, item("ثامنة", "PROPOSED", 6, 0));

        JsonNode plan = read(get(plan(patient)).session(clinic.doctor), 200);
        assertThat(ids(plan.path("items"))).as("by sortOrder, then by when they were created")
                .containsExactly(accepted, progress, proposed, doneSyp, doneUsd, declined, plain, same);
        assertThat(plan.path("items").get(6).has("tooth")).as("a general item has no tooth").isFalse();
        assertThat(plan.path("counts").path("PROPOSED").asInt()).isEqualTo(3);
        assertThat(plan.path("counts").path("ACCEPTED").asInt()).isEqualTo(1);
        assertThat(plan.path("counts").path("IN_PROGRESS").asInt()).isEqualTo(1);
        assertThat(plan.path("counts").path("DONE").asInt()).isEqualTo(2);
        assertThat(plan.path("counts").path("DECLINED").asInt()).isEqualTo(1);
        JsonNode totals = plan.path("totals").path("byCurrency");
        assertThat(totals).hasSize(2);
        assertThat(totals.get(0).path("currency").asString()).isEqualTo("SYP");
        assertThat(totals.get(0).path("remaining").asString()).as("100000 + 50000.50, the declined one left out")
                .isEqualTo("150000.50");
        assertThat(totals.get(0).path("done").asString()).isEqualTo("70000.00");
        assertThat(totals.get(1).path("currency").asString()).isEqualTo("USD");
        assertThat(totals.get(1).path("remaining").asString()).isEqualTo("20.00");
        assertThat(totals.get(1).path("done").asString()).isEqualTo("15.25");

        // The totals follow the statuses: finishing one and declining another moves them.
        save(clinic.doctor, patient, accepted, item("ثانية", "DONE", 0, versionOf(clinic.doctor, patient, accepted),
                "estimate", estimate("50000.50", "SYP")), 200);
        save(clinic.doctor, patient, proposed, item("أولى", "DECLINED", 2, versionOf(clinic.doctor, patient, proposed),
                "tooth", "11", "estimate", estimate("100000", "SYP")), 200);
        JsonNode moved = read(get(plan(patient)).session(clinic.doctor), 200).path("totals").path("byCurrency");
        assertThat(moved.get(0).path("remaining").asString()).isEqualTo("0.00");
        assertThat(moved.get(0).path("done").asString()).isEqualTo("120000.50");

        // A patient with no plan has an empty list, zero counts, and zero totals.
        JsonNode empty = read(get(plan(patient(clinic))).session(clinic.doctor), 200);
        assertThat(empty.path("items")).isEmpty();
        assertThat(empty.path("counts").path("DONE").asInt()).isZero();
        assertThat(empty.path("totals").path("byCurrency").get(0).path("remaining").asString()).isEqualTo("0.00");
    }

    @Test
    void theDoctorAndAReaderOfMoneySeeEstimatesAndTotalsAndEveryoneElseSeesTheItemsWithoutAnyMoney() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String pending = create(clinic, patient, item("حشوة", "PROPOSED", 1, 0, "tooth", "46", "estimate", estimate("100000", "SYP")));
        String done = create(clinic, patient, item("تنظيف", "DONE", 0, 0, "estimate", estimate("20", "USD")));
        String free = create(clinic, patient, item("استشارة", "ACCEPTED", 2, 0));
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY);
        MockHttpSession nurse = member(clinic, PermissionTemplate.NURSE);
        MockHttpSession reader = memberWith(clinic, EnumSet.of(Permission.VISITS_READ, Permission.FINANCE_READ));

        for (MockHttpSession who : List.of(clinic.doctor, reader)) {
            JsonNode plan = read(get(plan(patient)).session(who), 200);
            assertThat(ids(plan.path("items"))).containsExactly(done, pending, free);
            assertThat(plan.path("items").get(0).path("estimate").path("amount").asString()).isEqualTo("20.00");
            assertThat(plan.path("items").get(0).path("estimate").path("currency").asString()).isEqualTo("USD");
            assertThat(plan.path("items").get(1).path("estimate").path("amount").asString()).isEqualTo("100000.00");
            assertThat(plan.path("items").get(2).has("estimate")).as("an item with no estimate").isFalse();
            assertThat(plan.path("totals").path("byCurrency").get(0).path("remaining").asString()).isEqualTo("100000.00");
            assertThat(plan.path("totals").path("byCurrency").get(1).path("done").asString()).isEqualTo("20.00");
        }
        for (MockHttpSession who : List.of(secretary, nurse)) {
            String body = text(get(plan(patient)).session(who), 200);
            JsonNode plan = json.readTree(body);
            assertThat(ids(plan.path("items"))).as("the items are there").containsExactly(done, pending, free);
            assertThat(plan.path("items").get(1).path("description").asString()).isEqualTo("حشوة");
            assertThat(plan.has("totals")).as("no totals").isFalse();
            for (JsonNode item : plan.path("items")) assertThat(item.has("estimate")).isFalse();
            // The counts are not money and everyone who reads the plan gets them.
            assertThat(plan.path("counts").path("DONE").asInt()).isEqualTo(1);
            assertThat(plan.path("counts").path("PROPOSED").asInt()).isEqualTo(1);
            assertThat(plan.path("counts").path("ACCEPTED").asInt()).isEqualTo(1);
            assertThat(body).doesNotContain("estimate", "totals", "remaining", "byCurrency", "SYP", "USD", "100000");
        }
    }

    @Test
    void onlyFinanceWriteSetsOrChangesAnEstimateAndAnyoneElsesRequestLeavesItAloneWithoutShowingIt() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String id = create(clinic, patient, item("حشوة", "PROPOSED", 0, 0, "tooth", "46", "estimate", estimate("100000", "SYP")));
        MockHttpSession nurse = member(clinic, PermissionTemplate.NURSE);
        MockHttpSession reader = memberWith(clinic,
                EnumSet.of(Permission.VISITS_READ, Permission.VISITS_WRITE, Permission.FINANCE_READ));
        MockHttpSession blind = memberWith(clinic,
                EnumSet.of(Permission.VISITS_READ, Permission.VISITS_WRITE, Permission.FINANCE_WRITE));
        MockHttpSession full = memberWith(clinic, EnumSet.of(Permission.VISITS_READ, Permission.VISITS_WRITE,
                Permission.FINANCE_READ, Permission.FINANCE_WRITE));

        // A nurse (no finance keys): no estimate on a new item, none changed, not even the right one, and nothing is saved.
        save(nurse, patient, UUID.randomUUID().toString(), item("خلع", "PROPOSED", 1, 0, "estimate", estimate("5000", "SYP")), 403);
        assertThat(count("treatment_plan_items")).isEqualTo(1);
        long version = versionOf(clinic.doctor, patient, id);
        save(nurse, patient, id, item("حشوة", "PROPOSED", 0, version, "tooth", "46", "estimate", estimate("1", "SYP")), 403);
        save(nurse, patient, id, item("حشوة", "PROPOSED", 0, version, "tooth", "46", "estimate", estimate("100000", "SYP")), 403);
        save(nurse, patient, id, item("حشوة", "PROPOSED", 0, version, "tooth", "46", "estimate", estimate("100000", "USD")), 403);
        assertThat(storedEstimate(id)).isEqualTo("100000.00 SYP");
        assertThat(versionOf(clinic.doctor, patient, id)).as("a refused save changes nothing").isEqualTo(version);
        assertThat(count("treatment_plan_item_history WHERE item_id = '" + id + "'")).isEqualTo(1);

        // Leaving the estimate out, or sending none, keeps it, and the answer does not give it back.
        String left = text(putRequest(patient, id, nurse, item("حشوة", "ACCEPTED", 0, version, "tooth", "46")), 200);
        assertThat(left).doesNotContain("estimate", "100000");
        assertThat(json.readTree(left).path("status").asString()).isEqualTo("ACCEPTED");
        assertThat(storedEstimate(id)).isEqualTo("100000.00 SYP");
        String nullEstimate = text(putRequest(patient, id, nurse, item("حشوة", "DONE", 0, versionOf(clinic.doctor, patient, id),
                "tooth", "46", "estimate", null)), 200);
        assertThat(nullEstimate).doesNotContain("estimate", "100000");
        assertThat(storedEstimate(id)).as("a null estimate from someone who may not write money clears nothing")
                .isEqualTo("100000.00 SYP");
        JsonNode seen = itemOf(read(get(plan(patient)).session(clinic.doctor), 200), id);
        assertThat(seen.path("status").asString()).isEqualTo("DONE");
        assertThat(seen.path("estimate").path("amount").asString()).isEqualTo("100000.00");
        String general = UUID.randomUUID().toString();
        String created = text(putRequest(patient, general, nurse, item("استشارة", "PROPOSED", 5, 0)), 200);
        assertThat(created).doesNotContain("estimate");

        // A reader of money without the write key may send back what she was shown, and nothing else.
        save(reader, patient, id, item("حشوة", "DONE", 0, versionOf(clinic.doctor, patient, id), "tooth", "46",
                "estimate", estimate("200000", "SYP")), 403);
        assertThat(storedEstimate(id)).isEqualTo("100000.00 SYP");
        JsonNode echoed = save(reader, patient, id, item("حشوة", "IN_PROGRESS", 0, versionOf(clinic.doctor, patient, id),
                "tooth", "46", "estimate", estimate("100000", "SYP")), 200);
        assertThat(echoed.path("estimate").path("amount").asString()).as("she may read it").isEqualTo("100000.00");
        assertThat(echoed.path("status").asString()).isEqualTo("IN_PROGRESS");
        JsonNode omitted = save(reader, patient, id, item("حشوة", "DONE", 0, versionOf(clinic.doctor, patient, id),
                "tooth", "46"), 200);
        assertThat(omitted.path("estimate").path("amount").asString()).isEqualTo("100000.00");
        assertThat(storedEstimate(id)).as("omitting it is not clearing it").isEqualTo("100000.00 SYP");

        // Someone who writes money but cannot read it sets an estimate and is never shown it; omitting it keeps it.
        JsonNode set = save(blind, patient, id, item("حشوة", "DONE", 0, versionOf(clinic.doctor, patient, id), "tooth", "46",
                "estimate", estimate("120000", "SYP")), 200);
        assertThat(set.has("estimate")).isFalse();
        assertThat(storedEstimate(id)).isEqualTo("120000.00 SYP");
        save(blind, patient, id, item("حشوة", "DONE", 0, versionOf(clinic.doctor, patient, id), "tooth", "46"), 200);
        assertThat(storedEstimate(id)).as("kept, because she cannot see what she would be clearing").isEqualTo("120000.00 SYP");
        JsonNode estimated = save(blind, patient, UUID.randomUUID().toString(), item("تنظيف", "PROPOSED", 6, 0,
                "estimate", estimate("30", "USD")), 200);
        assertThat(estimated.has("estimate")).isFalse();
        assertThat(count("treatment_plan_items WHERE estimate_currency = 'USD'")).isEqualTo(1);

        // Someone who reads and writes money clears it by sending none, and sets it again.
        JsonNode cleared = save(full, patient, id, item("حشوة", "DONE", 0, versionOf(clinic.doctor, patient, id), "tooth", "46"), 200);
        assertThat(cleared.has("estimate")).isFalse();
        assertThat(storedEstimate(id)).isEqualTo("none");
        JsonNode again = save(full, patient, id, item("حشوة", "DONE", 0, versionOf(clinic.doctor, patient, id), "tooth", "46",
                "estimate", estimate("10.5", "USD")), 200);
        assertThat(again.path("estimate").path("amount").asString()).isEqualTo("10.50");
        assertThat(again.path("estimate").path("currency").asString()).isEqualTo("USD");
        // The history keeps the amounts of every version, including the one that was cleared.
        assertThat(jdbc.queryForList("SELECT COALESCE(CAST(estimate_amount AS CHAR), 'none') FROM treatment_plan_item_history "
                + "WHERE item_id = ? ORDER BY version", String.class, id)).contains("100000.00", "120000.00", "none", "10.50");
    }

    @Test
    void theSyncFeedHidesEstimatesFromWhoeverCannotReadMoneyAndCarriesTheKindOnlyToThoseWhoMayReadVisits() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String priced = create(clinic, patient, item("حشوة", "PROPOSED", 0, 0, "tooth", "46", "procedure", "FILLING",
                "estimate", estimate("100000", "SYP")));
        String free = create(clinic, patient, item("استشارة", "ACCEPTED", 1, 0));
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY);
        MockHttpSession nurse = member(clinic, PermissionTemplate.NURSE);
        MockHttpSession reader = memberWith(clinic, EnumSet.of(Permission.VISITS_READ, Permission.FINANCE_READ));
        MockHttpSession accountant = member(clinic, PermissionTemplate.ACCOUNTANT);

        JsonNode changes = read(get("/api/sync/changes").param("after", "0").session(clinic.doctor), 200);
        assertThat(texts(changes.path("kinds"))).contains("TREATMENT_PLAN");
        assertThat(changes.path("treatmentPlans")).as("one item for the patient, not one per plan item").hasSize(1);
        JsonNode plan = changes.path("treatmentPlans").get(0);
        assertThat(plan.path("patientId").asString()).isEqualTo(patient);
        assertThat(plan.path("items")).hasSize(2);
        assertThat(plan.path("items").get(0).path("id").asString()).isEqualTo(priced);
        assertThat(plan.path("items").get(0).path("estimate").path("amount").asString()).isEqualTo("100000.00");
        assertThat(plan.path("items").get(0).path("estimate").path("currency").asString()).isEqualTo("SYP");
        assertThat(plan.path("items").get(0).path("procedure").asString()).isEqualTo("FILLING");
        assertThat(plan.path("items").get(1).has("estimate")).isFalse();
        JsonNode snapshot = read(get("/api/sync/snapshot").param("kind", "TREATMENT_PLAN").session(clinic.doctor), 200);
        assertThat(snapshot.path("items").get(0).path("items").get(0).path("estimate").path("amount").asString())
                .isEqualTo("100000.00");
        assertThat(plan.path("items").get(1).path("id").asString()).isEqualTo(free);

        JsonNode withMoney = read(get("/api/sync/snapshot").param("kind", "TREATMENT_PLAN").session(reader), 200);
        assertThat(withMoney.path("items").get(0).path("items").get(0).path("estimate").path("amount").asString())
                .isEqualTo("100000.00");

        for (MockHttpSession who : List.of(secretary, nurse)) {
            String feed = text(get("/api/sync/changes").param("after", "0").session(who), 200);
            assertThat(texts(json.readTree(feed).path("kinds"))).contains("TREATMENT_PLAN");
            JsonNode theirs = json.readTree(feed).path("treatmentPlans");
            assertThat(theirs).hasSize(1);
            assertThat(theirs.get(0).path("items")).as("the items, without a price").hasSize(2);
            assertThat(theirs.get(0).path("items").get(0).path("description").asString()).isEqualTo("حشوة");
            assertThat(theirs.toString()).doesNotContain("estimate", "100000", "SYP");
            String page = text(get("/api/sync/snapshot").param("kind", "TREATMENT_PLAN").session(who), 200);
            assertThat(json.readTree(page).path("items")).hasSize(1);
            assertThat(page).doesNotContain("estimate", "100000", "SYP");
        }

        JsonNode noPlan = read(get("/api/sync/changes").param("after", "0").session(accountant), 200);
        assertThat(texts(noPlan.path("kinds"))).doesNotContain("TREATMENT_PLAN");
        assertThat(noPlan.has("treatmentPlans")).as("a kind the caller may not read is left out").isFalse();
        assertThat(status(get("/api/sync/snapshot").param("kind", "TREATMENT_PLAN").session(accountant))).isEqualTo(403);
    }

    @Test
    void aSecretaryReadsThePlanAndCannotChangeItAndAnAccountantSeesNothing() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String id = create(clinic, patient, item("حشوة", "PROPOSED", 0, 0, "estimate", estimate("100000", "SYP")));
        MockHttpSession secretary = member(clinic, PermissionTemplate.SECRETARY);
        MockHttpSession accountant = member(clinic, PermissionTemplate.ACCOUNTANT);

        assertThat(read(get(plan(patient)).session(secretary), 200).path("items")).hasSize(1);
        save(secretary, patient, id, item("حشوة", "DONE", 0, 1), 403);
        save(secretary, patient, UUID.randomUUID().toString(), item("خلع", "PROPOSED", 1, 0), 403);
        assertThat(status(get(plan(patient)).session(accountant))).isEqualTo(403);
        save(accountant, patient, id, item("حشوة", "DONE", 0, 1, "estimate", estimate("1", "SYP")), 403);
        save(accountant, patient, UUID.randomUUID().toString(), item("خلع", "PROPOSED", 1, 0), 403);
        assertThat(count("treatment_plan_items")).isEqualTo(1);
        JsonNode stored = itemOf(read(get(plan(patient)).session(clinic.doctor), 200), id);
        assertThat(stored.path("status").asString()).as("the secretary changed nothing").isEqualTo("PROPOSED");
        assertThat(stored.path("version").asLong()).isEqualTo(1);
        assertThat(count("audit_events WHERE action = 'TREATMENT_PLAN_SAVED'")).isEqualTo(1);
    }

    @Test
    void oneClinicNeverReadsOrChangesAnotherClinicsPlanAndAnItemIdBelongsToOnePatient() throws Exception {
        Clinic first = clinic();
        Clinic second = clinic();
        String patient = patient(first);
        String neighbour = patient(first);
        String id = create(first, patient, item("حشوة", "PROPOSED", 0, 0, "estimate", estimate("100000", "SYP")));

        assertThat(status(get(plan(patient)).session(second.doctor))).isEqualTo(404);
        save(second.doctor, patient, id, item("حشوة", "DONE", 0, 1), 404);
        save(second.doctor, patient, UUID.randomUUID().toString(), item("خلع", "PROPOSED", 0, 0), 404);
        assertThat(read(get("/api/sync/changes").session(second.doctor), 200).path("treatmentPlans")).isEmpty();
        assertThat(read(get("/api/sync/snapshot").param("kind", "TREATMENT_PLAN").session(second.doctor), 200).path("items"))
                .isEmpty();

        // The id of another clinic's item, or of another patient's item, is not theirs to take or to overwrite.
        String own = patient(second);
        assertThat(save(second.doctor, own, id, item("خلع", "PROPOSED", 0, 0), 409).path("code").asString())
                .isEqualTo("IDEMPOTENCY_CONFLICT");
        save(second.doctor, own, id, item("خلع", "PROPOSED", 0, 1), 409);
        assertThat(save(first.doctor, neighbour, id, item("خلع", "PROPOSED", 0, 0), 409).path("code").asString())
                .isEqualTo("IDEMPOTENCY_CONFLICT");
        assertThat(save(first.doctor, neighbour, id, item("خلع", "PROPOSED", 0, 1), 409).path("code").asString())
                .isEqualTo("IDEMPOTENCY_CONFLICT");

        JsonNode stored = itemOf(read(get(plan(patient)).session(first.doctor), 200), id);
        assertThat(stored.path("description").asString()).isEqualTo("حشوة");
        assertThat(stored.path("version").asLong()).isEqualTo(1);
        assertThat(count("treatment_plan_items")).isEqualTo(1);
        assertThat(read(get(plan(own)).session(second.doctor), 200).path("items")).isEmpty();
    }

    @Test
    void aPlanHoldsAtMostTwoHundredItemsButAnItemInAFullPlanCanStillBeChanged() throws Exception {
        Clinic clinic = clinic();
        String patient = patient(clinic);
        String first = create(clinic, patient, item("الأولى", "PROPOSED", 0, 0));
        String account = jdbc.queryForObject("SELECT id FROM accounts WHERE email = ?", String.class, clinic.email());
        for (int index = 1; index < 200; index++) {
            jdbc.update("INSERT INTO treatment_plan_items (id, clinic_id, patient_id, description, status, sort_order, "
                    + "version, created_at, created_by, updated_at, updated_by) VALUES (?, ?, ?, 'x', 'PROPOSED', ?, 1, "
                    + "NOW(6), ?, NOW(6), ?)", UUID.randomUUID().toString(), clinic.id(), patient, index, account, account);
        }
        save(clinic.doctor, patient, UUID.randomUUID().toString(), item("الزائدة", "PROPOSED", 0, 0), 400);
        assertThat(count("treatment_plan_items")).isEqualTo(200);
        assertThat(save(clinic.doctor, patient, first, item("الأولى", "DONE", 0, 1), 200).path("status").asString())
                .isEqualTo("DONE");
        assertThat(read(get(plan(patient)).session(clinic.doctor), 200).path("items")).hasSize(200);
    }

    // ---- helpers ----

    @Test
    void theSessionsOfAnItemAreCountedFromItsVisitsAndTheNextShareSpreadsWhatIsLeft() throws Exception {
        Clinic clinic = clinic();
        Clinic other = clinic();
        String patient = patient(clinic);
        String neighbour = patient(clinic);
        String id = UUID.randomUUID().toString();

        // 100 USD over two sessions: each session's share is 50. A new item takes one visit unless told otherwise.
        JsonNode saved = save(clinic.doctor, patient, id, item("حشوة", "ACCEPTED", 0, 0, "tooth", "36",
                "estimate", estimate("100", "USD"), "plannedVisits", 2), 200);
        assertThat(saved.path("plannedVisits").asInt()).isEqualTo(2);
        assertThat(saved.path("visitsDone").asInt()).isZero();
        assertThat(saved.path("charged").path("amount").asString()).isEqualTo("0.00");
        assertThat(saved.path("nextShare").path("amount").asString()).isEqualTo("50.00");
        String single = create(clinic, patient, item("خلع", "PROPOSED", 1, 0));
        assertThat(itemOf(read(get(plan(patient)).session(clinic.doctor), 200), single).path("plannedVisits").asInt())
                .isEqualTo(1);
        save(clinic.doctor, patient, UUID.randomUUID().toString(), item("حشوة", "PROPOSED", 2, 0, "plannedVisits", 0), 400);
        save(clinic.doctor, patient, UUID.randomUUID().toString(), item("حشوة", "PROPOSED", 2, 0, "plannedVisits", 51), 400);

        // A session is a visit that names the item; an item of another patient or clinic is refused.
        session(clinic.doctor, patient, id, "30", 201);
        session(clinic.doctor, neighbour, id, "30", 404);
        session(other.doctor, patient(other), id, "30", 404);
        session(clinic.doctor, patient, UUID.randomUUID().toString(), "30", 404);
        JsonNode first = itemOf(read(get(plan(patient)).session(clinic.doctor), 200), id);
        assertThat(first.path("visitsDone").asInt()).isEqualTo(1);
        assertThat(first.path("charged").path("amount").asString()).isEqualTo("30.00");
        assertThat(first.path("nextShare").path("amount").asString()).isEqualTo("70.00");

        // One more session is needed: the rest is spread over the two that are left, and the estimate stays.
        JsonNode longer = save(clinic.doctor, patient, id, item("حشوة", "IN_PROGRESS", 0, 1, "tooth", "36",
                "estimate", estimate("100", "USD"), "plannedVisits", 3), 200);
        assertThat(longer.path("nextShare").path("amount").asString()).isEqualTo("35.00");
        // A request that leaves the number out keeps it.
        JsonNode kept = save(clinic.doctor, patient, id, item("حشوة", "IN_PROGRESS", 0, 2, "tooth", "36",
                "estimate", estimate("100", "USD")), 200);
        assertThat(kept.path("plannedVisits").asInt()).isEqualTo(3);

        // Past the planned sessions the share is all that is left; nothing is suggested once the estimate is covered.
        session(clinic.doctor, patient, id, "35", 201);
        session(clinic.doctor, patient, id, null, 201);
        JsonNode late = itemOf(read(get(plan(patient)).session(clinic.doctor), 200), id);
        assertThat(late.path("visitsDone").asInt()).isEqualTo(3);
        assertThat(late.path("nextShare").path("amount").asString()).isEqualTo("35.00");
        session(clinic.doctor, patient, id, "35", 201);
        JsonNode covered = itemOf(read(get(plan(patient)).session(clinic.doctor), 200), id);
        assertThat(covered.path("charged").path("amount").asString()).isEqualTo("100.00");
        assertThat(covered.has("nextShare")).isFalse();

        // A device works the same numbers out by itself, so the feed says what they are made of.
        JsonNode feed = read(get("/api/sync/changes").param("after", "0").session(clinic.doctor), 200);
        assertThat(itemOf(feed.path("treatmentPlans").get(0), id).path("plannedVisits").asInt()).isEqualTo(3);
        assertThat(feed.path("visits")).hasSize(4);
        for (JsonNode visit : feed.path("visits")) assertThat(visit.path("planItemId").asString()).isEqualTo(id);

        // The amounts are money: a reader without FINANCE_READ gets the counts and neither amount.
        JsonNode hidden = itemOf(read(get(plan(patient)).session(member(clinic, PermissionTemplate.NURSE)), 200), id);
        assertThat(hidden.path("visitsDone").asInt()).isEqualTo(4);
        assertThat(hidden.has("charged")).isFalse();
        assertThat(hidden.has("nextShare")).isFalse();
        assertThat(hidden.has("estimate")).isFalse();
    }

    /** Records a visit as a session of the plan item, with a fee in USD when one is given. */
    private void session(MockHttpSession doctor, String patient, String item, String fee, int expected) throws Exception {
        var body = new LinkedHashMap<String, Object>();
        body.put("occurredAt", "2026-01-10T10:00:00+03:00");
        body.put("notes", "مراجعة");
        body.put("planItemId", item);
        if (fee != null) body.put("fee", estimate(fee, "USD"));
        read(post("/api/patients/" + patient + "/visits").session(doctor).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(body)), expected);
    }

    private static String plan(String patient) {
        return "/api/patients/" + patient + "/treatment-plan";
    }

    private static String itemPath(String patient, String item) {
        return plan(patient) + "/items/" + item;
    }

    private static Map<String, Object> estimate(String amount, String currency) {
        return Map.of("amount", amount, "currency", currency);
    }

    /** A request body; {@code extras} are key and value pairs, and a null value is sent as JSON null. */
    private static Map<String, Object> item(String description, String status, int sortOrder, long version, Object... extras) {
        var body = new LinkedHashMap<String, Object>();
        body.put("description", description);
        body.put("status", status);
        body.put("sortOrder", sortOrder);
        body.put("version", version);
        for (int index = 0; index < extras.length; index += 2) body.put((String) extras[index], extras[index + 1]);
        return body;
    }

    private static Map<String, Object> without(Map<String, Object> body, String key) {
        var copy = new LinkedHashMap<>(body);
        copy.remove(key);
        return copy;
    }

    private List<String> texts(JsonNode array) {
        var found = new ArrayList<String>();
        for (JsonNode item : array) found.add(item.asString());
        return found;
    }

    private List<String> ids(JsonNode items) {
        var found = new ArrayList<String>();
        for (JsonNode item : items) found.add(item.path("id").asString());
        return found;
    }

    private JsonNode itemOf(JsonNode plan, String id) {
        for (JsonNode item : plan.path("items")) {
            if (item.path("id").asString().equals(id)) return item;
        }
        throw new AssertionError("The plan has no item " + id);
    }

    /** The version of an item as the doctor reads it now. */
    private long versionOf(MockHttpSession doctor, String patient, String id) throws Exception {
        return itemOf(read(get(plan(patient)).session(doctor), 200), id).path("version").asLong();
    }

    /** What is stored for an item, straight from the table: the amount and the currency, or none. */
    private String storedEstimate(String id) {
        return jdbc.queryForObject("SELECT COALESCE(CONCAT(CAST(estimate_amount AS CHAR), ' ', estimate_currency), 'none') "
                + "FROM treatment_plan_items WHERE id = ?", String.class, id);
    }

    private int count(String fromAndWhere) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + fromAndWhere, Integer.class);
    }

    private JsonNode read(RequestBuilder request, int expected) throws Exception {
        return json.readTree(text(request, expected));
    }

    private String text(RequestBuilder request, int expected) throws Exception {
        MvcResult result = mvc.perform(request).andReturn();
        String body = result.getResponse().getContentAsString(StandardCharsets.UTF_8);
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(expected);
        return body.isBlank() ? "{}" : body;
    }

    private int status(RequestBuilder request) throws Exception {
        return mvc.perform(request).andReturn().getResponse().getStatus();
    }

    private RequestBuilder putRequest(String patient, String item, MockHttpSession session, Map<String, Object> request) {
        return put(itemPath(patient, item))
                .session(session).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(request));
    }

    private JsonNode save(MockHttpSession session, String patient, String item, Map<String, Object> request, int expected)
            throws Exception {
        return read(putRequest(patient, item, session, request), expected);
    }

    private int putStatus(MockHttpSession session, String patient, String item, Map<String, Object> request)
            throws Exception {
        return status(putRequest(patient, item, session, request));
    }

    /** The doctor creates a new item with a fresh id, which is returned. */
    private String create(Clinic clinic, String patient, Map<String, Object> request) throws Exception {
        String id = UUID.randomUUID().toString();
        save(clinic.doctor, patient, id, request, 200);
        return id;
    }

    private Clinic clinic() throws Exception {
        String email = "plan" + (seed++) + "@example.test";
        var registered = registrations.register(new RegistrationService.Registration(email, TestAccounts.DOCTOR_PIN,
                "عيادة تجريبية", "Asia/Baghdad", "الدكتورة تجريبية"));
        MvcResult login = mvc.perform(post("/api/auth/login").with(csrf()).param("email", email)
                .param("password", TestAccounts.DOCTOR_PIN)).andReturn();
        assertThat(login.getResponse().getStatus()).isEqualTo(204);
        return new Clinic(registered.clinic().id(), email, (MockHttpSession) login.getRequest().getSession(false));
    }

    private MockHttpSession member(Clinic clinic, PermissionTemplate template) throws Exception {
        return signedIn(clinic, template, null);
    }

    /** A member with exactly these keys, which the doctor sets after adding the member from a template. */
    private MockHttpSession memberWith(Clinic clinic, Set<Permission> permissions) throws Exception {
        return signedIn(clinic, PermissionTemplate.NURSE, permissions);
    }

    private MockHttpSession signedIn(Clinic clinic, PermissionTemplate template, Set<Permission> permissions)
            throws Exception {
        String phone = TestAccounts.phone("member" + (seed++));
        Actor doctor = TestAccounts.find(clinics, jdbc, clinic.email()).orElseThrow();
        StaffService.Member added = staff.addMember(doctor, new StaffService.NewMember("موظف تجريبي", phone,
                TestAccounts.PIN, Role.SECRETARY, null, true, null, template));
        if (permissions != null) staff.setPermissions(doctor, added.id(), permissions);
        MvcResult login = mvc.perform(post("/api/auth/login").with(csrf()).param("identifier", phone)
                .param("password", TestAccounts.PIN)).andReturn();
        assertThat(login.getResponse().getStatus()).isEqualTo(204);
        return (MockHttpSession) login.getRequest().getSession(false);
    }

    private String patient(Clinic clinic) throws Exception {
        return read(post("/api/patients").session(clinic.doctor).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("name", "مريضة تجريبية", "phone", "0944000321", "sex", "FEMALE",
                        "birthDate", "1990-01-15"))), 201).path("id").asString();
    }

    private String visit(MockHttpSession doctor, String patient) throws Exception {
        return read(post("/api/patients/" + patient + "/visits").session(doctor).with(csrf())
                .contentType(MediaType.APPLICATION_JSON).content(json.writeValueAsBytes(Map.of(
                        "occurredAt", "2026-01-10T10:00:00+03:00", "notes", "فحص"))), 201).path("id").asString();
    }
}
