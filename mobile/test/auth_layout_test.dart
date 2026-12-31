import 'dart:convert';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/l10n/strings.dart';
import 'package:clinics_mobile/session_gate.dart';
import 'package:clinics_mobile/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('sign-in and registration fit phone, tablet and desktop widths', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final api = ClinicApi(client: MockClient((_) async => http.Response('', 500)),
      origin: Uri.parse('https://clinic.example.test/'));
    for (final size in const [Size(360, 640), Size(768, 1024), Size(1280, 720)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(size),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
        theme: clinicsTheme(Brightness.light),
        home: AuthForm(api: api, onLogin: (_, _) async {}),
      ));
      await tester.pumpAndSettle();
      expect(find.text('تسجيل الدخول'), findsOneWidget);
      expect(find.text('دخول'), findsOneWidget);
      // Below the fold on the smallest phone, where the page builds it only when scrolled to.
      await tester.scrollUntilVisible(find.text('إنشاء حساب'), 120, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('إنشاء حساب'));
      await tester.pumpAndSettle();
      expect(find.text('إنشاء حساب طبيب'), findsOneWidget);
      expect(find.text('اسم العيادة'), findsOneWidget);
      expect(find.text('اسمك'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets("registration requires the doctor's name (D63)", (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final requests = <http.Request>[];
    final api = ClinicApi(client: MockClient((request) async {
      requests.add(request);
      return http.Response('', 500);
    }), origin: Uri.parse('https://clinic.example.test/'));
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
      theme: clinicsTheme(Brightness.light),
      home: AuthForm(api: api, onLogin: (_, _) async {}),
    ));
    await tester.ensureVisible(find.text('إنشاء حساب'));
    await tester.tap(find.text('إنشاء حساب'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('auth-identifier')), '0944000100');
    await tester.enterText(find.byKey(const ValueKey('auth-pin')), '40719358');
    await tester.enterText(find.byKey(const ValueKey('auth-clinic')), 'عيادة');
    await tester.ensureVisible(find.text('إنشاء الحساب'));
    await tester.tap(find.text('إنشاء الحساب'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل اسمك.'), findsOneWidget);
    // Opening the form reads the public terms (D103); nothing else leaves it.
    expect(requests.where((request) => request.url.path != '/api/app/legal'), isEmpty);
  });

  testWidgets('a guessable PIN is refused before it is sent, and the phone stays when switching forms',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final requests = <http.Request>[];
    final api = ClinicApi(client: MockClient((request) async {
      requests.add(request);
      return http.Response('', 500);
    }), origin: Uri.parse('https://clinic.example.test/'));
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
      theme: clinicsTheme(Brightness.light),
      home: AuthForm(api: api, onLogin: (_, _) async {}, notice: 'انتهت الجلسة. سجّل الدخول من جديد.'),
    ));
    expect(find.text('انتهت الجلسة. سجّل الدخول من جديد.'), findsOneWidget);
    await tester.tap(find.text('نسيت رمز الدخول؟'));
    await tester.pumpAndSettle();
    expect(find.textContaining('اطلب من طبيبها'), findsOneWidget);
    await tester.tap(find.text('حسنًا'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('auth-identifier')), '0944000100');
    await tester.tap(find.text('إنشاء حساب'));
    await tester.pumpAndSettle();
    expect(find.text('0944000100'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('auth-name')), 'د. تجريبي');
    await tester.enterText(find.byKey(const ValueKey('auth-clinic')), 'عيادة');
    await tester.enterText(find.byKey(const ValueKey('auth-pin-confirm')), '12345678');
    for (final pin in ['12345678', '44000100']) {
      await tester.enterText(find.byKey(const ValueKey('auth-pin')), pin);
      await tester.tap(find.text('إنشاء الحساب'));
      await tester.pumpAndSettle();
    }
    // Opening the form reads the public terms (D103); nothing else leaves it.
    expect(requests.where((request) => request.url.path != '/api/app/legal'), isEmpty);
  });

  testWidgets('with published terms, an account is created only after agreeing, and sends their versions (D103)',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final registrations = <Object?>[];
    final api = ClinicApi(client: MockClient((request) async {
      final json = {'content-type': 'application/json; charset=utf-8'};
      switch (request.url.path) {
        case '/api/app/legal':
          return http.Response(jsonEncode({
            'terms': {'version': 3, 'publishedAt': '2026-12-27T10:00:00Z', 'body': 'نص الشروط'},
            'privacy': {'version': 2, 'publishedAt': '2026-12-27T10:00:00Z', 'body': 'نص الخصوصية'},
          }), 200, headers: json);
        case '/api/auth/csrf':
          return http.Response(jsonEncode({'token': 't', 'headerName': 'X-CSRF-TOKEN'}), 200, headers: json);
        case '/api/auth/register':
          registrations.add(jsonDecode(request.body));
          return http.Response('{}', 201, headers: json);
        default:
          return http.Response('', 500);
      }
    }), origin: Uri.parse('https://clinic.example.test/'));
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
      theme: clinicsTheme(Brightness.light),
      home: AuthForm(api: api, onLogin: (_, _) async {}),
    ));
    await tester.ensureVisible(find.text('إنشاء حساب'));
    await tester.tap(find.text('إنشاء حساب'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('auth-name')), 'د. تجريبي');
    await tester.enterText(find.byKey(const ValueKey('auth-clinic')), 'عيادة');
    await tester.enterText(find.byKey(const ValueKey('auth-identifier')), '0944000100');
    await tester.enterText(find.byKey(const ValueKey('auth-pin')), '40719358');
    await tester.enterText(find.byKey(const ValueKey('auth-pin-confirm')), '40719358');
    expect(find.text('شروط الاستخدام'), findsOneWidget);
    expect(find.text('سياسة الخصوصية'), findsOneWidget);

    await tester.ensureVisible(find.text('إنشاء الحساب'));
    await tester.tap(find.text('إنشاء الحساب'));
    await tester.pumpAndSettle();
    expect(find.text('وافق على الشروط وسياسة الخصوصية للمتابعة.'), findsOneWidget);
    expect(registrations, isEmpty);

    await tester.ensureVisible(find.byKey(const ValueKey('auth-legal')));
    await tester.tap(find.byKey(const ValueKey('auth-legal')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إنشاء الحساب'));
    await tester.tap(find.text('إنشاء الحساب'));
    await tester.pumpAndSettle();
    expect(registrations, hasLength(1));
    expect(registrations.single, containsPair('acceptedTerms', 3));
    expect(registrations.single, containsPair('acceptedPrivacy', 2));
    expect(registrations.single, containsPair('phone', '+963944000100'));
  });
}
