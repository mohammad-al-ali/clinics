package com.clinics.appointments;

import java.util.List;
import java.util.UUID;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.identity.ClinicContext;

/** One patient's arrivals, for the patient record. */
@RestController
@RequestMapping("/api/patients/{id}/appointments")
public class PatientAppointmentsController {
    private final ClinicContext clinics;
    private final AppointmentService appointments;

    public PatientAppointmentsController(ClinicContext clinics, AppointmentService appointments) {
        this.clinics = clinics;
        this.appointments = appointments;
    }

    public enum When { UPCOMING, PAST }

    /** UPCOMING: from now, soonest first. PAST: before now, latest first. At most 50. */
    @GetMapping
    public List<AppointmentService.Appointment> list(Authentication auth, @PathVariable UUID id,
                                                     @RequestParam(defaultValue = "UPCOMING") When when) {
        return appointments.forPatient(clinics.current(auth).id(), id.toString(), when == When.UPCOMING);
    }
}
