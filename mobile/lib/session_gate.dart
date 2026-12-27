import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'assistant/assistant_client.dart';
import 'assistant/assistant_controller.dart';
import 'beta.dart';
import 'clinic.dart' show pinProblem;
import 'floating.dart';
import 'kit.dart';
import 'pickers.dart';
import 'theme.dart';
import 'update.dart';

class SessionGate extends StatefulWidget {
  const SessionGate({super.key, required this.builder, this.api});

  /// Replaced in tests; the app makes its own.
  final ClinicApi? api;
  final Widget Function(ApiClinicStore store, VoidCallback signOut) builder;
  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  late final ClinicApi api;
  ApiClinicStore? store;
  bool loading = true;
  String? error;

  /// The last session ended by itself, so the sign-in screen says why it is back.
  bool expired = false;

  /// What the server said of the clinic's licence at the last check (D81).
  ClinicLicense license = const ClinicLicense('', null);
  String? supportWhatsapp;

  /// The user chose to read the records of a clinic that may no longer write.
  bool browsing = false;

  @override
  void initState() {
    super.initState();
    api = (widget.api ?? ClinicApi())
      ..onExpired = expire
      ..onLicense = licenseRefused
      ..onUpgrade = upgradeRequired
      ..onMaintenance = maintenanceStarted;
    restore();
  }

  /// Whether an update or a maintenance screen covered the app at the last build.
  bool _covered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = UpdateScope.maybeOf(context)?.holding ?? false;
    // The first screen failed while something covered the app and the cover is gone: ask again, once.
    if (_covered && !covered && error != null && !loading) scheduleMicrotask(() { if (mounted) restore(); });
    _covered = covered;
  }

  /// The server refused a request because this build must update (426): the update screen takes over.
  void upgradeRequired(UpdatePolicy? policy) {
    if (mounted) UpdateScope.read(context)?.refuse(policy);
  }

  /// The server is in maintenance (503): a calm screen takes over until a retry finds it over.
  void maintenanceStarted(MaintenanceNotice notice) {
    if (mounted) UpdateScope.read(context)?.startMaintenance(notice);
  }

  void expire({bool signedOut = false}) {
    if (!mounted) return;
    AssistantHost.maybeOf(context)?.detach();
    Navigator.of(context).popUntil((route) => route.isFirst);
    // Several requests can fail together when a session ends; the later ones keep the reason.
    setState(() { expired = (expired || store != null) && !signedOut; store = null; loading = false; });
  }

  /// The server refused a request for the licence, so what this screen knew is out of date: ask again and
  /// show the activation screen. A clinic the user is knowingly only reading keeps its place.
  void licenseRefused(String code) {
    if (!mounted || loading || store == null) return;
    if (code == 'LICENSE_READ_ONLY' && browsing) return;
    AssistantHost.maybeOf(context)?.detach();
    Navigator.of(context).popUntil((route) => route.isFirst);
    restore();
  }

  /// The microphone appears only if the server reports the assistant as enabled.
  void _attachAssistant() {
    final signedIn = store;
    if (signedIn != null) unawaited(AssistantHost.maybeOf(context)?.attach(ApiAssistantClient(api), signedIn));
  }

  Future<void> restore() async {
    setState(() { loading = true; error = null; });
    try {
      final clinic = await api.current();
      if (!mounted) return;
      final found = ClinicLicense.of(clinic);
      final signedIn = ApiClinicStore(api, clinic)..trialEndsAt = found.trialEndsAt;
      setState(() {
        store = signedIn; loading = false; expired = false; browsing = false;
        license = found;
        supportWhatsapp = clinic['supportWhatsapp'] as String?;
      });
      if (!license.needsActivation) _attachAssistant();
    } on ApiFailure catch (failure) {
      if (mounted) setState(() {
        loading = false;
        error = failure.code == 'AUTHENTICATION_REQUIRED' || failure.code == 'HTTP_401'
            ? null : failure.message;
      });
    }
  }

  Future<void> logout() async {
    try {
      await api.logout();
      expire(signedOut: true);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  @override
  void dispose() {
    api.onExpired = null;
    api.onLicense = null;
    api.onUpgrade = null;
    api.onMaintenance = null;
    api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const _Connecting();
    if (store case final signedIn?) {
      if (!license.needsActivation || browsing) return widget.builder(signedIn, logout);
      return ActivationScreen(api: api, license: license, supportWhatsapp: supportWhatsapp,
          isDoctor: signedIn.me.isClinicDoctor, onActivated: restore, onSignOut: logout,
          onBrowse: license.readOnly ? () { setState(() => browsing = true); _attachAssistant(); } : null);
    }
    if (error case final message?) return _BrandPage(card: StateCard(icon: Icons.wifi_off_rounded,
        tone: GlassTone.warn, title: context.strings.connectionFailed, hint: message,
        action: context.strings.retry, onAction: restore));
    return AuthForm(api: api, onLogin: restore, notice: expired ? context.strings.sessionExpired : null);
  }
}

/// The app's mark on the brand colour.
class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Container(width: 76, height: 76,
      decoration: BoxDecoration(color: g.onBrand.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(26),
          border: Border.all(color: g.onBrand.withValues(alpha: 0.85), width: 2)),
      child: Icon(Icons.medical_services_rounded, size: 40, color: g.onBrand));
  }
}

/// Shown while the saved session is checked.
class _Connecting extends StatelessWidget {
  const _Connecting();

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Scaffold(body: Container(
      decoration: BoxDecoration(gradient: g.fill), alignment: Alignment.center,
      child: Semantics(label: context.strings.connecting, child: Column(mainAxisSize: MainAxisSize.min, children: [
        const _Logo(),
        const SizedBox(height: 28),
        SizedBox.square(dimension: 28, child: CircularProgressIndicator(color: g.onBrand, strokeWidth: 3)),
      ])),
    ));
  }
}

/// The screens before sign-in: the app's mark on the brand header and one card that rises into it.
class _BrandPage extends StatelessWidget {
  const _BrandPage({required this.card, this.below = const []});

  final Widget card;
  final List<Widget> below;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return Scaffold(body: HeaderPage(
      maxWidth: 480,
      header: Padding(padding: const EdgeInsets.only(top: 28, bottom: 16), child: Column(children: [
        const _Logo(),
        const SizedBox(height: 10),
        Text(strings.appName, textAlign: TextAlign.center, style: TextStyle(color: g.onBrand, fontSize: 24,
            fontWeight: FontWeight.w700, height: 1.35)),
        Text(strings.appTagline, textAlign: TextAlign.center,
            style: TextStyle(color: g.onBrand.withValues(alpha: 0.88), fontSize: 14.5)),
      ])),
      overlap: card,
      children: [
        ...below,
      ],
    ));
  }
}

/// What the server says of the clinic's licence in `/api/auth/me` (D81). An answer without one needs nothing.
class ClinicLicense {
  const ClinicLicense(this.status, this.enforcement, [this.endsAt]);

  factory ClinicLicense.of(Map clinic) {
    final license = clinic['license'];
    return license is Map
        ? ClinicLicense(license['status'] as String? ?? '', license['enforcement'] as String?,
            DateTime.tryParse(license['endsAt'] as String? ?? ''))
        : const ClinicLicense('', null);
  }

  final String status;

  /// Null while the clinic may work; READ_ONLY or BLOCK otherwise.
  final String? enforcement;

  /// When the current period ends or ended; null without one, and from an older server.
  final DateTime? endsAt;

  /// The end of a running trial, which the app counts down to; null for every other licence.
  DateTime? get trialEndsAt => status == 'TRIAL' && enforcement == null ? endsAt : null;

  bool get needsActivation => enforcement != null;
  bool get readOnly => enforcement == 'READ_ONLY';

  /// The owner stopped the clinic, as against a period that ran out.
  bool get stopped => status == 'SUSPENDED' || status == 'REVOKED';
}

/// Shown instead of the app when the clinic needs activating (D81): why, the support number on WhatsApp, and for
/// the clinic's doctor the field for the code the owner gives him.
class ActivationScreen extends StatefulWidget {
  const ActivationScreen({super.key, required this.api, required this.license, required this.isDoctor,
    required this.onActivated, required this.onSignOut, this.supportWhatsapp, this.onBrowse, this.open});

  final ClinicApi api;
  final ClinicLicense license;
  final bool isDoctor;

  /// Absent from a server older than D81; the button is then left out.
  final String? supportWhatsapp;
  final Future<void> Function() onActivated;
  final VoidCallback onSignOut;

  /// Present when the clinic may still read its records.
  final VoidCallback? onBrowse;

  /// Opens a link outside the app; replaced in tests.
  final Future<bool> Function(Uri url)? open;

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final form = GlobalKey<FormState>();
  final code = TextEditingController();
  bool busy = false;
  String? problem;

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() { busy = true; problem = null; });
    try {
      await widget.api.activate(code.text);
      await widget.onActivated();
    } on ApiFailure catch (failure) {
      if (mounted) setState(() { busy = false; problem = failure.message; });
    }
  }

  Future<void> contact(String number) async {
    final failed = context.strings.cannotOpenApp;
    final url = Uri.parse('https://wa.me/${number.replaceAll(RegExp('[^0-9]'), '')}');
    final opened = await (widget.open ?? (url) => launchUrl(url, mode: LaunchMode.externalApplication))(url);
    if (!opened && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failed)));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final number = widget.supportWhatsapp;
    return _BrandPage(
      card: Container(
        decoration: floating(g),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Form(key: form, child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.lock_clock_rounded, size: 40, color: g.brandStrong),
            const SizedBox(height: 10),
            Semantics(header: true, child: Text(strings.activationNeeded, textAlign: TextAlign.center,
                style: TextStyle(color: g.ink, fontSize: 20, fontWeight: FontWeight.w700))),
            const SizedBox(height: 8),
            Text('${widget.license.stopped ? strings.activationStopped : strings.activationExpired} '
                '${widget.isDoctor ? strings.activationContact : strings.activationStaff}',
                textAlign: TextAlign.center, style: TextStyle(color: g.ink2, fontSize: 15.5, height: 1.6)),
            if (number != null) ...[
              const SizedBox(height: 14),
              PillButton(strings.activationSupport, icon: Icons.chat_rounded, onTap: () => contact(number)),
              const SizedBox(height: 6),
              // A phone number reads left to right inside Arabic text.
              Text(number, textAlign: TextAlign.center, textDirection: TextDirection.ltr,
                  style: TextStyle(color: g.ink2, fontSize: 16, fontWeight: FontWeight.w600)),
            ],
            if (widget.isDoctor) ...[
              const SizedBox(height: 18),
              FieldBlock(label: strings.activationCode, child: Semantics(label: strings.activationCode,
                child: TextFormField(
                  key: const ValueKey('activation-code'), controller: code, enabled: !busy, maxLength: 40,
                  textDirection: TextDirection.ltr, textAlign: TextAlign.center, autocorrect: false,
                  enableSuggestions: false, textCapitalization: TextCapitalization.characters,
                  keyboardType: TextInputType.visiblePassword, textInputAction: TextInputAction.done,
                  inputFormatters: [TextInputFormatter.withFunction((old, value) =>
                      value.copyWith(text: foldArabic(value.text).toUpperCase()))],
                  onFieldSubmitted: (_) => submit(),
                  style: const TextStyle(fontSize: 19, letterSpacing: 1.5, fontWeight: FontWeight.w600),
                  decoration: const InputDecoration(counterText: '', hintText: 'XXXX-XXXX-XXXX'),
                  validator: (value) => value!.trim().isEmpty ? strings.activationCodeRequired : null,
                ))),
              if (problem case final text?) Padding(padding: const EdgeInsets.only(top: 12),
                  child: Notice(text, error: true)),
              const SizedBox(height: 14),
              PillButton(busy ? strings.activating : strings.activate, filled: true, onTap: busy ? null : submit),
            ],
          ],
        )),
      ),
      below: [
        if (widget.onBrowse case final browse?) ...[
          const SizedBox(height: 14),
          PillButton(strings.activationReadOnly, onTap: busy ? null : browse),
        ],
        const SizedBox(height: 6),
        TextButton(onPressed: busy ? null : widget.onSignOut, child: Text(strings.signOut)),
      ],
    );
  }
}

/// Sign-in and the doctor's registration, in one card.
class AuthForm extends StatefulWidget {
  const AuthForm({super.key, required this.api, required this.onLogin, this.notice});
  final ClinicApi api;
  final Future<void> Function() onLogin;

  /// Why the sign-in screen is shown, such as an ended session.
  final String? notice;

  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  /// A new key for each of the two forms, so one does not open with the other's errors.
  GlobalKey<FormState> form = GlobalKey<FormState>();
  final identifier = TextEditingController();
  final password = TextEditingController();
  final clinic = TextEditingController();
  final name = TextEditingController();
  bool registration = false;
  bool busy = false;
  bool show = false;
  String timezone = 'Asia/Damascus';
  late String? message = widget.notice;
  bool failed = false;

  @override
  void dispose() {
    identifier.dispose();
    password.dispose();
    clinic.dispose();
    name.dispose();
    super.dispose();
  }

  /// Switches between the two forms. The phone or email stays, and the PIN does not.
  void _switch({String? notice}) => setState(() {
    registration = !registration;
    form = GlobalKey<FormState>();
    password.clear();
    show = busy = failed = false;
    message = notice;
  });

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    final created = context.strings.accountCreated;
    setState(() { busy = true; message = null; });
    try {
      if (registration) {
        await widget.api.register(identifier.text, password.text, clinic.text, timezone, name: name.text);
        // Straight in, so the code just chosen is not typed again (D100).
        try {
          await widget.api.login(identifier.text, password.text);
          password.clear();
          await widget.onLogin();
        } on ApiFailure {
          if (mounted) _switch(notice: created);
        }
      } else {
        await widget.api.login(identifier.text, password.text);
        password.clear();
        await widget.onLogin();
      }
    } on ApiFailure catch (failure) {
      if (mounted) setState(() { busy = false; failed = true; message = failure.message; });
    }
  }

  void _forgotPin() => showDialog<void>(context: context, builder: (dialog) => AlertDialog(
    title: Text(dialog.strings.forgotPin),
    content: SizedBox(width: 360, child: SingleChildScrollView(child: Text(dialog.strings.forgotPinHelp))),
    actions: [FilledButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.strings.understood))],
  ));

  String? _identifierProblem(String? value) {
    final text = value!.trim();
    if (text.contains('@')) return null;
    return RegExp(r'[0-9٠-٩۰-۹]{9}').hasMatch(text.replaceAll(RegExp(r'[\s\-+().]'), ''))
        ? null : context.strings.phoneOrEmailInvalid;
  }

  /// Sign-in accepts any stored secret, since accounts older than D61 keep a long password; a new account
  /// must choose an eight-digit PIN that is not easy to guess.
  String? _pinProblem(String? value) {
    if (value == null || value.isEmpty) return context.strings.pinRequired;
    if (!registration) return null;
    return pinProblem(value, foldArabic(identifier.text).replaceAll(RegExp('[^0-9]'), ''));
  }

  Widget _field(String key, String label, TextEditingController controller, {required IconData icon,
    required FormFieldValidator<String> validator, int? maxLength, String? hint, String? helper, Widget? suffix,
    bool obscure = false, bool latin = false, TextInputType? keyboard, List<TextInputFormatter>? formatters,
    Iterable<String>? autofill, bool last = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: FieldBlock(label: label, child: Semantics(label: label, child: TextFormField(
        key: ValueKey(key), controller: controller, enabled: !busy, maxLength: maxLength, obscureText: obscure,
        keyboardType: keyboard, inputFormatters: formatters, autofillHints: autofill,
        textDirection: latin ? TextDirection.ltr : null, autocorrect: !latin, enableSuggestions: !latin,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        onFieldSubmitted: last ? (_) => submit() : null,
        style: const TextStyle(fontSize: 17),
        decoration: InputDecoration(counterText: '', hintText: hint, helperText: helper, helperMaxLines: 2,
            errorMaxLines: 2, prefixIcon: Icon(icon, color: context.glass.brandStrong), suffixIcon: suffix),
        validator: validator,
      ))),
    );

  Widget _card(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return Container(
      decoration: floating(g),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
      child: AutofillGroup(child: Form(key: form, child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const BetaWarning(padding: EdgeInsets.only(bottom: 14)),
          Semantics(header: true, child: Text(registration ? strings.createDoctorAccount : strings.signIn,
              style: TextStyle(color: g.ink, fontSize: 20, fontWeight: FontWeight.w700))),
          const SizedBox(height: 14),
          if (registration) ...[
            // Required (D63), so the staff list and the audit trail never show a phone number instead.
            _field('auth-name', strings.yourName, name, icon: Icons.person_rounded, maxLength: 80,
                autofill: const [AutofillHints.name],
                validator: (value) => value!.trim().isEmpty ? strings.yourNameRequired : null),
            _field('auth-clinic', strings.clinicName, clinic, icon: Icons.local_hospital_rounded, maxLength: 160,
                validator: (value) => value!.trim().isEmpty ? strings.clinicNameRequired : null),
            // The country sets the clinic's time zone.
            Padding(padding: const EdgeInsets.only(bottom: 14), child: FieldBlock(label: strings.clinicCountry,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 'Asia/Damascus', label: Text(strings.syria)),
                  ButtonSegment(value: 'Asia/Baghdad', label: Text(strings.iraq)),
                ],
                selected: {timezone},
                onSelectionChanged: busy ? null : (choice) => setState(() => timezone = choice.first),
              ))),
          ],
          // One field for both identifiers (D60): the server reads an `@` as an email, else a phone.
          _field('auth-identifier', strings.phoneOrEmail, identifier, icon: Icons.call_rounded, maxLength: 254,
              hint: '0944 000 000', latin: true, keyboard: TextInputType.emailAddress,
              autofill: const [AutofillHints.username], validator: _identifierProblem),
          _field('auth-pin', strings.pin, password, icon: Icons.lock_rounded, latin: true, obscure: !show, last: true,
              helper: registration ? strings.pinRules : null,
              keyboard: registration ? TextInputType.number : TextInputType.visiblePassword,
              formatters: registration
                  ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)] : null,
              autofill: [registration ? AutofillHints.newPassword : AutofillHints.password],
              suffix: IconButton(tooltip: show ? strings.hidePin : strings.showPin,
                  onPressed: () => setState(() => show = !show),
                  icon: Icon(show ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 22)),
              validator: _pinProblem),
          if (message case final text?) Padding(padding: const EdgeInsets.only(bottom: 14),
              child: Notice(text, error: failed)),
          PillButton(busy ? strings.connecting : registration ? strings.createTheAccount : strings.enter,
              filled: true, onTap: busy ? null : submit),
          if (!registration) Padding(padding: const EdgeInsets.only(top: 6),
              child: TextButton(onPressed: _forgotPin, child: Text(strings.forgotPin))),
        ],
      ))),
    );
  }

  @override
  Widget build(BuildContext context) => _BrandPage(card: _card(context), below: [
    const SizedBox(height: 14),
    PillButton(registration ? context.strings.haveAccount : context.strings.createAccount,
        onTap: busy ? null : _switch),
  ]);
}
