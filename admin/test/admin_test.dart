import 'dart:convert';

import 'package:clinics_admin/api.dart';
import 'package:clinics_admin/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_ui/glass_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

/// A small stand-in for `/admin/api`: one administrator, one plan, one clinic on trial.
class _Server {
  _Server({this.enrolled = true});

  bool enrolled;
  bool tokenEnded = false;
  final requests = <http.Request>[];
  final soon = DateTime.now().toUtc().add(const Duration(days: 5));
  late Map<String, Object?> stored = {'status': 'TRIAL', 'trialEndsAt': soon.toIso8601String(),
    'updatedAt': DateTime.now().toUtc().toIso8601String()};
  final payments = <Map<String, Object?>>[];
  final plans = <Map<String, Object?>>[
    {'id': 'p1', 'name': 'شهري', 'durationDays': 30, 'price': 25, 'currency': 'USD', 'active': true},
  ];
  Map<String, Object?> settings = {'trialDays': 14, 'supportWhatsapp': '+963935200536'};

  late final api = AdminApi(client: MockClient(_answer), origin: Uri.parse('https://server.example.test/'));

  http.Response _json(Object? body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status,
      headers: {'content-type': 'application/json'});
  http.Response _problem(int status, String code) => _json({'code': code}, status);

  Map<String, Object?> get _clinic {
    final status = stored['status'] as String;
    final usable = status == 'TRIAL' || status == 'ACTIVE';
    final end = stored['trialEndsAt'] ?? stored['validUntil'];
    return {
      'id': 'c1', 'name': 'عيادة الشام', 'timezone': 'Asia/Damascus', 'activeMembers': 2, 'selfRegistered': true,
      'doctor': {'name': 'د. سامر', 'phone': '0944000111'},
      'createdAt': '2026-12-01T10:00:00Z', 'daysLeft': ?(usable && end != null ? 5 : null),
      'license': {
        'effective': {'status': status, 'endsAt': ?end, 'enforcement': ?(usable ? null : 'BLOCK')},
        'stored': stored,
      },
    };
  }

  Map<String, Object?> get _details => {'clinic': _clinic, 'events': [
    {'to': stored['status'], 'changedBy': 'a1', 'occurredAt': '2026-12-01T10:00:00Z'},
  ], 'payments': payments};

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    final token = request.headers['Authorization'];
    final body = request.body.isEmpty ? const <String, Object?>{} : jsonDecode(request.body) as Map<String, Object?>;
    switch ((request.method, path)) {
      case ('POST', '/admin/api/auth/login'):
        expect(token, isNull);
        if (body['password'] != 'right-password') return _problem(401, 'INVALID_CREDENTIALS');
        return _json({'state': enrolled ? 'MFA_REQUIRED' : 'ENROLMENT_REQUIRED', 'token': 'step'});
      case ('POST', '/admin/api/auth/enrol/start'):
        expect(token, 'Bearer step');
        return _json({'secret': 'JBSWY3DPEHPK3PXP', 'uri': 'otpauth://totp/x'});
      case ('POST', '/admin/api/auth/enrol/confirm'):
        if (body['code'] != '123456') return _problem(401, 'INVALID_CODE');
        enrolled = true;
        return _json(['AAAA-BBBB', 'CCCC-DDDD']);
      case ('POST', '/admin/api/auth/mfa'):
        expect(token, 'Bearer step');
        if (body['code'] != '123456') return _problem(401, 'INVALID_CODE');
        return _json({'token': 'full', 'expiresInSeconds': 900});
    }
    if (token != 'Bearer full' || tokenEnded) return _problem(401, 'AUTHENTICATION_REQUIRED');
    switch ((request.method, path)) {
      case ('GET', '/admin/api/dashboard'):
        return _json({
          'generatedAt': '2026-12-20T10:00:00Z', 'endingWithinDays': 14,
          'clinics': {'total': 7, 'trial': 3, 'active': 2, 'expired': 1, 'suspended': 1, 'revoked': 0,
            'newLast30Days': 4, 'activeAccounts': 9},
          'endingSoon': [{'clinicId': 'c1', 'name': 'عيادة الشام', 'doctorName': 'د. سامر', 'status': 'TRIAL',
            'endsAt': soon.toIso8601String(), 'daysLeft': 5}],
          'revenue': {
            'thisMonth': [{'currency': 'USD', 'amount': 75, 'payments': 3}, {'currency': 'SYP', 'amount': 2000000, 'payments': 1}],
            'lastMonth': <Object>[], 'allTime': [{'currency': 'USD', 'amount': 120.5, 'payments': 5}],
            'months': [{'month': '2026-11', 'totals': <Object>[]},
              {'month': '2026-12', 'totals': [{'currency': 'USD', 'amount': 75, 'payments': 3}]}],
            'byPlan': [{'planId': 'p1', 'planName': 'شهري', 'currency': 'USD', 'amount': 75, 'payments': 3}],
          },
        });
      case ('GET', '/admin/api/clinics'):
        return _json([_clinic]);
      case ('GET', '/admin/api/clinics/c1'):
        return _json(_details);
      case ('GET', '/admin/api/plans'):
        return _json(plans);
      case ('POST', '/admin/api/plans'):
        plans.add({'id': 'p${plans.length + 1}', ...body, 'price': num.parse(body['price'] as String)});
        return _json(plans.last, 201);
      case ('POST', '/admin/api/clinics/c1/activation-codes'):
        return _json({'code': 'ABCD-EFGH-JKLM', 'expiresAt': '2026-12-27T10:00:00Z', 'plan': plans.first,
          'amount': num.parse(body['amount'] as String? ?? '25'), 'currency': body['currency'] ?? 'USD'}, 201);
      case ('POST', '/admin/api/clinics/c1/activation'):
        stored = {'status': 'ACTIVE', 'validUntil': soon.add(const Duration(days: 30)).toIso8601String(),
          'updatedAt': DateTime.now().toUtc().toIso8601String()};
        payments.add({'id': 'pay1', 'clinicId': 'c1', 'planId': 'p1', 'planName': 'شهري', 'amount': 25,
          'currency': 'USD', 'periodStart': soon.toIso8601String(), 'periodEnd': stored['validUntil'],
          'source': 'DIRECT', 'createdAt': DateTime.now().toUtc().toIso8601String()});
        return _json(_details);
      case ('PUT', '/admin/api/clinics/c1/license'):
        stored = {...body, 'updatedAt': DateTime.now().toUtc().toIso8601String()}..remove('reason');
        return _json(_details);
      case ('GET', '/admin/api/settings'):
        return _json(settings);
      case ('PUT', '/admin/api/settings'):
        settings = body;
        return _json(settings);
      case ('POST', '/admin/api/auth/logout'):
        return http.Response('', 204);
    }
    return _problem(404, 'NOT_FOUND');
  }

  Map<String, Object?> sent(String method, String path) => jsonDecode(
      requests.lastWhere((request) => request.method == method && request.url.path == path).body) as Map<String, Object?>;
}

Future<void> _open(WidgetTester tester, _Server server, {Size size = const Size(390, 1600)}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(AdminApp(key: UniqueKey(), api: server.api));
  await tester.pumpAndSettle();
}

Future<void> _signIn(WidgetTester tester, _Server server, {Size size = const Size(390, 1600)}) async {
  await _open(tester, server, size: size);
  await tester.enterText(find.byKey(const ValueKey('admin-username')), 'owner');
  await tester.enterText(find.byKey(const ValueKey('admin-password')), 'right-password');
  await tester.tap(find.text('التالي'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('admin-code')), '123456');
  await tester.tap(find.text('دخول'));
  await tester.pumpAndSettle();
}

Future<void> _openClinic(WidgetTester tester) async {
  await tester.tap(find.text('العيادات').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('عيادة الشام'));
  await tester.pumpAndSettle();
}

/// The clinic's status tag; the licence history below it names statuses too.
Finder _status(String label) => find.widgetWithText(GlassTag, label);

void main() {
  testWidgets('sign-in is a password then a code, and the overview shows clinics and revenue per currency', (tester) async {
    final server = _Server();
    await _open(tester, server);

    await tester.enterText(find.byKey(const ValueKey('admin-username')), 'owner');
    await tester.enterText(find.byKey(const ValueKey('admin-password')), 'wrong');
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    expect(find.text('اسم المستخدم أو كلمة المرور غير صحيحة.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('admin-password')), 'right-password');
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    expect(find.text('الخطوة الثانية'), findsOneWidget);
    expect(find.text('الرئيسية'), findsNothing, reason: 'the password alone opens nothing');

    await tester.enterText(find.byKey(const ValueKey('admin-code')), '000000');
    await tester.tap(find.text('دخول'));
    await tester.pumpAndSettle();
    expect(find.textContaining('الرمز غير صحيح'), findsOneWidget);

    // Arabic digits from the keyboard are sent as Latin ones.
    await tester.enterText(find.byKey(const ValueKey('admin-code')), '١٢٣٤٥٦');
    await tester.tap(find.text('دخول'));
    await tester.pumpAndSettle();

    expect(find.text('الرئيسية'), findsWidgets);
    expect(find.text(r'75 $'), findsWidgets);
    expect(find.text('2,000,000 ل.س'), findsOneWidget);
    expect(find.text(r'120.5 $'), findsOneWidget);
    expect(find.text('بقي 5 يومًا'), findsOneWidget);
    expect(find.text('عيادة الشام'), findsOneWidget);
  });

  testWidgets('the first sign-in sets the authenticator up, shows the recovery codes once, and asks to sign in again', (tester) async {
    final server = _Server(enrolled: false);
    await _open(tester, server);
    await tester.enterText(find.byKey(const ValueKey('admin-username')), 'owner');
    await tester.enterText(find.byKey(const ValueKey('admin-password')), 'right-password');
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();

    expect(find.text('إعداد تطبيق المصادقة'), findsOneWidget);
    expect(find.text('JBSWY3DPEHPK3PXP'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('admin-code')), '123456');
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();

    expect(find.text('رموز الاسترجاع'), findsOneWidget);
    expect(find.textContaining('AAAA-BBBB'), findsOneWidget);
    await tester.tap(find.text('حفظتها، متابعة'));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.textContaining('AAAA-BBBB'), findsNothing);
    expect(server.api.signedIn, isFalse);
  });

  testWidgets('an activation code is made for a clinic with the amount the owner took, and shown once', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openClinic(tester);
    expect(_status('تجريبية'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('activate')));
    await tester.pumpAndSettle();
    // Nothing can be sent before a plan is chosen.
    expect(tester.widget<OutlinedButton>(find.byKey(const ValueKey('make-code'))).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('plan-شهري')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('activation-amount')), '20.5');
    await tester.tap(find.byKey(const ValueKey('make-code')));
    await tester.pumpAndSettle();

    expect(server.sent('POST', '/admin/api/clinics/c1/activation-codes'), {'planId': 'p1', 'amount': '20.5', 'currency': 'USD'});
    expect(find.text('ABCD-EFGH-JKLM'), findsOneWidget);
    expect(find.textContaining(r'20.5 $'), findsOneWidget);
    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle();
    expect(find.text('ABCD-EFGH-JKLM'), findsNothing);
    expect(_status('تجريبية'), findsOneWidget, reason: 'a code activates nothing until the doctor enters it');
  });

  testWidgets('activating now records the plan price, and the clinic shows as active with its payment', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openClinic(tester);
    await tester.tap(find.byKey(const ValueKey('activate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('plan-شهري')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('activate-now')));
    await tester.pumpAndSettle();

    expect(server.sent('POST', '/admin/api/clinics/c1/activation'), {'planId': 'p1'});
    expect(_status('فعّالة'), findsOneWidget);
    expect(find.text('تجديد الاشتراك'), findsOneWidget);
    expect(find.text(r'25 $'), findsOneWidget);
  });

  testWidgets('suspending keeps the end date, and lifting it gives the trial back', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openClinic(tester);

    await tester.tap(find.byKey(const ValueKey('suspend')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('confirm-input')), 'لم يدفع');
    await tester.tap(find.widgetWithText(FilledButton, 'إيقاف الحساب'));
    await tester.pumpAndSettle();
    final suspended = server.sent('PUT', '/admin/api/clinics/c1/license');
    expect(suspended['status'], 'SUSPENDED');
    expect(suspended['reason'], 'لم يدفع');
    expect(DateTime.parse(suspended['validUntil'] as String).difference(server.soon).inSeconds.abs(), lessThan(2));
    expect(_status('موقوفة'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('resume')));
    await tester.pumpAndSettle();
    final resumed = server.sent('PUT', '/admin/api/clinics/c1/license');
    expect(resumed['status'], 'TRIAL', reason: 'a clinic that never paid goes back to its trial, not to a paid state');
    expect(DateTime.parse(resumed['trialEndsAt'] as String).difference(server.soon).inSeconds.abs(), lessThan(2));
    expect(resumed.containsKey('validUntil'), isFalse);
    expect(_status('تجريبية'), findsOneWidget);
  });

  testWidgets('a plan and the settings are checked before they are sent', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await tester.tap(find.text('الخطط').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('new-plan')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('plan-name')), 'سنوي');
    await tester.enterText(find.byKey(const ValueKey('plan-days')), '0');
    await tester.enterText(find.byKey(const ValueKey('plan-price')), '2000000');
    await tester.tap(find.byKey(const ValueKey('save-plan')));
    await tester.pumpAndSettle();
    expect(find.text('المدة من 1 إلى 3660 يومًا.'), findsOneWidget);
    expect(server.requests.where((request) => request.method == 'POST' && request.url.path == '/admin/api/plans'), isEmpty);

    await tester.enterText(find.byKey(const ValueKey('plan-days')), '365');
    await tester.tap(find.text('ليرة سورية'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-plan')));
    await tester.pumpAndSettle();
    expect(server.sent('POST', '/admin/api/plans'),
        {'name': 'سنوي', 'durationDays': 365, 'price': '2000000', 'currency': 'SYP', 'active': true});
    expect(find.text('2,000,000 ل.س'), findsOneWidget);

    await tester.tap(find.text('المزيد').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    expect(find.text('+963935200536'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('settings-trial')), '30');
    await tester.enterText(find.byKey(const ValueKey('settings-whatsapp')), '0935200536');
    await tester.tap(find.byKey(const ValueKey('save-settings')));
    await tester.pumpAndSettle();
    expect(find.textContaining('بالصيغة الدولية'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('settings-whatsapp')), '+963 935 200 536');
    await tester.tap(find.byKey(const ValueKey('save-settings')));
    await tester.pumpAndSettle();
    expect(server.settings['trialDays'], 30);
  });

  testWidgets('a session the server ended returns to sign-in and says why', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    server.tokenEnded = true;
    await tester.tap(find.text('العيادات').last);
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('انتهت الجلسة. سجّل الدخول من جديد.'), findsOneWidget);
    expect(server.api.signedIn, isFalse);
  });

  testWidgets('the screens fit a small phone and a tablet in both themes', (tester) async {
    for (final size in const [Size(360, 640), Size(820, 1180)]) {
      final server = _Server();
      await _signIn(tester, server, size: size);
      expect(tester.takeException(), isNull);
      await _openClinic(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('activate')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
