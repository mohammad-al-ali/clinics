package com.clinics.dental;

import java.time.LocalDateTime;
import java.util.Optional;
import com.clinics.identity.Actor;

/**
 * Read-only visit access for features that must never write clinic data, such as the assistant's
 * answers. Scoped to the caller's clinic; VISITS_READ for a visit, STATISTICS_READ for counts.
 */
public interface VisitLookup {
    /** The patient's most recent visit with its procedures. The patient must belong to the clinic. */
    Optional<DentalVisitService.Visit> latest(Actor actor, String patientId);

    /** Completed visits in {@code [startUtc, endUtc)}, for the clinic, or for one patient when given. */
    long countCompleted(Actor actor, String patientId, LocalDateTime startUtc, LocalDateTime endUtc);
}
