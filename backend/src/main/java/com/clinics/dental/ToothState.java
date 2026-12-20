package com.clinics.dental;

/**
 * What the doctor found on a tooth (D83, C1). Mirrors the enum in openapi.yaml. The list is a proposal for the two
 * dentists to review; a tooth that was never examined has no row, which is not the same as {@link #SOUND}.
 */
public enum ToothState {
    SOUND("سليم", false), CARIES("نخر", true), FILLED("محشو", false), ROOT_CANAL("معالجة جذور", false),
    CROWN("تاج", false), BRIDGE("جسر", false), IMPLANT("زرعة", false), MISSING("مفقود", false),
    EXTRACTION_NEEDED("يحتاج قلع", true), FRACTURED("مكسور", true), IMPACTED("مطمور", false);

    private final String label;
    private final boolean needsTreatment;

    ToothState(String label, boolean needsTreatment) {
        this.label = label;
        this.needsTreatment = needsTreatment;
    }

    /** Arabic name, as the assistant's answers write it. */
    public String label() {
        return label;
    }

    /** True for the states the chart offers to turn into a treatment plan. */
    public boolean needsTreatment() {
        return needsTreatment;
    }
}
