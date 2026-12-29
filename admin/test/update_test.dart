import 'dart:convert';

import 'package:clinics_admin/api.dart';
import 'package:clinics_admin/device_keys.dart';
import 'package:clinics_admin/home.dart';
import 'package:clinics_admin/l10n/strings.dart';
import 'package:clinics_admin/update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_ui/glass_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class _Installer implements UpdateInstaller {
  _Installer([this.failure]);
  final Exception? failure;
  final runs = <int>[];

  @override
  Future<void> run(AppUpdate update, void Function(double) progress) async {
    runs.add(update.build);
    if (failure case final thrown?) throw thrown;
  }
}

/// The server offers build [offered], or nothing when it is null. Every other request is refused.
AdminApi _api(int? offered) => AdminApi(origin: Uri.parse('https://server.example.test/'),
    keys: DemoDeviceKeys(available: false), client: MockClient((request) async {
      if (request.url.path != '/admin/api/app-update') return http.Response('{"code":"NOT_FOUND"}', 404);
      if (offered == null) return http.Response('', 204);
      return http.Response(jsonEncode({'build': offered, 'versionName': '0.1.0',
        'apkUrl': 'https://server.example.test/download/key/mina-admin.apk', 'sha256': 'ab' * 32, 'sizeBytes': 1024}), 200);
    }));

Future<void> _open(WidgetTester tester, int? offered, _Installer installer, {int build = 20}) async {
  await tester.pumpWidget(MaterialApp(locale: const Locale('ar'), supportedLocales: Strings.supportedLocales,
      localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
      theme: glassTheme(brightness: Brightness.light, fontFamily: 'Tajawal', bodySize: 16),
      home: Home(api: _api(offered), onSignOut: () async {}, installer: installer, build: build)));
  await tester.pumpAndSettle();
}

final _window = find.byKey(const ValueKey('update-window'));

void main() {
  testWidgets('a newer build is offered and installed from the app', (tester) async {
    final installer = _Installer();
    await _open(tester, 21, installer);
    expect(_window, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('update-now')));
    await tester.pumpAndSettle();
    expect(installer.runs, [21]);
  });

  testWidgets('the window can be put off', (tester) async {
    final installer = _Installer();
    await _open(tester, 21, installer);
    await tester.tap(find.byKey(const ValueKey('update-later')));
    await tester.pumpAndSettle();
    expect(_window, findsNothing);
    expect(installer.runs, isEmpty);
  });

  testWidgets('the same build, an older one, no build, and a build made by hand offer nothing', (tester) async {
    for (final (offered, build) in [(20, 20), (19, 20), (null, 20), (21, 0)]) {
      await _open(tester, offered, _Installer(), build: build);
      expect(_window, findsNothing, reason: 'offered $offered to build $build');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a failure and a missing permission are said, and the button works again', (tester) async {
    for (final failure in <Exception>[Exception('offline'), const InstallNotAllowed()]) {
      final installer = _Installer(failure);
      await _open(tester, 21, installer);
      await tester.tap(find.byKey(const ValueKey('update-now')));
      await tester.pumpAndSettle();
      final t = Strings.of(tester.element(_window));
      expect(find.text(failure is InstallNotAllowed ? t.updateAllow : t.updateFailed), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-now')));
      await tester.pumpAndSettle();
      expect(installer.runs, [21, 21]);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
