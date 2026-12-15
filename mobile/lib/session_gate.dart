import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_client.dart';
import 'assistant/assistant_controller.dart';
import 'clinic.dart' show pinProblem;
import 'floating.dart';
import 'kit.dart';
import 'pickers.dart';
import 'theme.dart';

class SessionGate extends StatefulWidget {
  const SessionGate({super.key, required this.builder});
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

  @override
  void initState() {
    super.initState();
    api = ClinicApi()..onExpired = expire;
    restore();
  }

  void expire({bool signedOut = false}) {
    if (!mounted) return;
    AssistantHost.maybeOf(context)?.detach();
    Navigator.of(context).popUntil((route) => route.isFirst);
    // Several requests can fail together when a session ends; the later ones keep the reason.
    setState(() { expired = (expired || store != null) && !signedOut; store = null; loading = false; });
  }

  Future<void> restore() async {
    setState(() { loading = true; error = null; });
    try {
      final clinic = await api.current();
      if (!mounted) return;
      final signedIn = ApiClinicStore(api, clinic);
      setState(() { store = signedIn; loading = false; expired = false; });
      // The microphone appears only if the server reports the assistant as enabled.
      unawaited(AssistantHost.maybeOf(context)?.attach(ApiAssistantClient(api), signedIn));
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
    api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const _Connecting();
    if (store != null) return widget.builder(store!, logout);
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
        const SizedBox(height: 18),
        Text(strings.testVersion, textAlign: TextAlign.center, style: TextStyle(color: g.ink3, fontSize: 13.5)),
      ],
    ));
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
        if (mounted) _switch(notice: created);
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
