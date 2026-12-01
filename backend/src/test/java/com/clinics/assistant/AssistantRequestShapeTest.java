package com.clinics.assistant;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import com.clinics.assistant.AssistantModel.Call;
import com.clinics.assistant.AssistantModel.Decision;
import com.clinics.assistant.AssistantModel.Request;
import com.clinics.identity.Actor;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.Role;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * What the service hands the model: instructions that never change, the request's own context in
 * the user message, and only the functions worth offering. The scripted model answers with a
 * greeting, which needs no clinic data, so this runs without a database.
 */
class AssistantRequestShapeTest {
    private final ObjectMapper json = new JsonMapper();
    private final AssistantCatalog catalog = ProductionCatalog.build(json);
    private final List<Request> sent = new ArrayList<>();

    @Test
    void theSystemMessageIsTheSameForEveryTimeScreenAndTranscript() {
        ZonedDateTime morning = ZonedDateTime.of(2026, 11, 21, 9, 59, 0, 0, ZoneId.of("Asia/Damascus"));
        ZonedDateTime later = ZonedDateTime.of(2027, 2, 3, 18, 30, 0, 0, ZoneId.of("Asia/Baghdad"));
        var today = new AssistantDtos.Context(AssistantScreen.TODAY, List.of(), null, null);
        var booking = new AssistantDtos.Context(AssistantScreen.BOOKING_CREATE,
                List.of(AssistantField.NAME, AssistantField.TIME), UUID.randomUUID(), null);
        Request first = AssistantService.modelRequest(catalog.allTools(), morning, today, false, "مواعيد اليوم", null);
        Request second = AssistantService.modelRequest(catalog.allTools(), later, booking, true, "الرقم صفر تسعة", null);

        assertThat(first.system()).isEqualTo(second.system()).isNotBlank();
        // Nothing that changes may sit in it: no date, time, zone, weekday, screen or field.
        assertThat(first.system()).doesNotContainPattern("\\d{4}-\\d{2}-\\d{2}").doesNotContainPattern("\\d{1,2}:\\d{2}")
                .doesNotContain("Asia/", "السبت", "الأربعاء", "BOOKING_CREATE", "Current screen");

        assertThat(first.context()).contains("2026-11-21 09:59 (السبت), time zone Asia/Damascus",
                "2026-11-20 الجمعة (yesterday)", "2026-12-04", "Current screen: TODAY. Fields already filled there: none.",
                "A patient record is open: no.");
        assertThat(second.context()).contains("2027-02-03 18:30 (الأربعاء), time zone Asia/Baghdad",
                "Current screen: BOOKING_CREATE. Fields already filled there: NAME, TIME.", "A patient record is open: yes.");
        // The dentist's words are their own part of the message, never mixed into the context.
        assertThat(first.context()).doesNotContain("مواعيد");
        assertThat(first.transcript()).isEqualTo("مواعيد اليوم");
    }

    @Test
    void theAdapterSendsTheSameSystemMessageAndPutsTheContextBeforeTheWords() {
        var properties = properties();
        var adapter = new OpenAiCompatibleModel(properties, json);
        ZonedDateTime morning = ZonedDateTime.of(2026, 11, 21, 9, 59, 0, 0, ZoneId.of("Asia/Damascus"));
        var today = new AssistantDtos.Context(AssistantScreen.TODAY, List.of(), null, null);
        var record = new AssistantDtos.Context(AssistantScreen.PATIENT_RECORD, List.of(), UUID.randomUUID(), null);
        var first = adapter.body(AssistantService.modelRequest(catalog.allTools(), morning, today, false, "مواعيد اليوم", null));
        var second = adapter.body(AssistantService.modelRequest(catalog.allTools(), morning.plusMinutes(1), record, true,
                "احجزلها بكرا", null));

        assertThat(json.writeValueAsString(first.path("messages").path(0)))
                .isEqualTo(json.writeValueAsString(second.path("messages").path(0)));
        assertThat(first.path("messages").path(0).path("role").asString()).isEqualTo("system");
        var user = second.path("messages").path(1).path("content");
        assertThat(user).hasSize(2);
        assertThat(user.path(0).path("text").asString()).startsWith("Context:").contains("10:00", "PATIENT_RECORD");
        assertThat(user.path(1).path("text").asString()).isEqualTo("احجزلها بكرا");
    }

    @Test
    void aTypedRequestIsOfferedTheSelectedFunctionsAPinnedOneItsActionAndAudioEverything() {
        var service = service();
        var clinic = new Actor(new ClinicContext.Clinic("clinic", "doctor", "عيادة تجريبية", "Asia/Damascus"),
                "doctor", Role.DOCTOR, null, java.util.Set.of());
        var today = new AssistantDtos.Context(AssistantScreen.TODAY, List.of(), null, null);

        // «ليلى حسن وصلت» alone is answered by a rule and sends nothing; a word after the verb goes to the model.
        service.fromText(clinic, new AssistantDtos.TextRequest(UUID.randomUUID(), "ليلى حسن وصلت متأخرة", today, null));
        assertThat(names(sent.get(0))).containsExactly("change_appointment_status", "open_day",
                AssistantCatalog.QUESTION, AssistantCatalog.ASK_CLARIFICATION, AssistantCatalog.REPLY);

        service.fromText(clinic, new AssistantDtos.TextRequest(UUID.randomUUID(), "ليلى حسن وصلت", today, "edit_patient"));
        assertThat(names(sent.get(1))).containsExactly("edit_patient", AssistantCatalog.REPLY);

        service.fromText(clinic, new AssistantDtos.TextRequest(UUID.randomUUID(), "ليلى حسن", today, null));
        assertThat(sent.get(2).tools()).isEqualTo(catalog.allTools());

        service.fromAudio(clinic, new AssistantDtos.AudioRequest(UUID.randomUUID(), today, null),
                WavClipTest.wav(16_000, 1, 16, 1.0, false));
        assertThat(sent.get(3).tools()).isEqualTo(catalog.allTools());
        assertThat(sent.get(3).transcript()).isNull();

        // Whatever was offered, the instructions are the same object of text and the context is separate.
        assertThat(sent).hasSize(4).allSatisfy(request -> {
            assertThat(request.system()).isEqualTo(AssistantPrompt.SYSTEM);
            assertThat(request.context()).contains("Current screen: TODAY", "Asia/Damascus");
        });
    }

    private static List<String> names(Request request) {
        return request.tools().stream().map(AssistantModel.Tool::name).toList();
    }

    private AssistantService service() {
        var arguments = json.createObjectNode().put("kind", "GREETING").put("heard", "مرحبا");
        var model = new AssistantModel() {
            @Override public boolean available() { return true; }
            @Override public boolean acceptsAudio() { return true; }
            @Override public Decision decide(Request request) {
                sent.add(request);
                return new Decision(List.of(new Call(AssistantCatalog.REPLY, arguments)));
            }
        };
        return new AssistantService(catalog, new ToolSelector(catalog), model, new AssistantLimits(properties()),
                null, null, null);
    }

    private static AssistantProperties properties() {
        return new AssistantProperties(true, "http://127.0.0.1:9/v1", "test-model", "unused", true, "required",
                Duration.ofSeconds(2), 600, 3, 10, 300);
    }
}
