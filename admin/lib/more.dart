import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'administrators.dart';
import 'api.dart';
import 'clinics.dart' show PaymentLine;
import 'devices.dart';
import 'legal.dart';
import 'models.dart';
import 'widgets.dart';

/// Settings, the payments, the audit trail, and signing out.
class MorePage extends StatelessWidget {
  const MorePage({super.key, required this.api, required this.onSignOut});
  final AdminApi api;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    void open(Widget page) => Navigator.of(context).push(GlassPageRoute<void>(builder: (_) => page));
    return ListView(padding: const EdgeInsets.all(16), children: [
      Panel(child: Column(children: [
        ListTile(key: const ValueKey('open-settings'), contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.tune_rounded), title: Text(t.settings), subtitle: Text(t.settingsHint),
            onTap: () => open(SettingsPage(api: api))),
        ListTile(key: const ValueKey('open-legal'), contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.gavel_rounded), title: Text(t.legal), subtitle: Text(t.legalHint),
            onTap: () => open(LegalPage(api: api))),
        ListTile(key: const ValueKey('open-payments'), contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.payments_rounded), title: Text(t.payments), subtitle: Text(t.paymentsHint),
            onTap: () => open(PaymentsPage(api: api))),
        ListTile(key: const ValueKey('open-account'), contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.shield_rounded), title: Text(t.account), subtitle: Text(t.accountHint),
            onTap: () => open(AccountPage(api: api, onSignOut: onSignOut))),
        ListTile(key: const ValueKey('open-admins'), contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.group_rounded), title: Text(t.administrators), subtitle: Text(t.administratorsHint),
            onTap: () => open(AdministratorsPage(api: api))),
        ListTile(key: const ValueKey('open-devices'), contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.fingerprint_rounded), title: Text(t.trustedDevices),
            subtitle: Text(t.trustedDevicesHint), onTap: () => open(TrustedDevicesPage(api: api))),
        ListTile(key: const ValueKey('open-audit'), contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.history_rounded), title: Text(t.audit), subtitle: Text(t.auditHint),
            onTap: () => open(AuditPage(api: api))),
      ])),
      OutlinedButton.icon(key: const ValueKey('sign-out'), onPressed: onSignOut,
          icon: const Icon(Icons.logout_rounded), label: Text(t.signOut)),
    ]);
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.api});
  final AdminApi api;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final form = GlobalKey<FormState>();
  final trial = TextEditingController();
  final whatsapp = TextEditingController();
  bool filled = false;
  bool busy = false;
  String? problem;

  @override
  void dispose() {
    trial.dispose();
    whatsapp.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (busy || !form.currentState!.validate()) return;
    final saved = context.t.saved;
    setState(() { busy = true; problem = null; });
    try {
      await widget.api.saveSettings(PlatformSettings(int.parse(trial.text.trim()), whatsapp.text));
      if (!mounted) return;
      setState(() => busy = false);
      showDone(context, saved);
    } on AdminFailure catch (failure) {
      if (mounted) setState(() { busy = false; problem = failure.message; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: AppBar(title: Text(t.settings)),
      body: SafeArea(child: Loaded<PlatformSettings>(
        load: widget.api.settings,
        builder: (context, settings, reload) {
          if (!filled) {
            filled = true;
            trial.text = '${settings.trialDays}';
            whatsapp.text = settings.supportWhatsapp;
          }
          return Form(key: form, child: ListView(padding: const EdgeInsets.all(16), children: [
            Field(id: 'settings-trial', label: t.trialDays, controller: trial, number: true, enabled: !busy,
                helper: t.trialDaysHelper, validator: (value) {
                  final count = int.tryParse(value!.trim());
                  return count == null || count < 0 || count > 365 ? t.trialDaysInvalid : null;
                }),
            Field(id: 'settings-whatsapp', label: t.supportWhatsapp, controller: whatsapp, latin: true, maxLength: 20,
                enabled: !busy, helper: t.supportWhatsappHelper,
                validator: (value) => RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(value!.replaceAll(RegExp(r'[\s-]'), ''))
                    ? null : t.supportWhatsappInvalid),
            if (problem case final text?) Problem(text),
            FilledButton(key: const ValueKey('save-settings'), onPressed: busy ? null : _save,
                child: Text(busy ? t.wait : t.save)),
          ]));
        },
      )),
    );
  }
}

class PaymentsPage extends StatelessWidget {
  const PaymentsPage({super.key, required this.api});
  final AdminApi api;

  Future<void> _void(BuildContext context, Payment payment, Future<void> Function() reload) async {
    final t = context.t;
    final reason = await askText(context, title: t.voidQuestion, hint: t.voidHint, action: t.voidPayment,
        label: t.reasonOptional);
    if (reason == null) return;
    try {
      await api.voidPayment(payment.id, reason: reason);
      await reload();
      if (context.mounted) showDone(context, t.paymentVoided);
    } on AdminFailure catch (failure) {
      if (context.mounted) showProblem(context, failure);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.t.payments)),
    body: SafeArea(child: Loaded<List<PaymentRow>>(
      load: api.payments,
      builder: (context, rows, reload) => ListView(padding: const EdgeInsets.all(16), children: [
        if (rows.isEmpty) Padding(padding: const EdgeInsets.all(24),
            child: Text(context.t.noPayments, textAlign: TextAlign.center)),
        for (final row in rows) Panel(child: PaymentLine(row.payment, clinicName: row.clinicName,
            onVoid: () => _void(context, row.payment, reload))),
      ]),
    )),
  );
}

/// The owner's own sign-in: a new password, and new recovery codes. Both ask for a fresh authenticator code.
class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.api, required this.onSignOut});
  final AdminApi api;
  final Future<void> Function() onSignOut;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final form = GlobalKey<FormState>();
  final current = TextEditingController();
  final next = TextEditingController();
  final repeat = TextEditingController();
  final code = TextEditingController();
  bool busy = false;
  String? problem;

  @override
  void dispose() {
    current.dispose();
    next.dispose();
    repeat.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() { busy = true; problem = null; });
    try {
      await widget.api.stepUp(code.text);
      await widget.api.changePassword(current.text, next.text);
      if (!mounted) return;
      // Every token ended with the change: back to sign-in.
      Navigator.of(context).popUntil((route) => route.isFirst);
      await widget.onSignOut();
    } on AdminFailure catch (failure) {
      if (mounted) setState(() { busy = false; problem = failure.message; code.clear(); });
    }
  }

  Future<void> _renewCodes() async {
    final t = context.t;
    final typed = await askText(context, title: t.renewCodes, hint: t.renewCodesHint, action: t.renewCodes,
        label: t.authCode, latin: true, maxLength: 20);
    if (typed == null || typed.trim().isEmpty || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.api.stepUp(typed);
      final codes = await widget.api.renewRecoveryCodes();
      if (mounted) await showOnce(context, title: t.recoveryTitle, hint: t.recoveryHint, text: codes.join('\n'));
    } on AdminFailure catch (failure) {
      if (mounted) showProblem(context, failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    String? required(String? value) => value == null || value.isEmpty ? t.required : null;
    return Scaffold(
      appBar: AppBar(title: Text(t.account)),
      body: SafeArea(child: Form(key: form, child: ListView(padding: const EdgeInsets.all(16), children: [
        Panel(title: t.changePassword, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field(id: 'password-current', label: t.currentPassword, controller: current, latin: true, obscure: true,
              maxLength: 72, enabled: !busy, validator: required),
          Field(id: 'password-new', label: t.newPassword, controller: next, latin: true, obscure: true, maxLength: 72,
              enabled: !busy, helper: t.passwordRule,
              validator: (value) => value == null || value.length < 12 ? t.passwordRule : null),
          Field(id: 'password-repeat', label: t.repeatPassword, controller: repeat, latin: true, obscure: true,
              maxLength: 72, enabled: !busy, validator: (value) => value == next.text ? null : t.passwordsDiffer),
          Field(id: 'password-code', label: t.authCode, controller: code, latin: true, maxLength: 20, enabled: !busy,
              validator: required),
          if (problem case final text?) Problem(text),
          FilledButton(key: const ValueKey('password-save'), onPressed: busy ? null : _changePassword,
              child: Text(busy ? t.wait : t.changePassword)),
          const SizedBox(height: 6),
          Text(t.passwordChangedHint, style: TextStyle(color: context.glass.ink2, fontSize: 14)),
        ])),
        Panel(title: t.recoveryTitle, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t.renewCodesAbout, style: TextStyle(color: context.glass.ink2, height: 1.6)),
          const SizedBox(height: 6),
          Text(t.accountEndsTrustedPhones, style: TextStyle(color: context.glass.ink2, height: 1.6)),
          const SizedBox(height: 10),
          OutlinedButton(key: const ValueKey('renew-codes'), onPressed: busy ? null : _renewCodes, child: Text(t.renewCodes)),
        ])),
      ]))),
    );
  }
}

class AuditPage extends StatelessWidget {
  const AuditPage({super.key, required this.api});
  final AdminApi api;

  static String _label(BuildContext context, String action) {
    final t = context.t;
    return switch (action) {
      'ADMIN_LOGIN' => t.auditLogin,
      'ADMIN_LOGOUT' => t.auditLogout,
      'ADMIN_CREATED' => t.auditAdminCreated,
      'ADMIN_DISABLED' => t.auditAdminDisabled,
      'ADMIN_ENABLED' => t.auditAdminEnabled,
      'ADMIN_DEVICE_ENROLLED' => t.auditDeviceEnrolled,
      'ADMIN_DEVICE_REVOKED' => t.auditDeviceRevoked,
      'ADMIN_DEVICE_LOGIN' => t.auditDeviceLogin,
      'ADMIN_DEVICE_STEP_UP' => t.auditDeviceStepUp,
      'ADMIN_MFA_ENROLLED' => t.auditEnrolled,
      'ADMIN_STEP_UP' => t.auditStepUp,
      'ADMIN_RECOVERY_CODE_USED' => t.auditRecoveryUsed,
      'CLINIC_CREATED' => t.auditClinicCreated,
      'LICENSE_CHANGED' => t.auditLicenseChanged,
      'SETTINGS_CHANGED' => t.auditSettingsChanged,
      'PLAN_CREATED' => t.auditPlanCreated,
      'PLAN_UPDATED' => t.auditPlanUpdated,
      'CLINIC_ACTIVATED' => t.auditClinicActivated,
      'ACTIVATION_CODE_CREATED' => t.auditCodeCreated,
      'PAYMENT_VOIDED' => t.auditPaymentVoided,
      'ACTIVATION_CODE_CANCELLED' => t.auditCodeCancelled,
      'DOCTOR_PIN_RESET' => t.auditPinReset,
      'ADMIN_PASSWORD_CHANGED' => t.auditPasswordChanged,
      'ADMIN_RECOVERY_CODES_RENEWED' => t.auditCodesRenewed,
      'RELEASE_REGISTERED' => t.auditReleaseRegistered,
      'RELEASE_PUBLISHED' => t.auditReleasePublished,
      'RELEASE_PAUSED' => t.auditReleasePaused,
      'RELEASE_RESUMED' => t.auditReleaseResumed,
      'RELEASE_REVOKED' => t.auditReleaseRevoked,
      'RELEASE_REQUIREMENT_SET' => t.auditReleaseRequirement,
      'APP_POLICY_CHANGED' => t.auditPolicyChanged,
      'LEGAL_PUBLISHED' => t.auditLegalPublished,
      _ => action,
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.t.audit)),
    body: SafeArea(child: Loaded<List<AuditEntry>>(
      load: api.audit,
      builder: (context, entries, reload) => ListView(padding: const EdgeInsets.all(16), children: [
        for (final entry in entries) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_label(context, entry.action), style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(minute(entry.occurredAt), textDirection: TextDirection.ltr,
                style: TextStyle(color: context.glass.ink2, fontSize: 13.5)),
            if (entry.details case final details?) Text(details, textDirection: TextDirection.ltr,
                textAlign: TextAlign.start, style: TextStyle(color: context.glass.ink2, fontSize: 13.5)),
          ])),
      ]),
    )),
  );
}
