package com.clinics.patients;

import java.util.List;

/**
 * Read-only patient access for features that must never write clinic data, such as the
 * voice assistant. Every method is scoped to one clinic.
 */
public interface PatientLookup {
    /** Returns the patient, or a 404 ApiException when it is missing or belongs to another clinic. */
    PatientService.Patient get(String clinicId, String id);

    /**
     * Patients whose name contains the given name after spelling variants are folded.
     * Exact folded matches come first. At most {@code limit} results.
     */
    List<PatientService.Patient> matchName(String clinicId, String name, int limit);

    /** Patients whose phone has the same digits, ignoring separators and digit script. */
    List<PatientService.Patient> matchPhone(String clinicId, String phone, int limit);
}
