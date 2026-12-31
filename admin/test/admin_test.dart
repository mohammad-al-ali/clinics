import 'dart:convert';

import 'package:clinics_admin/api.dart';
import 'package:clinics_admin/device_keys.dart';
import 'package:clinics_admin/legal_drafts.dart';
import 'package:clinics_admin/main.dart';
import 'package:clinics_admin/widgets.dart';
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
  final codes = <Map<String, Object?>>[];
  var steppedUp = false;
  final plans = <Map<String, Object?>>[
    {'id': 'p1', 'name': 'شهري', 'durationDays': 30, 'price': 25, 'currency': 'USD', 'active': true},
  ];
  Map<String, Object?> settings = {'trialDays': 14, 'supportWhatsapp': '+963935200536'};

  /// The current version of each legal document, as `GET /admin/api/legal` answers it.
  final legal = <String, Map<String, Object?>?>{'terms': null, 'privacy': null};

  /// Publishing a legal document then needs the second factor proven just before.
  bool legalNeedsCode = false;

  // The doctors' app builds. 9 clinics, 2 of which never reported a build; every change would reach 5 of them.
  final releases = <Map<String, Object?>>[
    _release(62, '1.5.0', 'STAGED'),
    _release(60, '1.4.0', 'PUBLISHED', rollout: 50),
    _release(57, '1.3.2', 'PUBLISHED', requirement: 'MANDATORY', from: DateTime(2026, 12, 25, 9, 30)),
  ];
  static const adoption = {60: 4, 57: 3};
  Map<String, Object?> policy = {'app': 'DOCTOR', 'minBuild': 0, 'maintenanceActive': false, 'version': 0};

  /// The next change to a release or the policy is refused as out of date, as if another device had changed it.
  bool forceStale = false;
  final trail = <String>[];

  static Map<String, Object?> _release(int build, String name, String status, {int rollout = 100,
    String requirement = 'OPTIONAL', DateTime? from}) => {
    'app': 'DOCTOR', 'build': build, 'versionName': name, 'apkUrl': 'https://downloads.example.test/clinics-$name.apk',
    'sha256': 'ab' * 32, 'sizeBytes': 25165824, 'notesAr': 'تحسينات عامة.', 'status': status, 'requirement': requirement,
    'mandatoryFrom': from?.toUtc().toIso8601String(), 'rolloutPercent': rollout, 'version': 0,
    'publishedAt': status == 'STAGED' ? null : '2026-12-10T10:00:00Z',
  };

  Map<String, Object?> _releaseView(Map<String, Object?> row) => {...row, 'clinics': adoption[row['build']] ?? 0,
    'mandatoryNow': row['status'] == 'PUBLISHED' && row['requirement'] == 'MANDATORY' && row['mandatoryFrom'] == null};

  static const _impact = {'affectedClinics': 5, 'unknownClinics': 2};

  /// `/admin/api/releases...` and `/admin/api/policy/DOCTOR`, with the server's rules: a dry run writes nothing and needs no
  /// code, a guarded change needs one proven just before, and a stale version is 409.
  http.Response _updates(http.Request request, Map<String, Object?> body) {
    final segments = request.url.pathSegments;
    final dryRun = request.url.queryParameters['dryRun'] == 'true';
    trail.add('${request.method} ${request.url.path}${dryRun ? '?dryRun' : ''}');
    if (request.method != 'GET' && forceStale) {
      forceStale = false;
      return _problem(409, 'STALE_VERSION');
    }
    if (segments[2] == 'policy') {
      if (request.method == 'GET') return _json(policy);
      if (body['version'] != policy['version']) return _problem(409, 'STALE_VERSION');
      final wanted = body['minBuild'] as int;
      if (wanted > 60 && wanted != policy['minBuild']) return _problem(409, 'MIN_BUILD_ABOVE_PUBLISHED');
      final proposed = {...policy, 'minBuild': wanted, 'maintenanceMessage': body['maintenanceMessage'],
        'maintenanceUntil': body['maintenanceUntil'], 'maintenanceActive': body['maintenanceUntil'] != null};
      if (dryRun) return _json({'policy': proposed, 'impact': _impact, 'dryRun': true});
      if (!steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
      steppedUp = false;
      policy = {...proposed, 'version': (policy['version'] as int) + 1};
      return _json({'policy': policy, 'impact': _impact, 'dryRun': false});
    }
    if (segments.length == 3) {
      if (request.method == 'GET') {
        return _json({'app': 'DOCTOR', 'totalClinics': 9, 'unknownClinics': 2,
          'releases': [for (final row in releases) _releaseView(row)]});
      }
      if (releases.any((row) => row['build'] == body['build'])) return _problem(409, 'RELEASE_EXISTS');
      releases.insert(0, {..._release(body['build'] as int, body['versionName'] as String, 'STAGED'), ...body});
      return _json(_releaseView(releases.first), 201);
    }
    final row = releases.firstWhere((row) => '${row['build']}' == segments[4]);
    if (body['version'] != null && body['version'] != row['version']) return _problem(409, 'STALE_VERSION');
    final status = row['status'];
    bool guarded = false;
    switch (segments[5]) {
      case 'publish':
        if (status != 'STAGED') return _problem(409, 'INVALID_RELEASE_STATE');
        row['status'] = 'PUBLISHED';
      case 'pause':
        if (status != 'PUBLISHED') return _problem(409, 'INVALID_RELEASE_STATE');
        row['status'] = 'PAUSED';
      case 'resume':
        if (status != 'PAUSED') return _problem(409, 'INVALID_RELEASE_STATE');
        guarded = row['requirement'] == 'MANDATORY';
        if (!dryRun && guarded && !steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
        if (!dryRun) row['status'] = 'PUBLISHED';
      case 'revoke':
        if ((body['reason'] as String? ?? '').trim().isEmpty) return _problem(400, 'VALIDATION_FAILED');
        guarded = true;
        if (!dryRun && !steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
        if (!dryRun) {
          row['status'] = 'REVOKED';
          row['revokeReason'] = body['reason'];
        }
      case 'requirement':
        guarded = row['requirement'] == 'MANDATORY' || body['requirement'] == 'MANDATORY';
        if (!dryRun && guarded && !steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
        if (!dryRun) {
          row['requirement'] = body['requirement'];
          row['mandatoryFrom'] = body['mandatoryFrom'];
          row['rolloutPercent'] = body['rolloutPercent'] ?? row['rolloutPercent'];
        }
      default:
        return _problem(404, 'NOT_FOUND');
    }
    if (!dryRun) {
      if (guarded) steppedUp = false;
      row['version'] = (row['version'] as int) + 1;
    }
    return _json({'release': _releaseView(row), 'impact': _impact, 'dryRun': dryRun});
  }

  /// These tests are about the clinics' screens: the phone has no fingerprint, and no platform channel is touched.
  late final api = AdminApi(client: MockClient(_answer), origin: Uri.parse('https://server.example.test/'),
      keys: DemoDeviceKeys(available: false));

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
  ], 'payments': payments, 'codes': codes};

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
    if (path.startsWith('/admin/api/releases') || path.startsWith('/admin/api/policy/')) return _updates(request, body);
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
      case ('POST', '/admin/api/clinics'):
        return _json(_details, 201);
      case ('GET', '/admin/api/clinics/c1'):
        return _json(_details);
      case ('GET', '/admin/api/plans'):
        return _json(plans);
      case ('POST', '/admin/api/plans'):
        plans.add({'id': 'p${plans.length + 1}', ...body, 'price': num.parse(body['price'] as String)});
        return _json(plans.last, 201);
      case ('POST', '/admin/api/clinics/c1/activation-codes'):
        codes.add({'id': 'k${codes.length + 1}', 'hint': 'JKLM', 'planName': 'شهري', 'amount': 25, 'currency': 'USD',
          'createdAt': '2026-12-20T10:00:00Z', 'expiresAt': '2026-12-27T10:00:00Z'});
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
      case ('POST', '/admin/api/auth/step-up'):
        if (body['code'] != '123456') return _problem(401, 'INVALID_CODE');
        steppedUp = true;
        return http.Response('', 204);
      case ('PUT', '/admin/api/clinics/c1/doctor-pin'):
        if (!steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
        steppedUp = false;
        return http.Response('', 204);
      case ('POST', '/admin/api/clinics/c1/extension'):
        stored = {...stored, 'trialEndsAt': soon.add(Duration(days: body['days'] as int)).toIso8601String()};
        return _json(_details);
      case ('DELETE', '/admin/api/clinics/c1/activation-codes/k1'):
        codes.clear();
        return http.Response('', 204);
      case ('POST', '/admin/api/payments/pay1/void'):
        payments.first..['voidedAt'] = '2026-12-20T11:00:00Z'..['voidReason'] = body['reason'];
        return _json(payments.first);
      case ('GET', '/admin/api/payments'):
        return _json([for (final payment in payments) {'payment': payment, 'clinicName': 'عيادة الشام'}]);
      case ('POST', '/admin/api/auth/password'):
        if (!steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
        if (body['currentPassword'] != 'right-password') return _problem(400, 'INVALID_CURRENT_PASSWORD');
        tokenEnded = true;
        return http.Response('', 204);
      case ('POST', '/admin/api/auth/recovery-codes'):
        if (!steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
        return _json(['NEW11-CODE1', 'NEW22-CODE2']);
      case ('GET', '/admin/api/settings'):
        return _json(settings);
      case ('PUT', '/admin/api/settings'):
        settings = body;
        return _json(settings);
      case ('GET', '/admin/api/legal'):
        return _json(legal);
      case ('PUT', '/admin/api/legal/terms') || ('PUT', '/admin/api/legal/privacy'):
        final kind = request.url.pathSegments.last;
        final text = (body['body'] as String? ?? '').trim();
        if (text.isEmpty || text.length > 60000) return _problem(400, 'VALIDATION_FAILED');
        if (legal[kind]?['body'] == text) return _problem(409, 'DATA_CONFLICT');
        if (legalNeedsCode) {
          if (!steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
          steppedUp = false;
        }
        legal[kind] = {'version': (legal[kind]?['version'] as int? ?? 0) + 1, 'publishedAt': '2026-12-27T09:00:00Z',
          'body': text};
        return _json(legal[kind]);
      case ('POST', '/admin/api/auth/logout'):
        return http.Response('', 204);
    }
    return _problem(404, 'NOT_FOUND');
  }

  Map<String, Object?> sent(String method, String path) => jsonDecode(
      requests.lastWhere((request) => request.method == method && request.url.path == path).body) as Map<String, Object?>;

  /// The last call that was not a dry run: what was really written.
  Map<String, Object?> written(String method, String path) => jsonDecode(requests.lastWhere((request) =>
      request.method == method && request.url.path == path && request.url.queryParameters['dryRun'] != 'true').body)
      as Map<String, Object?>;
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

Future<void> _openReleases(WidgetTester tester) async {
  await tester.tap(find.text('الإصدارات').last);
  await tester.pumpAndSettle();
}

Future<void> _openRelease(WidgetTester tester, String versionName) async {
  await _openReleases(tester);
  await tester.tap(find.text(versionName));
  await tester.pumpAndSettle();
}

/// A message shows for a few seconds and the next waits behind it; the tests look at them one at a time.
Future<void> _clearMessages(WidgetTester tester) async {
  ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).first).pop();
  await tester.pumpAndSettle();
}

/// Scrolls a lazily built list until the widget exists and is on screen.
Future<void> _reveal(WidgetTester tester, Finder target, {double delta = 150}) async {
  await tester.scrollUntilVisible(target, delta, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
}

/// Types the authenticator code into the confirm window and presses its button.
Future<void> _confirmWithCode(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(const ValueKey('confirm-code')), code);
  await tester.tap(find.byKey(const ValueKey('confirm-go')));
  await tester.pumpAndSettle();
}

Future<void> _openLegal(WidgetTester tester) async {
  await tester.tap(find.text('المزيد').last);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('open-legal')));
  await tester.pumpAndSettle();
}

String _typed(WidgetTester tester, String key) => tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

bool _enabled(WidgetTester tester, String key) => tester.widget<FilledButton>(find.byKey(ValueKey(key))).onPressed != null;

Iterable<http.Request> _legalWrites(_Server server) =>
    server.requests.where((request) => request.method == 'PUT' && request.url.path.startsWith('/admin/api/legal/'));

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

  testWidgets('days are added for free, an unused code is cancelled, and a mistaken payment is voided', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openClinic(tester);

    await tester.tap(find.byKey(const ValueKey('extend')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('confirm-input')), '٧');
    await tester.tap(find.widgetWithText(FilledButton, 'تمديد مجاني'));
    await tester.pumpAndSettle();
    expect(server.sent('POST', '/admin/api/clinics/c1/extension'), {'days': 7});
    expect(server.payments, isEmpty, reason: 'a gift is not revenue');

    // A code that was made shows by its last characters only, and can be cancelled alone.
    await tester.tap(find.byKey(const ValueKey('activate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('plan-شهري')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('make-code')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle();
    expect(find.text('••••-••••-JKLM'), findsOneWidget);
    expect(find.text('ABCD-EFGH-JKLM'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('cancel-code-JKLM')));
    await tester.tap(find.byKey(const ValueKey('cancel-code-JKLM')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'إلغاء الرمز'));
    await tester.pumpAndSettle();
    expect(find.text('••••-••••-JKLM'), findsNothing);

    // A payment recorded by mistake is voided with its reason and stays listed, marked.
    await tester.ensureVisible(find.byKey(const ValueKey('activate')));
    await tester.tap(find.byKey(const ValueKey('activate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('plan-شهري')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('activate-now')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('void-pay1')));
    await tester.tap(find.byKey(const ValueKey('void-pay1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('confirm-input')), 'عيادة خطأ');
    await tester.tap(find.widgetWithText(FilledButton, 'إلغاء الدفعة'));
    await tester.pumpAndSettle();
    expect(server.sent('POST', '/admin/api/payments/pay1/void'), {'reason': 'عيادة خطأ'});
    expect(find.text('ملغاة: عيادة خطأ'), findsOneWidget);
    expect(find.byKey(const ValueKey('void-pay1')), findsNothing, reason: 'a void payment cannot be voided again');
  });

  testWidgets("a doctor's new PIN is sent only with a fresh authenticator code", (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openClinic(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('reset-pin')));
    await tester.tap(find.byKey(const ValueKey('reset-pin')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('new-pin')), '1234');
    await tester.enterText(find.byKey(const ValueKey('pin-code')), '123456');
    await tester.tap(find.byKey(const ValueKey('pin-save')));
    await tester.pumpAndSettle();
    expect(find.text('الرمز ثمانية أرقام.'), findsOneWidget);
    expect(server.requests.where((request) => request.url.path.endsWith('/doctor-pin')), isEmpty);

    await tester.enterText(find.byKey(const ValueKey('new-pin')), '40719358');
    await tester.tap(find.byKey(const ValueKey('pin-save')));
    await tester.pumpAndSettle();
    final paths = [for (final request in server.requests) request.url.path];
    expect(paths.indexOf('/admin/api/auth/step-up'), lessThan(paths.indexOf('/admin/api/clinics/c1/doctor-pin')));
    expect(server.sent('PUT', '/admin/api/clinics/c1/doctor-pin'), {'pin': '40719358'});
    expect(find.text('تم وضع الرمز الجديد للطبيب.'), findsOneWidget);
  });

  testWidgets('the owner renews his recovery codes and changes his password, which signs him out', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await tester.tap(find.text('المزيد').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-account')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('renew-codes')));
    await tester.tap(find.byKey(const ValueKey('renew-codes')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('confirm-input')), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'رموز استرجاع جديدة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('NEW11-CODE1'), findsOneWidget);
    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle();
    expect(find.textContaining('NEW11-CODE1'), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('password-current')));
    await tester.enterText(find.byKey(const ValueKey('password-current')), 'right-password');
    await tester.enterText(find.byKey(const ValueKey('password-new')), 'a-new-long-password');
    await tester.enterText(find.byKey(const ValueKey('password-repeat')), 'a-new-long-passwerd');
    await tester.enterText(find.byKey(const ValueKey('password-code')), '123456');
    await tester.ensureVisible(find.byKey(const ValueKey('password-save')));
    await tester.tap(find.byKey(const ValueKey('password-save')));
    await tester.pumpAndSettle();
    expect(find.text('الكلمتان غير متطابقتين.'), findsOneWidget);
    expect(server.requests.where((request) => request.url.path.endsWith('/auth/password')), isEmpty);

    await tester.enterText(find.byKey(const ValueKey('password-repeat')), 'a-new-long-password');
    await tester.tap(find.byKey(const ValueKey('password-save')));
    await tester.pumpAndSettle();
    expect(server.sent('POST', '/admin/api/auth/password'),
        {'currentPassword': 'right-password', 'newPassword': 'a-new-long-password'});
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(server.api.signedIn, isFalse);
  });

  testWidgets('the owner makes a clinic for a doctor, on a trial, and it opens', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await tester.tap(find.text('العيادات').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('new-clinic')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('new-clinic-name')), 'عيادة الياسمين');
    await tester.enterText(find.byKey(const ValueKey('new-clinic-doctor')), 'د. ريم');
    await tester.enterText(find.byKey(const ValueKey('new-clinic-phone')), '0933');
    await tester.enterText(find.byKey(const ValueKey('new-clinic-pin')), '1234');
    await tester.ensureVisible(find.byKey(const ValueKey('create-clinic')));
    await tester.tap(find.byKey(const ValueKey('create-clinic')));
    await tester.pumpAndSettle();
    expect(find.text('اكتب رقم هاتف صحيحًا.'), findsOneWidget);
    expect(find.text('الرمز ثمانية أرقام.'), findsOneWidget);
    expect(server.requests.where((request) => request.method == 'POST' && request.url.path == '/admin/api/clinics'),
        isEmpty);

    await tester.enterText(find.byKey(const ValueKey('new-clinic-phone')), '0933000222');
    await tester.enterText(find.byKey(const ValueKey('new-clinic-pin')), '40719358');
    await tester.enterText(find.byKey(const ValueKey('new-clinic-days')), '30');
    await tester.ensureVisible(find.byKey(const ValueKey('create-clinic')));
    await tester.tap(find.byKey(const ValueKey('create-clinic')));
    await tester.pumpAndSettle();

    final sent = server.sent('POST', '/admin/api/clinics');
    expect(sent['clinicName'], 'عيادة الياسمين');
    expect(sent['doctorName'], 'د. ريم');
    expect(sent['phone'], '0933000222');
    expect(sent['pin'], '40719358');
    expect(sent['timezone'], 'Asia/Damascus');
    final license = sent['license'] as Map;
    expect(license['status'], 'TRIAL');
    final days = DateTime.parse(license['trialEndsAt'] as String).difference(DateTime.now()).inHours / 24;
    expect(days, closeTo(30, 0.1));
    // The form gives way to the new clinic's page.
    expect(find.byKey(const ValueKey('create-clinic')), findsNothing);
    expect(find.byKey(const ValueKey('activate')), findsOneWidget);
  });

  test('a WhatsApp link is made from a local or an international number, and not from a broken one', () {
    expect(whatsappLink('0944 000 111').toString(), 'https://wa.me/963944000111');
    expect(whatsappLink('+963 935 200 536').toString(), 'https://wa.me/963935200536');
    expect(whatsappLink('00963935200536').toString(), 'https://wa.me/963935200536');
    expect(whatsappLink('٠٩٤٤٠٠٠١١١').toString(), 'https://wa.me/963944000111');
    expect(whatsappLink('123'), isNull);
    expect(whatsappLink(''), isNull);
  });

  testWidgets("the clinic page opens the doctor's WhatsApp chat", (tester) async {
    final opened = <Uri>[];
    final before = openLink;
    openLink = (url) async {
      opened.add(url);
      return true;
    };
    addTearDown(() => openLink = before);
    final server = _Server();
    await _signIn(tester, server);
    await _openClinic(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('whatsapp')));
    await tester.tap(find.byKey(const ValueKey('whatsapp')));
    await tester.pumpAndSettle();
    expect(opened, hasLength(1));
    expect(opened.single.toString(), 'https://wa.me/963944000111');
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

  testWidgets('a legal document never published starts from its draft, marked as one; a published one shows its text', (tester) async {
    final server = _Server();
    server.legal['privacy'] = {'version': 3, 'publishedAt': '2026-12-20T10:00:00Z', 'body': 'نص الخصوصية المنشور.'};
    await _signIn(tester, server);
    await _openLegal(tester);

    expect(find.text('لم تُنشر بعد'), findsOneWidget);
    expect(find.byKey(const ValueKey('legal-terms-draft-note')), findsOneWidget);
    expect(_typed(tester, 'legal-terms-body'), termsDraft.trim());
    expect(_enabled(tester, 'publish-terms'), isTrue);

    await tester.tap(find.text('سياسة الخصوصية'));
    await tester.pumpAndSettle();
    expect(find.textContaining('النسخة 3، نُشرت في'), findsOneWidget);
    expect(find.text('لم تُنشر بعد'), findsNothing);
    expect(find.byKey(const ValueKey('legal-privacy-draft-note')), findsNothing);
    expect(_typed(tester, 'legal-privacy-body'), 'نص الخصوصية المنشور.');
    expect(_enabled(tester, 'publish-privacy'), isFalse, reason: 'the published text is not a new version');
    expect(_legalWrites(server), isEmpty);
  });

  testWidgets('publishing says every user will be asked to accept, sends the text, and shows the new version', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openLegal(tester);

    await tester.enterText(find.byKey(const ValueKey('legal-terms-body')), '   ');
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'publish-terms'), isFalse, reason: 'an empty text is not published');

    await tester.enterText(find.byKey(const ValueKey('legal-terms-body')), '  شروط تجريبية.\n');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('publish-terms')));
    await tester.pumpAndSettle();
    expect(find.textContaining('سيُطلب من كل مستخدم أن يوافق على النسخة الجديدة'), findsOneWidget);
    expect(_legalWrites(server), isEmpty, reason: 'nothing is sent before the owner confirms');
    await tester.tap(find.byKey(const ValueKey('confirm-go')));
    await tester.pumpAndSettle();

    expect(server.sent('PUT', '/admin/api/legal/terms'), {'body': 'شروط تجريبية.'});
    expect(find.text('نُشرت النسخة 1.'), findsOneWidget);
    expect(find.textContaining('النسخة 1، نُشرت في'), findsOneWidget);
    expect(find.byKey(const ValueKey('legal-terms-draft-note')), findsNothing);
    expect(_enabled(tester, 'publish-terms'), isFalse, reason: 'what is shown is now the published text');
    expect(_legalWrites(server), hasLength(1));
    expect(server.legal['privacy'], isNull, reason: 'the other document is untouched');

    // The same text with spaces around it is still the published text; a real change is version 2.
    await tester.enterText(find.byKey(const ValueKey('legal-terms-body')), ' شروط تجريبية. ');
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'publish-terms'), isFalse);
    await _clearMessages(tester);
    await tester.enterText(find.byKey(const ValueKey('legal-terms-body')), 'شروط تجريبية معدّلة.');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('publish-terms')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-go')));
    await tester.pumpAndSettle();
    expect(find.text('نُشرت النسخة 2.'), findsOneWidget);
    expect(server.legal['terms']!['body'], 'شروط تجريبية معدّلة.');
  });

  testWidgets('a text the server already holds as the current version is answered in words, and that version is shown', (tester) async {
    final server = _Server();
    server.legal['terms'] = {'version': 1, 'publishedAt': '2026-12-20T10:00:00Z', 'body': 'نص أول.'};
    await _signIn(tester, server);
    await _openLegal(tester);
    expect(_typed(tester, 'legal-terms-body'), 'نص أول.');

    // Published from another device after this page was loaded.
    server.legal['terms'] = {'version': 2, 'publishedAt': '2026-12-26T10:00:00Z', 'body': 'نص ثانٍ.'};
    await tester.enterText(find.byKey(const ValueKey('legal-terms-body')), 'نص ثانٍ.');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('publish-terms')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-go')));
    await tester.pumpAndSettle();

    expect(find.text('لم يتغيّر النص.'), findsOneWidget);
    expect(find.textContaining('النسخة 2، نُشرت في'), findsOneWidget);
    expect(server.legal['terms']!['version'], 2);
    expect(_enabled(tester, 'publish-terms'), isFalse);
  });

  testWidgets('when the server guards publishing, a fresh authenticator code is asked for and proven first', (tester) async {
    final server = _Server()..legalNeedsCode = true;
    await _signIn(tester, server);
    await _openLegal(tester);
    await tester.tap(find.text('سياسة الخصوصية'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('legal-privacy-body')), 'سياسة تجريبية.');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('publish-privacy')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-go')));
    await tester.pumpAndSettle();
    expect(server.legal['privacy'], isNull);
    expect(find.byKey(const ValueKey('confirm-code')), findsOneWidget);

    await _confirmWithCode(tester, '123456');
    final paths = [for (final request in server.requests) request.url.path];
    expect(paths.lastIndexOf('/admin/api/auth/step-up'), lessThan(paths.lastIndexOf('/admin/api/legal/privacy')));
    expect(server.legal['privacy']!['body'], 'سياسة تجريبية.');
    expect(find.text('نُشرت النسخة 1.'), findsOneWidget);
    expect(server.legal['terms'], isNull);
  });

  testWidgets('leaving the legal page with unpublished edits asks first', (tester) async {
    final server = _Server();
    server.legal['terms'] = {'version': 1, 'publishedAt': '2026-12-20T10:00:00Z', 'body': 'نص أول.'};
    await _signIn(tester, server);
    await _openLegal(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    await tester.enterText(find.byKey(const ValueKey('legal-terms-body')), 'نص لم يُنشر.');
    await tester.pumpAndSettle();

    await navigator.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('الخروج دون نشر؟'), findsOneWidget);
    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(_typed(tester, 'legal-terms-body'), 'نص لم يُنشر.');

    await navigator.maybePop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('legal-leave')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('legal-terms-body')), findsNothing);
    expect(find.byKey(const ValueKey('open-legal')), findsOneWidget);
    expect(_legalWrites(server), isEmpty);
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

  testWidgets('the releases list shows each build with its state, rollout, and how many clinics run it', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openReleases(tester);

    expect(find.text('1.4.0'), findsOneWidget);
    expect(find.text('البناء 60'), findsOneWidget);
    expect(find.text('نسبة الطرح 50%'), findsOneWidget);
    expect(find.text('عيادات على هذه النسخة: 4'), findsOneWidget);
    expect(find.text('عيادات على هذه النسخة: 3'), findsOneWidget);
    expect(find.text('عيادات على هذه النسخة: 0'), findsOneWidget, reason: 'a staged build has nobody');
    // The totals above the list: all clinics, and those that never said which build they run.
    expect(find.widgetWithText(Row, 'عدد العيادات'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('مجهّز (غير منشور)'), findsOneWidget);
    expect(find.text('منشور'), findsNWidgets(2));
    // The mandatory build carries its start: a weekday and a day/month/year, then a 12-hour time (D68, D76).
    expect(find.text('إلزامي'), findsOneWidget);
    expect(find.textContaining('من تاريخ'), findsOneWidget);
    expect(find.textContaining('الجمعة'), findsOneWidget);
    expect(find.textContaining('25/12/2026'), findsOneWidget);
    expect(find.textContaining('9:30'), findsOneWidget);
  });

  testWidgets('a new release is checked before it is sent, and starts staged', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openReleases(tester);
    await tester.tap(find.byKey(const ValueKey('new-release')));
    await tester.pumpAndSettle();

    Future<void> type(String key, String text) => tester.enterText(find.byKey(ValueKey(key)), text);
    await type('release-build', '0');
    await type('release-name', '-bad');
    await type('release-url', 'http://downloads.example.test/a.apk');
    await type('release-sha', 'abc');
    await type('release-size', '0');
    await tester.tap(find.byKey(const ValueKey('save-release')));
    await tester.pumpAndSettle();
    expect(find.text('رقم البناء عدد صحيح من 1.'), findsOneWidget);
    expect(find.textContaining('حتى 40 حرفًا'), findsOneWidget);
    expect(find.textContaining('يبدأ بـ https'), findsOneWidget);
    expect(find.textContaining('64 خانة'), findsOneWidget);
    expect(find.textContaining('من 1 بايت'), findsOneWidget);
    expect(find.textContaining('اكتب ما الجديد'), findsOneWidget);
    expect(server.requests.where((request) => request.method == 'POST' && request.url.path == '/admin/api/releases'), isEmpty);

    // A build that exists is refused by the server, in words.
    await type('release-build', '60');
    await type('release-name', '1.4.0');
    await type('release-url', 'https://downloads.example.test/clinics-1.4.0.apk');
    await type('release-sha', 'cd' * 32);
    await type('release-size', '25165824');
    await type('release-notes', 'إصلاحات.');
    await tester.tap(find.byKey(const ValueKey('save-release')));
    await tester.pumpAndSettle();
    expect(find.textContaining('مسجّل من قبل'), findsOneWidget);

    await type('release-build', '63');
    await type('release-name', '1.5.1');
    await tester.tap(find.byKey(const ValueKey('save-release')));
    await tester.pumpAndSettle();
    expect(server.written('POST', '/admin/api/releases'), {'app': 'DOCTOR', 'build': 63, 'versionName': '1.5.1',
      'apkUrl': 'https://downloads.example.test/clinics-1.4.0.apk', 'sha256': 'cd' * 32,
      'sizeBytes': 25165824, 'notesAr': 'إصلاحات.'});
    expect(find.text('1.5.1'), findsOneWidget);
    expect(find.text('مجهّز (غير منشور)'), findsNWidgets(2), reason: 'it is registered staged, offered to nobody');
  });

  testWidgets('a staged release is published after a plain confirmation, with the version it was read at', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openRelease(tester, '1.5.0');
    await tester.tap(find.byKey(const ValueKey('publish-release')));
    await tester.pumpAndSettle();
    expect(find.text('نشر هذا الإصدار؟'), findsOneWidget);
    expect(server.trail.where((line) => line.contains('publish')), isEmpty, reason: 'nothing is sent before the answer');
    await tester.tap(find.byKey(const ValueKey('confirm-go')));
    await tester.pumpAndSettle();

    expect(server.written('POST', '/admin/api/releases/DOCTOR/62/publish'), {'version': 0});
    expect(find.text('نُشر الإصدار.'), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-release')), findsNothing);
    expect(find.byKey(const ValueKey('pause-release')), findsOneWidget);
  });

  testWidgets('making a release mandatory is counted first, then asks for a fresh code, and only then is sent', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openRelease(tester, '1.4.0');
    await tester.tap(find.byKey(const ValueKey('set-requirement')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('req-mandatory')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-requirement')));
    await tester.pumpAndSettle();

    // The dry run came first and said how many clinics it reaches; nothing was written and no code was asked yet.
    expect(server.trail.last, 'PUT /admin/api/releases/DOCTOR/60/requirement?dryRun');
    expect(find.text('يؤثر على 5 عيادة (+2 لم تُبلغ نسخة)'), findsOneWidget);
    expect(find.textContaining('لن يستطيعوا استعمال التطبيق'), findsOneWidget, reason: 'the effect is stated plainly');
    expect(server.requests.where((request) => request.url.path.endsWith('/auth/step-up')), isEmpty);

    // A missing code stops at the form; a wrong one stops at the code and nothing is written.
    await tester.tap(find.byKey(const ValueKey('confirm-go')));
    await tester.pumpAndSettle();
    expect(find.text('هذا الحقل مطلوب.'), findsOneWidget);
    await _confirmWithCode(tester, '000000');
    expect(find.textContaining('الرمز غير صحيح'), findsOneWidget);
    expect(server.trail.where((line) => line.startsWith('PUT') && !line.contains('dryRun')), isEmpty);

    await tester.tap(find.byKey(const ValueKey('save-requirement')));
    await tester.pumpAndSettle();
    await _confirmWithCode(tester, '123456');
    final paths = [for (final request in server.requests) '${request.method} ${request.url.path}${request.url.query}'];
    final dry = paths.lastIndexOf('PUT /admin/api/releases/DOCTOR/60/requirementdryRun=true');
    final stepUp = paths.lastIndexOf('POST /admin/api/auth/step-up');
    final real = paths.lastIndexOf('PUT /admin/api/releases/DOCTOR/60/requirement');
    expect(dry, lessThan(stepUp));
    expect(stepUp, lessThan(real));
    expect(server.written('PUT', '/admin/api/releases/DOCTOR/60/requirement'),
        {'requirement': 'MANDATORY', 'version': 0, 'rolloutPercent': 50});
    // Back on the release, which now says it is mandatory.
    expect(find.text('إلزامي'), findsWidgets);
    expect(find.text('فورًا من نشره'), findsOneWidget);
  });

  testWidgets('a mandatory start can be set with the own calendar and a 12-hour clock', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openRelease(tester, '1.4.0');
    await tester.tap(find.byKey(const ValueKey('set-requirement')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('req-mandatory')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('when-time')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-from')));
    await tester.pumpAndSettle();

    final soon = DateTime.now().add(const Duration(days: 2));
    // The calendar opens on this month; in its last two days the chosen day is in the next one.
    final opened = find.text('${'${soon.month}'.padLeft(2, '0')} / ${soon.year}');
    if (opened.evaluate().isEmpty) {
      await tester.tap(find.byKey(const ValueKey('pick-month-next')));
      await tester.pumpAndSettle();
    }
    expect(opened, findsOneWidget);
    await tester.tap(find.byKey(ValueKey('pick-day-${soon.day}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-pm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-requirement')));
    await tester.pumpAndSettle();
    await _confirmWithCode(tester, '123456');

    final from = DateTime.parse(server.written('PUT', '/admin/api/releases/DOCTOR/60/requirement')['mandatoryFrom'] as String).toLocal();
    expect(from.day, soon.day);
    expect(from.hour, greaterThanOrEqualTo(12), reason: 'the evening was chosen');
    expect(find.textContaining('من تاريخ'), findsNothing, reason: 'the card text is on the list, not the detail');
  });

  testWidgets('a revocation asks for a reason first, is counted, and needs a fresh code', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openRelease(tester, '1.4.0');
    await tester.ensureVisible(find.byKey(const ValueKey('revoke-release')));
    await tester.tap(find.byKey(const ValueKey('revoke-release')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'سحب الإصدار'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب سبب السحب أولًا.'), findsOneWidget);
    expect(server.trail.where((line) => line.contains('revoke')), isEmpty, reason: 'no reason, no call, not even a dry run');
    await _clearMessages(tester);

    await tester.ensureVisible(find.byKey(const ValueKey('revoke-release')));
    await tester.tap(find.byKey(const ValueKey('revoke-release')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('confirm-input')), 'يتعطل عند الطباعة');
    await tester.tap(find.widgetWithText(FilledButton, 'سحب الإصدار'));
    await tester.pumpAndSettle();
    expect(server.trail.last, 'POST /admin/api/releases/DOCTOR/60/revoke?dryRun');
    expect(find.text('يؤثر على 5 عيادة (+2 لم تُبلغ نسخة)'), findsOneWidget);
    expect(find.textContaining('لا يمكن التراجع'), findsWidgets);
    await _confirmWithCode(tester, '123456');

    expect(server.written('POST', '/admin/api/releases/DOCTOR/60/revoke'), {'reason': 'يتعطل عند الطباعة', 'version': 0});
    expect(find.text('سُحب الإصدار.'), findsOneWidget);
    expect(find.text('يتعطل عند الطباعة'), findsOneWidget);
    expect(find.byKey(const ValueKey('revoke-release')), findsNothing, reason: 'nothing more can be done to a revoked build');
  });

  testWidgets('a release that changed elsewhere is reloaded and the owner is told, in words', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openRelease(tester, '1.5.0');
    final reads = server.requests.where((request) => request.method == 'GET' && request.url.path == '/admin/api/releases').length;
    server.forceStale = true;
    await tester.tap(find.byKey(const ValueKey('publish-release')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-go')));
    await tester.pumpAndSettle();

    expect(find.textContaining('تغيّر هذا السجل منذ فتحته'), findsOneWidget);
    expect(server.requests.where((request) => request.method == 'GET' && request.url.path == '/admin/api/releases').length,
        reads + 1, reason: 'the release was read again');
    expect(find.byKey(const ValueKey('publish-release')), findsOneWidget, reason: 'it is still staged');
  });

  testWidgets('the minimum build is counted before it is saved, and a number above the published builds is refused', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openReleases(tester);
    await tester.tap(find.byKey(const ValueKey('open-policy')));
    await tester.pumpAndSettle();
    // What each switch does, once, in plain Arabic.
    expect(find.textContaining('الحد الأدنى: كل نسخة'), findsOneWidget);
    expect(find.textContaining('الصيانة: توقف التطبيق'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('save-policy')));
    await tester.pumpAndSettle();
    expect(find.text('لا تغيير لحفظه.'), findsOneWidget);
    expect(server.trail.where((line) => line.startsWith('PUT')), isEmpty);
    await _clearMessages(tester);

    await tester.enterText(find.byKey(const ValueKey('policy-min-build')), '99');
    await tester.tap(find.byKey(const ValueKey('save-policy')));
    await tester.pumpAndSettle();
    expect(find.textContaining('أعلى من أحدث إصدار منشور'), findsOneWidget);
    expect(server.trail.where((line) => line.startsWith('PUT') && !line.contains('dryRun')), isEmpty);
    await _clearMessages(tester);

    await tester.enterText(find.byKey(const ValueKey('policy-min-build')), '60');
    await tester.tap(find.byKey(const ValueKey('save-policy')));
    await tester.pumpAndSettle();
    expect(server.trail.last, 'PUT /admin/api/policy/DOCTOR?dryRun');
    expect(find.text('يؤثر على 5 عيادة (+2 لم تُبلغ نسخة)'), findsOneWidget);
    expect(find.textContaining('أقل من 60'), findsOneWidget);
    await _confirmWithCode(tester, '123456');

    expect(server.written('PUT', '/admin/api/policy/DOCTOR'), {'minBuild': 60, 'version': 0});
    expect(find.text('حُفظ الحد الأدنى والصيانة.'), findsOneWidget);
    expect(server.policy['minBuild'], 60);
  });

  testWidgets('a maintenance window needs a message and an end, is counted first, and can be ended at once', (tester) async {
    final server = _Server();
    await _signIn(tester, server);
    await _openReleases(tester);
    await tester.tap(find.byKey(const ValueKey('open-policy')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('maintenance-switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-policy')));
    await tester.pumpAndSettle();
    expect(find.textContaining('اكتب رسالة للأطباء'), findsOneWidget);
    expect(find.textContaining('اختر وقت انتهاء'), findsOneWidget, reason: 'no end chosen yet');
    expect(server.trail.where((line) => line.startsWith('PUT')), isEmpty);

    await tester.enterText(find.byKey(const ValueKey('policy-message')), 'صيانة للخادم، نعود قريبًا.');
    await tester.tap(find.byKey(const ValueKey('pick-until')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-policy')));
    await tester.pumpAndSettle();
    expect(server.trail.last, 'PUT /admin/api/policy/DOCTOR?dryRun');
    expect(find.text('يؤثر على 5 عيادة (+2 لم تُبلغ نسخة)'), findsOneWidget);
    expect(find.textContaining('سيتوقف التطبيق عند كل الأطباء'), findsOneWidget);
    await _confirmWithCode(tester, '123456');

    final sent = server.written('PUT', '/admin/api/policy/DOCTOR');
    expect(sent['maintenanceMessage'], 'صيانة للخادم، نعود قريبًا.');
    expect(DateTime.parse(sent['maintenanceUntil'] as String).isAfter(DateTime.now().toUtc()), isTrue);
    expect(find.textContaining('الصيانة قائمة الآن حتى'), findsOneWidget);

    await _clearMessages(tester);
    // Ending it is its own step, with its own plain sentence and a code.
    await tester.tap(find.byKey(const ValueKey('end-maintenance')));
    await tester.pumpAndSettle();
    expect(find.textContaining('ستنتهي الصيانة الآن'), findsOneWidget);
    await _confirmWithCode(tester, '123456');
    expect(server.written('PUT', '/admin/api/policy/DOCTOR'), {'minBuild': 0, 'version': 1});
    expect(find.text('انتهت الصيانة.'), findsOneWidget);
    expect(find.text('لا صيانة حاليًا.'), findsOneWidget);
  });

  testWidgets('the release screens fit a small phone and a tablet, in light and dark', (tester) async {
    for (final dark in const [false, true]) {
      tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      for (final size in const [Size(360, 640), Size(820, 1180)]) {
        final server = _Server();
        await _signIn(tester, server, size: size);
        await _openReleases(tester);
        expect(tester.takeException(), isNull, reason: 'list $size dark=$dark');
        await tester.tap(find.byKey(const ValueKey('new-release')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'form $size dark=$dark');
        await _reveal(tester, find.byKey(const ValueKey('save-release')));
        await tester.tap(find.byKey(const ValueKey('save-release')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'form errors $size dark=$dark');
        await _back(tester);
        await _reveal(tester, find.text('1.4.0'));
        await tester.tap(find.text('1.4.0'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'detail $size dark=$dark');
        await _reveal(tester, find.byKey(const ValueKey('set-requirement')));
        await tester.tap(find.byKey(const ValueKey('set-requirement')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('req-mandatory')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('when-time')));
        await tester.pumpAndSettle();
        await _reveal(tester, find.byKey(const ValueKey('pick-from')));
        await tester.tap(find.byKey(const ValueKey('pick-from')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('pick-done')), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'picker $size dark=$dark');
        await tester.tap(find.byKey(const ValueKey('pick-done')));
        await tester.pumpAndSettle();
        await _reveal(tester, find.byKey(const ValueKey('save-requirement')));
        await tester.tap(find.byKey(const ValueKey('save-requirement')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('confirm-go')), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'confirm $size dark=$dark');
        await tester.tap(find.text('تراجع'));
        await tester.pumpAndSettle();
        await _back(tester);
        await _back(tester);
        await _reveal(tester, find.byKey(const ValueKey('open-policy')), delta: -150);
        await tester.tap(find.byKey(const ValueKey('open-policy')));
        await tester.pumpAndSettle();
        await _reveal(tester, find.byKey(const ValueKey('maintenance-switch')));
        await tester.tap(find.byKey(const ValueKey('maintenance-switch')));
        await tester.pumpAndSettle();
        await _reveal(tester, find.byKey(const ValueKey('pick-until')));
        await tester.tap(find.byKey(const ValueKey('pick-until')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('pick-done')), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'policy $size dark=$dark');
      }
    }
  });
}
