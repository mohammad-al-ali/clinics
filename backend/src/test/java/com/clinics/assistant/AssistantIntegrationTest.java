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
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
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
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowCallbackHandler;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.ResultActions;
import com.clinics.TestAccounts;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.Permission;
import com.clinics.identity.RegistrationService;
import com.clinics.identity.Role;
import com.clinics.identity.StaffService;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * The assistant API on real MySQL with a scripted model. These tests prove the plumbing,
 * isolation and safety rules; they say nothing about how well a real model understands speech.
 */
@SpringBootTest(properties = {"server.servlet.session.cookie.secure=false", "assistant.per-doctor-per-minute=6"})
@AutoConfigureMockMvc
@ExtendWith(OutputCaptureExtension.class)
class AssistantIntegrationTest {
    private static final String PASSWORD = TestAccounts.DOCTOR_PIN;
    private static final String ZONE = "Asia/Damascus";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired RegistrationService registrations;
    @Autowired StaffService staff;
    @Autowired ClinicContext clinics;
    @MockitoBean AssistantModel model;

    private record Doctor(String clinic, String email, MockHttpSession session) {}

    @BeforeEach
    void clearDisposableDatabase() {
        String database = jdbc.queryForObject("SELECT DATABASE()", String.class);
        assertThat(database).as("Tests must never target an application database").startsWith("clinics_test_");
        jdbc.update("UPDATE ledger_entries SET reverses_id = NULL");
        for (String table : List.of("ledger_entries", "appointments", "audit_events", "patient_attachments", "dental_visit_procedures",
                "dental_visits", "patient_medical_history_revisions", "patient_medical_histories", "patients",
                "membership_permissions", "clinic_memberships", "clinics", "accounts", "login_throttle")) {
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
        // What a caller may do comes from the membership: a secretary whose ASSISTANT_USE was removed is refused.
        var owner = TestAccounts.find(clinics, jdbc, doctor.email()).orElseThrow();
        var member = staff.addMember(owner, TestAccounts.secretary("guard-staff@example.test"));
        var permissions = new java.util.HashSet<>(Role.SECRETARY.preset());
        permissions.remove(Permission.ASSISTANT_USE);
        staff.setPermissions(owner, member.id(), permissions);
        var secretary = (MockHttpSession) mvc.perform(post("/api/auth/login").with(csrf())
                .param("identifier", TestAccounts.phone("guard-staff@example.test")).param("password", TestAccounts.PIN))
                .andExpect(status().isNoContent()).andReturn().getRequest().getSession(false);
        mvc.perform(post("/api/assistant/drafts").session(secretary).with(csrf())
                .contentType(APPLICATION_JSON).content(body)).andExpect(status().isForbidden());
        mvc.perform(get("/api/assistant/capabilities").session(secretary)).andExpect(status().isForbidden());
        mvc.perform(post("/api/assistant/drafts").with(user("nobody@example.test").roles("DOCTOR")).with(csrf())
                .contentType(APPLICATION_JSON).content(body)).andExpect(status().isUnauthorized());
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
        String everything = sent.system() + sent.context() + json.writeValueAsString(sent.tools());
        assertThat(everything).doesNotContain("0944000001", "سامي", "0933777888", leila);
        // A typed booking is offered the appointment functions and the three built-in ones, not the whole catalogue.
        assertThat(sent.tools()).extracting(AssistantModel.Tool::name).containsExactlyInAnyOrder("book_arrival",
                "change_appointment_status", "open_day", "open_patient", "reschedule_appointment", "answer_clinic_question",
                "ask_clarification", "reply");
        // The instructions never change; the date and the screen travel with the request.
        assertThat(sent.system()).isEqualTo(AssistantPrompt.SYSTEM).doesNotContain(today().toString(), ZONE);
        assertThat(sent.context()).contains(today().toString(), "Current screen: TODAY", ZONE);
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
                .andExpect(jsonPath("$.draft.missingFields", containsInAnyOrder("TIME")));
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
        // «افتح ملف <الاسم>» is answered by a rule (D45), through the same matching; only the phone
        // request reached the model.
        verify(model, times(1)).decide(any());
    }

    @Test
    void patientDraftsCarryTheRecordFieldsAndReportWhatIsMissing() throws Exception {
        Doctor doctor = doctor("record-draft@example.test");
        modelCalls("create_patient", """
                {"heard": "سجل مريضة جديدة اسمها لينا حسن عمرها 34 من المزة معلمة عرفتنا من فيسبوك",
                 "name": "لينا حسن", "sex": "FEMALE", "age_years": 34, "address": "المزة", "occupation": "معلمة",
                 "referral_source": "SOCIAL_MEDIA", "birth_date": "2999-01-01"}
                """);
        ask(doctor, "سجل مريضة جديدة اسمها لينا حسن عمرها 34 من المزة معلمة عرفتنا من فيسبوك", on("TODAY"))
                .andExpect(jsonPath("$.draft.target").value("PATIENT_CREATE"))
                .andExpect(jsonPath("$.draft.fields.sex").value("FEMALE"))
                .andExpect(jsonPath("$.draft.fields.age").value("34"))
                .andExpect(jsonPath("$.draft.fields.birthDate").doesNotExist())
                .andExpect(jsonPath("$.draft.fields.address").value("المزة"))
                .andExpect(jsonPath("$.draft.fields.occupation").value("معلمة"))
                .andExpect(jsonPath("$.draft.fields.referralSource").value("SOCIAL_MEDIA"))
                .andExpect(jsonPath("$.draft.missingFields", containsInAnyOrder("PHONE")));

        String patient = patient(doctor, "هدى كريم", "0944000099");
        modelCalls("edit_patient", """
                {"heard": "مواليدها 1988 شهر 3 يوم 12 وصارت ساكنة بالمنصور", "new_birth_date": "1988-03-12",
                 "new_address": "المنصور", "new_sex": "maybe"}
                """);
        ask(doctor, "مواليدها 1988 شهر 3 يوم 12 وصارت ساكنة بالمنصور", Map.of("screen", "PATIENT_RECORD", "patientId", patient))
                .andExpect(jsonPath("$.draft.target").value("PATIENT_EDIT"))
                .andExpect(jsonPath("$.draft.fields.birthDate").value("1988-03-12"))
                .andExpect(jsonPath("$.draft.fields.address").value("المنصور"))
                .andExpect(jsonPath("$.draft.fields.sex").doesNotExist());
    }

    @Test
    void medicalHistoryIsFilledByVoiceAndAlertsAreAnsweredFromTheRecord() throws Exception {
        Doctor doctor = doctor("alerts@example.test");
        String patient = patient(doctor, "ليلى حسن", "0944000777");
        modelCalls("fill_medical_history", """
                {"heard": "عندها سكري وبتاخد مميع", "conditions": ["DIABETES", "ANTICOAGULANT", "NOT_A_CODE"],
                 "medications": "وارفارين"}
                """);
        ask(doctor, "عندها سكري وبتاخد مميع", Map.of("screen", "PATIENT_RECORD", "patientId", patient))
                .andExpect(jsonPath("$.draft.target").value("MEDICAL_HISTORY_EDIT"))
                .andExpect(jsonPath("$.draft.patientId").value(patient))
                .andExpect(jsonPath("$.draft.fields.conditions").value("DIABETES,ANTICOAGULANT"))
                .andExpect(jsonPath("$.draft.fields.medications").value("وارفارين"));
        assertThat(lastRequest().tools()).extracting(AssistantModel.Tool::name).contains("fill_medical_history");

        modelCalls("answer_clinic_question", "{\"heard\": \"هل عندها حساسية\", \"metric\": \"PATIENT_ALERTS\", "
                + "\"about_open_record\": true}");
        ask(doctor, "هل عندها حساسية؟", Map.of("screen", "PATIENT_RECORD", "patientId", patient))
                .andExpect(jsonPath("$.answer.text").value("ليلى حسن: لم يُسجَّل التاريخ الطبي بعد."));
        mvc.perform(put("/api/patients/" + patient + "/medical-history").session(doctor.session()).with(csrf())
                .contentType(APPLICATION_JSON).content("{\"conditions\": [\"DIABETES\", \"ALLERGY_PENICILLIN\", "
                        + "\"SMOKING\"], \"version\": 0}")).andExpect(status().isOk());
        ask(doctor, "هل عندها حساسية؟", Map.of("screen", "PATIENT_RECORD", "patientId", patient))
                .andExpect(jsonPath("$.answer.text").value("ليلى حسن: حساسية البنسلين، سكري."))
                .andExpect(jsonPath("$.answer.items[0].detail").value("خطر عالٍ"))
                .andExpect(jsonPath("$.answer.items.length()").value(2));
    }

    @Test
    void appointmentRequestsPrepareTheChangeForTheDoctorToConfirm() throws Exception {
        Doctor doctor = doctor("appointment-actions@example.test");
        String leila = patient(doctor, "ليلى حسن", "0944000444");
        patient(doctor, "سامي يوسف", "0944000445");
        book(doctor, leila, today() + "T23:30:00+03:00");
        String next = book(doctor, leila, today().plusDays(2) + "T10:00:00+03:00");
        Map<String, Object> todayScreen = Map.of("screen", "TODAY", "viewedDate", today().toString());

        modelCalls("book_arrival", """
                {"heard": "احجز لليلى حسن بكرا الساعة عشرة ونص الصبح لتنظيف", "patient_name": "ليلى حسن",
                 "time": "10:30", "time_period_stated": true, "reason": "CLEANING", "note": "تفضّل الصباح"}
                """);
        ask(doctor, "احجز لليلى حسن بكرا الساعة عشرة ونص الصبح لتنظيف", todayScreen)
                .andExpect(jsonPath("$.draft.fields.reason").value("CLEANING"))
                .andExpect(jsonPath("$.draft.fields.note").value("تفضّل الصباح"));

        modelCalls("change_appointment_status", "{\"heard\": \"ليلى حسن وصلت\", \"patient_name\": \"ليلى حسن\", "
                + "\"status\": \"ARRIVED\"}");
        ask(doctor, "ليلى حسن وصلت", todayScreen)
                .andExpect(jsonPath("$.status").value("DRAFT"))
                .andExpect(jsonPath("$.draft.target").value("APPOINTMENT_STATUS"))
                .andExpect(jsonPath("$.draft.patientId").value(leila))
                .andExpect(jsonPath("$.draft.fields.status").value("ARRIVED"))
                .andExpect(jsonPath("$.draft.fields.date").value(today().toString()));

        modelCalls("change_appointment_status", "{\"heard\": \"سامي يوسف ما إجا\", \"patient_name\": \"سامي يوسف\", "
                + "\"status\": \"NO_SHOW\"}");
        ask(doctor, "سامي يوسف ما إجا", todayScreen)
                .andExpect(jsonPath("$.status").value("ANSWER"))
                .andExpect(jsonPath("$.answer.text").value("سامي يوسف: لا يوجد موعد اليوم."));

        modelCalls("reschedule_appointment", """
                {"heard": "أجّل موعد ليلى حسن للساعة خمسة المسا", "patient_name": "ليلى حسن", "time": "17:00",
                 "time_period_stated": true}
                """);
        ask(doctor, "أجّل موعد ليلى حسن للساعة خمسة المسا", todayScreen)
                .andExpect(jsonPath("$.draft.target").value("APPOINTMENT_RESCHEDULE"))
                .andExpect(jsonPath("$.draft.patientId").value(leila))
                .andExpect(jsonPath("$.draft.fields.time").value("17:00"))
                .andExpect(jsonPath("$.draft.appointmentId").value(org.hamcrest.Matchers.anyOf(
                        org.hamcrest.Matchers.equalTo(next), org.hamcrest.Matchers.notNullValue())));
        mvc.perform(get("/api/appointments").session(doctor.session()).param("date", today().toString()))
                .andExpect(jsonPath("$[0].status").value("BOOKED"));

        // With two patients of that name the doctor chooses, and the said time stays in the draft.
        patient(doctor, "ليلى حسن", "0944000446");
        modelCalls("reschedule_appointment", """
                {"heard": "أجّل موعد ليلى حسن للساعة خمسة المسا", "patient_name": "ليلى حسن", "time": "17:00",
                 "time_period_stated": true}
                """);
        ask(doctor, "أجّل موعد ليلى حسن للساعة خمسة المسا", todayScreen)
                .andExpect(jsonPath("$.status").value("NEEDS_CLARIFICATION"))
                .andExpect(jsonPath("$.choices.length()").value(2))
                .andExpect(jsonPath("$.draft.target").value("APPOINTMENT_RESCHEDULE"))
                .andExpect(jsonPath("$.draft.fields.time").value("17:00"))
                .andExpect(jsonPath("$.draft.appointmentId").doesNotExist());
    }

    @Test
    void visitsAndRecordSectionsArePreparedWithoutSaving() throws Exception {
        Doctor doctor = doctor("visit-actions@example.test");
        String leila = patient(doctor, "ليلى حسن", "0944000444");
        Map<String, Object> todayScreen = Map.of("screen", "TODAY", "viewedDate", today().toString());

        // A visit: known procedure codes in order, a valid tooth kept, a wrong one and an unknown code dropped.
        modelCalls("record_visit", """
                {"heard": "سجّل زيارة لليلى حسن: حشوة على ستة وأربعين وتلبيسة على تسعة تسعة", "patient_name": "ليلى حسن",
                 "procedures": ["FILLING:46", "CROWN:99", "MASSAGE", "XRAY:٨٥"], "notes": "سنّ حسّاس",
                 "fee_amount": "100", "fee_currency": "USD"}
                """);
        ask(doctor, "سجّل زيارة لليلى حسن: حشوة على ستة وأربعين", todayScreen)
                .andExpect(jsonPath("$.draft.target").value("VISIT_CREATE"))
                .andExpect(jsonPath("$.draft.patientId").value(leila))
                .andExpect(jsonPath("$.draft.fields.procedures").value("FILLING:46,CROWN,XRAY:85"))
                .andExpect(jsonPath("$.draft.fields.notes").value("سنّ حسّاس"))
                .andExpect(jsonPath("$.draft.fields.amount").value("100.00"))
                .andExpect(jsonPath("$.draft.fields.currency").value("USD"));
        modelCalls("open_patient", "{\"heard\": \"فرجيني زيارات ليلى حسن\", \"patient_name\": \"ليلى حسن\", "
                + "\"section\": \"VISITS\"}");
        ask(doctor, "فرجيني زيارات ليلى حسن", todayScreen)
                .andExpect(jsonPath("$.draft.target").value("PATIENT_RECORD"))
                .andExpect(jsonPath("$.draft.fields.section").value("VISITS"));
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM dental_visits", Long.class)).isZero();
    }

    @Test
    void paymentsAreFilledNotSavedAndBalancesAreComputedByTheServer() throws Exception {
        Doctor doctor = doctor("payment-actions@example.test");
        String leila = patient(doctor, "ليلى حسن", "0944000444");
        Map<String, Object> todayScreen = Map.of("screen", "TODAY", "viewedDate", today().toString());

        // Amounts are read defensively: Arabic digits and separators are fine, a negative or odd one is not.
        modelCalls("record_payment", """
                {"heard": "ليلى حسن دفعت خمسين ألف ليرة", "patient_name": "ليلى حسن", "amount": "٥٠,٠٠٠",
                 "currency": "SYP", "method": "CASH"}
                """);
        ask(doctor, "ليلى حسن دفعت خمسين ألف ليرة", todayScreen)
                .andExpect(jsonPath("$.draft.target").value("PAYMENT_CREATE"))
                .andExpect(jsonPath("$.draft.patientId").value(leila))
                .andExpect(jsonPath("$.draft.fields.amount").value("50000.00"))
                .andExpect(jsonPath("$.draft.fields.currency").value("SYP"))
                .andExpect(jsonPath("$.draft.fields.method").value("CASH"));
        modelCalls("record_payment", "{\"heard\": \"سجّل دفعة لليلى حسن\", \"patient_name\": \"ليلى حسن\", "
                + "\"amount\": \"-5\", \"currency\": \"IQD\"}");
        ask(doctor, "سجّل دفعة لليلى حسن", todayScreen)
                .andExpect(jsonPath("$.draft.fields.amount").doesNotExist())
                .andExpect(jsonPath("$.draft.fields.currency").doesNotExist())
                .andExpect(jsonPath("$.draft.missingFields[0]").value("AMOUNT"))
                .andExpect(jsonPath("$.draft.missingFields[1]").value("CURRENCY"));
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM ledger_entries", Long.class)).isZero();

        // The balance question is answered from the ledger, per currency, without conversion.
        ledgerCharge(doctor, leila, "250000", "SYP");
        ledgerCharge(doctor, leila, "20.5", "USD");
        modelCalls("answer_clinic_question", "{\"heard\": \"كم باقي على ليلى حسن\", \"metric\": \"PATIENT_BALANCE\", "
                + "\"patient_name\": \"ليلى حسن\"}");
        ask(doctor, "كم باقي على ليلى حسن", todayScreen)
                .andExpect(jsonPath("$.status").value("ANSWER"))
                .andExpect(jsonPath("$.answer.text").value("ليلى حسن: ليرة سورية عليه 250,000 ل.س · دولار عليه 20.5 $."));
    }

    @Test
    void statisticsOpenAtTheNamedPeriodOnly() throws Exception {
        Doctor doctor = doctor("stats-actions@example.test");
        modelCalls("open_statistics", "{\"heard\": \"فرجيني إحصاءات الشهر الماضي\", \"period\": \"LAST_MONTH\"}");
        ask(doctor, "فرجيني إحصاءات الشهر الماضي", Map.of("screen", "TODAY", "viewedDate", today().toString()))
                .andExpect(jsonPath("$.draft.target").value("STATISTICS"))
                .andExpect(jsonPath("$.draft.fields.period").value("LAST_MONTH"));
        // A day is not a period the screen offers. These words are not a rule, so the model's DAY is what is ignored.
        modelCalls("open_statistics", "{\"heard\": \"افتح إحصاءات يوم الخميس\", \"period\": \"DAY\"}");
        ask(doctor, "افتح إحصاءات يوم الخميس", Map.of("screen", "TODAY", "viewedDate", today().toString()))
                .andExpect(jsonPath("$.draft.target").value("STATISTICS"))
                .andExpect(jsonPath("$.draft.fields.period").doesNotExist());
    }

    private void ledgerCharge(Doctor doctor, String patient, String amount, String currency) throws Exception {
        mvc.perform(post("/api/patients/" + patient + "/charges").session(doctor.session()).with(csrf())
                .header("Idempotency-Key", UUID.randomUUID().toString()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"amount\":\"" + amount + "\",\"currency\":\"" + currency + "\"}"))
                .andExpect(status().isCreated());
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
        assertThat(lastRequest().context()).contains("A patient record is open: yes").doesNotContain("هدى");
    }

    @Test
    void unknownFunctionsRepliesAndAmbiguousIntentNeverProduceAWrongDraft() throws Exception {
        Doctor doctor = doctor("refuse@example.test");
        modelCalls("delete_patient", "{\"heard\": \"احذف\"}");
        ask(doctor, "احذف المريض", on("TODAY"))
                .andExpect(jsonPath("$.status").value("ANSWER"))
                .andExpect(jsonPath("$.answer.kind").value("NOT_UNDERSTOOD"))
                .andExpect(jsonPath("$.answer.items[0].examples.length()").value(4))
                .andExpect(jsonPath("$.draft").doesNotExist());
        modelCalls("reply", "{\"heard\": \"اطبع فاتورة\", \"kind\": \"OUT_OF_SCOPE\"}");
        ask(doctor, "اطبع فاتورة", on("TODAY"))
                .andExpect(jsonPath("$.answer.kind").value("OUT_OF_SCOPE"))
                .andExpect(jsonPath("$.answer.items.length()").value(13));
        when(model.decide(any())).thenReturn(AssistantModel.Decision.none());
        ask(doctor, "همم", on("TODAY")).andExpect(jsonPath("$.answer.kind").value("NOT_UNDERSTOOD"));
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
        assertThat(lastRequest().tools()).extracting(AssistantModel.Tool::name).containsExactly("edit_patient", "reply");
        modelCalls("open_day", "{\"heard\": \"مواعيد اليوم\"}");
        ask(doctor, "مواعيد اليوم", on("TODAY"), "answer_clinic_question")
                .andExpect(jsonPath("$.answer.kind").value("NOT_UNDERSTOOD"));
        assertThat(lastRequest().tools()).extracting(AssistantModel.Tool::name)
                .containsExactly("answer_clinic_question", "reply");
        ask(doctor, "ليلى", on("TODAY"), "drop_tables").andExpect(status().isBadRequest());
        ask(doctor, "ليلى", on("TODAY"), "reply").andExpect(status().isBadRequest());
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
        // The words of a clip are unknown before the model hears it, so every function is offered.
        assertThat(sent.tools()).hasSize(15);

        audio(doctor, WavClipTest.wav(16_000, 1, 16, 0.1, false))
                .andExpect(jsonPath("$.status").value("ANSWER"))
                .andExpect(jsonPath("$.answer.kind").value("NO_SPEECH"));
        audio(doctor, WavClipTest.wav(16_000, 1, 16, 16.0, false))
                .andExpect(status().isContentTooLarge()).andExpect(jsonPath("$.code").value("AUDIO_TOO_LARGE"));
        audio(doctor, "RIFF....not a wave file at all, only padding text".getBytes())
                .andExpect(status().isUnsupportedMediaType()).andExpect(jsonPath("$.code").value("UNSUPPORTED_AUDIO"));
        audio(doctor, new byte[WavClip.MAX_BYTES + 10])
                .andExpect(status().isContentTooLarge()).andExpect(jsonPath("$.code").value("AUDIO_TOO_LARGE"));
        verify(model, times(1)).decide(any());

        when(model.acceptsAudio()).thenReturn(false);
        audio(doctor, WavClipTest.wav(16_000, 1, 16, 1.0, false)).andExpect(status().isServiceUnavailable());
    }

    @Test
    void providerFailuresKeepStableCodesAndTheRateLimitApplies() throws Exception {
        Doctor doctor = doctor("limits@example.test");
        // A named weekday is not a rule, so these requests reach the model and count against the limit.
        when(model.decide(any())).thenThrow(AssistantErrors.timeout());
        ask(doctor, "اعرض مواعيد الخميس", on("TODAY"))
                .andExpect(status().isGatewayTimeout()).andExpect(jsonPath("$.code").value("ASSISTANT_TIMEOUT"));
        doReturn(AssistantModel.Decision.of("open_day", json.readTree("{\"heard\": \"اعرض مواعيد الخميس\"}")))
                .when(model).decide(any());
        for (int request = 0; request < 5; request++) {
            ask(doctor, "اعرض مواعيد الخميس", on("TODAY")).andExpect(status().isOk());
        }
        ask(doctor, "اعرض مواعيد الخميس", on("TODAY"))
                .andExpect(status().isTooManyRequests()).andExpect(jsonPath("$.code").value("ASSISTANT_RATE_LIMITED"));
        // A request a rule answers calls no model, so it neither counts against the limit nor is stopped by it.
        ask(doctor, "مواعيد اليوم", on("TODAY")).andExpect(status().isOk())
                .andExpect(jsonPath("$.draft.target").value("TODAY"))
                .andExpect(jsonPath("$.draft.fields.date").value(today().toString()));
        verify(model, times(6)).decide(any());
    }

    @Test
    void invalidRequestsAreRejectedBeforeTheModel() throws Exception {
        Doctor doctor = doctor("invalid@example.test");
        ask(doctor, "ا".repeat(501), on("TODAY")).andExpect(status().isBadRequest());
        ask(doctor, "مواعيد", on("NOT_A_SCREEN")).andExpect(status().isBadRequest());
        ask(doctor, "مواعيد", Map.of("screen", "TODAY",
                "filledFields", java.util.Collections.nCopies(31, "DATE"))).andExpect(status().isBadRequest());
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
        modelCalls("answer_clinic_question", "{\"heard\": \"متى آخر زيارة لوفاء ناصر\", \"metric\": \"LAST_VISIT\", "
                + "\"patient_name\": \"وفاء ناصر\"}");
        JsonNode question = body(ask(doctor, "متى آخر زيارة لوفاء ناصر", on("TODAY"))
                .andExpect(jsonPath("$.status").value("NEEDS_CLARIFICATION")).andReturn());
        answers(doctor, question.path("question"), question.path("choices").path(0).path("patientId").asString())
                .andExpect(jsonPath("$.answer.text").value("وفاء ناصر: لا توجد مراجعات مسجّلة."));
        ask(doctor, "بماذا تستطيع مساعدتي", on("TODAY")).andExpect(jsonPath("$.answer.kind").value("HELP"));

        assertThat(checksums()).as("The assistant must not change any table").isEqualTo(before);
        assertThat(output.getAll()).contains("Assistant request", "Assistant answer")
                .doesNotContain("وفاء", "0944777", "احجز", "سجل", "مراجعة", "مساعدتي");
    }

    @Test
    void helpIsBuiltFromTheRegistryAndATypedHelpRequestSkipsTheModel() throws Exception {
        Doctor doctor = doctor("help@example.test");
        JsonNode capabilities = body(mvc.perform(get("/api/assistant/capabilities").session(doctor.session()))
                .andExpect(status().isOk()).andReturn()).path("help");
        assertThat(capabilities).hasSize(13);
        assertThat(capabilities.get(0).path("title").asString()).isEqualTo("حجز موعد");
        assertThat(capabilities.get(12).path("title").asString()).isEqualTo("أسئلة عن العيادة");
        capabilities.forEach(item -> assertThat(item.path("examples")).isNotEmpty());

        for (String phrase : List.of("بماذا تستطيع مساعدتي؟", "شو بتقدر تعمل", "شنو تكدر تسوي يا مساعد")) {
            JsonNode answer = body(ask(doctor, phrase, on("TODAY")).andExpect(status().isOk())
                    .andExpect(jsonPath("$.status").value("ANSWER"))
                    .andExpect(jsonPath("$.heard").value(phrase))
                    .andExpect(jsonPath("$.answer.kind").value("HELP")).andReturn()).path("answer");
            assertThat(answer.path("items")).isEqualTo(capabilities);
        }
        verify(model, never()).decide(any());

        modelCalls("reply", "{\"heard\": \"قلي شو الأشياء اللي بتعرف تساعدني فيها بالعيادة\", \"kind\": \"HELP\"}");
        JsonNode answer = body(ask(doctor, "قلي شو الأشياء اللي بتعرف تساعدني فيها بالعيادة", on("TODAY"))
                .andExpect(jsonPath("$.answer.kind").value("HELP")).andReturn()).path("answer");
        assertThat(answer.path("items")).isEqualTo(capabilities);
        ask(doctor, "ساعدني احجز موعد لليلى", on("TODAY")).andExpect(status().isOk());
        verify(model, times(2)).decide(any());
    }

    @Test
    void medicalQuestionsGetTheFixedDeclineAndNeverTheModelsWords() throws Exception {
        Doctor doctor = doctor("medical@example.test");
        modelCalls("reply", """
                {"heard": "شو المضاد الحيوي المناسب لخراج", "kind": "MEDICAL_QUESTION",
                 "answer": "أموكسيسيلين خمسمية كل تمان ساعات"}
                """);
        String response = ask(doctor, "شو المضاد الحيوي المناسب لخراج؟", on("TODAY"))
                .andExpect(jsonPath("$.status").value("ANSWER"))
                .andExpect(jsonPath("$.answer.kind").value("MEDICAL_DECLINED"))
                .andExpect(jsonPath("$.answer.text").value(AssistantAnswers.MEDICAL))
                .andExpect(jsonPath("$.answer.items.length()").value(13))
                .andReturn().getResponse().getContentAsString();
        assertThat(response).doesNotContain("أموكسيسيلين", "خمسمية");

        modelCalls("reply", "{\"heard\": \"مرحبا\", \"kind\": \"GREETING\"}");
        ask(doctor, "مرحبا", on("TODAY")).andExpect(jsonPath("$.answer.kind").value("GREETING"));
        modelCalls("reply", "{\"heard\": \"شكرا\", \"kind\": \"THANKS\"}");
        ask(doctor, "شكرا", on("TODAY")).andExpect(jsonPath("$.answer.kind").value("THANKS"))
                .andExpect(jsonPath("$.answer.items").isEmpty());
        modelCalls("reply", "{\"heard\": \"شي\", \"kind\": \"SOMETHING_ELSE\"}");
        ask(doctor, "شي", on("TODAY")).andExpect(jsonPath("$.answer.kind").value("NOT_UNDERSTOOD"));
    }

    @Test
    void clinicQuestionsAreComputedOnTheServerWithinTheClinic() throws Exception {
        Doctor doctor = doctor("questions@example.test");
        Doctor other = doctor("questions-other@example.test");
        String leila = patient(doctor, "ليلى حسن", "0944100001");
        String sami = patient(doctor, "سامي يوسف", "0944100002");
        String rami = patient(other, "رامي فارس", "0944100003");
        LocalDate tomorrow = today().plusDays(1);
        book(doctor, leila, tomorrow + "T10:30:00+03:00");
        book(doctor, sami, tomorrow + "T12:00:00+03:00");
        book(other, rami, tomorrow + "T11:00:00+03:00");
        visit(doctor, leila, today().minusDays(1) + "T10:00:00+03:00", "حشوة", "46");

        modelCalls("answer_clinic_question", "{\"heard\": \"كم موعد عندي بكرا\", \"metric\": \"APPOINTMENTS\", \"period\": \"TOMORROW\"}");
        String appointments = ask(doctor, "كم موعد عندي بكرا؟", on("TODAY"))
                .andExpect(jsonPath("$.status").value("ANSWER"))
                .andExpect(jsonPath("$.answer.kind").value("DATA"))
                .andExpect(jsonPath("$.answer.text").value("غدًا: موعدان."))
                .andExpect(jsonPath("$.answer.items.length()").value(2))
                .andExpect(jsonPath("$.answer.items[0].title").value("10:30 صباحًا · ليلى حسن"))
                .andExpect(jsonPath("$.answer.items[0].detail").value("محجوز"))
                .andExpect(jsonPath("$.answer.action.label").value("عرض مواعيد الغد"))
                .andExpect(jsonPath("$.answer.action.draft.target").value("TODAY"))
                .andExpect(jsonPath("$.answer.action.draft.fields.date").value(tomorrow.toString()))
                .andReturn().getResponse().getContentAsString();
        assertThat(appointments).doesNotContain("رامي");

        modelCalls("answer_clinic_question", "{\"heard\": \"متى موعد ليلى الجاي\", \"metric\": \"NEXT_APPOINTMENT\", "
                + "\"patient_name\": \"ليلى حسن\"}");
        ask(doctor, "متى موعد ليلى حسن الجاي؟", on("TODAY"))
                .andExpect(jsonPath("$.answer.text").value("ليلى حسن: الموعد القادم غدًا الساعة 10:30 صباحًا."));

        modelCalls("answer_clinic_question", "{\"heard\": \"آخر زيارة لليلى\", \"metric\": \"LAST_VISIT\", "
                + "\"about_open_record\": true}");
        ask(doctor, "إيمتى آخر مرة إجت؟", Map.of("screen", "PATIENT_RECORD", "patientId", leila))
                .andExpect(jsonPath("$.answer.text", org.hamcrest.Matchers.allOf(
                        org.hamcrest.Matchers.startsWith("ليلى حسن: آخر مراجعة "),
                        org.hamcrest.Matchers.endsWith(" (أمس) — حشوة 46."))))
                .andExpect(jsonPath("$.answer.action.draft.target").value("PATIENT_RECORD"))
                .andExpect(jsonPath("$.answer.action.draft.patientId").value(leila));

        modelCalls("answer_clinic_question", "{\"heard\": \"كم زيارة مبارح\", \"metric\": \"VISIT_COUNT\", "
                + "\"period\": \"DAY\", \"date\": \"" + today().minusDays(1) + "\"}");
        ask(doctor, "كم زيارة صار مبارح؟", on("TODAY"))
                .andExpect(jsonPath("$.answer.text").value("أمس: مراجعة واحدة."));

        modelCalls("answer_clinic_question", "{\"heard\": \"كم مريض عندي\", \"metric\": \"PATIENT_COUNT\"}");
        ask(doctor, "قديش مريض عندي؟", on("TODAY"))
                .andExpect(jsonPath("$.answer.text").value("عدد المرضى المسجّلين: 2.\nالمضافون هذا الشهر: 2."));
        verify(model, times(5)).decide(any());
    }

    @Test
    void aQuestionAboutASharedNameAsksThenAnswersWithoutTheModel() throws Exception {
        Doctor doctor = doctor("shared-question@example.test");
        Doctor other = doctor("shared-question-other@example.test");
        String first = patient(doctor, "نور سالم", "0944200001");
        patient(doctor, "نور سالم", "0944200002");
        String foreign = patient(other, "نور سالم", "0944200003");
        book(doctor, first, today().plusDays(2) + "T09:00:00+03:00");

        modelCalls("answer_clinic_question", "{\"heard\": \"متى موعد نور سالم\", \"metric\": \"NEXT_APPOINTMENT\", "
                + "\"patient_name\": \"نور سالم\"}");
        JsonNode result = body(ask(doctor, "متى موعد نور سالم؟", on("TODAY"))
                .andExpect(jsonPath("$.status").value("NEEDS_CLARIFICATION"))
                .andExpect(jsonPath("$.reason").value("PATIENT_AMBIGUOUS"))
                .andExpect(jsonPath("$.question.metric").value("NEXT_APPOINTMENT"))
                .andExpect(jsonPath("$.choices.length()").value(2))
                .andExpect(jsonPath("$.choices[0].kind").value("PATIENT"))
                .andExpect(jsonPath("$.draft").doesNotExist()).andReturn());

        answers(doctor, result.path("question"), first)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ANSWER"))
                .andExpect(jsonPath("$.answer.text", org.hamcrest.Matchers.startsWith("نور سالم: الموعد القادم ")));
        answers(doctor, result.path("question"), foreign).andExpect(status().isNotFound());
        mvc.perform(post("/api/assistant/answers").session(doctor.session()).contentType(APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("requestId", UUID.randomUUID().toString(),
                        "question", Map.of("metric", "LAST_VISIT"), "patientId", first))))
                .andExpect(status().isForbidden());
        answers(doctor, json.readTree("{\"metric\": \"NOT_A_METRIC\"}"), first).andExpect(status().isBadRequest());
        verify(model, times(1)).decide(any());
    }

    @Test
    void severalRequestsInOneUtteranceKeepTheFirstAndOfferTheRest() throws Exception {
        Doctor doctor = doctor("several@example.test");
        when(model.decide(any())).thenReturn(new AssistantModel.Decision(List.of(
                call("reply", "{\"heard\": \"مرحبا\", \"kind\": \"GREETING\"}"),
                call("book_arrival", "{\"heard\": \"احجز لسامر بكرا الساعة عشرة\", \"patient_name\": \"سامر خليل\", "
                        + "\"time\": \"10:00\", \"time_period_stated\": true}"),
                call("open_patient", "{\"heard\": \"افتح ملف ليلى\", \"patient_name\": \"ليلى حسن\"}"))));
        ask(doctor, "مرحبا، احجز لسامر بكرا الساعة عشرة وافتحلي ملف ليلى", on("TODAY"))
                .andExpect(jsonPath("$.status").value("DRAFT"))
                .andExpect(jsonPath("$.draft.target").value("BOOKING_CREATE"))
                .andExpect(jsonPath("$.followUps.length()").value(1))
                .andExpect(jsonPath("$.followUps[0].action").value("open_patient"))
                .andExpect(jsonPath("$.followUps[0].label").value("فتح ملف مريض"))
                .andExpect(jsonPath("$.followUps[0].heard").value("افتح ملف ليلى"));

        when(model.decide(any())).thenReturn(new AssistantModel.Decision(List.of(
                call("answer_clinic_question", "{\"heard\": \"كم موعد اليوم\", \"metric\": \"APPOINTMENTS\", \"period\": \"TODAY\"}"),
                call("answer_clinic_question", "{\"heard\": \"كم مريض عندي\", \"metric\": \"PATIENT_COUNT\"}"))));
        ask(doctor, "كم موعد اليوم وكم مريض عندي؟", on("TODAY"))
                .andExpect(jsonPath("$.status").value("ANSWER"))
                .andExpect(jsonPath("$.answer.title").value("إجاباتك"))
                .andExpect(jsonPath("$.answer.text").value(
                        "مواعيد اليوم: لا مواعيد اليوم.\n\nالمرضى: عدد المرضى المسجّلين: 0.\nالمضافون هذا الشهر: 0."))
                .andExpect(jsonPath("$.followUps").doesNotExist());
    }

    private Doctor doctor(String email) throws Exception {
        var registered = registrations.register(new RegistrationService.Registration(email, PASSWORD, "عيادة تجريبية", ZONE, "الدكتورة تجريبية"));
        var login = mvc.perform(post("/api/auth/login").with(csrf()).param("email", email).param("password", PASSWORD))
                .andExpect(status().isNoContent()).andReturn();
        return new Doctor(registered.clinic().id(), email, (MockHttpSession) login.getRequest().getSession(false));
    }

    private String patient(Doctor doctor, String name, String phone) throws Exception {
        return body(mvc.perform(post("/api/patients").session(doctor.session()).with(csrf()).contentType(APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("name", name, "phone", phone, "sex", "FEMALE",
                        "birthDate", "1990-01-15"))))
                .andExpect(status().isCreated()).andReturn()).path("id").asString();
    }

    private void modelCalls(String function, String arguments) throws Exception {
        when(model.decide(any())).thenReturn(AssistantModel.Decision.of(function, json.readTree(arguments)));
    }

    private AssistantModel.Call call(String function, String arguments) throws Exception {
        return new AssistantModel.Call(function, json.readTree(arguments));
    }

    private String book(Doctor doctor, String patientId, String arrivalAt) throws Exception {
        return body(mvc.perform(post("/api/appointments").session(doctor.session()).with(csrf())
                .header("Idempotency-Key", UUID.randomUUID().toString()).contentType(APPLICATION_JSON)
                .content(json.writeValueAsBytes(Map.of("patientId", patientId, "arrivalAt", arrivalAt))))
                .andExpect(status().isCreated()).andReturn()).path("id").asString();
    }

    private void visit(Doctor doctor, String patientId, String occurredAt, String description, String tooth)
            throws Exception {
        mvc.perform(post("/api/patients/" + patientId + "/visits").session(doctor.session()).with(csrf())
                .contentType(APPLICATION_JSON).content(json.writeValueAsBytes(Map.of("occurredAt", occurredAt,
                        "procedures", List.of(Map.of("description", description, "toothCode", tooth))))))
                .andExpect(status().isCreated());
    }

    private ResultActions answers(Doctor doctor, JsonNode question, String patientId) throws Exception {
        return mvc.perform(post("/api/assistant/answers").session(doctor.session()).with(csrf())
                .contentType(APPLICATION_JSON).content(json.writeValueAsBytes(Map.of(
                        "requestId", UUID.randomUUID().toString(), "question", question, "patientId", patientId))));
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
