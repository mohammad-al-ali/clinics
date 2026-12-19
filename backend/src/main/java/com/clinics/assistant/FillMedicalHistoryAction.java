package com.clinics.assistant;

import java.util.Arrays;
import java.util.List;
import java.util.stream.Collectors;
import java.util.Set;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.assistant.AssistantDtos.PatientMatch;
import com.clinics.assistant.AssistantDtos.Reason;
import com.clinics.patients.MedicalCondition;
import com.clinics.identity.Permission;
import tools.jackson.databind.JsonNode;

/** Fills the medical-history form with what the dentist says the patient has (D25). Never saves. */
@Component
class FillMedicalHistoryAction implements AssistantAction {
    private final PatientMatcher matcher;

    FillMedicalHistoryAction(PatientMatcher matcher) {
        this.matcher = matcher;
    }

    @Override public String name() { return "fill_medical_history"; }
    @Override public String label() { return "تعبئة التاريخ الطبي"; }
    @Override public AssistantScreen target() { return AssistantScreen.MEDICAL_HISTORY_EDIT; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.MEDICAL_WRITE, Permission.PATIENTS_READ); }

    @Override
    public Help help() {
        return new Help(70, "التاريخ الطبي", "يعبّئ الأمراض والحساسية والأدوية التي تذكرها، وتراجعها أنت وتحفظ.",
                List.of("ليلى حسن عندها سكري وحساسية بنسلين"));
    }

    @Override
    public String description() {
        return "Fill a patient's medical history with the conditions, allergies and medicines the dentist says the "
                + "patient has. Use only conditions stated as present; never infer one from a symptom. Map a named "
                + "medicine to its class only when obvious: وارفارين أو أبيكسابان أو ريفاروكسابان = ANTICOAGULANT, "
                + "أسبرين أو كلوبيدوغريل = ANTIPLATELET, and also write the medicine in medications. Examples: "
                + "«عندها سكري وبتاخد مميع» (record open)، «ليلى حسن عندها حساسية بنسلين وضغط»، "
                + "«سجّل إنه علي كاظم بياخد وارفارين».";
    }

    @Override
    public String parameters() {
        // Only what a doctor may tick; the other codes are raised by answers, medicines, and allergies.
        String codes = Arrays.stream(MedicalCondition.values()).filter(MedicalCondition::tickable)
                .map(code -> '"' + code.name() + '"')
                .collect(Collectors.joining(", "));
        return """
                {"type": "object", "properties": {
                  "patient_name": {"type": "string", "description": "Patient name as said, in Arabic script. Omit when the dentist refers to the open record."},
                  "patient_phone": {"type": "string", "description": "Patient phone number as digits, only if said."},
                  "conditions": {"type": "array", "items": {"type": "string", "enum": [%s]}, "description": "Conditions the patient has, as stated."},
                  "medications": {"type": "string", "description": "Medicines the patient takes, as said."},
                  "details": {"type": "string", "description": "Other medical details the dentist asked to write, as said."}
                }}
                """.formatted(codes);
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        String conditions = Slots.list(arguments, "conditions", 60).stream()
                .flatMap(code -> Arrays.stream(MedicalCondition.values())
                        .filter(value -> value.tickable() && value.name().equals(code)))
                .distinct().map(Enum::name).collect(Collectors.joining(","));
        Fields fields = Fields.NONE.with(AssistantField.CONDITIONS, conditions.isEmpty() ? null : conditions)
                .with(AssistantField.MEDICATIONS, Slots.freeText(arguments, "medications", 500).orElse(null))
                .with(AssistantField.DETAILS, Slots.freeText(arguments, "details", 2000).orElse(null));
        String name = Slots.text(arguments, "patient_name", 160).orElse(null);
        String phone = Slots.phone(arguments, "patient_phone").orElse(null);
        if (name == null && phone == null) {
            if (resolution.currentPatient() == null) {
                return Outcome.ready(Draft.missing(AssistantScreen.PATIENT_SEARCH, AssistantField.QUERY));
            }
            return Outcome.ready(draft(resolution.currentPatient().id(), fields));
        }
        return switch (matcher.find(resolution.actor(), name, phone)) {
            case PatientMatcher.One(var patient) -> Outcome.ready(draft(patient.id(), fields));
            case PatientMatcher.Many(var patients) -> Outcome.choose(Reason.PATIENT_AMBIGUOUS, Draft.of(target(), fields),
                    patients.stream().map(Choice::patient).toList());
            case PatientMatcher.None ignored -> Outcome.ready(
                    Draft.of(AssistantScreen.PATIENT_SEARCH, Fields.NONE.withQuery(name != null ? name : phone)),
                    Reason.PATIENT_NOT_FOUND);
        };
    }

    private Draft draft(String patientId, Fields fields) {
        return new Draft(target(), patientId, PatientMatch.EXISTING, fields, null, null);
    }
}
