package com.clinics.patients;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import com.clinics.identity.ClinicContext;

@RestController
@RequestMapping("/api/patients")
public class PatientController {
    private final ClinicContext clinics;
    private final PatientService patients;

    public PatientController(ClinicContext clinics, PatientService patients) {
        this.clinics = clinics;
        this.patients = patients;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public PatientService.Patient create(Authentication auth,
            @RequestHeader(value = "Idempotency-Key", required = false) UUID key,
            @Valid @RequestBody PatientService.PatientInput input) {
        return patients.create(clinics.current(auth), key, input);
    }

    @GetMapping
    public PatientService.Page search(Authentication auth,
            @RequestParam(defaultValue="") @Size(max=100) String q,
            @RequestParam(defaultValue="0") @Min(0) int page,
            @RequestParam(defaultValue="20") @Min(1) @Max(100) int size) {
        return patients.search(clinics.current(auth), q, page, size);
    }

    @GetMapping("/{id}")
    public PatientService.Patient get(Authentication auth, @PathVariable UUID id) {
        return patients.view(clinics.current(auth), id.toString());
    }

    @PutMapping("/{id}")
    public PatientService.Patient update(Authentication auth, @PathVariable UUID id,
            @Valid @RequestBody PatientService.Update input) {
        return patients.update(clinics.current(auth), id.toString(), input);
    }
}
