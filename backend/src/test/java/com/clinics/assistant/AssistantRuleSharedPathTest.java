package com.clinics.assistant;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;
import java.util.UUID;
import java.util.function.Supplier;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import com.clinics.appointments.AppointmentLookup;
import com.clinics.appointments.AppointmentService.Appointment;
import com.clinics.appointments.AppointmentService.ArrivalStatus;
import com.clinics.assistant.AssistantDtos.AnswerKind;
import com.clinics.assistant.AssistantDtos.Context;
import com.clinics.assistant.AssistantDtos.Result;
import com.clinics.assistant.AssistantDtos.Status;
import com.clinics.assistant.AssistantDtos.TextRequest;
import com.clinics.assistant.AssistantModel.Call;
import com.clinics.assistant.AssistantModel.Decision;
import com.clinics.identity.Actor;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.Role;
import com.clinics.patients.PatientLookup;
import com.clinics.patients.PatientService.Patient;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * A request a rule answers and a request the model answers share one path: the same actions, the
 * same read-only resolution, the same result. The only differences are that the rule's request
 * never reaches the model and never takes a rate-limit permit. Collaborators are mocks; there is
 * no Spring context, database, or network.
 */
class AssistantRuleSharedPathTest {
    private static final ZoneId ZONE = ZoneId.of("Asia/Damascus");
    /** The clinic's doctor, who holds every permission. */
    private static final Actor CLINIC = new Actor(new ClinicContext.Clinic("clinic", "doctor", "عيادة تجريبية",
            ZONE.getId()), "doctor", Role.DOCTOR, null, java.util.Set.of());
    private static final Context TODAY_SCREEN = new Context(AssistantScreen.TODAY, List.of(), null, null);
    private static final Patient LEILA = new Patient("patient-1", "ليلى حسن", "0944000001", null, null, false, null,
            null, null, null, Instant.EPOCH, 0, List.of(), false);

    private final ObjectMapper json = new JsonMapper();
    private final AssistantModel model = mock(AssistantModel.class);
    private final AssistantLimits limits = mock(AssistantLimits.class);
    private final DraftResolver resolver = mock(DraftResolver.class);
    private final PatientLookup patients = mock(PatientLookup.class);
    private final AppointmentLookup appointments = mock(AppointmentLookup.class);
    private AssistantCatalog catalog;
    private AssistantService service;

    @BeforeEach
    void wireTheServiceWithRealActionsOverMockedPorts() {
        when(model.available()).thenReturn(true);
        when(model.acceptsAudio()).thenReturn(true);
        when(limits.acquire(any())).thenReturn(() -> { });
        // The read-only transaction is Spring's; here it only has to run the work it is given.
        when(resolver.read(any())).thenAnswer(call -> call.<Supplier<?>>getArgument(0).get());
        when(patients.matchName(eq(CLINIC), eq("ليلى حسن"), anyInt())).thenReturn(List.of(LEILA));
        when(appointments.forDay(eq(CLINIC), any())).thenReturn(List.of(new Appointment("appointment-1", LEILA.id(),
                LEILA.name(), LEILA.phone(), Instant.EPOCH, ArrivalStatus.BOOKED, 0, List.of(), true, null, null, null,
                false)));
        var matcher = new PatientMatcher(patients);
        catalog = new AssistantCatalog(List.of(new OpenDayAction(), new OpenStatisticsAction(), new FindPatientsAction(),
                new OpenPatientAction(matcher), new ChangeAppointmentStatusAction(matcher, appointments)), json);
        service = new AssistantService(catalog, new ToolSelector(catalog), model, limits, resolver, patients,
                mock(ClinicQuestions.class));
    }

    @Test
    void aRuleMatchedRequestNeverCallsTheModelAndNeverTakesAPermit() {
        LocalDate before = LocalDate.now(ZONE);

        Result arrived = ask("ليلى حسن وصلت", null);
        assertThat(arrived.status()).isEqualTo(Status.DRAFT);
        assertThat(arrived.heard()).isEqualTo("ليلى حسن وصلت");
        assertThat(arrived.draft().target()).isEqualTo(AssistantScreen.APPOINTMENT_STATUS);
        assertThat(arrived.draft().patientId()).isEqualTo(LEILA.id());
        assertThat(arrived.draft().fields().get(AssistantField.STATUS)).isEqualTo("ARRIVED");

        Result missed = ask("ليلى حسن ما إجت", null);
        assertThat(missed.draft().patientId()).isEqualTo(LEILA.id());
        assertThat(missed.draft().fields().get(AssistantField.STATUS)).isEqualTo("NO_SHOW");

        Result unknown = ask("سامر خليل وصل", null);
        assertThat(unknown.status()).isEqualTo(Status.ANSWER);
        assertThat(unknown.answer().kind()).isEqualTo(AnswerKind.PATIENT_NOT_FOUND);

        Result record = ask("افتح ملف ليلى حسن", null);
        assertThat(record.draft().target()).isEqualTo(AssistantScreen.PATIENT_RECORD);
        assertThat(record.draft().patientId()).isEqualTo(LEILA.id());

        Result search = ask("دوّر على سالم", null);
        assertThat(search.draft().target()).isEqualTo(AssistantScreen.PATIENT_SEARCH);
        assertThat(search.draft().fields().get(AssistantField.QUERY)).isEqualTo("سالم");

        Result tomorrow = ask("مواعيد بكرا", null);
        assertThat(tomorrow.draft().target()).isEqualTo(AssistantScreen.TODAY);
        // The clinic's own day, read on either side of the call in case midnight passes between them.
        assertThat(tomorrow.draft().fields().get(AssistantField.DATE))
                .isIn(before.plusDays(1).toString(), LocalDate.now(ZONE).plusDays(1).toString());

        Result statistics = ask("افتح إحصاءات هذا الشهر", null);
        assertThat(statistics.draft().target()).isEqualTo(AssistantScreen.STATISTICS);
        assertThat(statistics.draft().fields().get(AssistantField.PERIOD)).isEqualTo("THIS_MONTH");

        assertThat(ask("مرحبا", null).answer().kind()).isEqualTo(AnswerKind.GREETING);
        assertThat(ask("شكرًا عيني", null).answer().kind()).isEqualTo(AnswerKind.THANKS);
        Result help = ask("بماذا تستطيع مساعدتي؟", null);
        assertThat(help.answer().kind()).isEqualTo(AnswerKind.HELP);
        assertThat(help.answer().items()).isEqualTo(catalog.help());

        verify(model, never()).decide(any());
        verifyNoInteractions(limits);
        // The seven tasks were resolved inside the read-only transaction, as a model's call is.
        verify(resolver, times(7)).read(any());
    }

    @Test
    void aNearMissCallsTheModelOnceAndTakesOnePermit() throws Exception {
        when(model.decide(any())).thenReturn(Decision.of("change_appointment_status", json.readTree(
                "{\"heard\": \"ليلى حسن وصلت متأخرة\", \"patient_name\": \"ليلى حسن\", \"status\": \"ARRIVED\"}")));

        Result result = ask("ليلى حسن وصلت متأخرة", null);

        assertThat(result.draft().patientId()).isEqualTo(LEILA.id());
        var sent = ArgumentCaptor.forClass(AssistantModel.Request.class);
        verify(model, times(1)).decide(sent.capture());
        assertThat(sent.getValue().transcript()).isEqualTo("ليلى حسن وصلت متأخرة");
        verify(limits, times(1)).acquire(CLINIC.accountId());
    }

    /**
     * The same words, once left to the rules and once pinned to an action (which always goes to the
     * model), with the model returning the very call the rule synthesises: the results are equal.
     */
    @Test
    void aRuleAndTheModelGiveTheSameResultForTheSameCall() {
        String[][] requests = {
                {"ليلى حسن وصلت", "change_appointment_status"},
                {"ليلى حسن ما إجت", "change_appointment_status"},
                {"سامر خليل وصل", "change_appointment_status"},
                {"افتح ملف ليلى حسن", "open_patient"},
                {"ملف سامر خليل", "open_patient"},
                {"ابحث عن سالم", "find_patients"},
                {"مواعيد مبارح", "open_day"},
                {"الإحصاءات هالأسبوع", "open_statistics"},
                {"هلا دكتور شلونك", AssistantCatalog.QUESTION},
                {"شكرا", AssistantCatalog.QUESTION},
                {"شو بتقدر تعمل", AssistantCatalog.QUESTION}};
        int modelCalls = 0;
        for (String[] request : requests) {
            UUID id = UUID.randomUUID();
            Call call = RuleRouter.route(request[0], LocalDate.now(ZONE)).orElseThrow();
            Result byRule = service.fromText(CLINIC, new TextRequest(id, request[0], TODAY_SCREEN, null));
            verify(model, times(modelCalls)).decide(any());

            when(model.decide(any())).thenReturn(new Decision(List.of(call)));
            Result byModel = service.fromText(CLINIC, new TextRequest(id, request[0], TODAY_SCREEN, request[1]));
            verify(model, times(++modelCalls)).decide(any());

            assertThat(byRule).as(request[0]).isEqualTo(byModel);
        }
        verify(limits, times(requests.length)).acquire(CLINIC.accountId());
    }

    @Test
    void aPinnedActionAndAudioAlwaysGoToTheModel() throws Exception {
        when(model.decide(any())).thenReturn(Decision.of("open_day", json.readTree("{\"heard\": \"مواعيد اليوم\"}")));

        ask("مواعيد اليوم", "open_day");
        verify(model, times(1)).decide(any());

        service.fromAudio(CLINIC, new AssistantDtos.AudioRequest(UUID.randomUUID(), TODAY_SCREEN, null),
                WavClipTest.wav(16_000, 1, 16, 1.0, false));
        verify(model, times(2)).decide(any());
        verify(limits, times(2)).acquire(CLINIC.accountId());
    }

    /** A rule still needs the assistant switched on, and still checks that the open record is the clinic's. */
    @Test
    void aRuleDoesNotBypassAvailabilityOrTheOpenRecordCheck() {
        var open = new Context(AssistantScreen.PATIENT_RECORD, List.of(), UUID.randomUUID(), null);
        when(patients.get(CLINIC, open.patientId().toString())).thenThrow(com.clinics.shared.ApiException.notFound());
        org.assertj.core.api.Assertions.assertThatThrownBy(() -> service.fromText(CLINIC,
                new TextRequest(UUID.randomUUID(), "مواعيد اليوم", open, null)))
                .isInstanceOf(com.clinics.shared.ApiException.class);

        when(model.available()).thenReturn(false);
        org.assertj.core.api.Assertions.assertThatThrownBy(() -> ask("مواعيد اليوم", null))
                .isInstanceOf(com.clinics.shared.ApiException.class);
        verify(model, never()).decide(any());
    }

    private Result ask(String transcript, String action) {
        return service.fromText(CLINIC, new TextRequest(UUID.randomUUID(), transcript, TODAY_SCREEN, action));
    }
}
