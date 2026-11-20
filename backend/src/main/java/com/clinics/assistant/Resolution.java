package com.clinics.assistant;

import java.time.LocalDate;
import com.clinics.identity.ClinicContext;
import com.clinics.patients.PatientService;

/**
 * Server-side facts an action may use. {@code currentPatient} is the open record, already
 * checked to belong to the clinic, or null.
 */
public record Resolution(ClinicContext.Clinic clinic, LocalDate today, AssistantDtos.Context context,
                         PatientService.Patient currentPatient) {
    /** The day the doctor is looking at, or the clinic's today. */
    public LocalDate viewedDay() {
        return context.viewedDate() != null ? context.viewedDate() : today;
    }
}
