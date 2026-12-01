package com.clinics.assistant;

import java.util.List;
import java.util.Set;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.identity.Permission;
import tools.jackson.databind.JsonNode;

@Component
class FindPatientsAction implements AssistantAction {
    @Override public String name() { return "find_patients"; }
    @Override public String label() { return "البحث عن مريض"; }
    @Override public AssistantScreen target() { return AssistantScreen.PATIENT_SEARCH; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.PATIENTS_READ); }

    @Override
    public Help help() {
        return new Help(30, "البحث عن مريض", "يبحث بالاسم أو بجزء منه أو برقم الهاتف.",
                List.of("دوّر على سالم", "ابحث عن الرقم 0944"));
    }

    @Override
    public String description() {
        return "Search patients by part of a name or a phone number and show the list. Examples: «دوّر على سالم»، "
                + "«ابحث عن الرقم 0944»، «مين المرضى اللي اسمهم نور».";
    }

    @Override
    public String parameters() {
        return """
                {"type": "object", "properties": {
                  "query": {"type": "string", "description": "Name part in Arabic script, or phone digits, exactly as said."}
                }, "required": ["query"]}
                """;
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        return Slots.text(arguments, "query", 100)
                .map(query -> Outcome.ready(Draft.of(target(), Fields.NONE.withQuery(query))))
                .orElseGet(() -> Outcome.ready(Draft.missing(target(), AssistantField.QUERY)));
    }
}
