package com.clinics.assistant;

import java.util.List;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.assistant.AssistantDtos.PatientMatch;
import com.clinics.assistant.AssistantDtos.Reason;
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

    @Override
    public Help help() {
        return new Help(40, "فتح ملف مريض", "يفتح ملف المريض بالاسم أو برقم الهاتف.",
                List.of("افتح ملف ليلى حسن"));
    }

    @Override
    public String description() {
        return "Open one patient's record. Examples: «افتحلي ملف ليلى حسن»، «وين ملف المريض اللي رقمه 0944123456».";
    }

    @Override
    public String parameters() {
        return """
                {"type": "object", "properties": {
                  "patient_name": {"type": "string", "description": "Patient name as said, in Arabic script."},
                  "patient_phone": {"type": "string", "description": "Patient phone number as digits, only if said."}
                }}
                """;
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        String name = Slots.text(arguments, "patient_name", 160).orElse(null);
        String phone = Slots.phone(arguments, "patient_phone").orElse(null);
        if (name == null && phone == null) {
            if (resolution.currentPatient() == null) {
                return Outcome.ready(Draft.missing(AssistantScreen.PATIENT_SEARCH, AssistantField.QUERY));
            }
            return Outcome.ready(record(resolution.currentPatient().id()));
        }
        return switch (matcher.find(resolution.clinic().id(), name, phone)) {
            case PatientMatcher.One(var patient) -> Outcome.ready(record(patient.id()));
            case PatientMatcher.Many(var patients) -> Outcome.choose(Reason.PATIENT_AMBIGUOUS, Draft.of(target(), Fields.NONE),
                    patients.stream().map(Choice::patient).toList());
            case PatientMatcher.None ignored -> Outcome.ready(
                    Draft.of(AssistantScreen.PATIENT_SEARCH, Fields.NONE.withQuery(name != null ? name : phone)),
                    Reason.PATIENT_NOT_FOUND);
        };
    }

    private Draft record(String patientId) {
        return new Draft(target(), patientId, PatientMatch.EXISTING, Fields.NONE, null, null);
    }
}
