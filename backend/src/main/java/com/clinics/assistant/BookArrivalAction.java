package com.clinics.assistant;

import java.time.LocalDate;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Stream;
import java.util.Set;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.assistant.AssistantDtos.PatientMatch;
import com.clinics.assistant.AssistantDtos.Reason;
import com.clinics.identity.Permission;
import tools.jackson.databind.JsonNode;

@Component
class BookArrivalAction implements AssistantAction {
    private final PatientMatcher matcher;

    BookArrivalAction(PatientMatcher matcher) {
        this.matcher = matcher;
    }

    @Override public String name() { return "book_arrival"; }
    @Override public String label() { return "حجز موعد"; }
    @Override public AssistantScreen target() { return AssistantScreen.BOOKING_CREATE; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.APPOINTMENTS_WRITE, Permission.PATIENTS_READ); }

    @Override
    public Help help() {
        return new Help(10, "حجز موعد", "يجهّز موعدًا لمريض موجود أو جديد في اليوم والوقت اللذين تذكرهما.",
                List.of("احجز لليلى حسن بكرا الساعة عشرة ونص", "سجّل موعد لمريض جديد اسمه سامر خليل الخميس العصر"));
    }

    @Override
    public String description() {
        return "Prepare an appointment (an arrival time) for an existing or new patient. Examples: "
                + "«احجز لليلى حسن بكرا الساعة عشرة ونص لتنظيف»، «سجّل موعد لعلي كاظم باچر العصر»، «احجزله الخميس الساعة ٤».";
    }

    @Override
    public String parameters() {
        return """
                {"type": "object", "properties": {
                  "patient_name": {"type": "string", "description": "Patient name as said, in Arabic script. Omit when the dentist refers to the open record."},
                  "patient_phone": {"type": "string", "description": "Patient phone number as digits, only if said."},
                  "date": {"type": "string", "description": "Arrival day, YYYY-MM-DD from the calendar. Omit if no day was said."},
                  "time": {"type": "string", "description": "Arrival time, 24-hour HH:mm. Omit if no time was said."},
                  "time_period_stated": {"type": "boolean", "description": "True only if the part of day (morning, noon, afternoon, evening) or a 24-hour time was said."},
                  "reason": {"type": "string", "enum": ["CHECKUP", "CLEANING", "FILLING", "EXTRACTION", "ROOT_CANAL", "PROSTHODONTICS", "ORTHODONTICS", "EMERGENCY", "FOLLOW_UP", "OTHER"], "description": "Why the patient is coming, only if said: فحص، تنظيف أو تقليح، حشوة، خلع أو قلع، علاج عصب أو سحب عصب، تركيبات أو تلبيسة أو طقم، تقويم، ألم أو وجع طارئ، متابعة أو مراجعة."},
                  "note": {"type": "string", "description": "An extra remark for the appointment that is NOT already the reason (never repeat the reason or the procedure here), as said. Usually omitted."}
                }}
                """;
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        var missing = new ArrayList<AssistantField>();
        var assumed = new ArrayList<AssistantField>();
        LocalDate day = resolution.viewedDay();
        if (Slots.present(arguments, "date")) {
            day = Slots.date(arguments, "date").orElse(null);
            if (day == null) missing.add(AssistantField.DATE);
        }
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
        Fields fields = Fields.NONE.withDate(day == null ? null : day.toString()).withTime(time)
                .with(AssistantField.REASON, Slots.enumValue(arguments, "reason", com.clinics.appointments.AppointmentReason.class)
                        .map(Enum::name).orElse(null))
                .with(AssistantField.NOTE, Slots.freeText(arguments, "note", 200).orElse(null));

        String name = Slots.text(arguments, "patient_name", 160).orElse(null);
        String phone = Slots.phone(arguments, "patient_phone").orElse(null);
        if (name == null && phone == null) {
            var patient = resolution.currentPatient();
            return Outcome.ready(new Draft(target(), patient == null ? null : patient.id(),
                    patient == null ? null : PatientMatch.EXISTING, fields, missing, assumed));
        }
        return switch (matcher.find(resolution.actor(), name, phone)) {
            case PatientMatcher.One(var patient) ->
                    Outcome.ready(new Draft(target(), patient.id(), PatientMatch.EXISTING, fields, missing, assumed));
            case PatientMatcher.Many(var patients) -> Outcome.choose(Reason.PATIENT_AMBIGUOUS,
                    new Draft(target(), null, null, fields.withName(name).withPhone(phone), missing, assumed),
                    Stream.concat(patients.stream().map(Choice::patient),
                            Stream.of(Choice.newPatient(name, phone))).toList());
            case PatientMatcher.None ignored -> {
                // A new patient's phone is optional when booking (D73), so it is never asked for here.
                if (name == null) missing.add(AssistantField.NAME);
                yield Outcome.ready(new Draft(target(), null, PatientMatch.NEW,
                        fields.withName(name).withPhone(phone), List.copyOf(missing), assumed));
            }
        };
    }
}
