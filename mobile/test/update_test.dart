import 'dart:convert';

import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/floating.dart' show PillButton;
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/theme.dart' show appearance;
import 'package:material_ui/material_ui.dart' show ThemeMode, Size, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final base = Uri.parse('https://example.test/clinics');

Map<String, Object?> document([Map<String, Object?> extra = const {}]) => {
  'schema': 1, 'versionName': '0.2.0', 'versionCode': 20, 'minSupportedVersionCode': 10,
  'apkUrl': 'https://example.test/clinics/clinics.apk', 'notes': 'ميزة جديدة', ...extra,
};

class FakeSource implements UpdateSource {
  FakeSource(this.result);
  Object? result;
  int calls = 0;

  @override
  Future<UpdateInfo?> fetch() async {
    calls++;
    if (result is Exception) throw result! as Exception;
    return result as UpdateInfo?;
  }
}

UpdateInfo info({int code = 20, int minimum = 10}) =>
    UpdateInfo.parse(document({'versionCode': code, 'minSupportedVersionCode': minimum}), base)!;

void main() {
  test('version.json is read only when it is complete, https, and on the same host', () {
    expect(UpdateInfo.parse(document(), base)?.versionCode, 20);
    expect(UpdateInfo.parse(document({'schema': 2}), base), isNull);
    expect(UpdateInfo.parse(document({'versionCode': '20'}), base), isNull);
    expect(UpdateInfo.parse(document({'minSupportedVersionCode': null}), base), isNull);
    expect(UpdateInfo.parse(document({'apkUrl': 'http://example.test/clinics/clinics.apk'}), base), isNull);
    expect(UpdateInfo.parse(document({'apkUrl': 'https://other.test/clinics.apk'}), base), isNull);
    expect(UpdateInfo.parse('not json', base), isNull);
  });

  test('a build is current, optional, or required against the document', () async {
    Future<UpdateStatus> statusFor(int build, UpdateInfo found) async {
      final service = UpdateService(source: FakeSource(found), build: build);
      await service.check();
      return service.status;
    }
    expect(await statusFor(20, info()), UpdateStatus.current);
    expect(await statusFor(25, info()), UpdateStatus.current, reason: 'newer than published');
    expect(await statusFor(15, info()), UpdateStatus.optional);
    expect(await statusFor(9, info()), UpdateStatus.required);
    expect(await statusFor(10, info()), UpdateStatus.optional, reason: 'the minimum itself is allowed');
  });

  test('a failed check never blocks, and a hand-made build never checks', () async {
    final offline = FakeSource(Exception('offline'));
    final service = UpdateService(source: offline, build: 5);
    await service.check();
    expect((service.status, service.failed, service.blocking), (UpdateStatus.unknown, true, false));

    final unreadable = UpdateService(source: FakeSource(null), build: 5);
    await unreadable.check();
    expect((unreadable.failed, unreadable.blocking), (true, false));

    final manual = FakeSource(info(minimum: 99));
    await UpdateService(source: manual).check();
    expect(manual.calls, 0, reason: 'build 0 is a local build');
  });

  test('a required status clears after a later check says the build is current', () async {
    final source = FakeSource(info(minimum: 30, code: 30));
    final service = UpdateService(source: source, build: 20);
    await service.check();
    expect(service.blocking, isTrue);
    source.result = info(minimum: 10, code: 30);
    await service.check();
    expect((service.blocking, service.status), (false, UpdateStatus.optional));
  });

  test('the source reads the published version, and a missing file means there is no update', () async {
    final source = HttpUpdateSource(base, client: MockClient((request) async =>
        http.Response.bytes(utf8.encode(jsonEncode(document())), 200)));
    expect((await source.fetch())?.versionName, '0.2.0');
    final missing = HttpUpdateSource(base, client: MockClient((request) async => http.Response('', 404)));
    expect(await missing.fetch(), isNull);
  });

  testWidgets('an optional update shows a card that can be postponed; install opens the APK link', (tester) async {
    final opened = <Uri>[];
    final service = UpdateService(source: FakeSource(info()), build: 15, open: (url) async { opened.add(url); return true; });
    await tester.pumpWidget(ClinicsApp(now: () => DateTime(2026, 11, 6), store: DemoClinicStore(DateTime(2026, 11, 6)),
        updates: service));
    await tester.pumpAndSettle();
    expect(find.text('يتوفر إصدار جديد 0.2.0'), findsOneWidget);
    expect(find.text('تحديث مطلوب'), findsNothing);
    await tester.tap(find.widgetWithText(PillButton, 'تحديث'));
    expect(opened.single.toString(), 'https://example.test/clinics/clinics.apk');
    await tester.tap(find.text('لاحقًا'));
    await tester.pumpAndSettle();
    expect(find.text('يتوفر إصدار جديد 0.2.0'), findsNothing);
  });

  testWidgets('a required update covers the app and cannot be dismissed', (tester) async {
    final service = UpdateService(source: FakeSource(info(minimum: 18)), build: 15);
    await tester.pumpWidget(ClinicsApp(now: () => DateTime(2026, 11, 6), store: DemoClinicStore(DateTime(2026, 11, 6)),
        updates: service));
    await tester.pumpAndSettle();
    expect(find.text('تحديث مطلوب'), findsOneWidget);
    expect(find.text('تحديث الآن'), findsOneWidget);
    expect(find.text('لاحقًا'), findsNothing);
  });

  testWidgets('the update card and the required screen fit phone, tablet and desktop in both themes', (tester) async {
    addTearDown(() => appearance.mode = ThemeMode.system);
    for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
      appearance.mode = mode;
      for (final size in const [Size(320, 568), Size(768, 1024), Size(1280, 720)]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        for (final minimum in const [10, 18]) {
          final service = UpdateService(source: FakeSource(info(minimum: minimum)), build: 15);
          await tester.pumpWidget(ClinicsApp(key: ValueKey((size, mode, minimum)), now: () => DateTime(2026, 11, 6),
              store: DemoClinicStore(DateTime(2026, 11, 6)), updates: service));
          await tester.pumpAndSettle();
          expect(find.textContaining(minimum == 10 ? 'يتوفر إصدار جديد' : 'تحديث مطلوب'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: '$size $mode $minimum');
        }
      }
    }
  });

  testWidgets('without a service nothing changes', (tester) async {
    await tester.pumpWidget(ClinicsApp(now: () => DateTime(2026, 11, 6), store: DemoClinicStore(DateTime(2026, 11, 6))));
    await tester.pumpAndSettle();
    expect(find.text('تحديث مطلوب'), findsNothing);
    expect(find.text('المريض التالي'), findsOneWidget);
  });
}
