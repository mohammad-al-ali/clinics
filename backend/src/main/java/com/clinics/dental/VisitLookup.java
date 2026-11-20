package com.clinics.dental;

import java.time.LocalDateTime;
import java.util.Optional;

/** Read-only visit access for features that must never write clinic data, such as the assistant's answers. */
public interface VisitLookup {
    /** The patient's most recent visit with its procedures. The patient must belong to the clinic. */
    Optional<DentalVisitService.Visit> latest(String clinicId, String patientId);

    /** Completed visits in {@code [startUtc, endUtc)}, for the clinic, or for one patient when given. */
    long countCompleted(String clinicId, String patientId, LocalDateTime startUtc, LocalDateTime endUtc);
}
