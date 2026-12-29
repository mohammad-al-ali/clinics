package com.clinics.finance;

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
@RequestMapping("/api/patients/{id}")
public class LedgerController {
    private final ClinicContext clinics;
    private final LedgerService ledger;

    public LedgerController(ClinicContext clinics, LedgerService ledger) {
        this.clinics = clinics;
        this.ledger = ledger;
    }

    @PostMapping("/payments")
    @ResponseStatus(HttpStatus.CREATED)
    public LedgerService.Entry pay(Authentication auth, @PathVariable UUID id,
            @RequestHeader("Idempotency-Key") UUID key, @Valid @RequestBody LedgerService.PaymentInput request) {
        return ledger.recordPayment(clinics.current(auth), id, key, request);
    }

    @PostMapping("/charges")
    @ResponseStatus(HttpStatus.CREATED)
    public LedgerService.Entry charge(Authentication auth, @PathVariable UUID id,
            @RequestHeader("Idempotency-Key") UUID key, @Valid @RequestBody LedgerService.ChargeInput request) {
        return ledger.addCharge(clinics.current(auth), id, key, request);
    }

    @PostMapping("/refunds")
    @ResponseStatus(HttpStatus.CREATED)
    public LedgerService.Entry refund(Authentication auth, @PathVariable UUID id,
            @RequestHeader("Idempotency-Key") UUID key, @Valid @RequestBody LedgerService.RefundInput request) {
        return ledger.refund(clinics.current(auth), id, key, request);
    }

    @PostMapping("/ledger/{entryId}/reversal")
    @ResponseStatus(HttpStatus.CREATED)
    public LedgerService.Entry reverse(Authentication auth, @PathVariable UUID id, @PathVariable UUID entryId,
            @RequestHeader(value = "Idempotency-Key", required = false) UUID key,
            @Valid @RequestBody(required = false) LedgerService.ReversalInput request) {
        return ledger.reverse(clinics.current(auth), id, entryId, key, request);
    }

    @GetMapping("/ledger")
    public List<LedgerService.Entry> entries(Authentication auth, @PathVariable UUID id,
            @RequestParam(defaultValue = "0") @Min(0) int page,
            @RequestParam(defaultValue = "20") @Min(1) @Max(100) int size) {
        return ledger.entries(clinics.current(auth), id, page, size);
    }

    @GetMapping("/balance")
    public List<LedgerService.Balance> balance(Authentication auth, @PathVariable UUID id) {
        return ledger.balance(clinics.current(auth), id);
    }
}
