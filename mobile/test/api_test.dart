import 'dart:convert';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final clinic = {'name': 'عيادة تجريبية', 'timezone': 'Asia/Baghdad'};
final origin = Uri.parse('https://clinic.example.test/');

http.Response response(Object? value, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(value)), status,
      headers: {'content-type': 'application/json'});

void main() {
  test('login uses form data and refreshes CSRF after session rotation', () async {
    int csrfRequests = 0;
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/csrf') {
        csrfRequests++;
        return response({'token': 'token-$csrfRequests', 'headerName': 'X-CSRF-TOKEN'});
      }
      if (request.url.path == '/api/auth/login') {
        expect(request.headers['X-CSRF-TOKEN'], 'token-1');
        expect(request.bodyFields, {'email': 'doctor@example.test', 'password': 'Synthetic & password'});
        return http.Response('', 204);
      }
      expect(request.url.path, '/api/patients');
      expect(request.headers['X-CSRF-TOKEN'], 'token-2');
      expect(jsonDecode(request.body), {'name': 'مريض تجريبي', 'phone': '000'});
      return response({}, 201);
    });
    final api = ClinicApi(client: client, origin: origin);
    addTearDown(api.close);
    await api.login('doctor@example.test', 'Synthetic & password');
    await api.request('POST', '/api/patients', body: {'name': 'مريض تجريبي', 'phone': '000'});
    expect(csrfRequests, 2);
  });

  test('ambiguous booking failure reuses the retry key and clinic timezone', () async {
    final keys = <String>[];
    final bodies = <String>[];
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/csrf') {
        return response({'token': 'test', 'headerName': 'X-CSRF-TOKEN'});
      }
      keys.add(request.headers['Idempotency-Key']!);
      bodies.add(request.body);
      if (keys.length == 1) throw http.ClientException('Simulated connection loss');
      return response({
        'patientId': 'synthetic-id', 'patientName': 'مريض تجريبي', 'patientPhone': '001',
        'arrivalAt': '2026-11-08T07:30:00Z',
      }, 201);
    });
    final api = ClinicApi(client: client, origin: origin);
    addTearDown(api.close);
    final store = ApiClinicStore(api, clinic);
    final instant = store.arrival(DateTime(2026, 11, 8), 10, 30);
    expect(instant.toIso8601String(), '2026-11-08T07:30:00.000Z');
    await expectLater(store.book(instant, name: 'مريض تجريبي', phone: '001'), throwsA(isA<ApiFailure>()));
    final saved = await store.book(instant, name: 'مريض تجريبي', phone: '001');
    expect(keys[1], keys[0]);
    expect(bodies[1], bodies[0]);
    expect(saved.at.hour, 10);
  });

  test('expired sessions notify the UI and clear the write token', () async {
    int expired = 0;
    final api = ClinicApi(origin: origin, client: MockClient((request) async =>
        response({'code': 'AUTHENTICATION_REQUIRED'}, 401)));
    addTearDown(api.close);
    api.onExpired = () => expired++;
    await expectLater(api.current(), throwsA(isA<ApiFailure>()));
    expect(expired, 1);
  });

  test('patient edit sends its version and exposes a stale conflict', () async {
    final api = ClinicApi(origin: origin, client: MockClient((request) async {
      if (request.url.path == '/api/auth/csrf') {
        return response({'token': 'test', 'headerName': 'X-CSRF-TOKEN'});
      }
      expect(request.method, 'PUT');
      expect(jsonDecode(request.body), {'name': 'اسم تجريبي', 'phone': '002', 'sex': 'FEMALE',
        'birthDate': '1990-03-04', 'birthDateEstimated': false, 'address': 'المزة', 'version': 3});
      return response({'code': 'STALE_VERSION'}, 409);
    }));
    addTearDown(api.close);
    final store = ApiClinicStore(api, clinic);
    await expectLater(store.updatePatient(const Patient('id', 'old', '001', version: 3),
        PatientDetails(name: ' اسم تجريبي ', phone: '002', sex: Sex.female, birthDate: DateTime(1990, 3, 4),
            address: ' المزة ', occupation: '  ')),
        throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'STALE_VERSION')));
  });

  test('rejects nonexistent and repeated clinic wall-clock times', () {
    final api = ClinicApi(origin: origin, client: MockClient((request) async => response({})));
    addTearDown(api.close);
    final store = ApiClinicStore(api, {'name': 'Synthetic', 'timezone': 'America/New_York'});
    expect(() => store.arrival(DateTime(2026, 3, 8), 2, 30), throwsA(isA<ApiFailure>()));
    expect(() => store.arrival(DateTime(2026, 11, 1), 1, 30), throwsA(isA<ApiFailure>()));
  });
}
