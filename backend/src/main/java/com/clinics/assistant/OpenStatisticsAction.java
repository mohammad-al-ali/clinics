package com.clinics.assistant;

import java.util.List;
import java.util.Set;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.identity.Permission;
import tools.jackson.databind.JsonNode;

/** Opens the statistics screen at the period the dentist names. Nothing to resolve or save. */
@Component
class OpenStatisticsAction implements AssistantAction {
    private static final Set<AssistantPeriod> OFFERED = Set.of(AssistantPeriod.TODAY, AssistantPeriod.THIS_WEEK,
            AssistantPeriod.THIS_MONTH, AssistantPeriod.LAST_MONTH);

    @Override public String name() { return "open_statistics"; }
    @Override public String label() { return "فتح الإحصاءات"; }
    @Override public AssistantScreen target() { return AssistantScreen.STATISTICS; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.STATISTICS_READ); }

    @Override
    public Help help() {
        return new Help(25, "الإحصاءات", "يفتح شاشة الإحصاءات على الفترة التي تذكرها.",
                List.of("افتح إحصاءات هذا الشهر"));
    }

    @Override
    public String description() {
        return "Open the statistics screen (appointments, visits, new patients, money collected). Use it when the "
                + "dentist asks to see or open statistics or a report, not for a single question like how many. "
                + "Examples: «افتحلي الإحصائيات»، «فرجيني إحصاءات الشهر الماضي»، «تقرير هالأسبوع».";
    }

    @Override
    public String parameters() {
        return """
                {"type": "object", "properties": {
                  "period": {"type": "string", "enum": ["TODAY", "THIS_WEEK", "THIS_MONTH", "LAST_MONTH"], "description": "The period asked for, only if said. Weeks start on Saturday."}
                }}
                """;
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        AssistantPeriod period = Slots.enumValue(arguments, "period", AssistantPeriod.class)
                .filter(OFFERED::contains).orElse(null);
        return Outcome.ready(Draft.of(target(), Fields.NONE.with(AssistantField.PERIOD,
                period == null ? null : period.name())));
    }
}
