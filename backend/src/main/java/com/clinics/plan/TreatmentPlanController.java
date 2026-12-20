package com.clinics.plan;

import java.util.UUID;
import jakarta.validation.Valid;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.identity.ClinicContext;

@RestController
public class TreatmentPlanController {
    private final ClinicContext clinics;
    private final TreatmentPlanService plans;

    public TreatmentPlanController(ClinicContext clinics, TreatmentPlanService plans) {
        this.clinics = clinics;
        this.plans = plans;
    }

    @GetMapping("/api/patients/{id}/treatment-plan")
    public TreatmentPlanService.Plan plan(Authentication auth, @PathVariable UUID id) {
        return plans.plan(clinics.current(auth), id.toString());
    }

    @PutMapping("/api/patients/{id}/treatment-plan/items/{itemId}")
    public TreatmentPlanService.Item save(Authentication auth, @PathVariable UUID id, @PathVariable UUID itemId,
            @Valid @RequestBody TreatmentPlanService.Input input) {
        return plans.save(clinics.current(auth), id.toString(), itemId.toString(), input);
    }
}
