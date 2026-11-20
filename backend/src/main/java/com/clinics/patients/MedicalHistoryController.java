package com.clinics.patients;

import java.util.UUID;
import jakarta.validation.Valid;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.identity.ClinicContext;

@RestController
@RequestMapping("/api/patients/{id}/medical-history")
public class MedicalHistoryController {
    private final ClinicContext clinics;
    private final MedicalHistoryService histories;

    public MedicalHistoryController(ClinicContext clinics, MedicalHistoryService histories) {
        this.clinics = clinics;
        this.histories = histories;
    }

    @GetMapping
    public MedicalHistoryService.History get(Authentication auth, @PathVariable UUID id) {
        return histories.get(clinics.current(auth).id(), id.toString());
    }

    @PutMapping
    public MedicalHistoryService.History save(Authentication auth, @PathVariable UUID id,
                                              @Valid @RequestBody MedicalHistoryService.Input input) {
        return histories.save(clinics.current(auth), id.toString(), input);
    }
}
