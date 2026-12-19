import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'clinics.dart' show PaymentLine;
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
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    return ListView(padding: const EdgeInsets.all(16), children: [
      Panel(child: Column(children: [
        ListTile(key: const ValueKey('open-settings'), contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.tune_rounded), title: Text(t.settings), subtitle: Text(t.settingsHint),
            onTap: () => open(SettingsPage(api: api))),
        ListTile(key: const ValueKey('open-payments'), contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.payments_rounded), title: Text(t.payments), subtitle: Text(t.paymentsHint),
            onTap: () => open(PaymentsPage(api: api))),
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.t.payments)),
    body: SafeArea(child: Loaded<List<PaymentRow>>(
      load: api.payments,
      builder: (context, rows, reload) => ListView(padding: const EdgeInsets.all(16), children: [
        if (rows.isEmpty) Padding(padding: const EdgeInsets.all(24),
            child: Text(context.t.noPayments, textAlign: TextAlign.center)),
        for (final row in rows) Panel(child: PaymentLine(row.payment, clinicName: row.clinicName)),
      ]),
    )),
  );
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
