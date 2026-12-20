package com.clinics.diagnosis;

import java.util.List;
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
public class DiagnosisController {
    private final ClinicContext clinics;
    private final DiagnosisService diagnosis;

    public DiagnosisController(ClinicContext clinics, DiagnosisService diagnosis) {
        this.clinics = clinics;
        this.diagnosis = diagnosis;
    }

    @GetMapping("/api/diagnosis/templates")
    public List<DiagnosisService.Template> templates(Authentication auth) {
        return diagnosis.templates(clinics.current(auth));
    }

    @GetMapping("/api/patients/{id}/diagnosis-forms")
    public List<DiagnosisService.Summary> forms(Authentication auth, @PathVariable UUID id) {
        return diagnosis.forms(clinics.current(auth), id.toString());
    }

    @GetMapping("/api/patients/{id}/diagnosis-forms/{formId}")
    public DiagnosisService.Form form(Authentication auth, @PathVariable UUID id, @PathVariable UUID formId) {
        return diagnosis.form(clinics.current(auth), id.toString(), formId.toString());
    }

    @PutMapping("/api/patients/{id}/diagnosis-forms/{formId}")
    public DiagnosisService.Form save(Authentication auth, @PathVariable UUID id, @PathVariable UUID formId,
            @Valid @RequestBody DiagnosisService.Input input) {
        return diagnosis.save(clinics.current(auth), id.toString(), formId.toString(), input);
    }
}
