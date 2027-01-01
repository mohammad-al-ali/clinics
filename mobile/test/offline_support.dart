// A small server and a small vault for the offline tests. Everyone in it is invented.
import 'dart:convert';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/local/local_copy.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const doctorKeys = ['APPOINTMENTS_READ', 'APPOINTMENTS_WRITE', 'EXPENSES_READ', 'FINANCE_READ', 'FINANCE_WRITE',
  'MEDICAL_READ', 'MEDICAL_WRITE', 'PATIENTS_READ', 'PATIENTS_WRITE', 'PRESCRIPTIONS_READ', 'PRESCRIPTIONS_WRITE', 'STAFF_MANAGE', 'STATISTICS_READ',
  'VISITS_READ', 'VISITS_WRITE'];
const secretaryKeys = ['APPOINTMENTS_READ', 'APPOINTMENTS_WRITE', 'PATIENTS_READ', 'PATIENTS_WRITE'];

const _needs = {
  'PATIENT': 'PATIENTS_READ', 'APPOINTMENT': 'APPOINTMENTS_READ', 'MEDICAL_HISTORY': 'MEDICAL_READ',
  'VISIT': 'VISITS_READ', 'LEDGER_ENTRY': 'FINANCE_READ', 'TOOTH_CHART': 'VISITS_READ',
  'DIAGNOSIS_FORM': 'VISITS_READ', 'PRESCRIPTION': 'PRESCRIPTIONS_READ', 'TREATMENT_PLAN': 'VISITS_READ',
  'EXPENSE': 'EXPENSES_READ', 'EXPENSE_CATEGORY': 'EXPENSES_READ', 'PRICE_LIST': 'FINANCE_READ',
};

class FakeServer {
  FakeServer({this.role = 'DOCTOR', this.permissions = doctorKeys, this.clinic = 'c1', this.account = 'a1'});

  String role;
  List<String> permissions;
  String clinic;
  String account;
  String pin = '48151623';
  bool down = false;
  bool signedIn = false;
  bool colleagues = false;
  int pageSize = 2;

  /// Fails, once, the snapshot request with this number, counted from one.
  int? failAt;
  int snapshots = 0;
  int cursor = 100;
  final Map<String, List<Map<String, Object?>>> items = {};
  final List<(int, String, Map<String, Object?>)> later = [];
  final List<String> asked = [];

  /// What was changed here, and the paths the server answers with a refusal instead.
  final List<({String method, String path, Map body, String? key})> writes = [];
  final Map<String, String> refuses = {};

  late final api = ClinicApi(client: MockClient(_answer), origin: Uri.parse('https://clinic.example.test/'));

  Map<String, dynamic> get me => {
    'id': clinic, 'accountId': account, 'name': 'عيادة تجريبية', 'timezone': 'Asia/Damascus', 'role': role,
    'accountName': 'د. سامر التجريبي', 'permissions': permissions, 'license': {'status': 'ACTIVE'},
  };

  bool _reads(String kind) => _needs[kind] == null || permissions.contains(_needs[kind]);

  void change(String kind, Map<String, Object?> item) => later.add((++cursor, kind, item));

  http.Response _json(Object? body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status,
      headers: {'content-type': 'application/json'});

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    final query = request.url.queryParameters;
    asked.add('$path${request.url.hasQuery ? '?${request.url.query}' : ''}');
    if (down) throw http.ClientException('no connection');
    switch (path) {
      case '/api/auth/csrf': return _json({'token': 't', 'headerName': 'X-CSRF-TOKEN'});
      case '/api/auth/login':
        if (Uri.splitQueryString(request.body)['password'] != pin) return _json({'code': 'INVALID_CREDENTIALS'}, 401);
        signedIn = true;
        return _json(null, 204);
      case '/api/auth/logout': signedIn = false; return http.Response('', 204);
      case '/api/legal/pending': return _json({});
    }
    if (!signedIn) return _json({'code': 'AUTHENTICATION_REQUIRED'}, 401);
    switch (path) {
      case '/api/phones': return _json({'code': 2});
      case '/api/auth/me': return _json(me);
      case '/api/auth/remember': return http.Response('', 204);
      case '/api/diagnosis/templates': return _json([]);
      case '/api/staff': return _json([{'isClinicDoctor': true, 'status': 'ACTIVE'},
        if (colleagues) {'isClinicDoctor': false, 'status': 'ACTIVE'}]);
      case '/api/sync/snapshot':
        final kind = query['kind']!;
        if (++snapshots == failAt) throw http.ClientException('dropped');
        if (!_reads(kind)) return _json({'code': 'ACCESS_DENIED'}, 403);
        final from = int.parse(query['after'] ?? '0');
        final all = items[kind] ?? const [];
        final to = (from + pageSize).clamp(0, all.length);
        return _json({'kind': kind, 'cursor': cursor, 'items': all.sublist(from, to), if (to < all.length) 'next': '$to'});
      case '/api/sync/changes':
        final after = int.parse(query['after']!);
        return _json({
          'cursor': cursor, 'more': false, 'serverTime': '2026-01-10T09:00:00Z',
          'kinds': [for (final kind in syncKinds.keys) if (_reads(kind)) kind],
          for (final MapEntry(key: kind, value: name) in syncKinds.entries) if (_reads(kind))
            name: switch ([for (final (at, of, item) in later) if (at > after && of == kind) item]) {
              final found when const {'EXPENSE_CATEGORY', 'CLINIC_LIST', 'PRICE_LIST', 'LETTERHEAD'}.contains(kind) =>
                found.isEmpty ? null : found.last,
              final found => found,
            },
        });
    }
    if (request.method != 'GET') {
      if (refuses[path] case final code?) return _json({'code': code}, 409);
      writes.add((method: request.method, path: path, body: jsonDecode(request.body) as Map,
          key: request.headers['Idempotency-Key']));
      return _json({}, 201);
    }
    return _json({'code': 'ACCESS_DENIED'}, 403);
  }
}

/// VaultChannel.kt as the app sees it.
class FakeVault {
  FakeVault() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('clinics/vault'), _answer);
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('clinics/vault'), null));
  }

  static final key = 'ab' * 32;
  String? pin;
  String? owner;
  String? held;
  bool canBiometric = true;
  bool biometric = false;

  /// What the fingerprint window answers with instead of success.
  String? refuses;
  int wrong = 0;
  int wait = 0;
  int wipes = 0;

  Future<Object?> _answer(MethodCall call) async {
    final Map given = call.arguments as Map? ?? const {};
    switch (call.method) {
      case 'status': return {'supported': true, 'exists': pin != null, 'owner': owner, 'biometric': biometric,
        'canBiometric': canBiometric, 'wait': wait, 'wrong': wrong};
      case 'create': pin = given['pin'] as String; owner = given['owner'] as String; return key;
      case 'changePin': pin = given['pin'] as String; return null;
      case 'open':
        if (pin == null) throw PlatformException(code: 'missing');
        if (given['pin'] == pin) { wrong = 0; return key; }
        if (given['trusted'] != true) wrong++;
        if (wrong >= 10) throw PlatformException(code: 'wiped');
        wait = wrong >= 3 ? 30 : 0;
        throw PlatformException(code: 'wrong', details: {'wait': wait, 'wrong': wrong});
      case 'hold': held = (given['minutes'] as int) > 0 ? given['key'] as String? : null; return null;
      case 'openHeld': return held;
      case 'biometricOn' || 'openBiometric':
        if (refuses != null) throw PlatformException(code: refuses!);
        biometric = true;
        return call.method == 'biometricOn' ? null : key;
      case 'biometricOff': biometric = false; return null;
      case 'wipe': wipes++; pin = owner = held = null; biometric = false; wrong = wait = 0; return null;
    }
    return null;
  }
}
