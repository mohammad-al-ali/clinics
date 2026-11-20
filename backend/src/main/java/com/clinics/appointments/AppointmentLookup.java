package com.clinics.appointments;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;
import com.clinics.identity.ClinicContext;

/**
 * Read-only appointment access for features that must never write clinic data, such as the
 * assistant's answers. Every method is scoped to one clinic.
 */
public interface AppointmentLookup {
    /** Arrivals on one clinic-local day, all statuses, in arrival order. */
    List<AppointmentService.Appointment> forDay(ClinicContext.Clinic clinic, LocalDate date);

    /** Arrivals in {@code [startUtc, endUtc)} counted by current status. */
    AppointmentService.Counts countArrivals(String clinicId, LocalDateTime startUtc, LocalDateTime endUtc);

    /** The earliest BOOKED arrival at or after {@code fromUtc}, for one patient, or for the clinic when null. */
    Optional<AppointmentService.Appointment> nextBooked(String clinicId, String patientId, LocalDateTime fromUtc);
}
