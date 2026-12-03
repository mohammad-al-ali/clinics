import 'dart:async';

import 'package:flutter/services.dart';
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
  final identifier = TextEditingController();
  final password = TextEditingController();
  final clinic = TextEditingController();
  final name = TextEditingController();
  bool registration = false;
  bool busy = false;
  String timezone = 'Asia/Damascus';
  String? message;

  @override
  void dispose() {
    identifier.dispose();
    password.dispose();
    clinic.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() { busy = true; message = null; });
    try {
      if (registration) {
        await widget.api.register(identifier.text, password.text, clinic.text, timezone, name: name.text);
        if (mounted) setState(() {
          registration = false;
          busy = false;
          password.clear();
          message = 'تم إنشاء الحساب. سجّل الدخول للمتابعة.';
        });
      } else {
        await widget.api.login(identifier.text, password.text);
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
      // One field for both identifiers (D60): the server reads an `@` as an email, else a phone.
      TextFormField(controller: identifier, enabled: !busy, maxLength: 254,
        decoration: const InputDecoration(labelText: 'رقم الهاتف أو البريد', counterText: '',
          hintText: '0944000000', prefixIcon: Icon(Icons.phone_iphone_rounded)),
        keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr,
        autocorrect: false, textInputAction: TextInputAction.next,
        validator: (value) {
          final text = value!.trim();
          if (text.contains('@')) return null;
          return RegExp(r'[0-9٠-٩۰-۹]{9}').hasMatch(text.replaceAll(RegExp(r'[\s\-+().]'), ''))
              ? null : 'أدخل رقم موبايل سوري أو بريدًا إلكترونيًا.';
        }),
      const SizedBox(height: 12),
      // Sign-in accepts any stored secret, since accounts older than D61 keep a long password; a new
      // account must choose the eight-digit PIN.
      TextFormField(controller: password, enabled: !busy, obscureText: true,
        decoration: InputDecoration(labelText: 'رمز الدخول',
          helperText: registration ? 'ثمانية أرقام، غير متكررة ولا متتابعة.' : null,
          prefixIcon: const Icon(Icons.lock_outline)),
        keyboardType: registration ? TextInputType.number : TextInputType.visiblePassword,
        inputFormatters: registration
            ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)] : null,
        textDirection: TextDirection.ltr, autocorrect: false, enableSuggestions: false,
        onFieldSubmitted: (_) => submit(),
        validator: (value) {
          if (value == null || value.isEmpty) return 'أدخل رمز الدخول.';
          if (registration && !RegExp(r'^\d{8}$').hasMatch(value)) return 'الرمز ثمانية أرقام بالضبط.';
          return null;
        }),
      if (registration) ...[
        const SizedBox(height: 12),
        // Required (D63), so the staff list and the audit trail never show a phone number instead.
        TextFormField(controller: name, enabled: !busy, maxLength: 80,
          decoration: const InputDecoration(labelText: 'اسمك', counterText: '',
            prefixIcon: Icon(Icons.person_outline_rounded)),
          validator: (value) => value!.trim().isEmpty ? 'أدخل اسمك.' : null),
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
