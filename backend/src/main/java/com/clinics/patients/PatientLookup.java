package com.clinics.patients;

import java.time.LocalDateTime;
import java.util.List;
import com.clinics.identity.Actor;

/**
 * Read-only patient access for features that must never write clinic data, such as the
 * voice assistant. Every method is scoped to the caller's clinic and checks the caller's
 * permission: PATIENTS_READ for records, STATISTICS_READ for counts.
 */
public interface PatientLookup {
    /** Returns the patient, or a 404 ApiException when it is missing or belongs to another clinic. */
    PatientService.Patient get(Actor actor, String id);

    /**
     * Patients whose name contains the given name after spelling variants are folded.
     * Exact folded matches come first. At most {@code limit} results.
     */
    List<PatientService.Patient> matchName(Actor actor, String name, int limit);

    /** Patients whose phone has the same digits, ignoring separators and digit script. */
    List<PatientService.Patient> matchPhone(Actor actor, String phone, int limit);

    /** All patients of the clinic. */
    long count(Actor actor);

    /** Patients added in {@code [startUtc, endUtc)}. */
    long countCreated(Actor actor, LocalDateTime startUtc, LocalDateTime endUtc);
}
