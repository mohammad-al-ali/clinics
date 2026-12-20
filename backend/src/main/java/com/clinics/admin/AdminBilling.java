package com.clinics.admin;

import java.util.List;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.licensing.PlatformSettings;
import com.clinics.licensing.Subscriptions;

/**
 * The administrator's settings, plans, and activations (D81). Each write and its row in the chained audit commit
 * together. The audit holds what was chosen (a plan, an amount, a number of days), never an activation code.
 */
@Service
public class AdminBilling {
    private final PlatformSettings settings;
    private final Subscriptions subscriptions;
    private final AdminClinics clinics;
    private final AdminAuditLog audit;

    public AdminBilling(PlatformSettings settings, Subscriptions subscriptions, AdminClinics clinics, AdminAuditLog audit) {
        this.settings = settings;
        this.subscriptions = subscriptions;
        this.clinics = clinics;
        this.audit = audit;
    }

    public PlatformSettings.Settings settings() {
        return settings.get();
    }

    @Transactional
    public PlatformSettings.Settings updateSettings(AdminSessions.Principal admin, Integer trialDays, String supportWhatsapp,
                                                    Integer expiredReadOnlyDays) {
        PlatformSettings.Settings saved = settings.update(trialDays, supportWhatsapp, expiredReadOnlyDays);
        audit.record(admin.adminId(), AdminAuditLog.Action.SETTINGS_CHANGED, "settings", null,
                "trial " + saved.trialDays() + " days; support " + saved.supportWhatsapp()
                        + "; expired read-only " + saved.expiredReadOnlyDays() + " days");
        return saved;
    }

    public List<Subscriptions.Plan> plans() {
        return subscriptions.plans();
    }

    @Transactional
    public Subscriptions.Plan createPlan(AdminSessions.Principal admin, Subscriptions.PlanInput input) {
        Subscriptions.Plan plan = subscriptions.createPlan(input);
        audit.record(admin.adminId(), AdminAuditLog.Action.PLAN_CREATED, "plan", plan.id(), describe(plan));
        return plan;
    }

    @Transactional
    public Subscriptions.Plan updatePlan(AdminSessions.Principal admin, String id, Subscriptions.PlanInput input) {
        Subscriptions.Plan plan = subscriptions.updatePlan(id, input);
        audit.record(admin.adminId(), AdminAuditLog.Action.PLAN_UPDATED, "plan", plan.id(), describe(plan));
        return plan;
    }

    /** Activates the clinic on a plan now and records the amount. */
    @Transactional
    public AdminClinics.Details activate(AdminSessions.Principal admin, String clinicId, Subscriptions.Terms terms) {
        clinics.requireStepUpToLift(admin, clinicId);
        Subscriptions.Payment payment = subscriptions.activate(clinicId, terms, admin.adminId());
        audit.record(admin.adminId(), AdminAuditLog.Action.CLINIC_ACTIVATED, "clinic", clinicId,
                "plan " + payment.planName() + "; " + payment.amount() + " " + payment.currency() + "; until " + payment.periodEnd());
        return clinics.get(clinicId);
    }

    /** Makes a code for the clinic's doctor to enter. The code is in the answer only. */
    @Transactional
    public Subscriptions.IssuedCode issueCode(AdminSessions.Principal admin, String clinicId, Subscriptions.Terms terms) {
        clinics.requireStepUpToLift(admin, clinicId);
        Subscriptions.IssuedCode issued = subscriptions.issueCode(clinicId, terms, admin.adminId());
        audit.record(admin.adminId(), AdminAuditLog.Action.ACTIVATION_CODE_CREATED, "clinic", clinicId,
                "plan " + issued.plan().name() + "; " + issued.amount() + " " + issued.currency() + "; expires " + issued.expiresAt());
        return issued;
    }

    /** Voids a payment recorded by mistake. The licence stays as it is. */
    @Transactional
    public Subscriptions.Payment voidPayment(AdminSessions.Principal admin, String paymentId, String reason) {
        Subscriptions.Payment payment = subscriptions.voidPayment(paymentId, reason, admin.adminId());
        audit.record(admin.adminId(), AdminAuditLog.Action.PAYMENT_VOIDED, "clinic", payment.clinicId(),
                payment.amount() + " " + payment.currency() + "; plan " + payment.planName()
                        + (payment.voidReason() == null ? "" : "; " + payment.voidReason()));
        return payment;
    }

    /** Cancels one unused activation code of the clinic. */
    @Transactional
    public void cancelCode(AdminSessions.Principal admin, String clinicId, String codeId) {
        subscriptions.cancelCode(clinicId, codeId);
        audit.record(admin.adminId(), AdminAuditLog.Action.ACTIVATION_CODE_CANCELLED, "clinic", clinicId, null);
    }

    private static String describe(Subscriptions.Plan plan) {
        return plan.name() + "; " + plan.durationDays() + " days; " + plan.price() + " " + plan.currency()
                + (plan.active() ? "" : "; off");
    }
}
