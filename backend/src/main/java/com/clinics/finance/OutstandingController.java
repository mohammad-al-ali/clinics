package com.clinics.finance;

import java.time.LocalDate;
import java.util.List;
import com.clinics.identity.ClinicContext;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Money across patients: who owes the clinic and whom the clinic owes (D95), and what came in (D107). */
@RestController
@RequestMapping("/api/finance")
public class OutstandingController {
    private final ClinicContext clinics;
    private final LedgerService ledger;

    public OutstandingController(ClinicContext clinics, LedgerService ledger) {
        this.clinics = clinics;
        this.ledger = ledger;
    }

    @GetMapping("/balances")
    public LedgerService.Outstanding balances(Authentication auth,
            @RequestParam(defaultValue = "OWES") LedgerService.Side side,
            @RequestParam(required = false) Currency currency,
            @RequestParam(defaultValue = "0") @Min(0) int page,
            @RequestParam(defaultValue = "50") @Min(1) @Max(100) int size) {
        return ledger.outstanding(clinics.current(auth), side, currency, page, size);
    }

    @GetMapping("/payments")
    public List<LedgerService.Received> payments(Authentication auth,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @RequestParam(defaultValue = "0") @Min(0) int page,
            @RequestParam(defaultValue = "50") @Min(1) @Max(100) int size) {
        return ledger.received(clinics.current(auth), from, to, page, size);
    }
}
