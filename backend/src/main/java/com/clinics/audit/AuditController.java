package com.clinics.audit;

import java.time.Instant;
import java.util.List;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.identity.ClinicContext;

/** The clinic's audit trail, for the people who manage its staff (STAFF_MANAGE). */
@RestController
@RequestMapping("/api/audit")
public class AuditController {
    private final ClinicContext clinics;
    private final AuditService audit;

    public AuditController(ClinicContext clinics, AuditService audit) {
        this.clinics = clinics;
        this.audit = audit;
    }

    @GetMapping
    public List<AuditService.Event> list(Authentication authentication,
            @RequestParam(defaultValue = "50") @Min(1) @Max(AuditService.MAX_PAGE) int limit,
            @RequestParam(required = false) Instant before) {
        return audit.list(clinics.current(authentication), limit, before);
    }
}
