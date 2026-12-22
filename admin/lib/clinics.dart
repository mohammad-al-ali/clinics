import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'models.dart';
import 'widgets.dart';

/// Every clinic, searched by name, doctor, or phone, and filtered by what applies now.
class ClinicsPage extends StatefulWidget {
  const ClinicsPage({super.key, required this.api});
  final AdminApi api;

  @override
  State<ClinicsPage> createState() => _ClinicsPageState();
}

class _ClinicsPageState extends State<ClinicsPage> {
  final search = TextEditingController();
  String? status;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  bool _matches(Clinic clinic) {
    if (status == 'STOPPED' && clinic.license.status != 'SUSPENDED' && clinic.license.status != 'REVOKED') return false;
    if (status != null && status != 'STOPPED' && clinic.license.status != status) return false;
    final words = latinDigits(search.text).trim().toLowerCase();
    if (words.isEmpty) return true;
    return [clinic.name, clinic.doctorName, clinic.doctorPhone, clinic.doctorEmail]
        .any((text) => text != null && text.toLowerCase().contains(words));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Loaded<List<Clinic>>(
      load: widget.api.clinics,
      builder: (context, all, reload) {
        final shown = all.where(_matches).toList();
        return ListView(padding: const EdgeInsets.all(16), children: [
          FilledButton.icon(key: const ValueKey('new-clinic'), icon: const Icon(Icons.add_rounded),
              label: Text(t.newClinic), onPressed: () async {
                await Navigator.of(context).push(GlassPageRoute<void>(builder: (_) => NewClinicPage(api: widget.api)));
                await reload();
              }),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('clinic-search'), controller: search, onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: t.searchClinics, prefixIcon: const Icon(Icons.search_rounded)),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            for (final (value, label) in [(null, t.all), ('ACTIVE', t.statusActive), ('TRIAL', t.statusTrial),
              ('EXPIRED', t.statusExpired), ('STOPPED', t.stopped)])
              Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: ChoiceChip(
                  label: Text(label), selected: status == value, onSelected: (_) => setState(() => status = value))),
          ])),
          const SizedBox(height: 10),
          if (shown.isEmpty) Padding(padding: const EdgeInsets.all(24),
              child: Text(all.isEmpty ? t.noClinics : t.noMatch, textAlign: TextAlign.center)),
          for (final clinic in shown) Panel(
            onTap: () async {
              await Navigator.of(context).push(GlassPageRoute<void>(
                  builder: (_) => ClinicPage(api: widget.api, clinicId: clinic.id)));
              await reload();
            },
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(clinic.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                StatusTag(clinic.license),
              ]),
              const SizedBox(height: 4),
              Text([?clinic.doctorName, ?clinic.doctorPhone].join(' · '),
                  style: TextStyle(color: context.glass.ink2, fontSize: 14.5)),
              if (clinic.daysLeft case final days?) Padding(padding: const EdgeInsets.only(top: 6),
                  child: Text(t.daysLeft(days), style: TextStyle(
                      color: days <= 3 ? context.glass.danger : context.glass.ink2, fontWeight: FontWeight.w600))),
            ]),
          ),
        ]);
      },
    );
  }
}

/// A clinic the owner makes himself, for a doctor who did not register: the doctor signs in with the phone and the
/// first PIN, and starts on a trial.
class NewClinicPage extends StatefulWidget {
  const NewClinicPage({super.key, required this.api});
  final AdminApi api;

  @override
  State<NewClinicPage> createState() => _NewClinicPageState();
}

class _NewClinicPageState extends State<NewClinicPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final doctor = TextEditingController();
  final phone = TextEditingController();
  final pin = TextEditingController();
  final days = TextEditingController(text: '14');
  bool busy = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    // The trial the owner set for doctors who register themselves is the starting value here too.
    widget.api.settings().then((settings) {
      if (mounted && settings.trialDays > 0 && days.text == '14') days.text = '${settings.trialDays}';
    }, onError: (_) {});
  }

  @override
  void dispose() {
    for (final controller in [name, doctor, phone, pin, days]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _create() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() { busy = true; problem = null; });
    final t = context.t;
    try {
      final created = await widget.api.createClinic(clinicName: name.text.trim(), doctorName: doctor.text.trim(),
          phone: phone.text.trim(), pin: pin.text.trim(), trialDays: int.parse(days.text.trim()));
      if (!mounted) return;
      showDone(context, t.clinicCreated);
      await Navigator.of(context).pushReplacement(GlassPageRoute<void>(
          builder: (_) => ClinicPage(api: widget.api, clinicId: created.clinic.id)));
    } on AdminFailure catch (failure) {
      if (mounted) setState(() { busy = false; problem = failure.message; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    String? required(String? value) => value == null || value.trim().isEmpty ? t.required : null;
    return Scaffold(
      appBar: AppBar(title: Text(t.newClinic)),
      body: SafeArea(child: Form(key: form, child: ListView(padding: const EdgeInsets.all(16), children: [
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t.newClinicAbout, style: TextStyle(color: context.glass.ink2, height: 1.6)),
          const SizedBox(height: 12),
          Field(id: 'new-clinic-name', label: t.clinicNameField, controller: name, maxLength: 160, enabled: !busy,
              validator: required),
          Field(id: 'new-clinic-doctor', label: t.doctorNameField, controller: doctor, maxLength: 80, enabled: !busy,
              validator: required),
          Field(id: 'new-clinic-phone', label: t.doctorPhoneField, controller: phone, latin: true, maxLength: 40,
              enabled: !busy, helper: t.doctorPhoneHint,
              validator: (value) => RegExp(r'^\+?[0-9 ]{8,20}$').hasMatch(value!.trim()) ? null : t.phoneInvalid),
          Field(id: 'new-clinic-pin', label: t.firstPin, controller: pin, latin: true, maxLength: 8, enabled: !busy,
              helper: t.firstPinHint,
              validator: (value) => RegExp(r'^\d{8}$').hasMatch(value!.trim()) ? null : t.pinInvalid),
          Field(id: 'new-clinic-days', label: t.trialDaysNew, controller: days, number: true, maxLength: 4,
              enabled: !busy, validator: (value) {
                final count = int.tryParse(value!.trim());
                return count == null || count < 1 || count > 3660 ? t.newTrialDaysInvalid : null;
              }),
          if (problem case final text?) Problem(text),
          FilledButton(key: const ValueKey('create-clinic'), onPressed: busy ? null : _create,
              child: Text(busy ? t.wait : t.createClinic)),
        ])),
      ]))),
    );
  }
}

/// One clinic: its licence, what the owner can do to it, and what was recorded.
class ClinicPage extends StatefulWidget {
  const ClinicPage({super.key, required this.api, required this.clinicId});
  final AdminApi api;
  final String clinicId;

  @override
  State<ClinicPage> createState() => _ClinicPageState();
}

class _ClinicPageState extends State<ClinicPage> {
  final loaded = GlobalKey<LoadedState<ClinicDetails>>();
  bool busy = false;

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      await loaded.currentState?.reload();
      if (mounted && done != null) showDone(context, done);
    } on AdminFailure catch (failure) {
      if (mounted) showProblem(context, failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _activate(ClinicDetails details) async {
    final t = context.t;
    final outcome = await Navigator.of(context).push(GlassPageRoute<Object>(
        builder: (_) => ActivationForm(api: widget.api, clinic: details.clinic)));
    if (!mounted || outcome == null) return;
    await loaded.currentState?.reload();
    if (!mounted) return;
    if (outcome is IssuedCode) {
      await showDialog<void>(context: context, builder: (dialog) => AlertDialog(
        title: Text(dialog.t.codeReady),
        content: SizedBox(width: 360, child: Column(mainAxisSize: MainAxisSize.min, children: [
          Copyable(outcome.code, large: true),
          const SizedBox(height: 12),
          Text(dialog.t.codeReadyHint(day(outcome.expiresAt), money(outcome.amount, outcome.currency))),
        ])),
        actions: [FilledButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.t.done))],
      ));
      // The new code is now among the clinic's unused ones.
      await loaded.currentState?.reload();
    } else {
      showDone(context, t.activated);
    }
  }

  /// Asks before a change that stops the clinic; returns the reason or the code typed, or null when cancelled.
  Future<String?> _confirm(String title, String hint, String action, {bool code = false}) => askText(context,
      title: title, hint: hint, action: action, label: code ? context.t.code : context.t.reasonOptional, latin: code,
      maxLength: code ? 20 : 150);

  Future<void> _suspend(ClinicDetails details) async {
    final t = context.t;
    final reason = await _confirm(t.suspendQuestion, t.suspendHint, t.suspend);
    if (reason == null) return;
    // The end date is kept so that lifting the suspension gives back the days that were left.
    final end = details.clinic.storedEnd;
    await _run(() => widget.api.setLicense(details.clinic.id, 'SUSPENDED',
        validUntil: end != null && end.isAfter(DateTime.now()) ? end : null, reason: reason), done: t.suspended);
  }

  /// Gives back what the clinic had before it was suspended: the rest of its trial or paid period, or expired.
  Future<void> _resume(ClinicDetails details) async {
    final t = context.t;
    final end = details.clinic.storedEnd;
    final running = end != null && end.isAfter(DateTime.now());
    final paid = details.payments.isNotEmpty;
    await _run(() => widget.api.setLicense(details.clinic.id,
        !running ? 'EXPIRED' : paid ? 'ACTIVE' : 'TRIAL',
        trialEndsAt: running && !paid ? end : null, validUntil: running && paid ? end : null,
        reason: 'Suspension lifted'), done: running ? t.resumed : t.resumedExpired);
  }

  Future<void> _revoke(ClinicDetails details) async {
    final t = context.t;
    final code = await _confirm(t.revokeQuestion, t.revokeHint, t.revoke, code: true);
    if (code == null || code.trim().isEmpty) return;
    await _run(() async {
      await widget.api.stepUp(code);
      await widget.api.setLicense(details.clinic.id, 'REVOKED');
    }, done: t.revoked);
  }

  /// More days with no payment: a gift, or more time to try.
  Future<void> _extend(ClinicDetails details) async {
    final t = context.t;
    final typed = await askText(context, title: t.extendQuestion, hint: t.extendHint, action: t.extend,
        label: t.daysToAdd, latin: true, maxLength: 4);
    if (typed == null || !mounted) return;
    final days = int.tryParse(typed.trim());
    if (days == null || days < 1 || days > 3660) return showDone(context, t.planDaysInvalid);
    await _run(() => widget.api.extend(details.clinic.id, days), done: t.extended(days));
  }

  /// A revoked clinic goes back to expired, so it can read and be activated again.
  Future<void> _unrevoke(ClinicDetails details) async {
    final t = context.t;
    final reason = await _confirm(t.unrevokeQuestion, t.unrevokeHint, t.unrevoke);
    if (reason == null) return;
    await _run(() => widget.api.setLicense(details.clinic.id, 'EXPIRED', reason: reason), done: t.unrevoked);
  }

  Future<void> _resetPin(ClinicDetails details) async {
    final t = context.t;
    final typed = await showDialog<(String, String)>(context: context, builder: (_) => const _PinDialog());
    if (typed == null) return;
    await _run(() async {
      await widget.api.stepUp(typed.$2);
      await widget.api.resetDoctorPin(details.clinic.id, typed.$1);
    }, done: t.doctorPinDone);
  }

  Future<void> _cancelCode(ClinicDetails details, PendingCode code) async {
    final t = context.t;
    final agreed = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(dialog.t.cancelCodeQuestion),
      content: Text(dialog.t.cancelCodeHint),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.t.cancel)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.t.cancelCode)),
      ],
    ));
    if (agreed != true) return;
    await _run(() => widget.api.cancelCode(details.clinic.id, code.id), done: t.codeCancelled);
  }

  Future<void> _voidPayment(Payment payment) async {
    final t = context.t;
    final reason = await _confirm(t.voidQuestion, t.voidHint, t.voidPayment);
    if (reason == null) return;
    await _run(() => widget.api.voidPayment(payment.id, reason: reason), done: t.paymentVoided);
  }

  Future<void> _whatsapp(Uri link) async {
    final t = context.t;
    var opened = false;
    try {
      opened = await openLink(link);
    } catch (_) {
      // No app answers the link.
    }
    if (!opened && mounted) showDone(context, t.cannotOpenWhatsapp);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: AppBar(title: Text(t.clinic)),
      body: SafeArea(child: Loaded<ClinicDetails>(
        key: loaded,
        load: () => widget.api.clinic(widget.clinicId),
        builder: (context, details, reload) {
          final clinic = details.clinic;
          final license = clinic.license;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(clinic.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700))),
                StatusTag(license),
              ]),
              const SizedBox(height: 8),
              if (clinic.daysLeft case final days?) Fact(t.remaining, t.daysLeft(days)),
              if (license.endsAt case final end?) Fact(license.usable ? t.endsOn : t.endedOn, day(end), latin: true),
              if (license.usable && license.endsAt == null) Fact(t.endsOn, t.noEndDate),
              if (clinic.doctorName case final name?) Fact(t.doctor, name),
              if (clinic.doctorPhone case final phone?) Fact(t.phone, phone, latin: true),
              if (clinic.doctorEmail case final email?) Fact(t.email, email, latin: true),
              Fact(t.accounts, '${clinic.activeMembers}', latin: true),
              if (clinic.createdAt case final created?) Fact(t.registeredOn, day(created), latin: true),
              Fact(t.createdBy, clinic.selfRegistered ? t.byDoctor : t.byOwner),
              if (whatsappLink(clinic.doctorPhone ?? '') case final link?) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(key: const ValueKey('whatsapp'), onPressed: () => _whatsapp(link),
                    icon: const Icon(Icons.chat_rounded), label: Text(t.whatsappDoctor)),
              ],
            ])),
            if (license.status != 'REVOKED') ...[
              FilledButton.icon(
                key: const ValueKey('activate'), onPressed: busy ? null : () => _activate(details),
                icon: const Icon(Icons.verified_rounded),
                label: Text(license.status == 'ACTIVE' ? t.renew : t.activateOrCode)),
              const SizedBox(height: 8),
              if (license.status == 'SUSPENDED')
                OutlinedButton.icon(key: const ValueKey('resume'), onPressed: busy ? null : () => _resume(details),
                    icon: const Icon(Icons.play_arrow_rounded), label: Text(t.resume))
              else
                OutlinedButton.icon(key: const ValueKey('suspend'), onPressed: busy ? null : () => _suspend(details),
                    icon: const Icon(Icons.pause_rounded), label: Text(t.suspend)),
              if (clinic.storedEnd != null && license.status != 'SUSPENDED') ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(key: const ValueKey('extend'), onPressed: busy ? null : () => _extend(details),
                    icon: const Icon(Icons.more_time_rounded), label: Text(t.extend)),
              ],
              const SizedBox(height: 8),
              OutlinedButton.icon(key: const ValueKey('reset-pin'), onPressed: busy ? null : () => _resetPin(details),
                  icon: const Icon(Icons.password_rounded), label: Text(t.doctorPin)),
              TextButton(key: const ValueKey('revoke'), onPressed: busy ? null : () => _revoke(details),
                  style: TextButton.styleFrom(foregroundColor: context.glass.danger), child: Text(t.revoke)),
              const SizedBox(height: 8),
            ] else ...[
              OutlinedButton.icon(key: const ValueKey('unrevoke'), onPressed: busy ? null : () => _unrevoke(details),
                  icon: const Icon(Icons.undo_rounded), label: Text(t.unrevoke)),
              const SizedBox(height: 12),
            ],
            if (details.codes.isNotEmpty) Panel(title: t.pendingCodes, child: Column(children: [
              for (final code in details.codes) Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('••••-••••-${code.hint ?? '••••'}', textDirection: TextDirection.ltr,
                      style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
                  Text('${code.planName} · ${money(code.amount, code.currency)} · ${t.validUntil(day(code.expiresAt))}',
                      style: TextStyle(color: context.glass.ink2, fontSize: 13.5)),
                ])),
                TextButton(key: ValueKey('cancel-code-${code.hint}'), onPressed: busy ? null : () => _cancelCode(details, code),
                    child: Text(t.cancelCode)),
              ]),
            ])),
            Panel(title: t.payments, child: details.payments.isEmpty
                ? Text(t.noPayments, style: TextStyle(color: context.glass.ink2))
                : Column(children: [
                    for (final payment in details.payments)
                      PaymentLine(payment, onVoid: busy ? null : () => _voidPayment(payment)),
                  ])),
            Panel(title: t.history, child: Column(children: [
              for (final event in details.events) Fact(
                  '${event.from == null ? '' : '${statusLabel(t, event.from!)} ← '}${statusLabel(t, event.to)}'
                  '${event.reason == null ? '' : '\n${event.reason}'}',
                  minute(event.occurredAt), latin: true),
            ])),
          ]);
        },
      )),
    );
  }
}

class PaymentLine extends StatelessWidget {
  const PaymentLine(this.payment, {super.key, this.clinicName, this.onVoid});
  final Payment payment;
  final String? clinicName;

  /// Offers to void the payment; left out for one already void.
  final VoidCallback? onVoid;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    final struck = payment.voided ? TextDecoration.lineThrough : null;
    return Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(clinicName ?? payment.planName, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text([
            if (clinicName != null) payment.planName,
            payment.source == 'CODE' ? t.byCode : t.direct,
            '${day(payment.createdAt)} ← ${day(payment.periodEnd)}',
          ].join(' · '), style: TextStyle(color: g.ink2, fontSize: 13.5)),
          if (payment.note case final note?) Text(note, style: TextStyle(color: g.ink2, fontSize: 13.5)),
          if (payment.voided) Padding(padding: const EdgeInsets.only(top: 4), child: GlassTag(
              [t.voided, ?payment.voidReason].join(': '), tone: GlassTone.danger)),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(money(payment.amount, payment.currency), textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, decoration: struck,
                  color: payment.voided ? g.ink3 : null)),
          if (!payment.voided && onVoid != null) TextButton(key: ValueKey('void-${payment.id}'), onPressed: onVoid,
              style: TextButton.styleFrom(foregroundColor: g.danger, visualDensity: VisualDensity.compact),
              child: Text(t.voidPayment)),
        ]),
      ]));
  }
}

/// The doctor's new PIN and a fresh authenticator code; pops with both.
class _PinDialog extends StatefulWidget {
  const _PinDialog();

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final form = GlobalKey<FormState>();
  final pin = TextEditingController();
  final code = TextEditingController();

  @override
  void dispose() {
    pin.dispose();
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(t.doctorPin),
      content: SizedBox(width: 360, child: Form(key: form, child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min, children: [
          Text(t.doctorPinHint),
          const SizedBox(height: 12),
          Field(id: 'new-pin', label: t.newPin, controller: pin, latin: true, maxLength: 8,
              validator: (value) => RegExp(r'^\d{8}$').hasMatch(value!.trim()) ? null : t.pinInvalid),
          Field(id: 'pin-code', label: t.authCode, controller: code, latin: true, maxLength: 20,
              validator: (value) => value!.trim().isEmpty ? t.required : null),
        ])))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        FilledButton(key: const ValueKey('pin-save'), onPressed: () {
          if (form.currentState!.validate()) Navigator.pop(context, (pin.text.trim(), code.text.trim()));
        }, child: Text(t.save)),
      ],
    );
  }
}

/// A plan, and optionally another amount. Then either activate now or make a code for the doctor to enter.
/// Pops with the [ClinicDetails] after an activation, or the [IssuedCode].
class ActivationForm extends StatefulWidget {
  const ActivationForm({super.key, required this.api, required this.clinic});
  final AdminApi api;
  final Clinic clinic;

  @override
  State<ActivationForm> createState() => _ActivationFormState();
}

class _ActivationFormState extends State<ActivationForm> {
  final form = GlobalKey<FormState>();
  final amount = TextEditingController();
  final note = TextEditingController();
  Plan? plan;
  String? currency;
  bool busy = false;
  String? problem;

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool code}) async {
    final chosen = plan;
    if (busy || chosen == null || !form.currentState!.validate()) return;
    setState(() { busy = true; problem = null; });
    final terms = ActivationTerms(planId: chosen.id, amount: amount.text, currency: currency ?? chosen.currency,
        note: note.text);
    try {
      final Object outcome = code
          ? await widget.api.issueCode(widget.clinic.id, terms)
          : await widget.api.activate(widget.clinic.id, terms);
      if (mounted) Navigator.of(context).pop(outcome);
    } on AdminFailure catch (failure) {
      if (mounted) setState(() { busy = false; problem = failure.message; });
    }
  }

  String? _amountProblem(String? value) {
    final text = value!.trim();
    if (text.isEmpty) return null;
    return RegExp(r'^\d{1,12}(\.\d{1,2})?$').hasMatch(text) ? null : context.t.amountInvalid;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    return Scaffold(
      appBar: AppBar(title: Text(widget.clinic.name)),
      body: SafeArea(child: Loaded<List<Plan>>(
        load: () async => [for (final plan in await widget.api.plans()) if (plan.active) plan],
        builder: (context, plans, reload) {
          if (plans.isEmpty) {
            return ListView(padding: const EdgeInsets.all(24), children: [Text(t.noPlansYet, textAlign: TextAlign.center)]);
          }
          final chosen = plan;
          return Form(key: form, child: ListView(padding: const EdgeInsets.all(16), children: [
            Text(t.choosePlan, style: TextStyle(color: g.ink2, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            RadioGroup<Plan>(
              groupValue: chosen,
              onChanged: (value) { if (!busy) setState(() { plan = value; currency = value?.currency; }); },
              child: Column(children: [
                for (final option in plans) RadioListTile<Plan>(
                  key: ValueKey('plan-${option.name}'), value: option, contentPadding: EdgeInsets.zero,
                  title: Text(option.name),
                  subtitle: Text('${t.days(option.durationDays)} · ${money(option.price, option.currency)}'),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            Field(id: 'activation-amount', label: t.amountTaken, controller: amount, number: true, enabled: !busy,
                helper: t.amountHelper, validator: _amountProblem),
            CurrencyChoice(value: currency ?? chosen?.currency ?? 'USD',
                onChanged: busy ? null : (value) => setState(() => currency = value)),
            const SizedBox(height: 14),
            Field(id: 'activation-note', label: t.noteOptional, controller: note, maxLength: 200, enabled: !busy),
            if (problem case final text?) Problem(text),
            FilledButton(key: const ValueKey('activate-now'),
                onPressed: busy || chosen == null ? null : () => _submit(code: false), child: Text(t.activateNow)),
            const SizedBox(height: 8),
            OutlinedButton(key: const ValueKey('make-code'),
                onPressed: busy || chosen == null ? null : () => _submit(code: true), child: Text(t.makeCode)),
            const SizedBox(height: 10),
            Text(t.activationExplained, style: TextStyle(color: g.ink2, fontSize: 14, height: 1.6)),
          ]));
        },
      )),
    );
  }
}
