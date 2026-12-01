package com.clinics.assistant;

import java.util.List;
import java.util.Set;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.assistant.AssistantDtos.PatientMatch;
import com.clinics.assistant.AssistantDtos.Reason;
import com.clinics.identity.Permission;
import tools.jackson.databind.JsonNode;

@Component
class CreatePatientAction implements AssistantAction {
    private final PatientMatcher matcher;

    CreatePatientAction(PatientMatcher matcher) {
        this.matcher = matcher;
    }

    @Override public String name() { return "create_patient"; }
    @Override public String label() { return "إضافة مريض جديد"; }
    @Override public AssistantScreen target() { return AssistantScreen.PATIENT_CREATE; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.PATIENTS_WRITE, Permission.PATIENTS_READ); }

    @Override
    public Help help() {
        return new Help(50, "إضافة مريض جديد", "يفتح نموذج مريض جديد معبّأً بما تذكره.",
                List.of("سجّل مريض جديد اسمه سامر خليل رقمه 0944555666"));
    }

    @Override
    public String description() {
        return "Create a new patient record without booking an appointment. Examples: "
                + "«سجّل مريض جديد اسمه سامر خليل رقمه 0944555666 عمره 35 سنة»، "
                + "«أريد إنشاء سجل لمريضة جديدة اسمها لينا حسن مواليد 1990 من المزة، معلمة».";
    }

    @Override
    public String parameters() {
        return """
                {"type": "object", "properties": {
                  "name": {"type": "string", "description": "New patient's full name in Arabic script, exactly as said."},
                  "phone": {"type": "string", "description": "New patient's phone number as digits, only if said."},
                """ + PatientDetails.parameters("", "The new patient's") + "}}";
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        String name = Slots.text(arguments, "name", 160).orElse(null);
        String phone = Slots.phone(arguments, "phone").orElse(null);
        Fields fields = PatientDetails.read(arguments, "", resolution.today(), Fields.NONE.withName(name).withPhone(phone));
        var draft = new Draft(target(), null, PatientMatch.NEW, fields, PatientDetails.missing(fields), null);
        boolean similar = name != null && matcher.nameExists(resolution.actor(), name);
        return Outcome.ready(draft, similar ? Reason.SIMILAR_PATIENT_EXISTS : null);
    }
}
