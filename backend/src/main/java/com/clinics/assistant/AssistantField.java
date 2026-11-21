package com.clinics.assistant;

/** Form fields a draft can fill or report as missing. Mirrors the enum in openapi.yaml. */
public enum AssistantField {
    DATE("date"), TIME("time"), QUERY("query"), NAME("name"), PHONE("phone"),
    SEX("sex"), BIRTH_DATE("birthDate"), AGE("age"), ADDRESS("address"), OCCUPATION("occupation"),
    REFERRAL_SOURCE("referralSource"), NOTES("notes"),
    /** Comma-separated MedicalCondition codes. */
    CONDITIONS("conditions"), MEDICATIONS("medications"), DETAILS("details"),
    /** ARRIVED, NO_SHOW, or CANCELLED for an appointment-status draft. */
    STATUS("status"), REASON("reason"), NOTE("note"),
    /** Comma-separated VisitProcedure codes, each with an optional ":" and FDI tooth number. */
    PROCEDURES("procedures"),
    /** The RecordSection a record opens at. */
    SECTION("section"),
    /** A payment amount as text, such as 50000 or 20.50. */
    AMOUNT("amount"), CURRENCY("currency"),
    /** A PaymentMethod. */
    METHOD("method"),
    /** TODAY, THIS_WEEK, THIS_MONTH, or LAST_MONTH for the statistics screen. */
    PERIOD("period");

    private final String key;

    AssistantField(String key) {
        this.key = key;
    }

    /** The key of this field in a draft's {@code fields} object. */
    public String key() {
        return key;
    }
}
