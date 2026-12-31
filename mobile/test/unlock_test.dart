import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/device_lock.dart';
import 'package:clinics_mobile/l10n/strings.dart';
import 'package:clinics_mobile/local/phone_copy.dart';
import 'package:clinics_mobile/local/synced_store.dart';
import 'package:clinics_mobile/session_gate.dart';
import 'package:clinics_mobile/theme.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';

import 'offline_support.dart';

/// One phone: its file and its vault stay when the app is closed and opened again.
class _Phone {
  _Phone({this.minutes = 15}) {
    addTearDown(() => _file?.close());
  }

  final int minutes;
  final vault = FakeVault();
  Database? _file;
  DateTime now = DateTime.now();
  ApiClinicStore? store;
  VoidCallback? signOut;

  Future<void> open(WidgetTester tester, FakeServer server) async {
    store = null;
    final phone = PhoneCopy(now: () => now,
        openFile: (_) async => NativeDatabase.opened(_file ??= sqlite3.openInMemory(), closeUnderlyingOnClose: false),
        deleteFile: () async { _file?.close(); _file = null; });
    final lock = DeviceLock(() async => '{"minutes": $minutes}', (_) async {})..phone = phone;
    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(),
      locale: const Locale('ar'),
      supportedLocales: Strings.supportedLocales,
      localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
      theme: clinicsTheme(Brightness.light),
      home: SessionGate(api: ClinicApi(client: server.api.client, origin: server.api.origin), lock: lock,
          builder: (store, signOut) {
        this.store = store;
        this.signOut = signOut;
        return const Scaffold(body: Text('داخل التطبيق'));
      }),
    ));
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  }
}

/// The app waits for real work, the database, as well as for its own animations.
Future<void> settle(WidgetTester tester) async {
  for (var turn = 0; turn < 12; turn++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pump();
  await tester.tap(find.text(text));
  await settle(tester);
}

Future<void> _signIn(WidgetTester tester, String pin) async {
  await tester.enterText(find.byKey(const ValueKey('auth-identifier')), '0944000000');
  await tester.enterText(find.byKey(const ValueKey('auth-pin')), pin);
  await _tap(tester, 'دخول');
}

Future<void> _unlock(WidgetTester tester, String pin) async {
  await tester.enterText(find.byKey(const ValueKey('unlock-pin')), pin);
  await _tap(tester, 'دخول');
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  const inside = 'داخل التطبيق';

  Future<(_Phone, FakeServer)> used(WidgetTester tester, {bool finger = false}) async {
    final phone = _Phone();
    final server = FakeServer();
    await phone.open(tester, server);
    await _signIn(tester, server.pin);
    await _tap(tester, finger ? 'تفعيل البصمة' : 'ليس الآن');
    expect(find.text(inside), findsOneWidget);
    await phone.close(tester);
    phone.vault.held = null;
    server.signedIn = false;
    return (phone, server);
  }

  testWidgets('the first sign-in copies the clinic and offers the fingerprint once', (tester) async {
    final phone = _Phone();
    final server = FakeServer();
    await phone.open(tester, server);
    await _signIn(tester, server.pin);
    expect(find.text('أهلًا د. سامر التجريبي'), findsOneWidget);
    expect(find.text('افتح التطبيق ببصمتك'), findsOneWidget);
    expect(find.text('بيانات عيادتك جاهزة للعمل دون إنترنت'), findsOneWidget);
    await _tap(tester, 'ليس الآن');
    expect(find.text(inside), findsOneWidget);
    expect(phone.store, isA<SyncedClinicStore>());
    expect(phone.vault.biometric, isFalse);
    await phone.close(tester);
  });

  testWidgets('without a connection the PIN opens the copy, and signs in when it returns', (tester) async {
    final (phone, server) = await used(tester);
    server.down = true;
    await phone.open(tester, server);
    expect(find.text('د. سامر التجريبي'), findsOneWidget);
    await _unlock(tester, '11112222');
    expect(find.text('الرمز غير صحيح. حاول مجددًا.'), findsOneWidget);
    expect(find.textContaining('بعد 10 محاولات خاطئة'), findsOneWidget);
    await _unlock(tester, server.pin);
    expect(find.text(inside), findsOneWidget);
    expect(readingCopy.value, isNotNull);

    server.down = false;
    await tester.runAsync(() => (phone.store! as SyncedClinicStore).sync());
    await settle(tester);
    expect(server.signedIn, isTrue);
    expect(readingCopy.value, isNull);
    expect(find.text(inside), findsOneWidget);
    await phone.close(tester);
  });

  testWidgets('after three wrong PINs the screen counts down', (tester) async {
    final (phone, server) = await used(tester);
    server.down = true;
    await phone.open(tester, server);
    for (var turn = 0; turn < 3; turn++) {
      await _unlock(tester, '11112222');
    }
    expect(find.text('الرمز غير صحيح. حاول مجددًا بعد 30 ثانية.'), findsOneWidget);
    expect(find.textContaining('الدخول بعد 0:'), findsOneWidget);
    await phone.close(tester);
  });

  testWidgets('a PIN the server no longer takes erases the copy it opens', (tester) async {
    final (phone, server) = await used(tester);
    final old = server.pin;
    server.pin = '99887766';
    await phone.open(tester, server);
    await _unlock(tester, old);
    expect(find.textContaining('تغيّر رمز هذا الحساب'), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-pin')), findsOneWidget);
    expect(phone.vault.pin, isNull);
    await phone.close(tester);
  });

  testWidgets('the fingerprint opens the app, and an ended session asks for the PIN once', (tester) async {
    final (phone, server) = await used(tester, finger: true);
    server.signedIn = true;
    await phone.open(tester, server);
    expect(find.text(inside), findsOneWidget);
    await phone.close(tester);

    phone.vault..held = null..refuses = 'cancelled';
    await phone.open(tester, server);
    expect(find.text('المس مستشعر البصمة'), findsOneWidget);
    await _tap(tester, 'الدخول بالرمز');
    expect(find.byKey(const ValueKey('unlock-pin')), findsOneWidget);
    await phone.close(tester);

    phone.vault.refuses = null;
    server.signedIn = false;
    await phone.open(tester, server);
    expect(find.text('انتهت الجلسة. اكتب رمزك مرة واحدة للمتابعة.'), findsOneWidget);
    expect(find.text('استخدام البصمة'), findsNothing);
    await _unlock(tester, server.pin);
    expect(find.text(inside), findsOneWidget);
    await phone.close(tester);
  });

  testWidgets('a staff phone unheard of for seven days asks to connect once', (tester) async {
    final phone = _Phone();
    final server = FakeServer(role: 'STAFF', permissions: secretaryKeys);
    await phone.open(tester, server);
    await _signIn(tester, server.pin);
    await _tap(tester, 'ليس الآن');
    await phone.close(tester);
    phone.vault.held = null;
    phone.now = phone.now.add(const Duration(days: 8));
    server.down = true;
    await phone.open(tester, server);
    await _unlock(tester, server.pin);
    expect(find.text('اتصل بالإنترنت للمتابعة'), findsOneWidget);
    expect(find.text(inside), findsNothing);
    server.down = false;
    await _tap(tester, 'إعادة المحاولة');
    expect(find.text(inside), findsOneWidget);
    await phone.close(tester);
  });

  testWidgets('inside the chosen time the app opens without asking, unless it is «every opening»', (tester) async {
    for (final (minutes, asks) in [(60, false), (0, true)]) {
      final phone = _Phone(minutes: minutes);
      final server = FakeServer();
      await phone.open(tester, server);
      await _signIn(tester, server.pin);
      await _tap(tester, 'ليس الآن');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await phone.close(tester);
      await phone.open(tester, server);
      expect(find.text(inside), asks ? findsNothing : findsOneWidget, reason: '$minutes');
      expect(find.byKey(const ValueKey('unlock-pin')), asks ? findsOneWidget : findsNothing, reason: '$minutes');
      await phone.close(tester);
    }
  });

  testWidgets('signing out erases the copy', (tester) async {
    final (phone, server) = await used(tester);
    await phone.open(tester, server);
    await _unlock(tester, server.pin);
    phone.signOut!();
    await settle(tester);
    expect(phone.vault.pin, isNull);
    expect(find.byKey(const ValueKey('auth-pin')), findsOneWidget);
    await phone.close(tester);
  });
}
