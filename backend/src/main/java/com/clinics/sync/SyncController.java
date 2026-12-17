package com.clinics.sync;

import com.clinics.identity.ClinicContext;
import com.clinics.sync.SyncLog.Kind;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import org.springframework.security.core.Authentication;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/sync")
@Validated
public class SyncController {
    private final ClinicContext clinics;
    private final SyncService sync;

    public SyncController(ClinicContext clinics, SyncService sync) {
        this.clinics = clinics;
        this.sync = sync;
    }

    @GetMapping("/changes")
    public SyncService.Changes changes(Authentication auth, @RequestParam(defaultValue = "0") @Min(0) long after,
            @RequestParam(defaultValue = "500") @Min(SyncService.MIN_LIMIT) @Max(SyncService.MAX_LIMIT) int limit) {
        return sync.changes(clinics.current(auth), after, limit);
    }

    @GetMapping("/snapshot")
    public SyncService.Page snapshot(Authentication auth, @RequestParam String kind,
            @RequestParam(required = false) @Size(max = 36) String after,
            @RequestParam(defaultValue = "500") @Min(1) @Max(SyncService.MAX_LIMIT) int limit) {
        Kind parsed;
        try {
            parsed = Kind.valueOf(kind);
        } catch (IllegalArgumentException unknown) {
            throw SyncService.unknownKind();
        }
        return sync.snapshot(clinics.current(auth), parsed, after, limit);
    }
}
