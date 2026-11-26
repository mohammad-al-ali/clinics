import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/session_gate.dart';
import 'package:clinics_mobile/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: clinicsTheme(Brightness.light),
        home: AuthForm(api: api, onLogin: () async {}),
      ));
      await tester.pumpAndSettle();
      expect(find.text('تسجيل الدخول'), findsOneWidget);
      expect(find.text('دخول'), findsOneWidget);
      await tester.ensureVisible(find.text('إنشاء حساب'));
      await tester.tap(find.text('إنشاء حساب'));
      await tester.pumpAndSettle();
      expect(find.text('إنشاء حساب طبيب'), findsOneWidget);
      expect(find.text('اسم العيادة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
