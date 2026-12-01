package com.clinics.assistant;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import org.springframework.stereotype.Component;
import com.clinics.appointments.AppointmentLookup;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.assistant.AssistantDtos.PatientMatch;
import com.clinics.assistant.AssistantDtos.Reason;
import com.clinics.patients.PatientService.Patient;
import com.clinics.identity.Permission;
import tools.jackson.databind.JsonNode;

/** Prepares a new day and time for the patient's next booked arrival; the doctor saves it. */
@Component
class RescheduleAppointmentAction implements AssistantAction {
    private final PatientMatcher matcher;
    private final AppointmentLookup appointments;

    RescheduleAppointmentAction(PatientMatcher matcher, AppointmentLookup appointments) {
        this.matcher = matcher;
        this.appointments = appointments;
    }

    @Override public String name() { return "reschedule_appointment"; }
    @Override public String label() { return "تغيير وقت موعد"; }
    @Override public AssistantScreen target() { return AssistantScreen.APPOINTMENT_RESCHEDULE; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.APPOINTMENTS_WRITE, Permission.APPOINTMENTS_READ, Permission.PATIENTS_READ); }

    @Override
    public Help help() {
        return new Help(16, "تغيير وقت موعد", "يجهّز يومًا ووقتًا جديدين لأقرب موعد محجوز للمريض، وتحفظه أنت.",
                List.of("أجّل موعد ليلى حسن لبكرا الساعة خمسة"));
    }

    @Override
    public String description() {
        return "Move a patient's next booked appointment to a new day or time. Examples: "
                + "«أجّل موعد ليلى حسن لبكرا الساعة خمسة»، «قدّم موعد علي كاظم للساعة عشرة الصبح».";
    }

    @Override
    public String parameters() {
        return """
                {"type": "object", "properties": {
                  "patient_name": {"type": "string", "description": "Patient name as said, in Arabic script. Omit when the dentist refers to the open record."},
                  "patient_phone": {"type": "string", "description": "Patient phone number as digits, only if said."},
                  "date": {"type": "string", "description": "The new day, YYYY-MM-DD from the calendar. Omit if no day was said."},
                  "time": {"type": "string", "description": "The new arrival time, 24-hour HH:mm. Omit if no time was said."},
                  "time_period_stated": {"type": "boolean", "description": "True only if the part of day or a 24-hour time was said."}
                }}
                """;
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        var missing = new ArrayList<AssistantField>();
        var assumed = new ArrayList<AssistantField>();
        LocalDate day = Slots.date(arguments, "date").orElse(null);
        String time = null;
        LocalTime said = Slots.time(arguments, "time").orElse(null);
        if (said == null) {
            missing.add(AssistantField.TIME);
        } else if (Slots.flag(arguments, "time_period_stated")) {
            time = said.toString();
        } else {
            time = Slots.assumePeriod(said).toString();
            assumed.add(AssistantField.TIME);
        }
        Fields fields = Fields.NONE.withDate(day == null ? null : day.toString()).withTime(time);
        String name = Slots.text(arguments, "patient_name", 160).orElse(null);
        String phone = Slots.phone(arguments, "patient_phone").orElse(null);
        if (name == null && phone == null) {
            if (resolution.currentPatient() == null) {
                return Outcome.ready(Draft.missing(AssistantScreen.PATIENT_SEARCH, AssistantField.QUERY));
            }
            return forPatient(resolution, resolution.currentPatient(), fields, missing, assumed);
        }
        return switch (matcher.find(resolution.actor(), name, phone)) {
            case PatientMatcher.One(var patient) -> forPatient(resolution, patient, fields, missing, assumed);
            // The client takes the chosen patient's next booked arrival; the said day and time stay.
            case PatientMatcher.Many(var patients) -> Outcome.choose(Reason.PATIENT_AMBIGUOUS,
                    new Draft(target(), null, null, fields, missing, assumed), patients.stream().map(Choice::patient).toList());
            case PatientMatcher.None ignored -> Outcome.answered(AssistantAnswers.patientNotFound(name != null ? name : phone));
        };
    }

    private Outcome forPatient(Resolution resolution, Patient patient, Fields fields, List<AssistantField> missing,
                               List<AssistantField> assumed) {
        var next = appointments.nextBooked(resolution.actor(), patient.id(), LocalDateTime.now(ZoneOffset.UTC));
        if (next.isEmpty()) {
            return Outcome.answered(AssistantAnswers.data("لا يوجد موعد", patient.name() + ": لا يوجد موعد محجوز لتغييره.",
                    List.of(), null));
        }
        return Outcome.ready(new Draft(target(), patient.id(), PatientMatch.EXISTING, fields, missing, assumed,
                next.get().id()));
    }
}
