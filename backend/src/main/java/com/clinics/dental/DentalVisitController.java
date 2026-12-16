package com.clinics.dental;

import java.util.List;
import java.util.UUID;

import com.clinics.identity.ClinicContext;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/patients/{id}/visits")
public class DentalVisitController {
    private final ClinicContext clinics;
    private final DentalVisitService visits;

    public DentalVisitController(ClinicContext clinics, DentalVisitService visits) {
        this.clinics = clinics;
        this.visits = visits;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public DentalVisitService.Visit record(Authentication auth, @PathVariable UUID id,
            @RequestHeader(value = "Idempotency-Key", required = false) UUID key,
            @Valid @RequestBody DentalVisitService.Input request) {
        return visits.record(clinics.current(auth), id, key, request);
    }

    @GetMapping
    public List<DentalVisitService.Visit> history(Authentication auth, @PathVariable UUID id,
            @RequestParam(defaultValue = "0") @Min(0) int page,
            @RequestParam(defaultValue = "20") @Min(1) @Max(100) int size) {
        return visits.history(clinics.current(auth), id, page, size);
    }
}
