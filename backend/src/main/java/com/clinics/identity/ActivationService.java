package com.clinics.identity;

import java.util.Optional;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.audit.AuditService;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.Subscriptions;

/**
 * The doctor entering the activation code the owner gave him. The code's use, the licence it sets, the payment it records
 * and the clinic's audit row commit together, so a clinic is never activated without a trace of who did it.
 */
@Service
class ActivationService {
    private final Subscriptions subscriptions;
    private final LicenseService licenses;
    private final AuditService audit;

    ActivationService(Subscriptions subscriptions, LicenseService licenses, AuditService audit) {
        this.subscriptions = subscriptions;
        this.licenses = licenses;
        this.audit = audit;
    }

    /** Empty when the code is wrong, used, expired, cancelled, or made for another clinic; nothing is written then. */
    @Transactional
    Optional<LicenseService.Effective> redeem(Actor actor, String code) {
        var payment = subscriptions.redeem(actor.clinicId(), code);
        if (payment.isEmpty()) return Optional.empty();
        audit.record(actor, AuditService.Action.LICENSE_ACTIVATED, payment.get().id(), 0);
        return Optional.of(licenses.effective(actor.clinicId()));
    }
}
