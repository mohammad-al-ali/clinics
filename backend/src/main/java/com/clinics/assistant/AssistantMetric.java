package com.clinics.assistant;

/**
 * Clinic-data questions the assistant answers. The model only picks one; the server computes
 * the answer with read-only queries. Mirrors the enum in openapi.yaml.
 */
public enum AssistantMetric {
    /** Appointments on one day (with a list) or in a period (counts). */
    APPOINTMENTS,
    /** The next booked arrival, for one patient or the whole clinic. */
    NEXT_APPOINTMENT,
    /** A patient's most recent recorded visit. */
    LAST_VISIT,
    /** Completed visits in a period, for the clinic or one patient. */
    VISIT_COUNT,
    /** Registered patients, and how many were added in a period. */
    PATIENT_COUNT,
    /** A patient's recorded medical alerts. */
    PATIENT_ALERTS,
    /** What a patient owes or has paid ahead, in each currency. */
    PATIENT_BALANCE
}
