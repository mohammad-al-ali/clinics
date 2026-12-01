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
class EditPatientAction implements AssistantAction {
    private final PatientMatcher matcher;

    EditPatientAction(PatientMatcher matcher) {
        this.matcher = matcher;
    }

    @Override public String name() { return "edit_patient"; }
    @Override public String label() { return "تعديل بيانات مريض"; }
    @Override public AssistantScreen target() { return AssistantScreen.PATIENT_EDIT; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.PATIENTS_WRITE, Permission.PATIENTS_READ); }

    @Override
    public Help help() {
        return new Help(60, "تعديل بيانات مريض", "يفتح تعديل الاسم أو رقم الهاتف.",
                List.of("غيّر رقم ليلى حسن لـ 0933111222"));
    }

    @Override
    public String description() {
        return "Change an existing patient's details: name, phone, sex, birth date or age, address, occupation, "
                + "referral source, or notes. Examples: «غيّر رقم ليلى حسن لـ 0933111222»، "
                + "«صحّح اسم المريض لعلي كاظم» (when a record is open)، «عمرها 42 وساكنة بالمنصور».";
    }

    @Override
    public String parameters() {
        return """
                {"type": "object", "properties": {
                  "patient_name": {"type": "string", "description": "Current name of the patient to change, as said. Omit when the dentist refers to the open record."},
                  "patient_phone": {"type": "string", "description": "Current phone number used to find the patient, only if said."},
                  "new_name": {"type": "string", "description": "The corrected name, only if a new name was said."},
                  "new_phone": {"type": "string", "description": "The new phone number as digits, only if a new number was said."},
                """ + PatientDetails.parameters("new_", "The patient's new") + "}}";
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        Fields changes = PatientDetails.read(arguments, "new_", resolution.today(),
                Fields.NONE.withName(Slots.text(arguments, "new_name", 160).orElse(null))
                        .withPhone(Slots.phone(arguments, "new_phone").orElse(null)));
        String name = Slots.text(arguments, "patient_name", 160).orElse(null);
        String phone = Slots.phone(arguments, "patient_phone").orElse(null);
        if (name == null && phone == null) {
            if (resolution.currentPatient() == null) {
                return Outcome.ready(Draft.missing(AssistantScreen.PATIENT_SEARCH, AssistantField.QUERY));
            }
            return Outcome.ready(edit(resolution.currentPatient().id(), changes));
        }
        return switch (matcher.find(resolution.actor(), name, phone)) {
            case PatientMatcher.One(var patient) -> Outcome.ready(edit(patient.id(), changes));
            case PatientMatcher.Many(var patients) -> Outcome.choose(Reason.PATIENT_AMBIGUOUS, Draft.of(target(), changes),
                    patients.stream().map(Choice::patient).toList());
            case PatientMatcher.None ignored -> Outcome.ready(
                    Draft.of(AssistantScreen.PATIENT_SEARCH, Fields.NONE.withQuery(name != null ? name : phone)),
                    Reason.PATIENT_NOT_FOUND);
        };
    }

    private Draft edit(String patientId, Fields changes) {
        return new Draft(target(), patientId, PatientMatch.EXISTING, changes, null, null);
    }
}
