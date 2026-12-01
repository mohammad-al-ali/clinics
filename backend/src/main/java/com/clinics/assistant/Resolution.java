package com.clinics.assistant;

import java.time.LocalDate;
import com.clinics.identity.Actor;
import com.clinics.identity.ClinicContext;
import com.clinics.patients.PatientService;

/**
 * Server-side facts an action may use. {@code actor} is the caller; every lookup takes it, so a
 * draft or an answer never holds what the caller may not read. {@code currentPatient} is the open
 * record, already checked to belong to the caller's clinic, or null.
 */
public record Resolution(Actor actor, LocalDate today, AssistantDtos.Context context,
                         PatientService.Patient currentPatient) {
    /** The caller's clinic, for its timezone. */
    public ClinicContext.Clinic clinic() {
        return actor.clinic();
    }

    /** The day the doctor is looking at, or the clinic's today. */
    public LocalDate viewedDay() {
        return context.viewedDate() != null ? context.viewedDate() : today;
    }
}
