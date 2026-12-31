import 'dart:convert';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/beta.dart';
import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/l10n/strings.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/session_gate.dart';
import 'package:clinics_mobile/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

final day = DateTime(2026, 11, 6, 9, 30);

const warning = 'هذه نسخة تجريبية، يُمنع إدخال بيانات مرضى حقيقيين';
const contact = 'تواصل مع مزوّد الخدمة للتفعيل';
const oneDay = 'متبقٍّ يوم واحد من الفترة التجريبية';
const twoDays = 'متبقٍّ يومان من الفترة التجريبية';

/// A server that knows only who is signed in; [license] is left out of the answer when null.
ClinicApi server([Map<String, Object?>? license]) => ClinicApi(
    origin: Uri.parse('https://clinic.example.test/'),
    client: MockClient((request) async => request.url.path == '/api/auth/me'
        ? http.Response.bytes(utf8.encode(jsonEncode({
            'id': 'c1', 'name': 'عيادة الاختبار', 'timezone': 'Asia/Damascus', 'role': 'DOCTOR', 'accountName': 'طبيب',
            'permissions': <String>[], 'license': ?license,
          })), 200, headers: {'content-type': 'application/json'})
        : http.Response('', 404)));

Future<void> setSize(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

/// A new key each time, so a second call builds a fresh app.
Future<void> show(WidgetTester tester, Widget home, {Brightness brightness = Brightness.light}) async {
  await tester.pumpWidget(MaterialApp(
    key: UniqueKey(), locale: const Locale('ar'), supportedLocales: Strings.supportedLocales,
    localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
    theme: clinicsTheme(brightness), home: home,
  ));
  await tester.pumpAndSettle();
}

/// The three places that carry the warning.
final places = <String, Widget Function()>{
  'sign-in': () => AuthForm(api: server(), onLogin: (_, _) async {}),
  'home': () => HomePage(store: DemoClinicStore(day), now: () => day),
  'new patient': () => PatientCreatePage(store: DemoClinicStore(day)),
};

void main() {
  tearDown(() => isBetaBuild = false);

  group('the tester warning', () {
    testWidgets('is on the sign-in screen, the home page and the new patient form of a beta build only', (tester) async {
      await setSize(tester, const Size(390, 1400));
      for (final beta in [false, true]) {
        isBetaBuild = beta;
        for (final MapEntry(key: name, value: page) in places.entries) {
          await show(tester, page());
          expect(find.text(warning), beta ? findsOneWidget : findsNothing, reason: '$name, beta: $beta');
        }
      }
    });

    testWidgets('stays on the registration card, and is not on other screens', (tester) async {
      isBetaBuild = true;
      await setSize(tester, const Size(390, 1400));
      await show(tester, places['sign-in']!());
      await tester.ensureVisible(find.text('إنشاء حساب'));
      await tester.tap(find.text('إنشاء حساب'));
      await tester.pumpAndSettle();
      expect(find.text('إنشاء حساب طبيب'), findsOneWidget);
      expect(find.text(warning), findsOneWidget);

      final store = DemoClinicStore(day);
      // The edit form shares its layout with the new patient form.
      await show(tester, PatientEdit(store: store, patient: await store.getPatient('1')));
      expect(find.text(warning), findsNothing);
      await show(tester, AccountPage(store: store));
      expect(find.text(warning), findsNothing);
    });

    testWidgets('fits a 360 px phone in both themes', (tester) async {
      isBetaBuild = true;
      await setSize(tester, const Size(360, 640));
      for (final brightness in Brightness.values) {
        for (final MapEntry(key: name, value: page) in places.entries) {
          await show(tester, page(), brightness: brightness);
          expect(find.text(warning), findsOneWidget, reason: '$name $brightness');
          expect(tester.takeException(), isNull, reason: '$name $brightness');
        }
      }
    });
  });

  group('the days left in the trial', () {
    test('are the remaining time rounded up', () {
      final now = DateTime.utc(2026, 12, 23, 9);
      int left(Duration duration) => trialDaysLeft(now.add(duration), now);
      expect(left(const Duration(minutes: 1)), 1, reason: 'An end later today counts as a day');
      expect(left(const Duration(days: 1)), 1);
      expect(left(const Duration(days: 1, seconds: 1)), 2);
      expect(left(const Duration(days: 13, hours: 23)), 14);
      expect(left(Duration.zero), 0);
      expect(left(const Duration(days: -2)), 0);
    });

    test('take the Arabic form of their number', () {
      final strings = lookupStrings(const Locale('ar'));
      expect([for (final days in [1, 2, 3, 10, 11, 30]) trialDaysText(strings, days)], [
        oneDay,
        twoDays,
        'متبقٍّ 3 أيام من الفترة التجريبية',
        'متبقٍّ 10 أيام من الفترة التجريبية',
        'متبقٍّ 11 يومًا من الفترة التجريبية',
        'متبقٍّ 30 يومًا من الفترة التجريبية',
      ]);
    });

    test('are counted for a running trial only', () {
      DateTime? endOf(String status, {String? enforcement, String? endsAt = '2026-12-30T09:00:00Z'}) => ClinicLicense.of({
            'license': {'status': status, 'enforcement': ?enforcement, 'endsAt': ?endsAt},
          }).trialEndsAt;
      expect(endOf('TRIAL'), DateTime.utc(2026, 12, 30, 9));
      expect(endOf('ACTIVE'), isNull);
      expect(endOf('EXPIRED', enforcement: 'READ_ONLY'), isNull);
      expect(endOf('TRIAL', enforcement: 'BLOCK'), isNull);
      expect(endOf('TRIAL', endsAt: null), isNull);
      expect(ClinicLicense.of(const {}).trialEndsAt, isNull, reason: 'A server older than D81 sends no licence');
      expect(const ClinicLicense('TRIAL', null).trialEndsAt, isNull);
    });

    testWidgets('show while the end is ahead, and ask to contact the provider from three days on', (tester) async {
      final now = DateTime.utc(2026, 12, 23, 9);
      Future<void> line(Duration? left) => show(tester, Scaffold(body: TrialDaysLeft(
          ApiClinicStore(server(), {'name': 'عيادة', 'timezone': 'Asia/Damascus'})
            ..trialEndsAt = left == null ? null : now.add(left),
          now: now)));

      await line(const Duration(days: 4));
      expect(find.text('متبقٍّ 4 أيام من الفترة التجريبية'), findsOneWidget);
      expect(find.text(contact), findsNothing);
      await line(const Duration(days: 3));
      expect(find.text('متبقٍّ 3 أيام من الفترة التجريبية'), findsOneWidget);
      expect(find.text(contact), findsOneWidget);
      await line(const Duration(hours: 2));
      expect(find.text(oneDay), findsOneWidget);
      expect(find.text(contact), findsOneWidget);

      for (final left in [null, Duration.zero, const Duration(days: -1)]) {
        await line(left);
        expect(find.textContaining('الفترة التجريبية'), findsNothing, reason: '$left');
        expect(find.text(contact), findsNothing);
      }
      await show(tester, Scaffold(body: TrialDaysLeft(DemoClinicStore(day), now: now)));
      expect(find.textContaining('الفترة التجريبية'), findsNothing, reason: 'The demo has no licence');
    });

    testWidgets('go from the sign-in answer to the home and account pages, at 360 px in both themes', (tester) async {
      isBetaBuild = true;
      await setSize(tester, const Size(360, 640));
      // A day and a half from the device's clock: two days.
      final endsAt = DateTime.now().toUtc().add(const Duration(days: 1, hours: 12)).toIso8601String();
      for (final brightness in Brightness.values) {
        await show(tester, SessionGate(api: server({'status': 'TRIAL', 'endsAt': endsAt}),
            builder: (store, signOut) => AppShell(store: store, now: store.now, signOut: signOut)), brightness: brightness);
        expect(find.text(twoDays), findsOneWidget);
        expect(find.text(contact), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$brightness home');

        await tester.tap(find.byType(AccountButton));
        await tester.pumpAndSettle();
        expect(find.byType(AccountPage), findsOneWidget);
        expect(find.text(twoDays), findsOneWidget);
        expect(find.text(contact), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$brightness account');
      }
    });
  });
}
