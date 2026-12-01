package com.clinics.assistant;

import java.util.List;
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
class OpenPatientAction implements AssistantAction {
    private final PatientMatcher matcher;

    OpenPatientAction(PatientMatcher matcher) {
        this.matcher = matcher;
    }

    @Override public String name() { return "open_patient"; }
    @Override public String label() { return "فتح ملف مريض"; }
    @Override public AssistantScreen target() { return AssistantScreen.PATIENT_RECORD; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.PATIENTS_READ); }

    @Override
    public Help help() {
        return new Help(40, "فتح ملف مريض", "يفتح ملف المريض بالاسم أو برقم الهاتف.",
                List.of("افتح ملف ليلى حسن"));
    }

    @Override
    public String description() {
        return "Open one patient's record, at a part of it if one was named. Examples: «افتحلي ملف ليلى حسن»، "
                + "«وين ملف المريض اللي رقمه 0944123456»، «فرجيني زيارات سامر خليل» section VISITS.";
    }

    @Override
    public String parameters() {
        return """
                {"type": "object", "properties": {
                  "patient_name": {"type": "string", "description": "Patient name as said, in Arabic script."},
                  "patient_phone": {"type": "string", "description": "Patient phone number as digits, only if said."},
                  "section": {"type": "string", "enum": ["MEDICAL", "APPOINTMENTS", "VISITS"], "description": "The part of the record asked for, only if said: التاريخ الطبي أو الأمراض MEDICAL، المواعيد APPOINTMENTS، الزيارات أو الشغل اللي انعمل VISITS."}
                }}
                """;
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        Fields fields = Fields.NONE.with(AssistantField.SECTION,
                Slots.enumValue(arguments, "section", RecordSection.class).map(Enum::name).orElse(null));
        String name = Slots.text(arguments, "patient_name", 160).orElse(null);
        String phone = Slots.phone(arguments, "patient_phone").orElse(null);
        if (name == null && phone == null) {
            if (resolution.currentPatient() == null) {
                return Outcome.ready(Draft.missing(AssistantScreen.PATIENT_SEARCH, AssistantField.QUERY));
            }
            return Outcome.ready(record(resolution.currentPatient().id(), fields));
        }
        return switch (matcher.find(resolution.actor(), name, phone)) {
            case PatientMatcher.One(var patient) -> Outcome.ready(record(patient.id(), fields));
            case PatientMatcher.Many(var patients) -> Outcome.choose(Reason.PATIENT_AMBIGUOUS, Draft.of(target(), fields),
                    patients.stream().map(Choice::patient).toList());
            case PatientMatcher.None ignored -> Outcome.ready(
                    Draft.of(AssistantScreen.PATIENT_SEARCH, Fields.NONE.withQuery(name != null ? name : phone)),
                    Reason.PATIENT_NOT_FOUND);
        };
    }

    private Draft record(String patientId, Fields fields) {
        return new Draft(target(), patientId, PatientMatch.EXISTING, fields, null, null);
    }
}
