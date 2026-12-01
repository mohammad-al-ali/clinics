package com.clinics.assistant;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.assistant.AssistantDtos.PatientMatch;
import com.clinics.assistant.AssistantDtos.Reason;
import com.clinics.finance.Currency;
import com.clinics.finance.PaymentMethod;
import com.clinics.identity.Permission;
import tools.jackson.databind.JsonNode;

/** Fills the payment form with the amount, currency, and method the dentist says (D28). Never saves. */
@Component
class RecordPaymentAction implements AssistantAction {
    private final PatientMatcher matcher;

    RecordPaymentAction(PatientMatcher matcher) {
        this.matcher = matcher;
    }

    @Override public String name() { return "record_payment"; }
    @Override public String label() { return "تسجيل دفعة"; }
    @Override public AssistantScreen target() { return AssistantScreen.PAYMENT_CREATE; }
    @Override public Set<Permission> permissions() { return Set.of(Permission.FINANCE_WRITE, Permission.PATIENTS_READ); }

    @Override
    public Help help() {
        return new Help(18, "تسجيل دفعة", "يعبّئ المبلغ والعملة وطريقة الدفع، وتراجعها أنت وتحفظ.",
                List.of("سجّل دفعة من ليلى حسن خمسين ألف ليرة"));
    }

    @Override
    public String description() {
        return "Fill the payment form with an amount a patient paid; the dentist reviews and saves it. Never convert "
                + "between currencies. Examples: «ليلى حسن دفعت خمسين ألف ليرة»، «سجّل دفعة من علي كاظم مية دولار "
                + "كاش»، «قبضنا منها ٧٥ دولار» (record open).";
    }

    @Override
    public String parameters() {
        return """
                {"type": "object", "properties": {
                  "patient_name": {"type": "string", "description": "Patient name as said, in Arabic script. Omit when the dentist refers to the open record."},
                  "patient_phone": {"type": "string", "description": "Patient phone number as digits, only if said."},
                  "amount": {"type": "string", "description": "The amount as digits, with a decimal point only if said: «خمسين ألف» = 50000, «ألفين وخمسمية» = 2500. Omit if no amount was said."},
                  "currency": {"type": "string", "enum": ["SYP", "USD"], "description": "SYP for ليرة or سوري; USD for دولار or أخضر. Omit if no currency was said; never guess or convert."},
                  "method": {"type": "string", "enum": ["CASH", "CARD", "TRANSFER", "WALLET", "OTHER"], "description": "Only if said: كاش أو نقدا CASH، بطاقة CARD، حوالة TRANSFER، محفظة WALLET."}
                }}
                """;
    }

    @Override
    public Outcome resolve(Resolution resolution, JsonNode arguments) {
        String amount = Slots.amount(arguments, "amount").orElse(null);
        Currency currency = Slots.enumValue(arguments, "currency", Currency.class).orElse(null);
        PaymentMethod method = Slots.enumValue(arguments, "method", PaymentMethod.class).orElse(null);
        Fields fields = Fields.NONE.with(AssistantField.AMOUNT, amount)
                .with(AssistantField.CURRENCY, currency == null ? null : currency.name())
                .with(AssistantField.METHOD, method == null ? null : method.name());
        var missing = new ArrayList<AssistantField>();
        if (amount == null) missing.add(AssistantField.AMOUNT);
        if (currency == null) missing.add(AssistantField.CURRENCY);
        String name = Slots.text(arguments, "patient_name", 160).orElse(null);
        String phone = Slots.phone(arguments, "patient_phone").orElse(null);
        if (name == null && phone == null) {
            if (resolution.currentPatient() == null) {
                return Outcome.ready(Draft.missing(AssistantScreen.PATIENT_SEARCH, AssistantField.QUERY));
            }
            return Outcome.ready(draft(resolution.currentPatient().id(), fields, missing));
        }
        return switch (matcher.find(resolution.actor(), name, phone)) {
            case PatientMatcher.One(var patient) -> Outcome.ready(draft(patient.id(), fields, missing));
            case PatientMatcher.Many(var patients) -> Outcome.choose(Reason.PATIENT_AMBIGUOUS,
                    new Draft(target(), null, null, fields, missing, null), patients.stream().map(Choice::patient).toList());
            case PatientMatcher.None ignored -> Outcome.ready(
                    Draft.of(AssistantScreen.PATIENT_SEARCH, Fields.NONE.withQuery(name != null ? name : phone)),
                    Reason.PATIENT_NOT_FOUND);
        };
    }

    private Draft draft(String patientId, Fields fields, List<AssistantField> missing) {
        return new Draft(target(), patientId, PatientMatch.EXISTING, fields, missing, null);
    }
}
