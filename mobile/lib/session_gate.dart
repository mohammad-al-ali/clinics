import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_client.dart';
import 'assistant/assistant_controller.dart';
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

  @override
  void initState() {
    super.initState();
    api = ClinicApi()..onExpired = expire;
    restore();
  }

  void expire() {
    if (!mounted) return;
    AssistantHost.maybeOf(context)?.detach();
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() { store = null; loading = false; });
  }

  Future<void> restore() async {
    setState(() { loading = true; error = null; });
    try {
      final clinic = await api.current();
      if (!mounted) return;
      final signedIn = ApiClinicStore(api, clinic);
      setState(() { store = signedIn; loading = false; });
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
      expire();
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
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (store != null) return widget.builder(store!, logout);
    if (error != null) return Scaffold(body: Center(child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(error!),
        TextButton(onPressed: restore, child: const Text('إعادة الاتصال')),
      ],
    )));
    return AuthForm(api: api, onLogin: restore);
  }
}

class AuthForm extends StatefulWidget {
  const AuthForm({super.key, required this.api, required this.onLogin});
  final ClinicApi api;
  final Future<void> Function() onLogin;
  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  final clinic = TextEditingController();
  bool registration = false;
  bool busy = false;
  String timezone = 'Asia/Damascus';
  String? message;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    clinic.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() { busy = true; message = null; });
    try {
      if (registration) {
        await widget.api.register(email.text, password.text, clinic.text, timezone);
        if (mounted) setState(() {
          registration = false;
          busy = false;
          password.clear();
          message = 'تم إنشاء الحساب. سجّل الدخول للمتابعة.';
        });
      } else {
        await widget.api.login(email.text, password.text);
        password.clear();
        await widget.onLogin();
      }
    } on ApiFailure catch (failure) {
      if (mounted) setState(() { busy = false; message = failure.message; });
    }
  }

  String get title => registration ? 'إنشاء حساب طبيب' : 'تسجيل الدخول';

  Widget brand({required bool withTitle}) {
    final g = context.glass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 44, height: 44,
            decoration: BoxDecoration(color: g.onBrand, borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.medical_services_outlined, color: g.fillEnd)),
          const SizedBox(width: 12),
          Text('دفتر العيادة', style: TextStyle(
            color: g.onBrand, fontSize: 18, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 20),
        Text(withTitle ? title : 'مواعيد العيادة وملفات المرضى في مكان واحد.', style: TextStyle(
          color: g.onBrand, fontSize: 26, fontWeight: FontWeight.w800, height: 1.4)),
        const SizedBox(height: 4),
        Text('نسخة اختبار. استخدم بيانات وهمية.', style: TextStyle(color: g.onBrand.withValues(alpha: 0.85))),
      ],
    );
  }

  Widget fields({required bool withTitle}) => Form(key: form, child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (withTitle) ...[
        Text(title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 24),
      ],
      TextFormField(controller: email, enabled: !busy, maxLength: 254,
        decoration: const InputDecoration(labelText: 'البريد الإلكتروني', counterText: '',
          prefixIcon: Icon(Icons.mail_outline)),
        keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr,
        autocorrect: false, textInputAction: TextInputAction.next,
        validator: (value) => value!.trim().contains('@') ? null : 'أدخل بريدًا إلكترونيًا صحيحًا.'),
      const SizedBox(height: 12),
      TextFormField(controller: password, enabled: !busy, obscureText: true,
        decoration: const InputDecoration(labelText: 'كلمة المرور',
          prefixIcon: Icon(Icons.lock_outline)),
        autocorrect: false, enableSuggestions: false,
        onFieldSubmitted: (_) => submit(),
        validator: (value) {
          if (value == null || value.isEmpty) return 'أدخل كلمة المرور.';
          if (registration && (value.length < 12 || utf8.encode(value).length > 72)) {
            return 'استخدم 12 حرفًا على الأقل وبحد أقصى 72 بايت.';
          }
          return null;
        }),
      if (registration) ...[
        const SizedBox(height: 12),
        TextFormField(controller: clinic, enabled: !busy, maxLength: 160,
          decoration: const InputDecoration(labelText: 'اسم العيادة', counterText: '',
            prefixIcon: Icon(Icons.local_hospital_outlined)),
          validator: (value) => value!.trim().isEmpty ? 'أدخل اسم العيادة.' : null),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: timezone,
          decoration: const InputDecoration(labelText: 'توقيت العيادة',
            prefixIcon: Icon(Icons.public)),
          items: const [
            DropdownMenuItem(value: 'Asia/Damascus', child: Text('سوريا')),
            DropdownMenuItem(value: 'Asia/Baghdad', child: Text('العراق')),
          ],
          onChanged: busy ? null : (value) => setState(() => timezone = value!),
        ),
      ],
      const SizedBox(height: 20),
      if (message != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(message!)),
      FilledButton(onPressed: busy ? null : submit,
        child: Text(busy ? 'جارٍ الاتصال' : registration ? 'إنشاء الحساب' : 'دخول')),
      const SizedBox(height: 4),
      TextButton(onPressed: busy ? null : () => setState(() {
        registration = !registration;
        password.clear();
        message = null;
        form.currentState?.reset();
      }), child: Text(registration ? 'لدي حساب' : 'إنشاء حساب')),
    ],
  ));

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LayoutBuilder(builder: (context, box) {
      // Wide windows split into a brand panel and the form; narrow ones stack them.
      if (box.maxWidth >= 840) return Row(children: [
        Expanded(child: SizedBox.expand(child: PageHeader(margin: EdgeInsets.zero, radius: 0, child: SafeArea(
          child: Padding(padding: const EdgeInsets.all(48),
            child: Align(alignment: AlignmentDirectional.centerStart, child: brand(withTitle: false))),
        )))),
        Expanded(child: SafeArea(child: Center(child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
            child: fields(withTitle: true)),
        )))),
      ]);
      return ListView(padding: EdgeInsets.zero, children: [
        PageHeader(child: SafeArea(bottom: false, child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Align(alignment: AlignmentDirectional.centerStart, child: brand(withTitle: true))),
        )))),
        SafeArea(top: false, child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(padding: const EdgeInsets.all(24), child: fields(withTitle: false)),
        ))),
      ]);
    }),
  );
}
