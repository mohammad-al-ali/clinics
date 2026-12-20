package com.clinics.admin;

import java.math.BigDecimal;
import java.util.List;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.finance.Currency;
import com.clinics.licensing.PlatformSettings;
import com.clinics.licensing.Subscriptions;

/** Settings, plans, and activations for the administrator (D81). Every route needs a FULL administrator token. */
@RestController
@RequestMapping("/admin/api")
class AdminBillingController {
    /** {@code expiredReadOnlyDays} may be left out, which keeps the value as it is. */
    record SettingsRequest(@NotNull Integer trialDays, @NotBlank @Size(max = 20) String supportWhatsapp,
                           Integer expiredReadOnlyDays) {}

    record PlanRequest(@NotBlank @Size(max = 80) String name, @NotNull Integer durationDays, @NotNull BigDecimal price,
                       @NotNull Currency currency, Boolean active) {
        Subscriptions.PlanInput input() {
            return new Subscriptions.PlanInput(name, durationDays, price, currency, active);
        }
    }

    /** {@code amount} and {@code currency} are only sent to record something other than the plan's price. */
    record ActivationRequest(@NotBlank @Size(max = 36) String planId, BigDecimal amount, Currency currency,
                             @Size(max = 200) String note) {
        Subscriptions.Terms terms() {
            return new Subscriptions.Terms(planId, amount, currency, note);
        }
    }

    record VoidRequest(@Size(max = 200) String reason) {}

    private final AdminBilling billing;

    AdminBillingController(AdminBilling billing) {
        this.billing = billing;
    }

    @GetMapping("/settings")
    PlatformSettings.Settings settings() {
        return billing.settings();
    }

    @PutMapping("/settings")
    PlatformSettings.Settings updateSettings(Authentication authentication, @Valid @RequestBody SettingsRequest request) {
        return billing.updateSettings(principal(authentication), request.trialDays(), request.supportWhatsapp(),
                request.expiredReadOnlyDays());
    }

    @GetMapping("/plans")
    List<Subscriptions.Plan> plans() {
        return billing.plans();
    }

    @PostMapping("/plans")
    @ResponseStatus(HttpStatus.CREATED)
    Subscriptions.Plan createPlan(Authentication authentication, @Valid @RequestBody PlanRequest request) {
        return billing.createPlan(principal(authentication), request.input());
    }

    @PutMapping("/plans/{id}")
    Subscriptions.Plan updatePlan(Authentication authentication, @PathVariable String id, @Valid @RequestBody PlanRequest request) {
        return billing.updatePlan(principal(authentication), id, request.input());
    }

    @PostMapping("/clinics/{id}/activation")
    AdminClinics.Details activate(Authentication authentication, @PathVariable String id,
                                  @Valid @RequestBody ActivationRequest request) {
        return billing.activate(principal(authentication), id, request.terms());
    }

    @PostMapping("/clinics/{id}/activation-codes")
    @ResponseStatus(HttpStatus.CREATED)
    Subscriptions.IssuedCode issueCode(Authentication authentication, @PathVariable String id,
                                       @Valid @RequestBody ActivationRequest request) {
        return billing.issueCode(principal(authentication), id, request.terms());
    }

    @DeleteMapping("/clinics/{id}/activation-codes/{codeId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void cancelCode(Authentication authentication, @PathVariable String id, @PathVariable String codeId) {
        billing.cancelCode(principal(authentication), id, codeId);
    }

    @PostMapping("/payments/{id}/void")
    Subscriptions.Payment voidPayment(Authentication authentication, @PathVariable String id,
                                      @Valid @RequestBody VoidRequest request) {
        return billing.voidPayment(principal(authentication), id, request.reason());
    }

    private static AdminSessions.Principal principal(Authentication authentication) {
        return ((AdminTokenFilter.AdminAuthentication) authentication).getPrincipal();
    }
}
