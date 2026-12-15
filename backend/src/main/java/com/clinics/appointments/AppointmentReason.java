package com.clinics.appointments;

/**
 * The common visit reasons the assistant recognises. An appointment stores free text (D69), so a code
 * sent as a reason, by the assistant's form or an older app, is stored as its Arabic name.
 */
public enum AppointmentReason {
    CHECKUP("فحص"), CLEANING("تنظيف"), FILLING("حشوة"), EXTRACTION("خلع"), ROOT_CANAL("علاج عصب"),
    PROSTHODONTICS("تركيبات"), ORTHODONTICS("تقويم"), EMERGENCY("ألم طارئ"), FOLLOW_UP("متابعة"), OTHER("أخرى");

    private final String label;

    AppointmentReason(String label) {
        this.label = label;
    }

    /** The text to store: a code becomes its name, anything else stays as typed; null when blank. */
    static String text(String reason) {
        if (reason == null || reason.isBlank()) return null;
        String typed = reason.strip();
        for (AppointmentReason known : values()) if (known.name().equals(typed)) return known.label;
        return typed;
    }

    /** Arabic name, as the assistant's answers write it. */
    public String label() {
        return label;
    }
}
