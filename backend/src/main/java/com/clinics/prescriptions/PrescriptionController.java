package com.clinics.prescriptions;

import java.util.List;
import java.util.UUID;
import com.clinics.identity.ClinicContext;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class PrescriptionController {
    private final ClinicContext clinics;
    private final PrescriptionService prescriptions;

    public PrescriptionController(ClinicContext clinics, PrescriptionService prescriptions) {
        this.clinics = clinics;
        this.prescriptions = prescriptions;
    }

    @PostMapping("/api/patients/{id}/prescriptions")
    @ResponseStatus(HttpStatus.CREATED)
    public PrescriptionService.Prescription issue(Authentication auth, @PathVariable UUID id,
            @RequestHeader("Idempotency-Key") UUID key, @Valid @RequestBody PrescriptionService.Input request) {
        return prescriptions.issue(clinics.current(auth), id, key, request);
    }

    @GetMapping("/api/patients/{id}/prescriptions")
    public List<PrescriptionService.Prescription> list(Authentication auth, @PathVariable UUID id,
            @RequestParam(defaultValue = "0") @Min(0) int page,
            @RequestParam(defaultValue = "" + PrescriptionService.DEFAULT_PAGE_SIZE) @Min(1)
            @Max(PrescriptionService.MAX_PAGE_SIZE) int size) {
        return prescriptions.list(clinics.current(auth), id, page, size);
    }

    @PostMapping("/api/patients/{id}/prescriptions/check")
    public PrescriptionService.Check check(Authentication auth, @PathVariable UUID id,
            @Valid @RequestBody PrescriptionService.CheckInput request) {
        return prescriptions.check(clinics.current(auth), id, request);
    }

    @GetMapping("/api/patients/{id}/prescriptions/{prescriptionId}")
    public PrescriptionService.Prescription get(Authentication auth, @PathVariable UUID id,
            @PathVariable UUID prescriptionId) {
        return prescriptions.get(clinics.current(auth), id, prescriptionId);
    }

    @PostMapping("/api/patients/{id}/prescriptions/{prescriptionId}/cancel")
    public PrescriptionService.Prescription cancel(Authentication auth, @PathVariable UUID id,
            @PathVariable UUID prescriptionId, @Valid @RequestBody PrescriptionService.CancelInput request) {
        return prescriptions.cancel(clinics.current(auth), id, prescriptionId, request);
    }

    @PostMapping("/api/phones")
    public PrescriptionService.PhoneCode phone(Authentication auth,
            @Valid @RequestBody PrescriptionService.PhoneInput request) {
        return prescriptions.phoneCode(clinics.current(auth), request);
    }

    @GetMapping("/api/prescriptions/medicines")
    public List<String> medicines(Authentication auth, @RequestParam(required = false) @Size(max = 80) String q,
            @RequestParam(defaultValue = "" + PrescriptionService.DEFAULT_SUGGESTIONS) @Min(1)
            @Max(PrescriptionService.MAX_SUGGESTIONS) int limit) {
        return prescriptions.medicines(clinics.current(auth), q, limit);
    }
}
