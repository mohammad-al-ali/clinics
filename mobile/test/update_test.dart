import 'dart:async';
import 'dart:convert';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/floating.dart' show PillButton;
import 'package:clinics_mobile/l10n/strings.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/session_gate.dart';
import 'package:clinics_mobile/theme.dart' show appearance, clinicsTheme;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const apiHost = 'example.test';
final origin = Uri.parse('https://$apiHost/');
final uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

/// The policy document of openapi.yaml (UpdatePolicyDecision), with every field present.
Map<String, Object?> policyJson({String state = 'CURRENT', String? reason, int minBuild = 0, String? mandatoryFrom,
  Object? latest = 'default', Map<String, Object?>? maintenance}) => {
  'serverTime': '2026-12-20T12:00:00Z', 'state': state, 'reason': reason, 'minBuild': minBuild,
  'mandatoryFrom': mandatoryFrom,
  'latest': latest == 'default' ? offerJson() : latest,
  'maintenance': maintenance,
};

Map<String, Object?> offerJson([Map<String, Object?> extra = const {}]) => {
  'build': 20, 'versionName': '0.2.0', 'notesAr': 'ميزة جديدة', 'sha256': 'a' * 64, 'sizeBytes': 22 * 1024 * 1024,
  'apkUrl': 'https://$apiHost/releases/clinics.apk', ...extra,
};

UpdatePolicy parsed([Map<String, Object?>? json]) => UpdatePolicy.parse(json ?? policyJson(), apiHost: apiHost)!;

UpdatePolicy optional({String? from}) => parsed(policyJson(state: 'OPTIONAL', mandatoryFrom: from));
UpdatePolicy mandatory([String reason = 'BELOW_MINIMUM']) => parsed(policyJson(state: 'MANDATORY', reason: reason, minBuild: 18));

Map<String, Object?> maintenanceWindow({String message = 'نحدّث الخادم الآن. تعود الخدمة قريبًا.', String until = '2026-12-20T14:30:00Z'}) =>
    {'message': message, 'until': until};

class FakeSource implements UpdateSource {
  FakeSource(this.result);
  Object? result;
  int calls = 0;

  @override
  Future<UpdatePolicy?> fetch(int build) async {
    calls++;
    if (result is Exception) throw result! as Exception;
    return result as UpdatePolicy?;
  }
}

/// A stand-in server: the policy route, a session, and one route that can answer 426 or 503 like the real filter.
class Server {
  Map<String, Object?> policy = policyJson();
  int policyStatus = 200;
  Object? policyBody;
  Map<String, Object?>? maintenance;
  Map<String, Object?>? refusal;
  final requests = <http.Request>[];

  http.Response json(Object body, [int status = 200, Map<String, String> headers = const {}]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status,
          headers: {'content-type': 'application/json', ...headers});

  Future<http.Response> answer(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    if (path == '/api/app/policy') {
      if (policyStatus != 200) return http.Response('', policyStatus);
      return json(policyBody ?? {...policy, 'maintenance': maintenance});
    }
    if (maintenance != null) {
      return json({'status': 503, 'code': 'MAINTENANCE', 'maintenance': maintenance}, 503, {'retry-after': '600'});
    }
    if (refusal != null) {
      return json({'type': 'about:blank', 'status': 426, 'code': 'UPGRADE_REQUIRED', 'policy': refusal}, 426);
    }
    return switch (path) {
      '/api/auth/csrf' => json({'token': 't', 'headerName': 'X-CSRF-TOKEN'}),
      '/api/auth/me' => json({'id': 'c1', 'name': 'عيادة الاختبار', 'timezone': 'Asia/Damascus', 'role': 'DOCTOR',
        'accountName': 'طبيب', 'permissions': <String>[]}),
      '/api/patients' => json({'ok': true}),
      _ => http.Response('', 404),
    };
  }

  MockClient get client => MockClient(answer);
  HttpUpdateSource source({Duration timeout = const Duration(seconds: 8), ClientIdentity? identity}) =>
      HttpUpdateSource(origin: origin, client: client, identity: identity, timeout: timeout);
}

ClientIdentity identityFor(int build, {Map<String, String?>? store, Future<void> Function(String)? write}) {
  final kept = store ?? <String, String?>{};
  return ClientIdentity(build: build, installId: InstallId(
      read: () async => kept['id'], write: write ?? (id) async => kept['id'] = id));
}

void main() {
  group('the policy document', () {
    test('every state and reason is read, and latest comes with it', () {
      final current = parsed(policyJson());
      expect((current.state, current.reason, current.latest?.build), (UpdateState.current, null, 20));
      final cases = {'BELOW_MINIMUM': UpdateReason.belowMinimum, 'BUILD_REVOKED': UpdateReason.buildRevoked,
        'MANDATORY_RELEASE': UpdateReason.mandatoryRelease};
      for (final entry in cases.entries) {
        final policy = mandatory(entry.key);
        expect((policy.state, policy.reason), (UpdateState.mandatory, entry.value));
        expect(policy.latest?.versionName, '0.2.0');
        expect(policy.latest?.sha256, 'a' * 64, reason: 'kept for the installer of a later stage');
        expect(policy.latest?.sizeBytes, 22 * 1024 * 1024);
      }
      final announced = parsed(policyJson(state: 'OPTIONAL', mandatoryFrom: '2026-12-28T12:00:00Z'));
      expect(announced.mandatoryFrom, DateTime.utc(2026, 12, 28, 12));
      expect(parsed(policyJson(state: 'OPTIONAL', reason: 'BELOW_MINIMUM')).reason, UpdateReason.belowMinimum,
          reason: 'a flagged build with nowhere to move to is not mandatory');
      expect(parsed(policyJson(maintenance: maintenanceWindow())).maintenance?.message, 'نحدّث الخادم الآن. تعود الخدمة قريبًا.');
    });

    test('garbage is not a policy', () {
      for (final bad in <Object?>[null, 'x', 5, <Object?>[], <String, Object?>{}, {'state': 'SOMETIMES'}, {'state': 3}]) {
        expect(UpdatePolicy.parse(bad), isNull, reason: '$bad');
      }
    });

    test('a download link is trusted only on https, without credentials, on the API host, github.com or a listed host', () {
      bool trusted(String link, {Set<String>? hosts}) =>
          UpdatePolicy.parse(policyJson(state: 'OPTIONAL', latest: offerJson({'apkUrl': link})), apiHost: apiHost, hosts: hosts)
              ?.latest != null;
      expect(trusted('https://example.test/a.apk'), isTrue);
      expect(trusted('https://EXAMPLE.test/a.apk'), isTrue, reason: 'host names ignore case');
      expect(trusted('https://github.com/owner/repo/releases/download/v1/a.apk'), isTrue);
      expect(trusted('http://example.test/a.apk'), isFalse);
      expect(trusted('http://github.com/a.apk'), isFalse);
      expect(trusted('https://evil.test/a.apk'), isFalse);
      expect(trusted('https://github.com.evil.test/a.apk'), isFalse);
      expect(trusted('https://github.com@evil.test/a.apk'), isFalse);
      expect(trusted('https://user:pass@github.com/a.apk'), isFalse);
      expect(trusted('https://github.com:8443/a.apk'), isFalse);
      expect(trusted('ftp://github.com/a.apk'), isFalse);
      expect(trusted('/relative/a.apk'), isFalse);
      expect(trusted('javascript:alert(1)'), isFalse);
      expect(trusted('https://cdn.example.org/a.apk', hosts: trustedUpdateHosts('cdn.example.org, Other.example')), isTrue,
          reason: 'a host from CLINICS_UPDATE_HOSTS');
      expect(trusted('https://cdn.example.org/a.apk', hosts: trustedUpdateHosts('')), isFalse);
    });
  });

  group('the service', () {
    Future<UpdateService> checked(UpdatePolicy? found, {int build = 15}) async {
      final service = UpdateService(source: FakeSource(found), build: build);
      await service.check();
      return service;
    }

    test('current, optional and mandatory', () async {
      expect((await checked(parsed())).status, UpdateStatus.current);
      final soft = await checked(optional());
      expect((soft.status, soft.offerOptional, soft.blocking, soft.offer?.versionName), (UpdateStatus.optional, true, false, '0.2.0'));
      final hard = await checked(mandatory('MANDATORY_RELEASE'));
      expect((hard.status, hard.blocking, hard.reason), (UpdateStatus.mandatory, true, UpdateReason.mandatoryRelease));
    });

    test('an offer with a link the app may not open is ignored, as if there were no update', () async {
      final hostile = parsed(policyJson(state: 'MANDATORY', reason: 'BELOW_MINIMUM',
          latest: offerJson({'apkUrl': 'https://evil.test/clinics.apk'})));
      expect(hostile.latest, isNull);
      final service = await checked(hostile);
      expect((service.status, service.blocking, service.offer), (UpdateStatus.current, false, null));
      final opened = <Uri>[];
      expect(await UpdateService(source: FakeSource(hostile), build: 15, open: (url) async { opened.add(url); return true; }).install(),
          isFalse);
      expect(opened, isEmpty);
    });

    test('a failed or unreadable check never blocks, and never lifts a block either', () async {
      final offline = FakeSource(TimeoutException('slow'));
      final service = UpdateService(source: offline, build: 5);
      await service.check();
      expect((service.status, service.failed, service.blocking), (UpdateStatus.unknown, true, false));

      final unreadable = UpdateService(source: FakeSource(null), build: 5);
      await unreadable.check();
      expect((unreadable.failed, unreadable.blocking), (true, false));

      final source = FakeSource(mandatory());
      final blocked = UpdateService(source: source, build: 5);
      await blocked.check();
      source.result = null;
      await blocked.check();
      expect((blocked.blocking, blocked.failed), (true, true), reason: 'a server that cannot be read says nothing new');
    });

    test('a mandatory status clears after a later check says the build is fine', () async {
      final source = FakeSource(mandatory());
      final service = UpdateService(source: source, build: 15);
      await service.check();
      expect(service.blocking, isTrue);
      source.result = optional();
      await service.check();
      expect((service.blocking, service.status), (false, UpdateStatus.optional));
      source.result = parsed();
      await service.check();
      expect((service.status, service.offer), (UpdateStatus.current, null));
    });

    test('a build that reports no number never checks, never blocks, and is told only of maintenance', () async {
      final source = FakeSource(mandatory());
      final local = UpdateService(source: source, build: 0);
      await local.check();
      local.refuse(mandatory());
      expect((source.calls, local.blocking, local.status), (0, false, UpdateStatus.unknown));
      expect(local.active, isFalse);

      local.startMaintenance(const MaintenanceNotice(message: 'صيانة'));
      expect(local.showMaintenance, isTrue);
      source.result = parsed(policyJson(state: 'MANDATORY', reason: 'BELOW_MINIMUM'));
      await local.retryMaintenance();
      expect(source.calls, 1, reason: 'a retry during maintenance asks');
      expect((local.blocking, local.maintenance), (false, null), reason: 'build 0 is below every minimum, and is still not blocked');
    });
  });

  group('the check on the wire', () {
    test('asks for this build and install, with the headers, and reads the answer', () async {
      final server = Server()..policy = policyJson(state: 'OPTIONAL');
      final source = server.source(identity: identityFor(15));
      final found = await source.fetch(15);
      expect(found?.state, UpdateState.optional);
      final request = server.requests.single;
      expect(request.method, 'GET');
      expect(request.url.path, '/api/app/policy');
      expect(request.url.queryParameters['app'], 'doctor');
      expect(request.url.queryParameters['build'], '15');
      expect(request.url.queryParameters['installId'], matches(uuid));
      expect(request.headers['X-Clinics-Build'], '15');
      expect(request.headers['X-Clinics-App'], 'DOCTOR');
      expect(request.headers['X-Clinics-Install'], request.url.queryParameters['installId']);
    });

    test('a timeout, a 500, a 429, a missing page or garbage is a failed check that blocks nobody', () async {
      Future<void> expectFailed(Server server, {Duration timeout = const Duration(seconds: 8)}) async {
        final service = UpdateService(source: server.source(timeout: timeout, identity: identityFor(15)), build: 15);
        await service.check();
        expect((service.failed, service.blocking, service.status), (true, false, UpdateStatus.unknown));
      }
      await expectFailed(Server()..policyStatus = 500);
      await expectFailed(Server()..policyStatus = 429);
      await expectFailed(Server()..policyStatus = 404);
      await expectFailed(Server()..policyBody = 'garbage');
      await expectFailed(Server()..policyBody = <Object?>[]);
      await expectFailed(Server()..policyBody = {'state': 'MAYBE'});

      final html = UpdateService(source: HttpUpdateSource(origin: origin, identity: identityFor(15),
          client: MockClient((_) async => http.Response('<html>', 200))), build: 15);
      await html.check();
      expect((html.failed, html.blocking), (true, false));

      final hanging = Completer<http.Response>();
      final slow = UpdateService(source: HttpUpdateSource(origin: origin, identity: identityFor(15),
          timeout: const Duration(milliseconds: 30), client: MockClient((_) => hanging.future)), build: 15);
      await slow.check();
      expect((slow.failed, slow.blocking), (true, false));

      final nowhere = UpdateService(source: HttpUpdateSource(origin: null, client: MockClient((_) async => http.Response('', 200))), build: 15);
      await nowhere.check();
      expect((nowhere.failed, nowhere.blocking), (true, false), reason: 'a build with no server address has nothing to ask');
    });
  });

  group('the headers on api requests', () {
    test('every request carries build, app and install; the install id is stable across requests and restarts', () async {
      final kept = <String, String?>{};
      final server = Server();
      final first = ClinicApi(client: server.client, origin: origin, identity: identityFor(57, store: kept));
      await first.current();
      await first.request('POST', '/api/patients', body: {});
      expect(server.requests.map((r) => r.url.path), ['/api/auth/me', '/api/auth/csrf', '/api/patients']);
      for (final request in server.requests) {
        expect(request.headers['X-Clinics-Build'], '57', reason: request.url.path);
        expect(request.headers['X-Clinics-App'], 'DOCTOR', reason: request.url.path);
        expect(request.headers['X-Clinics-Install'], matches(uuid), reason: request.url.path);
      }
      final id = server.requests.first.headers['X-Clinics-Install'];
      expect(server.requests.map((r) => r.headers['X-Clinics-Install']).toSet(), {id});

      // The app restarts: a new store object over the same file finds the same id.
      server.requests.clear();
      final second = ClinicApi(client: server.client, origin: origin, identity: identityFor(58, store: kept));
      await second.current();
      expect(server.requests.single.headers['X-Clinics-Install'], id);
      expect(server.requests.single.headers['X-Clinics-Build'], '58');

      // Another phone has another id.
      server.requests.clear();
      await ClinicApi(client: server.client, origin: origin, identity: identityFor(57)).current();
      expect(server.requests.single.headers['X-Clinics-Install'], isNot(id));
    });

    test('an id that cannot be kept lasts for the run, and a damaged one is replaced', () async {
      final unwritable = identityFor(57, write: (_) async => throw const FormatException('disk full'));
      final one = (await unwritable.headers())['X-Clinics-Install'];
      expect((await unwritable.headers())['X-Clinics-Install'], one);
      expect(one, matches(uuid));

      final damaged = identityFor(57, store: {'id': 'not-a-uuid'});
      expect((await damaged.headers())['X-Clinics-Install'], matches(uuid));
    });

    test('the web and a local build (build 0) send no build header and are never checked', () async {
      expect(reportedBuild, 0, reason: 'tests run as a local build');
      expect(ClientIdentity.device, isNull);
      final server = Server();
      final api = ClinicApi(client: server.client, origin: origin);
      await api.current();
      await api.request('POST', '/api/patients', body: {});
      for (final request in server.requests) {
        expect(request.headers.keys.where((name) => name.toLowerCase().startsWith('x-clinics')), isEmpty,
            reason: request.url.path);
      }
      final service = UpdateService(source: HttpUpdateSource(origin: origin, client: server.client));
      await service.check();
      expect(server.requests.where((r) => r.url.path == '/api/app/policy'), isEmpty);
    });

    test('a 426 hands over its policy, a 503 its window, and other failures neither', () async {
      final server = Server();
      final api = ClinicApi(client: server.client, origin: origin, identity: identityFor(15));
      final policies = <UpdatePolicy?>[];
      final windows = <MaintenanceNotice>[];
      api..onUpgrade = policies.add..onMaintenance = windows.add;

      server.refusal = policyJson(state: 'MANDATORY', reason: 'BELOW_MINIMUM');
      await expectLater(api.current(), throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'UPGRADE_REQUIRED')));
      expect(policies.single?.state, UpdateState.mandatory);
      expect(policies.single?.latest?.versionName, '0.2.0');

      server.refusal = {'state': 'garbage'};
      await expectLater(api.current(), throwsA(isA<ApiFailure>()));
      expect(policies.length, 2);
      expect(policies.last, isNull, reason: 'still reported, so the screen can block');

      server.refusal = null;
      server.maintenance = maintenanceWindow();
      await expectLater(api.current(), throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'MAINTENANCE')));
      expect(windows.single.message, 'نحدّث الخادم الآن. تعود الخدمة قريبًا.');
      expect(windows.single.until, DateTime.utc(2026, 12, 20, 14, 30));

      final proxy = ClinicApi(client: MockClient((_) async => http.Response('<html>down</html>', 503)), origin: origin)
        ..onUpgrade = policies.add..onMaintenance = windows.add;
      await expectLater(proxy.current(), throwsA(isA<ApiFailure>()));
      expect((policies.length, windows.length), (2, 1), reason: 'a proxy 503 is not the owner\'s maintenance');
    });
  });

  group('the screens', () {
    Future<void> pumpDemo(WidgetTester tester, UpdateService service) async {
      await tester.pumpWidget(ClinicsApp(now: () => DateTime(2026, 11, 6), store: DemoClinicStore(DateTime(2026, 11, 6)),
          updates: service));
      await tester.pumpAndSettle();
    }

    testWidgets('an optional update shows one card that can be postponed; install opens the APK link', (tester) async {
      final opened = <Uri>[];
      final service = UpdateService(source: FakeSource(optional()), build: 15,
          open: (url) async { opened.add(url); return true; });
      await pumpDemo(tester, service);
      expect(find.text('يتوفر إصدار جديد 0.2.0'), findsOneWidget);
      expect(find.text('ميزة جديدة'), findsOneWidget);
      expect(find.text('الحجم 22.0 ميغابايت'), findsOneWidget);
      expect(find.textContaining('إلزاميًا'), findsNothing);
      expect(find.text('تحديث مطلوب'), findsNothing);
      await tester.tap(find.widgetWithText(PillButton, 'تحديث'));
      expect(opened.single.toString(), 'https://example.test/releases/clinics.apk');
      await tester.tap(find.text('لاحقًا'));
      await tester.pumpAndSettle();
      expect(find.text('يتوفر إصدار جديد 0.2.0'), findsNothing);
      expect(service.status, UpdateStatus.optional, reason: 'postponing hides the card; the entry in المزيد stays');
    });

    testWidgets('an announced mandatory date is written on the card, with the weekday, dd/mm/yyyy and a 12-hour time', (tester) async {
      final from = DateTime.utc(2026, 12, 28, 15, 30);
      await pumpDemo(tester, UpdateService(source: FakeSource(optional(from: from.toIso8601String())), build: 15));
      final note = tester.widget<Text>(find.textContaining('سيصبح هذا التحديث إلزاميًا يوم ')).data!;
      expect(note, contains(fullDate(from.toLocal())));
      expect(note, matches(RegExp(r'الساعة (1[0-2]|[1-9]):[0-5]\d (صباحًا|مساءً)\.$')));
    });

    testWidgets('a mandatory update covers the app, cannot be dismissed, and clears after the fix', (tester) async {
      final opened = <Uri>[];
      final source = FakeSource(mandatory());
      final service = UpdateService(source: source, build: 15, open: (url) async { opened.add(url); return true; });
      await pumpDemo(tester, service);
      expect(find.text('تحديث مطلوب'), findsOneWidget);
      expect(find.textContaining('0.2.0'), findsOneWidget);
      expect(find.text('لاحقًا'), findsNothing);
      await tester.tap(find.widgetWithText(PillButton, 'تحديث الآن'));
      expect(opened.single.host, apiHost);
      expect(find.textContaining('المتصفح'), findsOneWidget, reason: 'it says the link opens in the browser');

      source.result = parsed();
      await tester.tap(find.text('ثبّتُّ التحديث، تحقق مجددًا'));
      await tester.pumpAndSettle();
      expect(find.text('تحديث مطلوب'), findsNothing);
      expect(find.text('المريض التالي'), findsOneWidget);
    });

    testWidgets('a mandatory screen is checked again every time the app returns to the foreground', (tester) async {
      final source = FakeSource(mandatory());
      await pumpDemo(tester, UpdateService(source: source, build: 15));
      expect(find.text('تحديث مطلوب'), findsOneWidget);
      final before = source.calls;
      source.result = parsed();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(source.calls, before + 1);
      expect(find.text('تحديث مطلوب'), findsNothing);
    });

    testWidgets('a failed check shows nothing, and the app stays usable', (tester) async {
      await pumpDemo(tester, UpdateService(source: FakeSource(TimeoutException('slow')), build: 15));
      expect(find.text('تحديث مطلوب'), findsNothing);
      expect(find.textContaining('يتوفر إصدار جديد'), findsNothing);
      expect(find.text('المريض التالي'), findsOneWidget);
    });

    testWidgets('a 426 in the middle of a session shows the update screen, which clears after the fix', (tester) async {
      final server = Server();
      final opened = <Uri>[];
      final service = UpdateService(source: server.source(identity: identityFor(15)), build: 15,
          open: (url) async { opened.add(url); return true; });
      final api = ClinicApi(client: server.client, origin: origin, identity: identityFor(15));
      await _openSession(tester, service, api);
      expect(find.text('داخل التطبيق'), findsOneWidget);

      server.refusal = policyJson(state: 'MANDATORY', reason: 'MANDATORY_RELEASE');
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('تحديث مطلوب'), findsOneWidget);
      expect(find.textContaining('0.2.0'), findsOneWidget);
      await tester.tap(find.widgetWithText(PillButton, 'تحديث الآن'));
      expect(opened.single.path, '/releases/clinics.apk');

      // The owner lifts the requirement. The screen leaves when a check reads that, not before.
      server.refusal = null;
      await tester.tap(find.text('ثبّتُّ التحديث، تحقق مجددًا'));
      await tester.pumpAndSettle();
      expect(find.text('تحديث مطلوب'), findsNothing);
      expect(find.text('داخل التطبيق'), findsOneWidget);
    });

    testWidgets('a 503 shows a calm maintenance screen with the message and end time; a retry clears it only when it is over', (tester) async {
      final server = Server();
      final service = UpdateService(source: server.source(identity: identityFor(15)), build: 15);
      final api = ClinicApi(client: server.client, origin: origin, identity: identityFor(15));
      await _openSession(tester, service, api);

      server.maintenance = maintenanceWindow();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('الخدمة في صيانة مؤقتة'), findsOneWidget);
      expect(find.text('نحدّث الخادم الآن. تعود الخدمة قريبًا.'), findsOneWidget);
      expect(find.textContaining('تنتهي الصيانة نحو'), findsOneWidget);
      expect(find.text('تحديث مطلوب'), findsNothing);

      await tester.tap(find.widgetWithText(PillButton, 'إعادة المحاولة').last);
      await tester.pumpAndSettle();
      expect(find.text('ما زالت الصيانة مستمرة.'), findsOneWidget);
      expect(find.text('الخدمة في صيانة مؤقتة'), findsOneWidget);

      server.maintenance = null;
      await tester.tap(find.widgetWithText(PillButton, 'إعادة المحاولة').last);
      await tester.pumpAndSettle();
      expect(find.text('الخدمة في صيانة مؤقتة'), findsNothing);
      expect(find.text('داخل التطبيق'), findsOneWidget);
    });

    testWidgets('maintenance at start: the sign-in check is repeated by itself once the window is over', (tester) async {
      final server = Server()..maintenance = maintenanceWindow();
      final service = UpdateService(source: server.source(identity: identityFor(15)), build: 15);
      final api = ClinicApi(client: server.client, origin: origin, identity: identityFor(15));
      await _openSession(tester, service, api);
      expect(find.text('الخدمة في صيانة مؤقتة'), findsOneWidget);
      expect(find.text('داخل التطبيق'), findsNothing);

      server.maintenance = null;
      await tester.tap(find.widgetWithText(PillButton, 'إعادة المحاولة').last);
      await tester.pumpAndSettle();
      expect(find.text('الخدمة في صيانة مؤقتة'), findsNothing);
      expect(find.text('داخل التطبيق'), findsOneWidget);
    });

    testWidgets('a local or web build is told of maintenance but never of updates', (tester) async {
      final server = Server()..policy = policyJson(state: 'MANDATORY', reason: 'BELOW_MINIMUM');
      final service = UpdateService(source: server.source(), build: 0);
      final api = ClinicApi(client: server.client, origin: origin);
      await _openSession(tester, service, api);
      expect(find.text('داخل التطبيق'), findsOneWidget);
      expect(find.text('تحديث مطلوب'), findsNothing);
      expect(server.requests.where((r) => r.url.path == '/api/app/policy'), isEmpty);

      server.maintenance = maintenanceWindow();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('الخدمة في صيانة مؤقتة'), findsOneWidget);
    });

    testWidgets('the update card and the covering screens fit phone, tablet and desktop in both themes', (tester) async {
      addTearDown(() => appearance.mode = ThemeMode.system);
      final long = 'صيانة مجدولة لتحسين سرعة الخادم ونقل البيانات إلى جهاز جديد. لن تضيع أي بيانات، وستعود الخدمة بعد انتهاء العمل. '
          'نعتذر عن الإزعاج.';
      final cases = <(String, UpdatePolicy, String)>[
        ('optional', optional(from: '2026-12-28T12:00:00Z'), 'يتوفر إصدار جديد'),
        ('mandatory', mandatory(), 'تحديث مطلوب'),
        ('maintenance', parsed(policyJson(maintenance: maintenanceWindow(message: long))), 'الخدمة في صيانة مؤقتة'),
      ];
      for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
        appearance.mode = mode;
        for (final size in const [Size(320, 568), Size(768, 1024), Size(1280, 720)]) {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          for (final (name, policy, text) in cases) {
            await tester.pumpWidget(ClinicsApp(key: ValueKey((size, mode, name)), now: () => DateTime(2026, 11, 6),
                store: DemoClinicStore(DateTime(2026, 11, 6)), updates: UpdateService(source: FakeSource(policy), build: 15)));
            await tester.pumpAndSettle();
            expect(find.textContaining(text), findsOneWidget, reason: '$size $mode $name');
            expect(tester.takeException(), isNull, reason: '$size $mode $name');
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
  });
}

/// The connected app in miniature: the update gate above a session gate, as in ClinicsApp.
Future<void> _openSession(WidgetTester tester, UpdateService service, ClinicApi api) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 1400);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
    theme: clinicsTheme(Brightness.light),
    builder: (context, child) => UpdateGate(service: service, child: child!),
    home: SessionGate(api: api, builder: (store, signOut) => Scaffold(body: Column(children: [
      const Text('داخل التطبيق'),
      TextButton(onPressed: () => api.request('POST', '/api/patients', body: {}).catchError((_) => null),
          child: const Text('حفظ')),
    ]))),
  ));
  await tester.pumpAndSettle();
}
