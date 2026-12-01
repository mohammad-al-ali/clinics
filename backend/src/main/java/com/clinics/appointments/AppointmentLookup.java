package com.clinics.appointments;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;
import com.clinics.identity.Actor;

/**
 * Read-only appointment access for features that must never write clinic data, such as the
 * assistant's answers. Every method is scoped to the caller's clinic and checks the caller's
 * permission: APPOINTMENTS_READ for arrivals, STATISTICS_READ for counts.
 */
public interface AppointmentLookup {
    /** Arrivals on one clinic-local day, all statuses, in arrival order. */
    List<AppointmentService.Appointment> forDay(Actor actor, LocalDate date);

    /** Arrivals in {@code [startUtc, endUtc)} counted by current status. */
    AppointmentService.Counts countArrivals(Actor actor, LocalDateTime startUtc, LocalDateTime endUtc);

    /** The earliest BOOKED arrival at or after {@code fromUtc}, for one patient, or for the clinic when null. */
    Optional<AppointmentService.Appointment> nextBooked(Actor actor, String patientId, LocalDateTime fromUtc);
}
