import 'dart:convert';

import 'package:clinics_admin/api.dart';
import 'package:clinics_admin/demo.dart';
import 'package:clinics_admin/device_keys.dart';
import 'package:clinics_admin/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_ui/glass_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

// The ids use upper-case hex digits on purpose: the phone must lower-case them in what it signs.
const _ownerId = '00000000-0000-4000-8000-0000000000A1';
const _ranaId = '00000000-0000-4000-8000-0000000000A2';
const _karimId = '00000000-0000-4000-8000-0000000000A3';
const _tempPassword = 'Tm9-fake-Temp-2345';

/// A small stand-in for `/admin/api` for the administrators and the trusted phones (D92): three administrators (the signed-in
/// "owner", "rana", and a disabled "karim"), and the server's rules for the proofs a phone signs. The canonical message is
/// written out here, not taken from the app, so the test fails if the app signs anything else.
class _Access {
  _Access({this.loginState = 'MFA_REQUIRED'});

  /// What the password step answers: MFA_REQUIRED, ENROLMENT_REQUIRED, or PASSWORD_CHANGE_REQUIRED.
  String loginState;

  /// The second factor was proven in the last five minutes.
  bool stepped = false;

  /// Every proof a phone signs is refused, as for a phone revoked elsewhere.
  bool refuseProofs = false;

  /// The challenge route answers 429.
  bool throttled = false;

  /// The error code the next disable or enable answers with, if any.
  String? refuseDisable;
  final requests = <http.Request>[];
  final challenges = <String>{};
  var issued = 0;
  String? lastChallenge;
  final devices = <Map<String, Object?>>[];
  late final admins = <Map<String, Object?>>[
    _admin(_ownerId, 'owner', 'ACTIVE'),
    _admin(_ranaId, 'rana', 'ACTIVE'),
    _admin(_karimId, 'karim', 'DISABLED'),
  ];

  static Map<String, Object?> _admin(String id, String username, String status) =>
      {'id': id, 'username': username, 'status': status, 'enrolled': true, 'createdAt': '2026-10-01T10:00:00Z'};

  AdminApi api([DeviceKeys? keys]) => AdminApi(client: MockClient(_answer),
      origin: Uri.parse('https://server.example.test/'), keys: keys ?? DemoDeviceKeys(available: false));

  http.Response _json(Object? body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status,
      headers: {'content-type': 'application/json'});
  http.Response _problem(int status, String code) => _json({'code': code}, status);

  Map<String, Object?> _view(Map<String, Object?> row) => {
    ...row,
    'deviceCount': devices.where((device) => device['revoked'] != true && _recent(device)).length,
  };

  bool _recent(Map<String, Object?> device) {
    final last = DateTime.parse((device['lastUsedAt'] ?? device['createdAt']) as String);
    return DateTime.now().toUtc().difference(last).inDays < 90;
  }

  /// A phone this server knows, with a key the phone's [DeviceKeys] holds, and the record on the phone.
  Future<Map<String, Object?>> trust(DemoDeviceKeys keys, {String label = 'هاتف المكتب'}) async {
    final key = await keys.createKey();
    final device = addDevice(label, key: key);
    await keys.saveTrusted(TrustedPhone(deviceId: device['id'] as String, adminId: _ownerId.toLowerCase(), username: 'owner'));
    return device;
  }

  Map<String, Object?> addDevice(String label, {String key = 'other-key', int createdDaysAgo = 10, int? usedDaysAgo = 1}) {
    final now = DateTime.now().toUtc();
    final device = <String, Object?>{
      'id': 'dddddddd-0000-4000-8000-00000000000${devices.length + 1}', 'adminId': _ownerId, 'label': label,
      'publicKey': key, 'createdAt': now.subtract(Duration(days: createdDaysAgo)).toIso8601String(),
      'lastUsedAt': usedDaysAgo == null ? null : now.subtract(Duration(days: usedDaysAgo)).toIso8601String(),
      'revoked': false,
    };
    devices.add(device);
    return device;
  }

  /// The one rule of the proof: the challenge was issued and is spent now, the phone is known and not revoked, and the
  /// signature is over exactly these five lines joined by a line feed, with no line feed after the last.
  bool _proof(String purpose, Map<String, Object?> body) {
    expect(body.keys.toSet(), {'deviceId', 'challenge', 'signature'});
    final challenge = body['challenge'] as String;
    final fresh = challenges.remove(challenge);
    if (refuseProofs || !fresh) return false;
    final id = '${body['deviceId']}'.toLowerCase();
    final device = devices.where((row) => row['id'] == id && row['revoked'] != true).firstOrNull;
    if (device == null) return false;
    final message = 'clinics-admin-device-v1\n$purpose\n$id\n${_ownerId.toLowerCase()}\n$challenge';
    return body['signature'] == DemoDeviceKeys.signatureFor(device['publicKey'] as String, message);
  }

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    final token = request.headers['Authorization'];
    final body = request.body.isEmpty ? const <String, Object?>{} : jsonDecode(request.body) as Map<String, Object?>;
    switch ((request.method, path)) {
      case ('POST', '/admin/api/auth/login'):
        expect(token, isNull);
        final changing = loginState == 'PASSWORD_CHANGE_REQUIRED';
        if (body['password'] != (changing ? _tempPassword : 'right-password')) return _problem(401, 'INVALID_CREDENTIALS');
        return _json({'state': loginState, 'token': changing ? 'change' : 'step'});
      case ('POST', '/admin/api/auth/password/initial'):
        expect(token, 'Bearer change');
        if (body['currentPassword'] != _tempPassword) return _problem(400, 'INVALID_CURRENT_PASSWORD');
        loginState = 'ENROLMENT_REQUIRED';
        return _json({'state': 'ENROLMENT_REQUIRED', 'token': 'step'});
      case ('POST', '/admin/api/auth/enrol/start'):
        return _json({'secret': 'JBSWY3DPEHPK3PXP', 'uri': 'otpauth://totp/x'});
      case ('POST', '/admin/api/auth/enrol/confirm'):
        if (body['code'] != '123456') return _problem(401, 'INVALID_CODE');
        loginState = 'MFA_REQUIRED';
        return _json(['AAAA-BBBB', 'CCCC-DDDD']);
      case ('POST', '/admin/api/auth/mfa'):
        expect(token, 'Bearer step');
        if (body['code'] != '123456') return _problem(401, 'INVALID_CODE');
        stepped = true;
        return _json({'token': 'full', 'expiresInSeconds': 900});
      case ('POST', '/admin/api/auth/device/challenge'):
        expect(token, isNull);
        if (throttled) return _problem(429, 'TOO_MANY_ATTEMPTS');
        lastChallenge = 'challenge-${++issued}-ABCDEFGHIJKLMNOP';
        challenges.add(lastChallenge!);
        return _json({'challenge': lastChallenge, 'expiresInSeconds': 60});
      case ('POST', '/admin/api/auth/device/login'):
        expect(token, isNull);
        if (!_proof('login', body)) return _problem(401, 'DEVICE_PROOF_REFUSED');
        stepped = true;
        return _json({'token': 'full', 'expiresInSeconds': 900});
    }
    if (token != 'Bearer full') return _problem(401, 'AUTHENTICATION_REQUIRED');
    switch ((request.method, path)) {
      case ('GET', '/admin/api/me'):
        return _json({'id': _ownerId, 'username': 'owner'});
      case ('POST', '/admin/api/auth/step-up'):
        if (body['code'] != '123456') return _problem(401, 'INVALID_CODE');
        stepped = true;
        return http.Response('', 204);
      case ('POST', '/admin/api/auth/device/step-up'):
        if (!_proof('step-up', body)) return _problem(401, 'DEVICE_PROOF_REFUSED');
        stepped = true;
        return http.Response('', 204);
      case ('POST', '/admin/api/auth/logout'):
        return http.Response('', 204);
      case ('POST', '/admin/api/auth/password'):
        if (!stepped) return _problem(401, 'STEP_UP_REQUIRED');
        return http.Response('', 204);
      case ('POST', '/admin/api/auth/recovery-codes'):
        if (!stepped) return _problem(401, 'STEP_UP_REQUIRED');
        return _json(['NEW11-CODE1', 'NEW22-CODE2']);
      case ('GET', '/admin/api/dashboard'):
        return _json({
          'generatedAt': '2026-12-20T10:00:00Z', 'endingWithinDays': 14, 'endingSoon': <Object>[],
          'clinics': {'total': 0, 'trial': 0, 'active': 0, 'expired': 0, 'suspended': 0, 'revoked': 0,
            'newLast30Days': 0, 'activeAccounts': 0},
          'revenue': {'thisMonth': <Object>[], 'lastMonth': <Object>[], 'allTime': <Object>[],
            'months': <Object>[], 'byPlan': <Object>[]},
        });
      case ('GET', '/admin/api/admins'):
        return _json([for (final row in admins) _view(row)]);
      case ('POST', '/admin/api/admins'):
        if (!stepped) return _problem(401, 'STEP_UP_REQUIRED');
        final name = body['username'] as String;
        if (admins.any((row) => row['username'] == name)) return _problem(409, 'DATA_CONFLICT');
        admins.add({..._admin('00000000-0000-4000-8000-0000000000B${admins.length}', name, 'ACTIVE'), 'enrolled': false});
        return _json({..._view(admins.last), 'temporaryPassword': _tempPassword}, 201);
      case ('GET', '/admin/api/devices'):
        return _json([
          for (final device in devices.reversed)
            if (device['revoked'] != true)
              {'id': device['id'], 'label': device['label'], 'createdAt': device['createdAt'],
                'lastUsedAt': device['lastUsedAt']},
        ]);
      case ('POST', '/admin/api/devices'):
        if (!stepped) return _problem(401, 'STEP_UP_REQUIRED');
        if (devices.where((device) => device['revoked'] != true && _recent(device)).length >= 5) {
          return _problem(409, 'DEVICE_LIMIT_REACHED');
        }
        final made = addDevice(body['label'] as String, key: body['publicKey'] as String, usedDaysAgo: null, createdDaysAgo: 0);
        // The id and the key are lower case, and the administrator's id comes back as the server holds it.
        return _json({'id': made['id'], 'adminId': _ownerId, 'label': made['label'], 'createdAt': made['createdAt']}, 201);
    }
    final parts = request.url.pathSegments;
    if (request.method == 'DELETE' && parts.length == 4 && parts[2] == 'devices') {
      final device = devices.where((row) => row['id'] == parts[3].toLowerCase()).firstOrNull;
      if (device == null) return _problem(404, 'NOT_FOUND');
      device['revoked'] = true;
      return http.Response('', 204);
    }
    if (request.method == 'POST' && parts.length == 5 && parts[2] == 'admins' && (parts[4] == 'disable' || parts[4] == 'enable')) {
      if (!stepped) return _problem(401, 'STEP_UP_REQUIRED');
      if (refuseDisable case final code?) return _problem(409, code);
      final row = admins.where((one) => one['id'] == parts[3]).firstOrNull;
      if (row == null) return _problem(404, 'NOT_FOUND');
      row['status'] = parts[4] == 'disable' ? 'DISABLED' : 'ACTIVE';
      return _json(_view(row));
    }
    return _problem(404, 'NOT_FOUND');
  }

  Map<String, Object?> sent(String method, String path) => jsonDecode(
      requests.lastWhere((request) => request.method == method && request.url.path == path).body) as Map<String, Object?>;

  List<String> get trail => [for (final request in requests) '${request.method} ${request.url.path}'];
}

/// Remembers every message the phone was asked to sign.
class _RecordingKeys extends DemoDeviceKeys {
  final signed = <String>[];

  @override
  Future<String> sign(String message) {
    signed.add(message);
    return super.sign(message);
  }
}

Future<void> _open(WidgetTester tester, AdminApi api, {Size size = const Size(390, 1600)}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(AdminApp(key: UniqueKey(), api: api));
  await tester.pumpAndSettle();
}

Future<void> _typeSignIn(WidgetTester tester, {String name = 'owner', String password = 'right-password'}) async {
  await tester.enterText(find.byKey(const ValueKey('admin-username')), name);
  await tester.enterText(find.byKey(const ValueKey('admin-password')), password);
  await tester.tap(find.text('التالي'));
  await tester.pumpAndSettle();
}

/// The password, then the authenticator code.
Future<void> _signInWithCode(WidgetTester tester, AdminApi api, {Size size = const Size(390, 1600)}) async {
  await _open(tester, api, size: size);
  await _typeSignIn(tester);
  await tester.enterText(find.byKey(const ValueKey('admin-code')), '123456');
  await tester.tap(find.text('دخول'));
  await tester.pumpAndSettle();
}

Future<void> _openFromMore(WidgetTester tester, String key) async {
  await tester.tap(find.text('المزيد').last);
  await tester.pumpAndSettle();
  await _tapRow(tester, key);
}

/// The list of «المزيد» is longer than a small phone.
Future<void> _tapRow(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

Future<void> _confirmWithCode(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(const ValueKey('confirm-code')), code);
  await tester.tap(find.byKey(const ValueKey('confirm-go')));
  await tester.pumpAndSettle();
}

/// A message shows for a few seconds and the next waits behind it; the tests look at them one at a time.
Future<void> _clearMessages(WidgetTester tester) async {
  ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
  await tester.pumpAndSettle();
}

Finder _tag(String label) => find.widgetWithText(GlassTag, label);

const _offerTitle = 'تفعيل البصمة على هذا الهاتف؟';

void main() {
  testWidgets('the administrators are listed with their state, and one is added: the temporary password shows once', (tester) async {
    final server = _Access();
    await _signInWithCode(tester, server.api());
    expect(find.text(_offerTitle), findsNothing, reason: 'a phone without a fingerprint is offered nothing');
    await _openFromMore(tester, 'open-admins');

    expect(find.text('owner'), findsOneWidget);
    expect(find.text('rana'), findsOneWidget);
    expect(find.text('karim'), findsOneWidget);
    expect(_tag('فعّال'), findsNWidgets(2));
    expect(_tag('معطّل'), findsOneWidget);
    expect(_tag('أنت'), findsOneWidget);
    expect(_tag('أكمل إعداد المصادقة'), findsNWidgets(3));
    expect(find.text('الهواتف الموثوقة: 0'), findsNWidgets(3));
    expect(find.byKey(const ValueKey('disable-$_ownerId')), findsNothing, reason: 'nobody disables themselves');
    expect(find.byKey(const ValueKey('disable-$_ranaId')), findsOneWidget);
    expect(find.byKey(const ValueKey('enable-$_karimId')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('add-admin')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('new-admin-name')), 'ab');
    await tester.tap(find.byKey(const ValueKey('new-admin-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('اسم المستخدم من 3 إلى 40 خانة'), findsOneWidget);
    expect(server.trail.where((line) => line == 'POST /admin/api/admins'), isEmpty);

    // Capitals are folded, and the code is proven before the call.
    await tester.enterText(find.byKey(const ValueKey('new-admin-name')), 'Sami.K');
    await tester.tap(find.byKey(const ValueKey('new-admin-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('confirm-fingerprint')), findsNothing, reason: 'this phone is not trusted');
    await _confirmWithCode(tester, '123456');
    final trail = server.trail;
    expect(trail.indexOf('POST /admin/api/auth/step-up'), lessThan(trail.indexOf('POST /admin/api/admins')));
    expect(server.sent('POST', '/admin/api/admins'), {'username': 'sami.k'});

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    expect(find.text('كلمة المرور المؤقتة'), findsOneWidget);
    expect(find.text(_tempPassword), findsOneWidget);
    expect(find.textContaining('مرة واحدة فقط'), findsOneWidget, reason: 'the warning that it is shown once');
    await tester.tap(find.byKey(const ValueKey('copy-password')));
    await tester.pumpAndSettle();
    expect(copied, _tempPassword);

    await tester.tap(find.byKey(const ValueKey('password-handed')));
    await tester.pumpAndSettle();
    expect(find.text(_tempPassword), findsNothing, reason: 'it is never shown again');
    expect(find.text('sami.k'), findsOneWidget);
    expect(_tag('لم يكمل إعداد المصادقة'), findsOneWidget);
  });

  testWidgets('a taken name and a refused disable are explained, and a disabled administrator can be enabled again', (tester) async {
    final server = _Access();
    await _signInWithCode(tester, server.api());
    await _openFromMore(tester, 'open-admins');

    await tester.tap(find.byKey(const ValueKey('add-admin')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('new-admin-name')), 'rana');
    await tester.tap(find.byKey(const ValueKey('new-admin-save')));
    await tester.pumpAndSettle();
    await _confirmWithCode(tester, '123456');
    expect(find.text('اسم المستخدم هذا مستعمل. اختر اسمًا آخر.'), findsOneWidget);
    expect(find.text(_tempPassword), findsNothing);
    await tester.tap(find.text('تراجع').last);
    await tester.pumpAndSettle();

    server.refuseDisable = 'LAST_ADMINISTRATOR';
    await tester.tap(find.byKey(const ValueKey('disable-$_ranaId')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تنتهي كل جلساته ويُلغى ما وثق به من هواتف'), findsOneWidget);
    await _confirmWithCode(tester, '123456');
    expect(find.text('هذا آخر مدير فعّال، فلا يمكن تعطيله.'), findsOneWidget);
    expect(_tag('معطّل'), findsOneWidget, reason: 'nothing changed');
    await _clearMessages(tester);

    server.refuseDisable = 'CANNOT_DISABLE_SELF';
    await tester.tap(find.byKey(const ValueKey('disable-$_ranaId')));
    await tester.pumpAndSettle();
    await _confirmWithCode(tester, '123456');
    expect(find.text('لا يمكنك تعطيل حسابك بنفسك. يعطّله مدير آخر.'), findsOneWidget);
    await _clearMessages(tester);

    server.refuseDisable = null;
    await tester.tap(find.byKey(const ValueKey('disable-$_ranaId')));
    await tester.pumpAndSettle();
    await _confirmWithCode(tester, '123456');
    expect(server.trail.where((line) => line == 'POST /admin/api/admins/$_ranaId/disable'), isNotEmpty);
    expect(_tag('معطّل'), findsNWidgets(2));
    expect(find.text('عُطّل المدير.'), findsOneWidget);
    await _clearMessages(tester);

    await tester.tap(find.byKey(const ValueKey('enable-$_karimId')));
    await tester.pumpAndSettle();
    expect(find.textContaining('هواتفه الموثوقة السابقة تبقى ملغاة'), findsOneWidget);
    await _confirmWithCode(tester, '123456');
    expect(server.trail, contains('POST /admin/api/admins/$_karimId/enable'));
    expect(_tag('معطّل'), findsOneWidget);
  });

  testWidgets('after a full sign-in the fingerprint is offered once; accepting makes this phone trusted', (tester) async {
    final server = _Access();
    final keys = DemoDeviceKeys();
    await _signInWithCode(tester, server.api(keys));
    expect(find.text(_offerTitle), findsOneWidget);
    final nameField = tester.widget<TextFormField>(find.byKey(const ValueKey('offer-name')));
    expect(nameField.controller!.text, 'هاتف تجريبي', reason: 'the phone model is the starting name');

    await tester.enterText(find.byKey(const ValueKey('offer-name')), 'هاتف المكتب');
    await tester.tap(find.byKey(const ValueKey('offer-enable')));
    await tester.pumpAndSettle();

    expect(find.text(_offerTitle), findsNothing);
    expect(find.text('تم تفعيل البصمة على هذا الهاتف.'), findsOneWidget);
    expect(keys.publicKey, isNotNull);
    expect(server.sent('POST', '/admin/api/devices'), {'label': 'هاتف المكتب', 'publicKey': keys.publicKey});
    final record = (await keys.trusted())!;
    expect(record.deviceId, server.devices.single['id']);
    expect(record.adminId, _ownerId.toLowerCase(), reason: 'ids are kept in lower case');
    expect(record.username, 'owner');
  });

  testWidgets('the offer asks for a fresh code when the second factor is too old, and keeps no key when the server refuses', (tester) async {
    final server = _Access();
    final keys = DemoDeviceKeys();
    await _signInWithCode(tester, server.api(keys));
    server.stepped = false;
    await tester.tap(find.byKey(const ValueKey('offer-enable')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('confirm-code')), findsOneWidget);
    expect(find.byKey(const ValueKey('confirm-fingerprint')), findsNothing, reason: 'not trusted yet');
    await _confirmWithCode(tester, '123456');
    expect(server.trail.where((line) => line == 'POST /admin/api/devices'), hasLength(2));
    expect(await keys.trusted(), isNotNull);

    // Five phones at most: the sixth is refused and leaves nothing on this phone.
    final other = _Access();
    final more = DemoDeviceKeys();
    for (var i = 0; i < 5; i++) {
      other.addDevice('هاتف ${i + 1}');
    }
    await _signInWithCode(tester, other.api(more));
    await tester.tap(find.byKey(const ValueKey('offer-enable')));
    await tester.pumpAndSettle();
    expect(find.text('بلغت الحد الأقصى: خمسة هواتف موثوقة. ألغِ الثقة بأحدها أولًا.'), findsOneWidget);
    expect(more.publicKey, isNull, reason: 'the key made for the refused enrolment is removed');
    expect(await more.trusted(), isNull);
  });

  testWidgets('"not now" is remembered, so the next sign-in does not ask again', (tester) async {
    final server = _Access();
    final keys = DemoDeviceKeys();
    final api = server.api(keys);
    await _signInWithCode(tester, api);
    await tester.tap(find.byKey(const ValueKey('offer-later')));
    await tester.pumpAndSettle();
    expect(find.text(_offerTitle), findsNothing);
    expect(await keys.offerDeclined(), isTrue);
    expect(await keys.trusted(), isNull);

    await tester.tap(find.text('المزيد').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sign-out')));
    await tester.pumpAndSettle();
    await _typeSignIn(tester);
    await tester.enterText(find.byKey(const ValueKey('admin-code')), '123456');
    await tester.tap(find.text('دخول'));
    await tester.pumpAndSettle();
    expect(find.text('الرئيسية'), findsWidgets);
    expect(find.text(_offerTitle), findsNothing);
  });

  testWidgets('a trusted phone signs in with the fingerprint alone, with the exact challenge it was given', (tester) async {
    final server = _Access();
    final keys = DemoDeviceKeys();
    final device = await server.trust(keys);
    await _open(tester, server.api(keys));

    expect(find.byKey(const ValueKey('fingerprint-sign-in')), findsOneWidget);
    expect(find.text('الدخول بالبصمة'), findsOneWidget);
    expect(find.byKey(const ValueKey('admin-password')), findsOneWidget, reason: 'the password form stays below it');
    await tester.tap(find.byKey(const ValueKey('fingerprint-sign-in')));
    await tester.pumpAndSettle();

    expect(find.text('الرئيسية'), findsWidgets);
    expect(find.text(_offerTitle), findsNothing, reason: 'a trusted phone is not offered again');
    final auth = [for (final line in server.trail) if (line.contains('/auth/')) line];
    expect(auth, ['POST /admin/api/auth/device/challenge', 'POST /admin/api/auth/device/login'],
        reason: 'no password and no code');
    expect(server.sent('POST', '/admin/api/auth/device/challenge'), {'deviceId': device['id']});
    expect(server.sent('POST', '/admin/api/auth/device/login')['challenge'], server.lastChallenge);
  });

  testWidgets('a refused fingerprint falls back to the password and removes the stale record', (tester) async {
    final server = _Access();
    final keys = DemoDeviceKeys();
    final device = await server.trust(keys);
    device['revoked'] = true;
    await _open(tester, server.api(keys));

    await tester.tap(find.byKey(const ValueKey('fingerprint-sign-in')));
    await tester.pumpAndSettle();
    expect(find.textContaining('لم تُقبل البصمة. سجّل الدخول بكلمة المرور والرمز.'), findsOneWidget);
    expect(find.textContaining('أُزيلت الثقة بهذا الهاتف'), findsOneWidget);
    expect(await keys.trusted(), isNull, reason: 'the record is stale');
    expect(keys.publicKey, isNull, reason: 'and so is its key');
    expect(find.byKey(const ValueKey('fingerprint-sign-in')), findsNothing);
    expect(find.text('الرئيسية'), findsNothing);

    // The password form works as ever, and the phone is then offered the fingerprint again.
    await _typeSignIn(tester);
    await tester.enterText(find.byKey(const ValueKey('admin-code')), '123456');
    await tester.tap(find.text('دخول'));
    await tester.pumpAndSettle();
    expect(find.text('الرئيسية'), findsWidgets);
    expect(find.text(_offerTitle), findsOneWidget);
  });

  testWidgets('a cancelled fingerprint keeps the phone trusted, and trying again signs in', (tester) async {
    final server = _Access();
    final keys = DemoDeviceKeys();
    await server.trust(keys);
    await _open(tester, server.api(keys));

    keys.cancelNext = true;
    await tester.tap(find.byKey(const ValueKey('fingerprint-sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('لم يكتمل التحقق بالبصمة.'), findsOneWidget);
    expect(await keys.trusted(), isNotNull);
    expect(find.byKey(const ValueKey('fingerprint-sign-in')), findsOneWidget);
    expect(server.trail.where((line) => line.endsWith('/device/login')), isEmpty, reason: 'nothing was sent without a signature');

    await tester.tap(find.byKey(const ValueKey('fingerprint-sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('الرئيسية'), findsWidgets);
  });

  testWidgets('the trusted phones are listed and revoked, the switch makes this phone trusted, and the 90 days are explained', (tester) async {
    final server = _Access();
    final keys = DemoDeviceKeys();
    final here = await server.trust(keys);
    final other = server.addDevice('هاتف رنا', usedDaysAgo: null);
    server.addDevice('هاتف قديم', createdDaysAgo: 200, usedDaysAgo: 100);
    await _open(tester, server.api(keys));
    await tester.tap(find.byKey(const ValueKey('fingerprint-sign-in')));
    await tester.pumpAndSettle();
    await _openFromMore(tester, 'open-devices');

    expect(find.text('الأجهزة الموثوقة'), findsWidgets);
    expect(find.text('هاتف المكتب'), findsOneWidget);
    expect(find.text('هاتف رنا'), findsOneWidget);
    expect(_tag('هذا الهاتف'), findsOneWidget);
    expect(find.text('لم يُستعمل بعد'), findsOneWidget);
    expect(find.textContaining('انتهت الثقة: لم يُستعمل منذ 90 يومًا'), findsOneWidget, reason: 'only the idle phone');
    expect(find.textContaining('تنتهي الثقة بالهاتف إن لم يُستعمل 90 يومًا'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('fingerprint-switch'))).value, isTrue);

    await tester.tap(find.byKey(ValueKey('revoke-${other['id']}')));
    await tester.pumpAndSettle();
    expect(find.text('إلغاء الثقة بهذا الهاتف؟'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('revoke-go')));
    await tester.pumpAndSettle();
    expect(server.trail, contains('DELETE /admin/api/devices/${other['id']}'));
    expect(find.text('هاتف رنا'), findsNothing);
    expect(await keys.trusted(), isNotNull, reason: 'another phone was revoked, not this one');
    await _clearMessages(tester);

    // Revoking this phone removes its key and record, and the switch goes off.
    await tester.tap(find.byKey(ValueKey('revoke-${here['id']}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('revoke-go')));
    await tester.pumpAndSettle();
    expect(await keys.trusted(), isNull);
    expect(keys.publicKey, isNull);
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('fingerprint-switch'))).value, isFalse);
    expect(_tag('هذا الهاتف'), findsNothing);

    // Turning it on shows the offer; closing it from here is not remembered as "not now".
    await tester.tap(find.byKey(const ValueKey('fingerprint-switch')));
    await tester.pumpAndSettle();
    expect(find.text(_offerTitle), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('offer-later')));
    await tester.pumpAndSettle();
    expect(await keys.offerDeclined(), isFalse);
    await tester.tap(find.byKey(const ValueKey('fingerprint-switch')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('offer-name')), 'هاتف جديد');
    await tester.tap(find.byKey(const ValueKey('offer-enable')));
    await tester.pumpAndSettle();
    expect(find.text('هاتف جديد'), findsOneWidget);
    expect(_tag('هذا الهاتف'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('fingerprint-switch'))).value, isTrue);
  });

  testWidgets('a phone without a fingerprint shows no switch, and a record of another administrator is not overwritten', (tester) async {
    final server = _Access();
    await _signInWithCode(tester, server.api());
    await _openFromMore(tester, 'open-devices');
    expect(find.byKey(const ValueKey('fingerprint-switch')), findsNothing);
    expect(find.textContaining('هذا الهاتف لا يوفّر البصمة لهذا التطبيق'), findsOneWidget);
    expect(find.text('لا هواتف موثوقة بعد.'), findsOneWidget);

    final keys = DemoDeviceKeys();
    await keys.saveTrusted(TrustedPhone(deviceId: 'dddddddd-0000-4000-8000-000000000099', adminId: _ranaId.toLowerCase(), username: 'rana'));
    await _signInWithCode(tester, _Access().api(keys));
    expect(find.text(_offerTitle), findsNothing, reason: 'the phone already belongs to someone else');
    await _openFromMore(tester, 'open-devices');
    expect(find.byKey(const ValueKey('fingerprint-switch')), findsNothing);
    expect(find.textContaining('موثوق لمدير آخر (rana)'), findsOneWidget);
  });

  testWidgets('a sensitive action asks for the fingerprint first, signed for a step-up and not for a login', (tester) async {
    final server = _Access();
    final keys = DemoDeviceKeys();
    await server.trust(keys);
    await _open(tester, server.api(keys));
    await tester.tap(find.byKey(const ValueKey('fingerprint-sign-in')));
    await tester.pumpAndSettle();
    server.stepped = false;
    await _openFromMore(tester, 'open-admins');

    await tester.tap(find.byKey(const ValueKey('disable-$_ranaId')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('confirm-fingerprint')), findsOneWidget);
    expect(find.text('أو أدخل رمزًا من تطبيق المصادقة.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm-fingerprint')));
    await tester.pumpAndSettle();

    expect(server.trail, contains('POST /admin/api/auth/device/step-up'));
    expect(server.trail, isNot(contains('POST /admin/api/auth/step-up')), reason: 'no code was typed');
    final trail = server.trail;
    expect(trail.indexOf('POST /admin/api/auth/device/step-up'), lessThan(trail.indexOf('POST /admin/api/admins/$_ranaId/disable')));
    expect(_tag('معطّل'), findsNWidgets(2));
    expect(find.text('عُطّل المدير.'), findsOneWidget);
  });

  testWidgets('when the fingerprint is refused in a sensitive action the code still works, and a cancelled one can be retried', (tester) async {
    final server = _Access();
    final keys = DemoDeviceKeys();
    await server.trust(keys);
    await _open(tester, server.api(keys));
    await tester.tap(find.byKey(const ValueKey('fingerprint-sign-in')));
    await tester.pumpAndSettle();
    server.stepped = false;
    await _openFromMore(tester, 'open-admins');

    await tester.tap(find.byKey(const ValueKey('disable-$_ranaId')));
    await tester.pumpAndSettle();
    keys.cancelNext = true;
    await tester.tap(find.byKey(const ValueKey('confirm-fingerprint')));
    await tester.pumpAndSettle();
    expect(find.text('لم يكتمل التحقق بالبصمة.'), findsOneWidget);
    expect(find.byKey(const ValueKey('confirm-fingerprint')), findsOneWidget, reason: 'still trusted');

    server.refuseProofs = true;
    await tester.tap(find.byKey(const ValueKey('confirm-fingerprint')));
    await tester.pumpAndSettle();
    expect(find.text('لم تُقبل البصمة. سجّل الدخول بكلمة المرور والرمز.'), findsOneWidget);
    expect(find.byKey(const ValueKey('confirm-fingerprint')), findsNothing, reason: 'the stale record is gone');
    expect(await keys.trusted(), isNull);

    await _confirmWithCode(tester, '123456');
    expect(server.trail, contains('POST /admin/api/auth/step-up'));
    expect(server.trail, contains('POST /admin/api/admins/$_ranaId/disable'));
    expect(_tag('معطّل'), findsNWidgets(2));
  });

  testWidgets('a new administrator replaces the temporary password first, then sets the authenticator up', (tester) async {
    final server = _Access(loginState: 'PASSWORD_CHANGE_REQUIRED');
    await _open(tester, server.api());
    await _typeSignIn(tester, name: 'newbie', password: _tempPassword);

    expect(find.text('كلمة مرور جديدة'), findsOneWidget);
    expect(find.text('الخطوة الثانية'), findsNothing, reason: 'the temporary password opens nothing else');
    await tester.enterText(find.byKey(const ValueKey('first-password-new')), 'short');
    await tester.enterText(find.byKey(const ValueKey('first-password-repeat')), 'short');
    await tester.tap(find.text('حفظ ومتابعة'));
    await tester.pumpAndSettle();
    expect(find.text('12 حرفًا على الأقل.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('first-password-new')), _tempPassword);
    await tester.enterText(find.byKey(const ValueKey('first-password-repeat')), _tempPassword);
    await tester.tap(find.text('حفظ ومتابعة'));
    await tester.pumpAndSettle();
    expect(find.text('اختر كلمة مختلفة عن المؤقتة.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('first-password-new')), 'a-new-long-password');
    await tester.enterText(find.byKey(const ValueKey('first-password-repeat')), 'a-new-long-passwerd');
    await tester.tap(find.text('حفظ ومتابعة'));
    await tester.pumpAndSettle();
    expect(find.text('الكلمتان غير متطابقتين.'), findsOneWidget);
    expect(server.trail.where((line) => line.endsWith('/password/initial')), isEmpty);

    await tester.enterText(find.byKey(const ValueKey('first-password-repeat')), 'a-new-long-password');
    await tester.tap(find.text('حفظ ومتابعة'));
    await tester.pumpAndSettle();
    expect(server.sent('POST', '/admin/api/auth/password/initial'),
        {'currentPassword': _tempPassword, 'newPassword': 'a-new-long-password'},
        reason: 'the temporary password is not typed a second time');
    expect(find.text('إعداد تطبيق المصادقة'), findsOneWidget);
    expect(find.text('JBSWY3DPEHPK3PXP'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('admin-code')), '123456');
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(find.text('رموز الاسترجاع'), findsOneWidget);
    await tester.tap(find.text('حفظتها، متابعة'));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text(_tempPassword), findsNothing);
  });

  group('the client', () {
    test('a sign-in that needs a new password says so, and replacing it answers the next step', () async {
      final server = _Access(loginState: 'PASSWORD_CHANGE_REQUIRED');
      final api = server.api();
      final step = await api.login('newbie', _tempPassword);
      expect(step.passwordChange, isTrue);
      expect(step.enrolment, isFalse);
      final next = await api.replaceTemporaryPassword(step, _tempPassword, 'a-new-long-password');
      expect(next.enrolment, isTrue);
      expect(next.passwordChange, isFalse);
      final call = server.requests.last;
      expect(call.url.path, '/admin/api/auth/password/initial');
      expect(call.headers['Authorization'], 'Bearer change');
      await expectLater(api.replaceTemporaryPassword(step, 'wrong', 'a-new-long-password'),
          throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'INVALID_CURRENT_PASSWORD')));
    });

    Future<AdminApi> signedIn(_Access server, [DeviceKeys? keys]) async {
      final api = server.api(keys);
      await api.secondFactor(await api.login('owner', 'right-password'), '123456');
      return api;
    }

    test('administrators are listed, added with a lower-case name, disabled and enabled, and the refusals have their own words', () async {
      final server = _Access();
      final api = await signedIn(server);
      expect((await api.me()).username, 'owner');
      final list = await api.admins();
      expect([for (final admin in list) admin.username], ['owner', 'rana', 'karim']);
      expect([for (final admin in list) admin.active], [true, true, false]);

      final created = await api.createAdmin('  Sami.K ');
      expect(server.sent('POST', '/admin/api/admins'), {'username': 'sami.k'});
      expect(created.temporaryPassword, _tempPassword);
      expect(created.admin.enrolled, isFalse);

      final off = await api.disableAdmin(_ranaId);
      expect(off.active, isFalse);
      expect(server.requests.last.method, 'POST');
      expect(server.requests.last.url.path, '/admin/api/admins/$_ranaId/disable');
      expect((await api.enableAdmin(_ranaId)).active, isTrue);
      expect(server.requests.last.url.path, '/admin/api/admins/$_ranaId/enable');

      for (final (code, words) in const [
        ('LAST_ADMINISTRATOR', 'آخر مدير فعّال'),
        ('CANNOT_DISABLE_SELF', 'لا يمكنك تعطيل حسابك'),
      ]) {
        server.refuseDisable = code;
        await expectLater(api.disableAdmin(_ranaId), throwsA(isA<AdminFailure>()
            .having((failure) => failure.code, 'code', code).having((failure) => failure.message, 'message', contains(words))));
      }
      await expectLater(api.createAdmin('rana'), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'DATA_CONFLICT')));
      server.stepped = false;
      server.refuseDisable = null;
      await expectLater(api.createAdmin('someone'), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'STEP_UP_REQUIRED')));
    });

    test('a phone is enrolled with a key made after the fingerprint, listed, and revoked', () async {
      final server = _Access();
      final keys = DemoDeviceKeys();
      final api = await signedIn(server, keys);
      final made = await api.enrolThisPhone(' هاتفي ');
      expect(server.sent('POST', '/admin/api/devices'), {'label': 'هاتفي', 'publicKey': keys.publicKey});
      expect(made.adminId, _ownerId.toLowerCase());
      expect((await keys.trusted())!.deviceId, made.id);

      final listed = await api.devices();
      expect(listed.single.label, 'هاتفي');
      expect(listed.single.lastUsedAt, isNull);
      expect(listed.single.idle(DateTime.now()), isFalse);
      expect(listed.single.idle(DateTime.now().add(const Duration(days: 91))), isTrue);

      await api.revokeDevice(made.id.toUpperCase());
      expect(server.requests.last.method, 'DELETE');
      expect(await keys.trusted(), isNull, reason: 'it was this phone');
      expect(keys.publicKey, isNull);
    });

    test('a failed or cancelled enrolment leaves no key and no record', () async {
      final server = _Access();
      final keys = DemoDeviceKeys();
      final api = await signedIn(server, keys);
      keys.cancelNext = true;
      await expectLater(api.enrolThisPhone('هاتفي'), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'FINGERPRINT_CANCELLED')));
      expect(server.trail.where((line) => line == 'POST /admin/api/devices'), isEmpty);

      for (var i = 0; i < 5; i++) {
        server.addDevice('هاتف ${i + 1}');
      }
      await expectLater(api.enrolThisPhone('هاتفي'), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'DEVICE_LIMIT_REACHED')));
      expect(keys.publicKey, isNull);
      expect(await keys.trusted(), isNull);
    });

    test('the phone signs exactly five lines joined by a line feed, in lower case, with the purpose in the second', () async {
      final server = _Access();
      final keys = _RecordingKeys();
      final key = await keys.createKey();
      final device = server.addDevice('هاتفي', key: key);
      // The record holds upper-case ids on purpose.
      final deviceUpper = (device['id'] as String).toUpperCase();
      await keys.saveTrusted(TrustedPhone(deviceId: deviceUpper, adminId: _ownerId.toUpperCase(), username: 'owner'));
      final api = server.api(keys);

      await api.signInWithDevice();
      expect(api.signedIn, isTrue);
      expect(keys.signed, hasLength(1));
      expect(keys.signed.single, 'clinics-admin-device-v1\nlogin\n${device['id']}\n${_ownerId.toLowerCase()}\n${server.lastChallenge}');
      expect(keys.signed.single.endsWith('\n'), isFalse);
      expect(keys.signed.single.split('\n'), hasLength(5));
      final login = server.requests.lastWhere((request) => request.url.path.endsWith('/device/login'));
      expect(login.headers['Authorization'], isNull);

      await api.stepUpWithDevice();
      expect(keys.signed.last, 'clinics-admin-device-v1\nstep-up\n${device['id']}\n${_ownerId.toLowerCase()}\n${server.lastChallenge}');
      final stepUp = server.requests.last;
      expect(stepUp.url.path, '/admin/api/auth/device/step-up');
      expect(stepUp.headers['Authorization'], 'Bearer full');
      expect(server.stepped, isTrue);
      expect(deviceProofMessage(purpose: 'login', deviceId: 'AB', adminId: 'CD', challenge: 'xyz'), 'clinics-admin-device-v1\nlogin\nab\ncd\nxyz');
    });

    test('only a refusal or an invalidated key removes the record; a throttle or a cancel keeps it', () async {
      final server = _Access();
      final keys = DemoDeviceKeys();
      await server.trust(keys);
      final api = server.api(keys);

      server.throttled = true;
      await expectLater(api.signInWithDevice(), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'TOO_MANY_ATTEMPTS')));
      expect(await keys.trusted(), isNotNull);
      server.throttled = false;

      keys.cancelNext = true;
      await expectLater(api.signInWithDevice(), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'FINGERPRINT_CANCELLED')));
      expect(await keys.trusted(), isNotNull);

      server.refuseProofs = true;
      await expectLater(api.signInWithDevice(), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'DEVICE_PROOF_REFUSED')));
      expect(await keys.trusted(), isNull);

      server.refuseProofs = false;
      await server.trust(keys);
      keys.invalidateNext = true;
      await expectLater(api.signInWithDevice(), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'FINGERPRINT_INVALIDATED')));
      expect(await keys.trusted(), isNull, reason: 'new fingerprints on the phone end the trust');
      await expectLater(api.signInWithDevice(), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'NO_TRUSTED_PHONE')));
    });

    test('a new password or new recovery codes end the trust of this phone, as they do on the server', () async {
      final server = _Access();
      final keys = DemoDeviceKeys();
      final api = await signedIn(server, keys);
      await api.enrolThisPhone('هاتفي');
      await api.renewRecoveryCodes();
      expect(await keys.trusted(), isNull);
      expect(keys.publicKey, isNull);

      await api.enrolThisPhone('هاتفي');
      await api.changePassword('right-password', 'a-new-long-password');
      expect(await keys.trusted(), isNull);
      expect(api.signedIn, isFalse);
    });

    test('without the native side the phone reports no fingerprint, and nothing breaks', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final keys = PlatformDeviceKeys();
      expect(await keys.isAvailable(), isFalse);
      expect(await keys.trusted(), isNull);
      expect(await keys.offerDeclined(), isFalse);
      await expectLater(keys.createKey(), throwsA(isA<DeviceKeyException>()
          .having((failure) => failure.reason, 'reason', DeviceKeyFailure.unavailable)));
      await keys.forget();
    });

    test('the channel is called with the names and shapes the Android side implements', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('clinics_admin/device_keys'), (call) async {
        calls.add(call);
        return switch (call.method) {
          'isAvailable' => true,
          'createKey' => 'cHVibGljLWtleQ==',
          'sign' => 'c2lnbmF0dXJl',
          'readTrusted' => {'deviceId': 'd', 'adminId': 'a', 'username': 'owner'},
          _ => null,
        };
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('clinics_admin/device_keys'), null));
      final keys = PlatformDeviceKeys();
      expect(await keys.isAvailable(), isTrue);
      expect(await keys.createKey(), 'cHVibGljLWtleQ==');
      expect(await keys.sign('one\ntwo'), 'c2lnbmF0dXJl');
      expect((await keys.trusted())!.username, 'owner');
      await keys.saveTrusted(const TrustedPhone(deviceId: 'd', adminId: 'a', username: 'owner'));
      await keys.deleteKey();
      expect([for (final call in calls) call.method], ['isAvailable', 'createKey', 'sign', 'readTrusted', 'saveTrusted', 'deleteKey']);
      expect(calls[2].arguments, {'message': 'one\ntwo'});
      expect(calls[4].arguments, {'deviceId': 'd', 'adminId': 'a', 'username': 'owner'});
    });
  });

  group('the review build', () {
    Future<AdminApi> owner(http.Client client, DemoDeviceKeys keys) async {
      final api = AdminApi(client: client, origin: demoOrigin, keys: keys);
      await api.secondFactor(await api.login('owner', 'any-password'), '123456');
      return api;
    }

    test('it keeps the rules: nobody disables themselves, a name is taken once, and a disabled administrator loses their phones', () async {
      final client = demoClient();
      final api = await owner(client, DemoDeviceKeys());
      final list = await api.admins();
      final me = await api.me();
      expect(me.username, 'owner');
      expect([for (final admin in list) admin.username], ['owner', 'rana', 'karim']);
      expect(list.firstWhere((admin) => admin.username == 'rana').deviceCount, 1);

      await expectLater(api.disableAdmin(me.id), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'CANNOT_DISABLE_SELF')));
      await expectLater(api.createAdmin('rana'), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'DATA_CONFLICT')));
      await expectLater(api.createAdmin('X'), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'VALIDATION_FAILED')));

      final rana = list.firstWhere((admin) => admin.username == 'rana');
      final off = await api.disableAdmin(rana.id);
      expect(off.active, isFalse);
      expect(off.deviceCount, 0, reason: 'a disabled administrator\'s phones are gone');
      await expectLater(api.login('rana', 'any-password'), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'INVALID_CREDENTIALS')));
      expect((await api.enableAdmin(rana.id)).active, isTrue);
      expect((await api.enableAdmin(rana.id)).deviceCount, 0, reason: 'enabling does not bring the phones back');
    });

    test('a new administrator signs in with the temporary password, changes it, and sets the authenticator up', () async {
      final client = demoClient();
      final api = await owner(client, DemoDeviceKeys());
      final created = await api.createAdmin('new.person');
      expect(created.temporaryPassword, hasLength(16));
      expect(created.admin.enrolled, isFalse);

      final other = AdminApi(client: client, origin: demoOrigin, keys: DemoDeviceKeys(available: false));
      await expectLater(other.login('new.person', 'wrong'), throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'INVALID_CREDENTIALS')));
      final step = await other.login('new.person', created.temporaryPassword);
      expect(step.passwordChange, isTrue);
      await expectLater(other.replaceTemporaryPassword(step, created.temporaryPassword, 'short'),
          throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'WEAK_PASSWORD')));
      final next = await other.replaceTemporaryPassword(step, created.temporaryPassword, 'a-new-long-password');
      expect(next.enrolment, isTrue);
      await other.startEnrolment(next);
      expect(await other.confirmEnrolment(next, '123456'), hasLength(8));
      final again = await other.login('new.person', 'whatever');
      expect(again.enrolment, isFalse);
      expect(again.passwordChange, isFalse);
      await other.secondFactor(again, '123456');
      expect((await other.me()).username, 'new.person');
    });

    test('at most five phones are trusted, and a trusted phone signs in and steps up with its fingerprint', () async {
      final client = demoClient();
      // Three other phones, each with its own key store, and this one: with the seeded one that is five.
      for (var i = 0; i < 3; i++) {
        await (await owner(client, DemoDeviceKeys())).enrolThisPhone('هاتف ${i + 1}');
      }
      final keys = DemoDeviceKeys();
      final api = await owner(client, keys);
      await api.enrolThisPhone('هاتفي');
      expect((await api.admins()).first.deviceCount, 5);

      final sixth = DemoDeviceKeys();
      await expectLater((await owner(client, sixth)).enrolThisPhone('هاتف سادس'),
          throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'DEVICE_LIMIT_REACHED')));
      expect(sixth.publicKey, isNull);
      final phone = (await keys.trusted())!;
      expect((await api.devices()).first.id, phone.deviceId);

      final fresh = AdminApi(client: client, origin: demoOrigin, keys: keys);
      await fresh.signInWithDevice();
      expect(fresh.signedIn, isTrue);
      expect((await fresh.me()).username, 'owner');
      await fresh.stepUpWithDevice();
      expect((await fresh.createAdmin('after.fingerprint')).admin.username, 'after.fingerprint');

      // Once revoked, the phone's record and key are gone and the fingerprint is not offered again.
      await fresh.revokeDevice(phone.deviceId);
      await expectLater(fresh.signInWithDevice(),
          throwsA(isA<AdminFailure>().having((failure) => failure.code, 'code', 'NO_TRUSTED_PHONE')));
    });
  });

  testWidgets('the new screens fit a 360 px phone, in light and dark', (tester) async {
    Future<void> fits(String where, bool dark) async => expect(tester.takeException(), isNull, reason: '$where dark=$dark');
    for (final dark in const [false, true]) {
      tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      const size = Size(360, 640);

      // Sign-in on a trusted phone, with a refusal shown under the button.
      final first = _Access();
      final firstKeys = DemoDeviceKeys();
      final device = await first.trust(firstKeys);
      await _open(tester, first.api(firstKeys), size: size);
      await fits('sign-in with fingerprint', dark);
      device['revoked'] = true;
      await tester.tap(find.byKey(const ValueKey('fingerprint-sign-in')));
      await tester.pumpAndSettle();
      await fits('sign-in refused', dark);

      // The offer, the administrators, the sheets, the confirmation with the fingerprint, and the phones.
      final server = _Access();
      final keys = DemoDeviceKeys();
      await _signInWithCode(tester, server.api(keys), size: size);
      await fits('offer', dark);
      await tester.tap(find.byKey(const ValueKey('offer-enable')));
      await tester.pumpAndSettle();
      await fits('offer done', dark);
      await _openFromMore(tester, 'open-devices');
      await fits('phones', dark);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      await _tapRow(tester, 'open-admins');
      await fits('administrators', dark);
      await tester.tap(find.byKey(const ValueKey('add-admin')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('new-admin-save')));
      await tester.pumpAndSettle();
      await fits('new administrator errors', dark);
      await tester.enterText(find.byKey(const ValueKey('new-admin-name')), 'sami.k');
      await tester.tap(find.byKey(const ValueKey('new-admin-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('confirm-fingerprint')), findsOneWidget);
      server.refuseProofs = true;
      await tester.tap(find.byKey(const ValueKey('confirm-fingerprint')));
      await tester.pumpAndSettle();
      await fits('confirmation refused', dark);
      await _confirmWithCode(tester, '123456');
      expect(find.text(_tempPassword), findsOneWidget);
      await fits('temporary password', dark);
      await tester.tap(find.byKey(const ValueKey('password-handed')));
      await tester.pumpAndSettle();
      await fits('administrators after', dark);

      // A new administrator's first password.
      final changing = _Access(loginState: 'PASSWORD_CHANGE_REQUIRED');
      await _open(tester, changing.api(), size: size);
      await _typeSignIn(tester, name: 'newbie', password: _tempPassword);
      await tester.tap(find.text('حفظ ومتابعة'));
      await tester.pumpAndSettle();
      await fits('first password', dark);
    }
  });
}
