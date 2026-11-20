package com.clinics.assistant;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.containsInAnyOrder;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowCallbackHandler;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.ResultActions;
import com.clinics.identity.RegistrationService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

/**
 * The assistant API on real MySQL with a scripted model. These tests prove the plumbing,
 * isolation and safety rules; they say nothing about how well a real model understands speech.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "assistant.per-doctor-per-minute=6"})
@AutoConfigureMockMvc
@ExtendWith(OutputCaptureExtension.class)
class AssistantIntegrationTest {
    private static final String PASSWORD = "Synthetic-test-only-123!";
    private static final String ZONE = "Asia/Damascus";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @MockitoBean AssistantModel model;

    private record Doctor(String clinic, String email, MockHttpSession session) {}

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        for (String table : List.of("appointments", "audit_events", "patient_attachments", "dental_visit_procedures",
                "dental_visits", "patients", "clinics", "doctors")) {
            jdbc.update("DELETE FROM " + table);
        }
        when(model.available()).thenReturn(true);
        when(model.acceptsAudio()).thenReturn(true);
    }

    @Test
    void requiresADoctorSessionAndCsrf() throws Exception {
        Doctor doctor = doctor("guard@example.test");
        byte[] body = json.writeValueAsBytes(Map.of("requestId", UUID.randomUUID().toString(),
                "transcript", "مواعيد اليوم", "context", on("TODAY")));
        mvc.perform(post("/api/assistant/drafts").with(csrf()).contentType(APPLICATION_JSON).content(body))
                .andExpect(status().isUnauthorized());
        mvc.perform(post("/api/assistant/drafts").session(doctor.session()).contentType(APPLICATION_JSON).content(body))
                .andExpect(status().isForbidden());
        mvc.perform(post("/api/assistant/drafts").with(user(doctor.email()).roles("STAFF")).with(csrf())
                .contentType(APPLICATION_JSON).content(body)).andExpect(status().isForbidden());
        mvc.perform(get("/api/assistant/capabilities")).andExpect(status().isUnauthorized());
        verify(model, never()).decide(any());
    }

    @Test
    void disabledAssistantIsReportedAndManualBookingStillWorks() throws Exception {
        when(model.available()).thenReturn(false);
        Doctor doctor = doctor("disabled@example.test");
        mvc.perform(get("/api/assistant/capabilities").session(doctor.session()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.enabled").value(false))
                .andExpect(jsonPath("$.audioInput").value(false))
                .andExpect(jsonPath("$.maxAudioSeconds").value(15));
        ask(doctor, "احجز لمريض", on("TODAY"))
                .andExpect(status().isServiceUnavailable())
                .andExpect(jsonPath("$.code").value("ASSISTANT_UNAVAILABLE"));
        mvc.perform(post("/api/appointments").session(doctor.session()).with(csrf())
                .header("Idempotency-Key", UUID.randomUUID().toString()).contentType(APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("newPatient", Map.of("name", "مريض يدوي", "phone", "0900000001"),
                        "arrivalAt", "2026-11-10T10:00:00+03:00"))))
                .andExpect(status().isCreated());
    }

    @Test
    void bookingDraftSelectsTheUniqueNamedPatientWithoutSendingRecordsToTheModel() throws Exception {
        Doctor doctor = doctor("book@example.test");
        String leila = patient(doctor, "ليلى حسن", "0944000001");
        patient(doctor, "سامي يوسف", "0933777888");
        String tomorrow = today().plusDays(1).toString();
        modelCalls("book_arrival", """
                {"heard": "احجز لليلى حسن بكرا الساعة عشرة ونص الصبح", "patient_name": "ليلى حسن",
                 "date": "%s", "time": "10:30", "time_period_stated": true}
                """.formatted(tomorrow));

        ask(doctor, "احجز لليلى حسن بكرا الساعة عشرة ونص الصبح", on("TODAY"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("DRAFT"))
                .andExpect(jsonPath("$.heard").value("احجز لليلى حسن بكرا الساعة عشرة ونص الصبح"))
                .andExpect(jsonPath("$.draft.target").value("BOOKING_CREATE"))
                .andExpect(jsonPath("$.draft.patientId").value(leila))
                .andExpect(jsonPath("$.draft.patientMatch").value("EXISTING"))
                .andExpect(jsonPath("$.draft.fields.date").value(tomorrow))
                .andExpect(jsonPath("$.draft.fields.time").value("10:30"))
                .andExpect(jsonPath("$.draft.fields.name").doesNotExist())
                .andExpect(jsonPath("$.draft.missingFields").isEmpty())
                .andExpect(jsonPath("$.draft.assumedFields").isEmpty());

        AssistantModel.Request sent = lastRequest();
        String everything = sent.system() + json.writeValueAsString(sent.tools());
        assertThat(everything).doesNotContain("0944000001", "سامي", "0933777888", leila);
        assertThat(sent.tools()).extracting(AssistantModel.Tool::name).containsExactlyInAnyOrder("book_arrival",
                "create_patient", "edit_patient", "find_patients", "open_day", "open_patient", "ask_clarification",
                "cannot_prepare");
        assertThat(sent.system()).contains(today().toString(), "Current screen: TODAY", ZONE);
    }

    @Test
    void sharedNamesNeedAChoiceAndUnknownNamesBecomeNewPatients() throws Exception {
        Doctor doctor = doctor("choices@example.test");
        String first = patient(doctor, "نور سالم", "0944000002");
        String second = patient(doctor, "نور سالم", "0944000003");
        modelCalls("book_arrival", """
                {"heard": "احجز لنور سالم الساعة ٤", "patient_name": "نور سالم", "time": "04:00"}
                """);
        ask(doctor, "احجز لنور سالم الساعة ٤", Map.of("screen", "TODAY", "viewedDate", "2026-12-01"))
                .andExpect(jsonPath("$.status").value("NEEDS_CLARIFICATION"))
                .andExpect(jsonPath("$.reason").value("PATIENT_AMBIGUOUS"))
                .andExpect(jsonPath("$.draft.target").value("BOOKING_CREATE"))
                .andExpect(jsonPath("$.draft.fields.date").value("2026-12-01"))
                .andExpect(jsonPath("$.draft.fields.time").value("16:00"))
                .andExpect(jsonPath("$.draft.assumedFields[0]").value("TIME"))
                .andExpect(jsonPath("$.choices.length()").value(3))
                .andExpect(jsonPath("$.choices[0].patientId").value(first))
                .andExpect(jsonPath("$.choices[0].phone").value("0944000002"))
                .andExpect(jsonPath("$.choices[1].patientId").value(second))
                .andExpect(jsonPath("$.choices[2].kind").value("NEW_PATIENT"));

        modelCalls("book_arrival", """
                {"heard": "احجز لسامر جديد", "patient_name": "سامر جديد"}
                """);
        ask(doctor, "احجز لسامر جديد", on("TODAY"))
                .andExpect(jsonPath("$.status").value("DRAFT"))
                .andExpect(jsonPath("$.draft.patientMatch").value("NEW"))
                .andExpect(jsonPath("$.draft.fields.name").value("سامر جديد"))
                .andExpect(jsonPath("$.draft.fields.date").value(today().toString()))
                .andExpect(jsonPath("$.draft.missingFields", containsInAnyOrder("TIME", "PHONE")));
    }

    @Test
    void matchingToleratesSpellingAndDigitScriptsButNeverCrossesClinics() throws Exception {
        Doctor owner = doctor("spell@example.test");
        Doctor other = doctor("spell-other@example.test");
        String fatima = patient(owner, "فاطمه علي", "٠٩٤٤١٢٣٤٥٦");
        String foreign = patient(other, "رامي فارس", "0955000000");

        modelCalls("open_patient", "{\"heard\": \"افتح ملف فاطمة على\", \"patient_name\": \"فاطمة على\"}");
        ask(owner, "افتح ملف فاطمة على", on("TODAY"))
                .andExpect(jsonPath("$.draft.target").value("PATIENT_RECORD"))
                .andExpect(jsonPath("$.draft.patientId").value(fatima));

        modelCalls("open_patient", "{\"heard\": \"افتح ملف صاحب الرقم\", \"patient_phone\": \"0944 123 456\"}");
        ask(owner, "افتح ملف صاحب الرقم ٠٩٤٤١٢٣٤٥٦", on("TODAY"))
                .andExpect(jsonPath("$.draft.patientId").value(fatima));

        modelCalls("open_patient", "{\"heard\": \"افتح ملف رامي فارس\", \"patient_name\": \"رامي فارس\"}");
        ask(owner, "افتح ملف رامي فارس", on("TODAY"))
                .andExpect(jsonPath("$.status").value("DRAFT"))
                .andExpect(jsonPath("$.reason").value("PATIENT_NOT_FOUND"))
                .andExpect(jsonPath("$.draft.target").value("PATIENT_SEARCH"))
                .andExpect(jsonPath("$.draft.fields.query").value("رامي فارس"))
                .andExpect(jsonPath("$.draft.patientId").doesNotExist());

        ask(owner, "احجزله بكرا", Map.of("screen", "PATIENT_RECORD", "patientId", foreign))
                .andExpect(status().isNotFound());
        verify(model, times(3)).decide(any());
    }

    @Test
    void theOpenRecordLetsTheDoctorReferToThePatient() throws Exception {
        Doctor doctor = doctor("context@example.test");
        String patient = patient(doctor, "هدى كريم", "0944000004");
        modelCalls("edit_patient", "{\"heard\": \"غيّر رقمها لـ 0933000000\", \"new_phone\": \"0933000000\"}");
        ask(doctor, "غيّر رقمها لـ 0933000000", Map.of("screen", "PATIENT_RECORD", "patientId", patient))
                .andExpect(jsonPath("$.draft.target").value("PATIENT_EDIT"))
                .andExpect(jsonPath("$.draft.patientId").value(patient))
                .andExpect(jsonPath("$.draft.fields.phone").value("0933000000"))
                .andExpect(jsonPath("$.draft.fields.name").doesNotExist());
        assertThat(lastRequest().system()).contains("A patient record is open: yes").doesNotContain("هدى");
    }

    @Test
    void refusalsUnknownFunctionsAndAmbiguousIntentNeverProduceAWrongDraft() throws Exception {
        Doctor doctor = doctor("refuse@example.test");
        modelCalls("delete_patient", "{\"heard\": \"احذف\"}");
        ask(doctor, "احذف المريض", on("TODAY"))
                .andExpect(jsonPath("$.status").value("UNSUPPORTED"))
                .andExpect(jsonPath("$.reason").value("NOT_UNDERSTOOD"))
                .andExpect(jsonPath("$.draft").doesNotExist());
        modelCalls("cannot_prepare", "{\"heard\": \"اطبع فاتورة\", \"reason\": \"NOT_SUPPORTED\"}");
        ask(doctor, "اطبع فاتورة", on("TODAY")).andExpect(jsonPath("$.reason").value("NOT_SUPPORTED"));
        when(model.decide(any())).thenReturn(new AssistantModel.Decision("open_day", json.readTree("{}"), true));
        ask(doctor, "مواعيد اليوم وافتح ملف ليلى", on("TODAY")).andExpect(jsonPath("$.reason").value("MULTIPLE_REQUESTS"));
        when(model.decide(any())).thenReturn(AssistantModel.Decision.none());
        ask(doctor, "همم", on("TODAY")).andExpect(jsonPath("$.reason").value("NOT_UNDERSTOOD"));
        modelCalls("ask_clarification", "{\"heard\": \"ليلى\", \"options\": [\"open_patient\", \"edit_patient\", \"bogus\"]}");
        ask(doctor, "ليلى", on("TODAY"))
                .andExpect(jsonPath("$.status").value("NEEDS_CLARIFICATION"))
                .andExpect(jsonPath("$.reason").value("INTENT_AMBIGUOUS"))
                .andExpect(jsonPath("$.choices.length()").value(2))
                .andExpect(jsonPath("$.choices[0].action").value("open_patient"))
                .andExpect(jsonPath("$.choices[0].label").value("فتح ملف مريض"))
                .andExpect(jsonPath("$.draft").doesNotExist());
    }

    @Test
    void aChosenActionRestrictsTheModelAndUnknownActionsAreRejected() throws Exception {
        Doctor doctor = doctor("hint@example.test");
        modelCalls("edit_patient", "{\"heard\": \"ليلى\"}");
        ask(doctor, "ليلى", on("TODAY"), "edit_patient").andExpect(status().isOk());
        assertThat(lastRequest().tools()).extracting(AssistantModel.Tool::name)
                .containsExactly("edit_patient", "cannot_prepare");
        ask(doctor, "ليلى", on("TODAY"), "drop_tables").andExpect(status().isBadRequest());
    }

    @Test
    void audioIsValidatedAndSentInline() throws Exception {
        Doctor doctor = doctor("audio@example.test");
        modelCalls("find_patients", "{\"heard\": \"دوّر على سالم\", \"query\": \"سالم\"}");
        audio(doctor, WavClipTest.wav(16_000, 1, 16, 1.0, false))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.heard").value("دوّر على سالم"))
                .andExpect(jsonPath("$.draft.target").value("PATIENT_SEARCH"))
                .andExpect(jsonPath("$.draft.fields.query").value("سالم"));
        AssistantModel.Request sent = lastRequest();
        assertThat(sent.wav()).hasSize(44 + 32_000);
        assertThat(sent.transcript()).isNull();

        audio(doctor, WavClipTest.wav(16_000, 1, 16, 0.1, false))
                .andExpect(jsonPath("$.status").value("UNSUPPORTED"))
                .andExpect(jsonPath("$.reason").value("NO_SPEECH"));
        audio(doctor, WavClipTest.wav(16_000, 1, 16, 16.0, false))
                .andExpect(status().isPayloadTooLarge()).andExpect(jsonPath("$.code").value("AUDIO_TOO_LARGE"));
        audio(doctor, "RIFF....not a wave file at all, only padding text".getBytes())
                .andExpect(status().isUnsupportedMediaType()).andExpect(jsonPath("$.code").value("UNSUPPORTED_AUDIO"));
        audio(doctor, new byte[WavClip.MAX_BYTES + 10])
                .andExpect(status().isPayloadTooLarge()).andExpect(jsonPath("$.code").value("AUDIO_TOO_LARGE"));
        verify(model, times(1)).decide(any());

        when(model.acceptsAudio()).thenReturn(false);
        audio(doctor, WavClipTest.wav(16_000, 1, 16, 1.0, false)).andExpect(status().isServiceUnavailable());
    }

    @Test
    void providerFailuresKeepStableCodesAndTheRateLimitApplies() throws Exception {
        Doctor doctor = doctor("limits@example.test");
        when(model.decide(any())).thenThrow(AssistantErrors.timeout());
        ask(doctor, "مواعيد اليوم", on("TODAY"))
                .andExpect(status().isGatewayTimeout()).andExpect(jsonPath("$.code").value("ASSISTANT_TIMEOUT"));
        doReturn(new AssistantModel.Decision("open_day", json.readTree("{\"heard\": \"مواعيد اليوم\"}"), false))
                .when(model).decide(any());
        for (int request = 0; request < 5; request++) {
            ask(doctor, "مواعيد اليوم", on("TODAY")).andExpect(status().isOk());
        }
        ask(doctor, "مواعيد اليوم", on("TODAY"))
                .andExpect(status().isTooManyRequests()).andExpect(jsonPath("$.code").value("ASSISTANT_RATE_LIMITED"));
    }

    @Test
    void invalidRequestsAreRejectedBeforeTheModel() throws Exception {
        Doctor doctor = doctor("invalid@example.test");
        ask(doctor, "ا".repeat(501), on("TODAY")).andExpect(status().isBadRequest());
        ask(doctor, "مواعيد", on("NOT_A_SCREEN")).andExpect(status().isBadRequest());
        ask(doctor, "مواعيد", Map.of("screen", "TODAY",
                "filledFields", List.of("DATE", "TIME", "QUERY", "NAME", "PHONE", "DATE"))).andExpect(status().isBadRequest());
        mvc.perform(post("/api/assistant/drafts").session(doctor.session()).with(csrf()).contentType(APPLICATION_JSON)
                .content("{\"requestId\": \"" + UUID.randomUUID() + "\", \"transcript\": \"x\", "
                        + "\"context\": {\"screen\": \"TODAY\"}, \"clinicId\": \"x\"}"))
                .andExpect(status().isBadRequest());
        verify(model, never()).decide(any());
    }

    @Test
    void assistantRequestsNeverWriteOrLogClinicalData(CapturedOutput output) throws Exception {
        Doctor doctor = doctor("silent@example.test");
        patient(doctor, "وفاء ناصر", "0944777111");
        patient(doctor, "وفاء ناصر", "0944777222");
        Map<String, Long> before = checksums();

        modelCalls("book_arrival", "{\"heard\": \"احجز لوفاء ناصر\", \"patient_name\": \"وفاء ناصر\", "
                + "\"time\": \"09:00\", \"time_period_stated\": true}");
        ask(doctor, "احجز لوفاء ناصر الساعة تسعة الصبح", on("TODAY"))
                .andExpect(jsonPath("$.status").value("NEEDS_CLARIFICATION"));
        modelCalls("create_patient", "{\"heard\": \"سجل مريض جديد وفاء ناصر\", \"name\": \"وفاء ناصر\", \"phone\": \"0944777333\"}");
        ask(doctor, "سجل مريض جديد وفاء ناصر", on("TODAY"))
                .andExpect(jsonPath("$.draft.target").value("PATIENT_CREATE"))
                .andExpect(jsonPath("$.reason").value("SIMILAR_PATIENT_EXISTS"));
        modelCalls("edit_patient", "{\"heard\": \"غير رقم وفاء\", \"patient_phone\": \"0944777111\", \"new_phone\": \"0944777999\"}");
        ask(doctor, "غير رقم وفاء", on("TODAY"))
                .andExpect(jsonPath("$.draft.target").value("PATIENT_EDIT"))
                .andExpect(jsonPath("$.draft.fields.phone").value("0944777999"));
        audio(doctor, WavClipTest.wav(16_000, 1, 16, 1.0, false)).andExpect(status().isOk());

        assertThat(checksums()).as("The assistant must not change any table").isEqualTo(before);
        assertThat(output.getAll()).contains("Assistant request")
                .doesNotContain("وفاء", "0944777", "احجز", "سجل");
    }

    private Doctor doctor(String email) throws Exception {
        var registered = registrations.register(new RegistrationService.Registration(email, PASSWORD, "عيادة تجريبية", ZONE));
        var login = mvc.perform(post("/api/auth/login").with(csrf()).param("email", email).param("password", PASSWORD))
                .andExpect(status().isNoContent()).andReturn();
        return new Doctor(registered.clinic().id(), email, (MockHttpSession) login.getRequest().getSession(false));
    }

    private String patient(Doctor doctor, String name, String phone) throws Exception {
        return body(mvc.perform(post("/api/patients").session(doctor.session()).with(csrf()).contentType(APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("name", name, "phone", phone))))
                .andExpect(status().isCreated()).andReturn()).path("id").asText();
    }

    private void modelCalls(String function, String arguments) throws Exception {
        when(model.decide(any())).thenReturn(new AssistantModel.Decision(function, json.readTree(arguments), false));
    }

    private AssistantModel.Request lastRequest() {
        var captor = ArgumentCaptor.forClass(AssistantModel.Request.class);
        verify(model, org.mockito.Mockito.atLeastOnce()).decide(captor.capture());
        return captor.getValue();
    }

    private ResultActions ask(Doctor doctor, String transcript, Map<String, ?> context) throws Exception {
        return ask(doctor, transcript, context, null);
    }

    private ResultActions ask(Doctor doctor, String transcript, Map<String, ?> context, String action) throws Exception {
        var request = new LinkedHashMap<String, Object>();
        request.put("requestId", UUID.randomUUID().toString());
        request.put("transcript", transcript);
        request.put("context", context);
        if (action != null) request.put("action", action);
        return mvc.perform(post("/api/assistant/drafts").session(doctor.session()).with(csrf())
                .contentType(APPLICATION_JSON).content(json.writeValueAsBytes(request)));
    }

    private ResultActions audio(Doctor doctor, byte[] wav) throws Exception {
        var request = new MockMultipartFile("request", "", "application/json", json.writeValueAsBytes(
                Map.of("requestId", UUID.randomUUID().toString(), "context", on("TODAY"))));
        return mvc.perform(multipart("/api/assistant/drafts/audio")
                .file(new MockMultipartFile("audio", "clip.wav", "audio/wav", wav)).file(request)
                .session(doctor.session()).with(csrf()));
    }

    private static Map<String, String> on(String screen) {
        return Map.of("screen", screen);
    }

    private static LocalDate today() {
        return LocalDate.now(ZoneId.of(ZONE));
    }

    private JsonNode body(MvcResult result) throws Exception {
        return json.readTree(result.getResponse().getContentAsByteArray());
    }

    private Map<String, Long> checksums() {
        var tables = jdbc.queryForList("SELECT table_name FROM information_schema.tables "
                + "WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE'", String.class);
        var sums = new TreeMap<String, Long>();
        for (String table : tables) {
            jdbc.query("CHECKSUM TABLE `" + table + "`", (RowCallbackHandler) row -> sums.put(table, row.getLong(2)));
        }
        assertThat(sums).containsKeys("patients", "appointments", "audit_events", "dental_visits");
        return sums;
    }
}
