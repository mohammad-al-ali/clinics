import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'demo.dart';
import 'models.dart';
import 'widgets.dart';

enum _Stage { password, code, enrol, recovery }

/// The password, then the authenticator code. The first sign-in sets the authenticator up and shows the
/// recovery codes once, then asks to sign in again, as the server requires.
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
  _Stage stage = _Stage.password;
  LoginStep? step;
  Enrolment? enrolment;
  List<String> recovery = const [];
  bool busy = false;
  bool failed = false;
  late String? message = widget.notice;

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    code.dispose();
    super.dispose();
  }

  void _show(_Stage next, {String? notice}) => setState(() {
    stage = next;
    form = GlobalKey<FormState>();
    code.clear();
    busy = failed = false;
    message = notice;
    if (next == _Stage.password) { password.clear(); step = null; enrolment = null; recovery = const []; }
  });

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    final t = context.t;
    setState(() { busy = true; message = null; failed = false; });
    try {
      switch (stage) {
        case _Stage.password:
          final next = await widget.api.login(username.text, password.text);
          password.clear();
          step = next;
          if (next.enrolment) {
            enrolment = await widget.api.startEnrolment(next);
            if (mounted) _show(_Stage.enrol);
          } else if (mounted) {
            _show(_Stage.code);
          }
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

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    final title = switch (stage) {
      _Stage.password => t.signIn,
      _Stage.code => t.secondStep,
      _Stage.enrol => t.enrolTitle,
      _Stage.recovery => t.recoveryTitle,
    };
    final action = switch (stage) {
      _Stage.password => t.next,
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
          ..._fields(context),
          if (message case final text?) Problem(text, error: failed),
          FilledButton(onPressed: busy ? null : submit, child: Text(busy ? t.wait : action)),
          if (stage == _Stage.code || stage == _Stage.enrol) TextButton(
              onPressed: busy ? null : () => _show(_Stage.password), child: Text(t.startOver)),
        ]),
      ))),
    ))));
  }
}
