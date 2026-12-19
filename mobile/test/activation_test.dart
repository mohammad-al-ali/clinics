import 'dart:convert';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/l10n/strings.dart';
import 'package:clinics_mobile/session_gate.dart';
import 'package:clinics_mobile/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

/// A server whose answer to `/api/auth/me` the test sets, and which accepts one activation code.
class _Server {
  _Server({required this.status, this.enforcement, this.role = 'DOCTOR'});

  String status;
  String? enforcement;
  final String role;
  final activations = <String>[];
  var writes = 0;

  late final api = ClinicApi(client: MockClient(_answer), origin: Uri.parse('https://clinic.example.test/'));

  http.Response _json(Object body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status,
      headers: {'content-type': 'application/json'});

  Future<http.Response> _answer(http.Request request) async {
    switch (request.url.path) {
      case '/api/auth/csrf':
        return _json({'token': 't', 'headerName': 'X-CSRF-TOKEN'});
      case '/api/auth/me':
        return _json({
          'id': 'c1', 'name': 'عيادة الاختبار', 'timezone': 'Asia/Damascus', 'role': role, 'accountName': 'طبيب',
          'permissions': <String>[], 'supportWhatsapp': '+963935200536',
          'license': {'status': status, 'enforcement': ?enforcement},
        });
      case '/api/auth/license/activate':
        expect(request.headers['X-CSRF-TOKEN'], 't');
        final code = (jsonDecode(request.body) as Map)['code'] as String;
        activations.add(code);
        if (code != 'ABCD-EFGH-JKLM') return _json({'code': 'INVALID_ACTIVATION_CODE'}, 400);
        status = 'ACTIVE';
        enforcement = null;
        return _json({'status': 'ACTIVE'});
      case '/api/patients':
        writes++;
        return _json({'code': enforcement == 'BLOCK' ? 'LICENSE_BLOCKED' : 'LICENSE_READ_ONLY'}, 403);
    }
    return http.Response('', 404);
  }
}

Future<void> _open(WidgetTester tester, _Server server, {Size size = const Size(390, 1400)}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(MaterialApp(
    key: ValueKey(size),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
    theme: clinicsTheme(Brightness.light),
    home: SessionGate(api: server.api, builder: (store, signOut) => Scaffold(body: Column(children: [
      const Text('داخل التطبيق'),
      TextButton(onPressed: () => server.api.request('POST', '/api/patients', body: {}).catchError((_) => null),
          child: const Text('حفظ')),
    ]))),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a stopped clinic sees why and whom to contact, and its doctor activates it with the code', (tester) async {
    final server = _Server(status: 'SUSPENDED', enforcement: 'BLOCK');
    await _open(tester, server);

    expect(find.text('تطبيقك بحاجة للتنشيط'), findsOneWidget);
    expect(find.text('+963935200536'), findsOneWidget);
    expect(find.text('فريق الدعم على واتساب'), findsOneWidget);
    expect(find.text('داخل التطبيق'), findsNothing);
    expect(find.text('متابعة للقراءة فقط'), findsNothing, reason: 'a blocked clinic reads nothing');

    // Nothing is sent for an empty field.
    await tester.tap(find.text('تنشيط'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل رمز التنشيط.'), findsOneWidget);
    expect(server.activations, isEmpty);

    // A wrong code says so and leaves the screen in place; the field sends capitals whatever was typed.
    await tester.enterText(find.byKey(const ValueKey('activation-code')), 'zzzz-zzzz-zzzz');
    await tester.tap(find.text('تنشيط'));
    await tester.pumpAndSettle();
    expect(server.activations, ['ZZZZ-ZZZZ-ZZZZ']);
    expect(find.textContaining('رمز التنشيط غير صحيح'), findsOneWidget);
    expect(find.text('داخل التطبيق'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('activation-code')), 'abcd-efgh-jklm');
    await tester.tap(find.text('تنشيط'));
    await tester.pumpAndSettle();
    expect(find.text('داخل التطبيق'), findsOneWidget);
    expect(find.text('تطبيقك بحاجة للتنشيط'), findsNothing);
  });

  testWidgets('an expired clinic may go on reading, and a refused save keeps it where it is', (tester) async {
    final server = _Server(status: 'EXPIRED', enforcement: 'READ_ONLY');
    await _open(tester, server);

    expect(find.text('تطبيقك بحاجة للتنشيط'), findsOneWidget);
    expect(find.textContaining('انتهت الفترة التجريبية'), findsOneWidget);
    await tester.tap(find.text('متابعة للقراءة فقط'));
    await tester.pumpAndSettle();
    expect(find.text('داخل التطبيق'), findsOneWidget);

    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(server.writes, 1);
    expect(find.text('داخل التطبيق'), findsOneWidget);
  });

  testWidgets('a clinic that stops while the app is open is taken to the activation screen', (tester) async {
    final server = _Server(status: 'ACTIVE');
    await _open(tester, server);
    expect(find.text('داخل التطبيق'), findsOneWidget);

    server..status = 'SUSPENDED'..enforcement = 'BLOCK';
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('تطبيقك بحاجة للتنشيط'), findsOneWidget);
    expect(find.textContaining('أُوقف حساب العيادة'), findsOneWidget);
  });

  testWidgets('staff are told to ask the doctor and get no code field', (tester) async {
    final server = _Server(status: 'EXPIRED', enforcement: 'READ_ONLY', role: 'SECRETARY');
    await _open(tester, server);

    expect(find.text('تطبيقك بحاجة للتنشيط'), findsOneWidget);
    expect(find.textContaining('اطلب من طبيب العيادة'), findsOneWidget);
    expect(find.byKey(const ValueKey('activation-code')), findsNothing);
    expect(find.text('تنشيط'), findsNothing);
    expect(find.text('تسجيل الخروج'), findsOneWidget);
  });

  testWidgets('the activation screen fits phone, tablet and desktop widths', (tester) async {
    for (final size in const [Size(360, 640), Size(768, 1024), Size(1280, 720)]) {
      await _open(tester, _Server(status: 'SUSPENDED', enforcement: 'BLOCK'), size: size);
      expect(find.text('تطبيقك بحاجة للتنشيط'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
