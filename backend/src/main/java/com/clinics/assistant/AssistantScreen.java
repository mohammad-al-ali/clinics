package com.clinics.assistant;

/** Client screens the assistant can open or fill. Mirrors the enum in openapi.yaml. */
public enum AssistantScreen {
    TODAY, PATIENT_SEARCH, PATIENT_RECORD, PATIENT_CREATE, PATIENT_EDIT, BOOKING_CREATE,
    /** The المزيد tab: settings, help, and sign-out. Context only; no action targets it yet. */
    MORE,
    /** A patient's medical-history form. */
    MEDICAL_HISTORY_EDIT,
    /** One arrival with the status change to confirm. */
    APPOINTMENT_STATUS,
    /** The new day and time for one arrival. */
    APPOINTMENT_RESCHEDULE,
    /** A new visit for one patient. */
    VISIT_CREATE,
    /** A payment for one patient. */
    PAYMENT_CREATE,
    /** The statistics screen. */
    STATISTICS
}
