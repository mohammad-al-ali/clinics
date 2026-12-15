package com.clinics.appointments;

import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import jakarta.validation.Valid;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import com.clinics.identity.ClinicContext;

@RestController
@RequestMapping("/api/appointments")
public class AppointmentController {
    private final ClinicContext clinics;
    private final AppointmentService appointments;

    public AppointmentController(ClinicContext clinics, AppointmentService appointments) {
        this.clinics = clinics;
        this.appointments = appointments;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public AppointmentService.Appointment book(Authentication auth,
            @RequestHeader("Idempotency-Key") UUID key, @Valid @RequestBody AppointmentService.Booking request) {
        return appointments.book(clinics.current(auth), key, request);
    }

    @GetMapping
    public List<AppointmentService.Appointment> list(Authentication auth,
            @RequestParam(required=false) @DateTimeFormat(iso=DateTimeFormat.ISO.DATE) LocalDate date) {
        return appointments.forDay(clinics.current(auth), date);
    }

    @GetMapping("/reasons")
    public List<String> reasons(Authentication auth) {
        return appointments.reasons(clinics.current(auth));
    }

    @GetMapping("/{id}")
    public AppointmentService.Appointment get(Authentication auth, @PathVariable UUID id) {
        return appointments.get(clinics.current(auth), id.toString());
    }

    @PutMapping("/{id}/schedule")
    public AppointmentService.Appointment reschedule(Authentication auth, @PathVariable UUID id,
            @Valid @RequestBody AppointmentService.Schedule request) {
        return appointments.reschedule(clinics.current(auth), id.toString(), request);
    }

    @PatchMapping("/{id}/status")
    public AppointmentService.Appointment status(Authentication auth, @PathVariable UUID id,
            @Valid @RequestBody AppointmentService.StatusChange request) {
        return appointments.changeStatus(clinics.current(auth), id.toString(), request);
    }
}
