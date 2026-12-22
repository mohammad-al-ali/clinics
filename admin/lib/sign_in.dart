import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'demo.dart';
import 'device_keys.dart';
import 'models.dart';
import 'widgets.dart';

enum _Stage { password, newPassword, code, enrol, recovery }

/// The password, then the authenticator code; or, on a phone that was made trusted, the fingerprint alone. An
/// administrator added by another one first replaces the temporary password. The first sign-in sets the authenticator
/// up and shows the recovery codes once, then asks to sign in again, as the server requires.
class SignIn extends StatefulWidget {
  const SignIn({super.key, required this.api, required this.onSignedIn, this.notice});
  final AdminApi api;
  final VoidCallback onSignedIn;
  final String? notice;

  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  GlobalKey<FormState> form = GlobalKey<FormState>();
  final username = TextEditingController();
  final password = TextEditingController();
  final code = TextEditingController();
  final newPassword = TextEditingController();
  final repeatPassword = TextEditingController();
  _Stage stage = _Stage.password;
  LoginStep? step;

  /// The temporary password just typed, kept in memory until it is replaced (the server asks for it again).
  String? temporary;

  /// Set while this phone is trusted and has a fingerprint: the sign-in then offers it first.
  TrustedPhone? trusted;
  Enrolment? enrolment;
  List<String> recovery = const [];
  bool busy = false;
  bool failed = false;
  late String? message = widget.notice;

  @override
  void initState() {
    super.initState();
    _loadTrusted();
  }

  Future<void> _loadTrusted() async {
    final keys = widget.api.keys;
    final phone = await keys.trusted();
    final usable = phone != null && await keys.isAvailable();
    if (mounted && usable) setState(() => trusted = phone);
  }

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    code.dispose();
    newPassword.dispose();
    repeatPassword.dispose();
    super.dispose();
  }

  void _show(_Stage next, {String? notice}) => setState(() {
    stage = next;
    form = GlobalKey<FormState>();
    code.clear();
    newPassword.clear();
    repeatPassword.clear();
    busy = failed = false;
    message = notice;
    if (next == _Stage.password) {
      password.clear();
      step = null;
      enrolment = null;
      recovery = const [];
      temporary = null;
    }
  });

  /// The step after a password has been accepted: the authenticator's setup, or its code.
  Future<void> _next(LoginStep next) async {
    step = next;
    temporary = null;
    if (next.enrolment) {
      enrolment = await widget.api.startEnrolment(next);
      if (mounted) _show(_Stage.enrol);
    } else if (mounted) {
      _show(_Stage.code);
    }
  }

  Future<void> _fingerprint() async {
    if (busy) return;
    final t = context.t;
    setState(() { busy = true; message = null; failed = false; });
    try {
      await widget.api.signInWithDevice();
      widget.onSignedIn();
    } on AdminFailure catch (failure) {
      if (!mounted) return;
      // A refusal (a revoked phone, 90 days unused) or a key the phone invalidated removes the record: the password and
      // code form below is then the only way, and the button goes.
      final phone = await widget.api.keys.trusted();
      if (!mounted) return;
      setState(() {
        busy = false;
        failed = true;
        message = phone == null && trusted != null ? '${failure.message}\n${t.fingerprintRemoved}' : failure.message;
        if (phone == null) trusted = null;
      });
    }
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    final t = context.t;
    setState(() { busy = true; message = null; failed = false; });
    try {
      switch (stage) {
        case _Stage.password:
          final typed = password.text;
          final next = await widget.api.login(username.text, typed);
          password.clear();
          if (next.passwordChange) {
            step = next;
            temporary = typed;
            if (mounted) _show(_Stage.newPassword);
          } else {
            await _next(next);
          }
        case _Stage.newPassword:
          await _next(await widget.api.replaceTemporaryPassword(step!, temporary!, newPassword.text));
        case _Stage.code:
          await widget.api.secondFactor(step!, code.text);
          widget.onSignedIn();
        case _Stage.enrol:
          recovery = await widget.api.confirmEnrolment(step!, code.text);
          if (mounted) _show(_Stage.recovery);
        case _Stage.recovery:
          _show(_Stage.password, notice: t.enrolledSignIn);
      }
    } on AdminFailure catch (failure) {
      if (!mounted) return;
      // The short-lived token of a step ends after five wrong codes or a few minutes: start again.
      if (failure.code == 'AUTHENTICATION_REQUIRED' && stage != _Stage.password) {
        _show(_Stage.password, notice: t.signInAgain);
        setState(() => failed = true);
      } else {
        setState(() { busy = false; failed = true; message = failure.message; });
      }
    }
  }

  String? _required(String? value) => value == null || value.trim().isEmpty ? context.t.required : null;

  List<Widget> _fields(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    switch (stage) {
      case _Stage.password:
        return [
          Field(id: 'admin-username', label: t.username, controller: username, latin: true, maxLength: 40,
              enabled: !busy, validator: _required, autofill: const [AutofillHints.username]),
          Field(id: 'admin-password', label: t.password, controller: password, latin: true, obscure: true,
              maxLength: 72, enabled: !busy, validator: _required, onSubmit: submit,
              autofill: const [AutofillHints.password]),
        ];
      case _Stage.newPassword:
        return [
          Text(t.newPasswordHint, style: TextStyle(color: g.ink2, height: 1.6)),
          const SizedBox(height: 12),
          Field(id: 'first-password-new', label: t.newPassword, controller: newPassword, latin: true, obscure: true,
              maxLength: 72, enabled: !busy, helper: t.passwordRule, autofill: const [AutofillHints.newPassword],
              validator: (value) {
                if (value == null || value.length < 12) return t.passwordRule;
                return value == temporary ? t.passwordSameAsTemporary : null;
              }),
          Field(id: 'first-password-repeat', label: t.repeatPassword, controller: repeatPassword, latin: true,
              obscure: true, maxLength: 72, enabled: !busy, onSubmit: submit,
              validator: (value) => value == newPassword.text ? null : t.passwordsDiffer),
        ];
      case _Stage.code:
        return [
          Text(t.codeHint, style: TextStyle(color: g.ink2, height: 1.6)),
          const SizedBox(height: 12),
          Field(id: 'admin-code', label: t.code, controller: code, latin: true, maxLength: 20, enabled: !busy,
              validator: _required, onSubmit: submit, helper: t.codeHelper),
        ];
      case _Stage.enrol:
        return [
          Text(t.enrolHint, style: TextStyle(color: g.ink2, height: 1.6)),
          const SizedBox(height: 12),
          Copyable(enrolment!.secret),
          const SizedBox(height: 14),
          Field(id: 'admin-code', label: t.code, controller: code, latin: true, maxLength: 20, enabled: !busy,
              validator: _required, onSubmit: submit),
        ];
      case _Stage.recovery:
        return [
          Text(t.recoveryHint, style: TextStyle(color: g.ink2, height: 1.6)),
          const SizedBox(height: 12),
          Copyable(recovery.join('\n')),
          const SizedBox(height: 14),
        ];
    }
  }

  /// The fingerprint first, on a phone that was made trusted; the password form stays below it.
  List<Widget> _fingerprintOffer(BuildContext context, TrustedPhone phone) {
    final t = context.t;
    final g = context.glass;
    return [
      FilledButton.icon(key: const ValueKey('fingerprint-sign-in'), onPressed: busy ? null : _fingerprint,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          icon: const Icon(Icons.fingerprint_rounded, size: 28), label: Text(busy ? t.wait : t.signInWithFingerprint)),
      Padding(padding: const EdgeInsets.only(top: 6), child: Text(phone.username, textDirection: TextDirection.ltr,
          textAlign: TextAlign.center, style: TextStyle(color: g.ink2, fontSize: 14))),
      Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text(t.orPassword, textAlign: TextAlign.center,
          style: TextStyle(color: g.ink2))),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    final title = switch (stage) {
      _Stage.password => t.signIn,
      _Stage.newPassword => t.newPasswordTitle,
      _Stage.code => t.secondStep,
      _Stage.enrol => t.enrolTitle,
      _Stage.recovery => t.recoveryTitle,
    };
    final action = switch (stage) {
      _Stage.password => t.next,
      _Stage.newPassword => t.savePasswordNext,
      _Stage.code => t.enter,
      _Stage.enrol => t.confirm,
      _Stage.recovery => t.savedThem,
    };
    return Scaffold(body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: AutofillGroup(child: Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.admin_panel_settings_rounded, size: 56, color: g.brandStrong),
          const SizedBox(height: 8),
          Text(t.appName, textAlign: TextAlign.center,
              style: TextStyle(color: g.ink, fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 24),
          Semantics(header: true, child: Text(title,
              style: TextStyle(color: g.ink, fontSize: 19, fontWeight: FontWeight.w700))),
          const SizedBox(height: 14),
          if (demoMode) Problem(t.demoHint, error: false),
          if (stage == _Stage.password && trusted != null) ..._fingerprintOffer(context, trusted!),
          ..._fields(context),
          if (message case final text?) Problem(text, error: failed),
          FilledButton(onPressed: busy ? null : submit, child: Text(busy ? t.wait : action)),
          if (stage == _Stage.newPassword || stage == _Stage.code || stage == _Stage.enrol) TextButton(
              onPressed: busy ? null : () => _show(_Stage.password), child: Text(t.startOver)),
        ]),
      ))),
    ))));
  }
}
