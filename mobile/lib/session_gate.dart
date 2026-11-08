import 'dart:convert';

import 'package:flutter/material.dart';

import 'api.dart';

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
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() { store = null; loading = false; });
  }

  Future<void> restore() async {
    setState(() { loading = true; error = null; });
    try {
      final clinic = await api.current();
      if (mounted) setState(() { store = ApiClinicStore(api, clinic); loading = false; });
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('دفتر العيادة')),
    body: SafeArea(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Form(key: form, child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(registration ? 'إنشاء حساب طبيب' : 'تسجيل الدخول',
            style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          const Text('نسخة اختبار. استخدم بيانات وهمية.'),
          const SizedBox(height: 24),
          TextFormField(controller: email, enabled: !busy, maxLength: 254,
            decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
            keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr,
            autocorrect: false, textInputAction: TextInputAction.next,
            validator: (value) => value!.trim().contains('@') ? null : 'أدخل بريدًا إلكترونيًا صحيحًا.'),
          const SizedBox(height: 12),
          TextFormField(controller: password, enabled: !busy, obscureText: true,
            decoration: const InputDecoration(labelText: 'كلمة المرور'),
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
              decoration: const InputDecoration(labelText: 'اسم العيادة'),
              validator: (value) => value!.trim().isEmpty ? 'أدخل اسم العيادة.' : null),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: timezone,
              decoration: const InputDecoration(labelText: 'توقيت العيادة'),
              items: const [
                DropdownMenuItem(value: 'Asia/Damascus', child: Text('سوريا')),
                DropdownMenuItem(value: 'Asia/Baghdad', child: Text('العراق')),
              ],
              onChanged: busy ? null : (value) => setState(() => timezone = value!),
            ),
          ],
          const SizedBox(height: 20),
          if (message != null) Semantics(liveRegion: true, child: Text(message!)),
          FilledButton(onPressed: busy ? null : submit,
            child: Text(busy ? 'جارٍ الاتصال' : registration ? 'إنشاء الحساب' : 'دخول')),
          TextButton(onPressed: busy ? null : () => setState(() {
            registration = !registration;
            password.clear();
            message = null;
            form.currentState?.reset();
          }), child: Text(registration ? 'لدي حساب' : 'إنشاء حساب')),
        ],
      )),
    ))),
  );
}
