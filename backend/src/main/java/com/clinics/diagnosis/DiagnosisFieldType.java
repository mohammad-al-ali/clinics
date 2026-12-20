package com.clinics.diagnosis;

import java.util.Arrays;

/**
 * The kinds of field a diagnosis template (D87, C2) may hold. The code is what the template's JSON and the contract
 * (DiagnosisFieldType in openapi.yaml) call it.
 */
public enum DiagnosisFieldType {
    CHOICE("choice"), MULTI_CHOICE("multi_choice"), NUMBER("number"), TEXT("text"), DATE("date"), TOOTH("tooth"),
    TOOTH_FINDINGS("tooth_findings");

    private final String code;

    DiagnosisFieldType(String code) {
        this.code = code;
    }

    public String code() {
        return code;
    }

    /** The type of a template field; an unknown code means the stored template itself is wrong. */
    static DiagnosisFieldType of(String code) {
        return Arrays.stream(values()).filter(type -> type.code.equals(code)).findFirst()
                .orElseThrow(() -> new IllegalStateException("A diagnosis template names an unknown field type."));
    }

    /** True for the types whose answers are picked from the field's options. */
    boolean hasOptions() {
        return this == CHOICE || this == MULTI_CHOICE || this == TOOTH_FINDINGS;
    }
}
