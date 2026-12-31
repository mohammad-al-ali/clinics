package com.clinics.assistant;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import java.util.Set;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.assistant.AssistantDtos.PatientMatch;
import com.clinics.assistant.AssistantDtos.Reason;
import com.clinics.dental.VisitProcedure;
import com.clinics.shared.ArabicText;
import com.clinics.identity.Permission;
import tools.jackson.databind.JsonNode;

/**
 * Fills the visit form with the procedures, teeth, and notes the dentist says (D29). Never saves.
 * The fee is offered to the model, and kept in the draft, only for a caller with FINANCE_WRITE.
 */
@Component
class RecordVisitAction implements AssistantAction {
    private static final Pattern TOOTH = Pattern.compile("[1-4][1-8]|[5-8][1-5]");

    private final PatientMatcher matcher;

    RecordVisitAction(PatientMatcher matcher) {
        this.matcher = matcher;
    }

    @Override public String name() { return "record_visit"; }
    @Override public String label() { return "تسجيل مراجعة"; }
    @Override public AssistantScreen target() { return AssistantScreen.VISIT_CREATE; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.VISITS_WRITE, Permission.PATIENTS_READ); }

    @Override
    public Map<String, Permission> restrictedParameters() {
        return Map.of("fee_amount", Permission.FINANCE_WRITE, "fee_currency", Permission.FINANCE_WRITE);
    }

    @Override
    public Help help() {
        return new Help(17, "تسجيل مراجعة", "يعبّئ الإجراءات وأرقام الأسنان والملاحظات، وتراجعها أنت وتحفظ.",
                List.of("سجّل مراجعة لليلى حسن: حشوة على ستة وأربعين"));
    }

    @Override
    public String description() {
        return "Fill the visit form with the procedures done, their teeth, and notes; the dentist reviews and saves "
                + "it. Examples: «سجّل مراجعة لسامر خليل: حشوة على ستة وأربعين وتنظيف»، "
                + "«عملتله سحب عصب على أربعة ستة» (record open)، «سويت لزينب جاسم قلع ثمانية خمسة».";
    }

    @Override
    public String parameters() {
        String codes = Arrays.stream(VisitProcedure.values()).map(Enum::name).collect(Collectors.joining(", "));
        return """
                {"type": "object", "properties": {
                  "patient_name": {"type": "string", "description": "Patient name as said, in Arabic script. Omit when the dentist refers to the open record."},
                  "patient_phone": {"type": "string", "description": "Patient phone number as digits, only if said."},
                  "procedures": {"type": "array", "items": {"type": "string"}, "description": "Each procedure done, in the order said, as CODE or CODE:TOOTH. CODE is one of %s: فحص CHECKUP، تنظيف أو تقليح CLEANING، حشوة FILLING، علاج عصب أو سحب عصب ROOT_CANAL، خلع أو قلع EXTRACTION، تاج أو تلبيسة CROWN، جسر BRIDGE، طقم DENTURE، تقويم ORTHODONTICS، صورة أو أشعة XRAY، استشارة CONSULTATION. TOOTH is the two-digit FDI number, only if it was said: «ستة وأربعين» or «أربعة ستة» = 46."},
                  "notes": {"type": "string", "description": "Other visit notes the dentist asked to write, as said."},
                  "fee_amount": {"type": "string", "description": "The fee for this visit as digits, only if said: «الأجرة مية دولار» = 100. Omit otherwise."},
                  "fee_currency": {"type": "string", "enum": ["SYP", "USD"], "description": "SYP for ليرة or سوري; USD for دولار. Omit if not said; never convert."}
                }}
                """.formatted(codes);
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        Fields fields = Fields.NONE.with(AssistantField.PROCEDURES, procedures(arguments))
                .with(AssistantField.NOTES, Slots.freeText(arguments, "notes", 1000).orElse(null));
        if (resolution.actor().can(Permission.FINANCE_WRITE)) {
            fields = fields.with(AssistantField.AMOUNT, Slots.amount(arguments, "fee_amount").orElse(null))
                    .with(AssistantField.CURRENCY, Slots.enumValue(arguments, "fee_currency",
                            com.clinics.finance.Currency.class).map(Enum::name).orElse(null));
        }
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

    /**
     * "FILLING:46,CHECKUP". Unknown codes are dropped; a tooth that is not a valid FDI number is left out,
     * so the doctor picks it rather than saving a wrong one.
     */
    static String procedures(JsonNode arguments) {
        var items = new ArrayList<String>();
        for (String said : Slots.list(arguments, "procedures", 20)) {
            String[] parts = said.split(":", 2);
            String code = parts[0].strip().toUpperCase(java.util.Locale.ROOT);
            if (Arrays.stream(VisitProcedure.values()).noneMatch(value -> value.name().equals(code))) continue;
            String tooth = parts.length == 2 ? ArabicText.digits(parts[1]) : "";
            items.add(TOOTH.matcher(tooth).matches() ? code + ":" + tooth : code);
        }
        return items.isEmpty() ? null : String.join(",", items);
    }

    private Draft draft(String patientId, Fields fields) {
        return new Draft(target(), patientId, PatientMatch.EXISTING, fields, null, null);
    }
}
