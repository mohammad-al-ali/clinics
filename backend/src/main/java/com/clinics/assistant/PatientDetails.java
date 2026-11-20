package com.clinics.assistant;

import java.time.LocalDate;
import java.util.List;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.patients.ReferralSource;
import com.clinics.patients.Sex;
import tools.jackson.databind.JsonNode;

/**
 * The patient record fields the assistant can suggest (D24), shared by creating and editing a
 * patient. {@code prefix} is "" when creating and "new_" when editing.
 */
final class PatientDetails {
    private PatientDetails() {}

    /** JSON Schema properties, without the surrounding braces, for one prefix. */
    static String parameters(String prefix, String subject) {
        return """
                "%1$ssex": {"type": "string", "enum": ["MALE", "FEMALE"], "description": "%2$s sex, only when said or clear from Arabic gender words such as مريضة or اسمها. Never guess from a name."},
                "%1$sbirth_date": {"type": "string", "description": "%2$s full birth date YYYY-MM-DD, only if a full date was said."},
                "%1$sage_years": {"type": "integer", "description": "%2$s age in years, only if an age was said instead of a birth date."},
                "%1$saddress": {"type": "string", "description": "%2$s city or area, as said."},
                "%1$soccupation": {"type": "string", "description": "%2$s occupation, as said."},
                "%1$sreferral_source": {"type": "string", "enum": [%3$s], "description": "How the patient heard of the clinic, only if said: FAMILY_FRIEND صديق أو قريب، EXISTING_PATIENT مريض عندنا، DOCTOR طبيب، SOCIAL_MEDIA فيسبوك أو إنستغرام، INTERNET بحث أو خرائط، CLINIC_SIGN لافتة العيادة، OTHER غير ذلك."},
                "%1$snotes": {"type": "string", "description": "A note about the patient that the dentist asked to write, as said."}
                """.formatted(prefix, subject, String.join(", ", java.util.Arrays.stream(ReferralSource.values())
                .map(value -> '"' + value.name() + '"').toList()));
    }

    /** Adds the said details to {@code fields}. A birth date outside 1900 to today counts as not said. */
    static Fields read(JsonNode arguments, String prefix, LocalDate today, Fields fields) {
        LocalDate birth = Slots.date(arguments, prefix + "birth_date")
                .filter(date -> !date.isBefore(LocalDate.of(1900, 1, 1)) && !date.isAfter(today)).orElse(null);
        Integer age = birth != null ? null : Slots.integer(arguments, prefix + "age_years", 0, 120).orElse(null);
        return fields
                .with(AssistantField.SEX, Slots.enumValue(arguments, prefix + "sex", Sex.class).map(Enum::name).orElse(null))
                .with(AssistantField.BIRTH_DATE, birth == null ? null : birth.toString())
                .with(AssistantField.AGE, age == null ? null : age.toString())
                .with(AssistantField.ADDRESS, Slots.text(arguments, prefix + "address", 120).orElse(null))
                .with(AssistantField.OCCUPATION, Slots.text(arguments, prefix + "occupation", 80).orElse(null))
                .with(AssistantField.REFERRAL_SOURCE, Slots.enumValue(arguments, prefix + "referral_source",
                        ReferralSource.class).map(Enum::name).orElse(null))
                .with(AssistantField.NOTES, Slots.display(arguments, prefix + "notes", 1000).isBlank() ? null
                        : Slots.display(arguments, prefix + "notes", 1000));
    }

    /** The required record fields still missing from a new patient's draft. */
    static List<AssistantField> missing(Fields fields) {
        var missing = new java.util.ArrayList<AssistantField>();
        if (fields.get(AssistantField.NAME) == null) missing.add(AssistantField.NAME);
        if (fields.get(AssistantField.PHONE) == null) missing.add(AssistantField.PHONE);
        if (fields.get(AssistantField.SEX) == null) missing.add(AssistantField.SEX);
        if (fields.get(AssistantField.BIRTH_DATE) == null && fields.get(AssistantField.AGE) == null) {
            missing.add(AssistantField.BIRTH_DATE);
        }
        return missing;
    }
}
