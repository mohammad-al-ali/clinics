package com.clinics.assistant;

import java.time.LocalDate;
import java.util.List;
import java.util.Set;
import org.springframework.stereotype.Component;
import com.clinics.appointments.AppointmentLookup;
import com.clinics.appointments.AppointmentService.ArrivalStatus;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.assistant.AssistantDtos.PatientMatch;
import com.clinics.assistant.AssistantDtos.Reason;
import com.clinics.patients.PatientService.Patient;
import com.clinics.shared.ArabicFormat;
import com.clinics.identity.Permission;
import tools.jackson.databind.JsonNode;

/** Prepares «وصل», «لم يحضر», or «إلغاء» for a patient's arrival on a day; the doctor confirms it. */
@Component
class ChangeAppointmentStatusAction implements AssistantAction {
    private static final List<ArrivalStatus> OFFERED = List.of(ArrivalStatus.ARRIVED, ArrivalStatus.NO_SHOW,
            ArrivalStatus.CANCELLED);

    private final PatientMatcher matcher;
    private final AppointmentLookup appointments;

    ChangeAppointmentStatusAction(PatientMatcher matcher, AppointmentLookup appointments) {
        this.matcher = matcher;
        this.appointments = appointments;
    }

    @Override public String name() { return "change_appointment_status"; }
    @Override public String label() { return "تسجيل الوصول أو الغياب"; }
    @Override public AssistantScreen target() { return AssistantScreen.APPOINTMENT_STATUS; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.APPOINTMENTS_WRITE, Permission.APPOINTMENTS_READ, Permission.PATIENTS_READ); }

    @Override
    public Help help() {
        return new Help(15, "تسجيل الوصول أو الغياب", "يجهّز «وصل» أو «لم يحضر» أو «إلغاء» لموعد المريض، وتؤكده أنت.",
                List.of("ليلى حسن وصلت", "علي كاظم ما إجا"));
    }

    @Override
    public String description() {
        return "Mark a patient's appointment as arrived, no-show, or cancelled; the dentist confirms it. Examples: "
                + "«ليلى حسن وصلت» ARRIVED، «علي كاظم ما إجا» NO_SHOW، «ألغِ موعد سامر خليل بكرا» CANCELLED.";
    }

    @Override
    public String parameters() {
        return """
                {"type": "object", "properties": {
                  "patient_name": {"type": "string", "description": "Patient name as said, in Arabic script. Omit when the dentist refers to the open record."},
                  "patient_phone": {"type": "string", "description": "Patient phone number as digits, only if said."},
                  "status": {"type": "string", "enum": ["ARRIVED", "NO_SHOW", "CANCELLED"], "description": "ARRIVED: came or is here. NO_SHOW: did not come. CANCELLED: the appointment is called off."},
                  "date": {"type": "string", "description": "The appointment's day, YYYY-MM-DD from the calendar, only if said."}
                }, "required": ["status"]}
                """;
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        ArrivalStatus status = Slots.enumValue(arguments, "status", ArrivalStatus.class)
                .filter(OFFERED::contains).orElse(null);
        LocalDate day = Slots.date(arguments, "date").orElse(resolution.viewedDay());
        Fields fields = Fields.NONE.withDate(day.toString())
                .with(AssistantField.STATUS, status == null ? null : status.name());
        var missing = status == null ? List.of(AssistantField.STATUS) : List.<AssistantField>of();
        String name = Slots.text(arguments, "patient_name", 160).orElse(null);
        String phone = Slots.phone(arguments, "patient_phone").orElse(null);
        if (name == null && phone == null) {
            if (resolution.currentPatient() == null) {
                return Outcome.ready(Draft.missing(AssistantScreen.PATIENT_SEARCH, AssistantField.QUERY));
            }
            return forPatient(resolution, resolution.currentPatient(), day, fields, missing);
        }
        return switch (matcher.find(resolution.actor(), name, phone)) {
            case PatientMatcher.One(var patient) -> forPatient(resolution, patient, day, fields, missing);
            case PatientMatcher.Many(var patients) -> Outcome.choose(Reason.PATIENT_AMBIGUOUS,
                    new Draft(target(), null, null, fields, missing, null), patients.stream().map(Choice::patient).toList());
            case PatientMatcher.None ignored -> Outcome.answered(AssistantAnswers.patientNotFound(name != null ? name : phone));
        };
    }

    /** The draft names the patient and day; the client finds the arrival in that day's list. */
    private Outcome forPatient(Resolution resolution, Patient patient, LocalDate day, Fields fields,
                               List<AssistantField> missing) {
        boolean booked = appointments.forDay(resolution.actor(), day).stream()
                .anyMatch(appointment -> appointment.patientId().equals(patient.id()));
        if (!booked) {
            return Outcome.answered(AssistantAnswers.data("لا يوجد موعد", patient.name() + ": لا يوجد موعد "
                    + ArabicFormat.day(day, resolution.today()) + ".", List.of(), null));
        }
        return Outcome.ready(new Draft(target(), patient.id(), PatientMatch.EXISTING, fields, missing, null));
    }
}
