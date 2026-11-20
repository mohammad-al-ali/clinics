package com.clinics.appointments;

/** Why the patient is coming (D27). Optional. Mirrors the enum in openapi.yaml. */
public enum AppointmentReason {
    CHECKUP("فحص"), CLEANING("تنظيف"), FILLING("حشوة"), EXTRACTION("خلع"), ROOT_CANAL("علاج عصب"),
    PROSTHODONTICS("تركيبات"), ORTHODONTICS("تقويم"), EMERGENCY("ألم طارئ"), FOLLOW_UP("متابعة"), OTHER("أخرى");

    private final String label;

    AppointmentReason(String label) {
        this.label = label;
    }

    /** Arabic name, as the assistant's answers write it. */
    public String label() {
        return label;
    }
}
