package com.clinics.assistant;

import java.util.List;
import java.util.Set;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.identity.Permission;
import tools.jackson.databind.JsonNode;

@Component
class OpenDayAction implements AssistantAction {
    @Override public String name() { return "open_day"; }
    @Override public String label() { return "عرض مواعيد يوم"; }
    @Override public AssistantScreen target() { return AssistantScreen.TODAY; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.APPOINTMENTS_READ); }

    @Override
    public Help help() {
        return new Help(20, "عرض مواعيد يوم", "يفتح قائمة المواعيد لليوم الذي تذكره.",
                List.of("مواعيد بكرا", "اعرض مواعيد الخميس"));
    }

    @Override
    public String description() {
        return "Show the list of patient arrivals for one day. Examples: «شو عندي مواعيد بكرا»، "
                + "«اعرض مواعيد الخميس»، «مواعيد اليوم».";
    }

    @Override
    public String parameters() {
        return """
                {"type": "object", "properties": {
                  "date": {"type": "string", "description": "The day to show, YYYY-MM-DD from the calendar. Omit for today."}
                }}
                """;
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        if (!Slots.present(arguments, "date")) {
            return Outcome.ready(Draft.of(target(), Fields.NONE.withDate(resolution.today().toString())));
        }
        return Slots.date(arguments, "date")
                .map(date -> Outcome.ready(Draft.of(target(), Fields.NONE.withDate(date.toString()))))
                .orElseGet(() -> Outcome.ready(Draft.missing(target(), AssistantField.DATE)));
    }
}
