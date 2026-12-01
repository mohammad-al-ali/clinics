package com.clinics.assistant;

import com.clinics.identity.Permission;

/**
 * Clinic-data questions the assistant answers. The model only picks one; the server computes
 * the answer with read-only queries. Mirrors the enum in openapi.yaml.
 *
 * <p>Each metric names the permission its answer needs. A metric is offered to the model only for
 * a caller who holds it, and anyone else who asks gets the fixed "cannot do this" reply.
 */
public enum AssistantMetric {
    /** Appointments on one day (with a list) or in a period (counts). */
    APPOINTMENTS(Permission.APPOINTMENTS_READ),
    /** The next booked arrival, for one patient or the whole clinic. */
    NEXT_APPOINTMENT(Permission.APPOINTMENTS_READ),
    /** A patient's most recent recorded visit. */
    LAST_VISIT(Permission.VISITS_READ),
    /** Completed visits in a period, for the clinic or one patient. */
    VISIT_COUNT(Permission.STATISTICS_READ),
    /** Registered patients, and how many were added in a period. */
    PATIENT_COUNT(Permission.STATISTICS_READ),
    /** A patient's recorded medical alerts. */
    PATIENT_ALERTS(Permission.MEDICAL_READ),
    /** What a patient owes or has paid ahead, in each currency. */
    PATIENT_BALANCE(Permission.FINANCE_READ);

    private final Permission permission;

    AssistantMetric(Permission permission) {
        this.permission = permission;
    }

    public Permission permission() {
        return permission;
    }
}
