import 'dart:convert';
import 'dart:typed_data';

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

/// An Appointment as openapi.yaml requires it, with [extra] fields on top.
Map<String, Object?> appointment([Map<String, Object?> extra = const {}]) => {
  'id': 'arrival-id', 'patientId': 'synthetic-id', 'patientName': 'مريض تجريبي', 'patientPhone': '001',
  'arrivalAt': '2026-11-08T07:30:00Z', 'status': 'BOOKED', 'version': 0, 'patientAlerts': <String>[],
  'patientProfileIncomplete': true, 'visitRecorded': false, ...extra,
};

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
        expect(request.bodyFields, {'identifier': '0944000100', 'password': '40719358'});
        return http.Response('', 204);
      }
      expect(request.url.path, '/api/patients');
      expect(request.headers['X-CSRF-TOKEN'], 'token-2');
      expect(jsonDecode(request.body), {'name': 'مريض تجريبي', 'phone': '000'});
      return response({}, 201);
    });
    final api = ClinicApi(client: client, origin: origin);
    addTearDown(api.close);
    await api.login(' 0944000100 ', '40719358');
    await api.request('POST', '/api/patients', body: {'name': 'مريض تجريبي', 'phone': '000'});
    expect(csrfRequests, 2);
  });

  test('registration sends a phone or an email by the shape of the identifier', () async {
    final bodies = <Object?>[];
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/csrf') return response({'token': 't', 'headerName': 'X-CSRF-TOKEN'});
      expect(request.url.path, '/api/auth/register');
      bodies.add(jsonDecode(request.body));
      return response({}, 201);
    });
    final api = ClinicApi(client: client, origin: origin);
    addTearDown(api.close);
    await api.register('0944000100', '40719358', ' عيادة ', 'Asia/Damascus', name: ' سامر ');
    await api.register('Doctor@example.test', '40719358', 'عيادة', 'Asia/Damascus', name: 'سامر');
    expect(bodies, [
      {'phone': '0944000100', 'password': '40719358', 'clinicName': 'عيادة', 'timezone': 'Asia/Damascus', 'name': 'سامر'},
      {'email': 'Doctor@example.test', 'password': '40719358', 'clinicName': 'عيادة', 'timezone': 'Asia/Damascus', 'name': 'سامر'},
    ]);
  });

  test('the terms a doctor agreed to go with the registration, and unreadable pending terms read as none (D103)',
      () async {
    final bodies = <Object?>[];
    final api = ClinicApi(origin: origin, client: MockClient((request) async {
      switch (request.url.path) {
        case '/api/auth/csrf': return response({'token': 't', 'headerName': 'X-CSRF-TOKEN'});
        case '/api/auth/register':
          bodies.add(jsonDecode(request.body));
          return response({}, 201);
        case '/api/app/legal':
          return response({'terms': {'version': 4, 'publishedAt': '2026-12-27T10:00:00Z', 'body': 'نص'}, 'privacy': null});
        // A server from before the documents, a proxy's page, or a blocked clinic.
        case '/api/legal/pending': return http.Response('<html>', 404);
        case '/api/legal/acceptances':
          bodies.add(jsonDecode(request.body));
          return http.Response('', 204);
        default: return response({'code': 'NOT_FOUND'}, 404);
      }
    }));
    addTearDown(api.close);
    final found = await api.legal();
    expect(found.terms?.version, 4);
    expect(found.privacy, isNull);
    expect(found.all.single.body, 'نص');
    expect((await api.pendingLegal()).isEmpty, isTrue);
    await api.register('0944000100', '40719358', 'عيادة', 'Asia/Damascus', name: 'سامر',
        acceptedTerms: found.terms?.version, acceptedPrivacy: found.privacy?.version);
    await api.acceptLegal(found);
    expect(bodies, [
      {'phone': '0944000100', 'password': '40719358', 'clinicName': 'عيادة', 'timezone': 'Asia/Damascus',
        'name': 'سامر', 'acceptedTerms': 4},
      {'terms': 4},
    ]);
  });

  test('the signed-in account has its own name, and its photo is read once and replaced', () async {
    final requests = <String>[];
    final api = ClinicApi(origin: origin, client: MockClient((request) async {
      if (request.url.path == '/api/auth/csrf') {
        return response({'token': 'test', 'headerName': 'X-CSRF-TOKEN'});
      }
      requests.add('${request.method} ${request.url.path}');
      return request.method == 'GET' ? http.Response.bytes([1, 2, 3], 200) : http.Response('', 204);
    }));
    addTearDown(api.close);
    final store = ApiClinicStore(api, {...clinic, 'accountName': 'رنا', 'accountPhone': '+963944000101',
      'role': 'SECRETARY', 'jobTitle': 'سكرتيرة', 'hasPhoto': true});
    expect((store.me.name, store.me.phone, store.me.jobTitle, store.me.isClinicDoctor),
        ('رنا', '+963944000101', 'سكرتيرة', false));
    await store.loadPhoto();
    await store.loadPhoto();
    expect(store.photo.value, [1, 2, 3]);
    await store.setPhoto(Uint8List.fromList([9]));
    await store.setPhoto(null);
    await store.loadPhoto();
    expect(store.photo.value, isNull);
    expect(requests, ['GET /api/auth/photo', 'POST /api/auth/photo', 'DELETE /api/auth/photo']);

    final older = ApiClinicStore(api, clinic);
    expect(older.me.name, clinic['name'], reason: 'A server without the name still opens');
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
      return response(appointment(), 201);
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
    // Reason and note are left out when not given, so retries of older forms keep their key.
    expect(jsonDecode(bodies[0]), isNot(contains('reason')));
  });

  test('the day list reads status, reason, and notes; changes send the version', () async {
    final requests = <http.Request>[];
    final api = ClinicApi(origin: origin, client: MockClient((request) async {
      if (request.url.path == '/api/auth/csrf') {
        return response({'token': 'test', 'headerName': 'X-CSRF-TOKEN'});
      }
      requests.add(request);
      return switch (request.method) {
        'GET' => response([appointment({'status': 'CANCELLED', 'version': 2, 'reason': 'FILLING', 'note': 'سن يؤلم',
            'statusNote': 'سافر', 'patientAlerts': ['ASTHMA', 'ANTICOAGULANT'], 'visitRecorded': true})]),
        'PATCH' => response(appointment({'status': 'BOOKED', 'version': 3})),
        _ => response(appointment({'arrivalAt': '2026-11-09T14:00:00Z', 'version': 4})),
      };
    }));
    addTearDown(api.close);
    final store = ApiClinicStore(api, clinic);
    final arrival = (await store.today(DateTime(2026, 11, 8))).single;
    expect(arrival.status, ArrivalStatus.cancelled);
    expect(arrival.reason, 'حشوة', reason: 'A code from an older server reads as its name');
    expect((arrival.note, arrival.statusNote, arrival.visitRecorded, arrival.version), ('سن يؤلم', 'سافر', true, 2));
    expect(arrival.alerts, [MedicalCondition.anticoagulant, MedicalCondition.asthma]);
    expect(arrival.at.hour, 10, reason: 'clinic-local time');

    final restored = await store.changeStatus(arrival, ArrivalStatus.booked);
    expect(requests.last.url.path, '/api/appointments/arrival-id/status');
    expect(jsonDecode(requests.last.body), {'status': 'BOOKED', 'version': 2});
    await store.changeStatus(restored, ArrivalStatus.cancelled, statusNote: '  سافر ');
    expect(jsonDecode(requests.last.body), {'status': 'CANCELLED', 'version': 3, 'statusNote': 'سافر'});

    final moved = await store.reschedule(restored, store.arrival(DateTime(2026, 11, 9), 17, 0));
    expect(requests.last.method, 'PUT');
    expect(jsonDecode(requests.last.body), {'arrivalAt': '2026-11-09T14:00:00.000Z', 'version': 3});
    expect((moved.at.hour, moved.version), (17, 4));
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

  test('an attachment is checked, sent as multipart field file, and downloaded as raw bytes', () async {
    final requests = <http.Request>[];
    final png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3]);
    final api = ClinicApi(origin: origin, client: MockClient((request) async {
      if (request.url.path == '/api/auth/csrf') {
        return response({'token': 'test', 'headerName': 'X-CSRF-TOKEN'});
      }
      requests.add(request);
      if (request.method == 'GET') return http.Response.bytes(png, 200, headers: {'content-type': 'application/octet-stream'});
      return response({'id': 'file-id', 'filename': 'scan.png', 'mediaType': 'image/png', 'sizeBytes': png.length,
        'createdAt': '2026-11-08T07:30:00Z'}, 201);
    }));
    addTearDown(api.close);
    final store = ApiClinicStore(api, clinic);
    await expectLater(store.uploadAttachment('p1', filename: 'x.exe', bytes: Uint8List.fromList([1, 2, 3])),
        throwsA(isA<ApiFailure>()), reason: 'wrong type never reaches the server');
    expect(requests, isEmpty);
    final saved = await store.uploadAttachment('p1', filename: 'scan.png', bytes: png);
    expect(requests.single.url.path, '/api/patients/p1/attachments');
    expect(requests.single.headers['content-type'], startsWith('multipart/form-data'));
    final sent = latin1.decode(requests.single.bodyBytes);
    expect(sent, allOf(contains('name="file"'), contains('filename="scan.png"'), contains('image/png')));
    expect((saved.mediaType, saved.isImage), ('image/png', true));
    expect(await store.downloadAttachment('p1', saved), png);
  });

  test('rejects nonexistent and repeated clinic wall-clock times', () {
    final api = ClinicApi(origin: origin, client: MockClient((request) async => response({})));
    addTearDown(api.close);
    final store = ApiClinicStore(api, {'name': 'Synthetic', 'timezone': 'America/New_York'});
    expect(() => store.arrival(DateTime(2026, 3, 8), 2, 30), throwsA(isA<ApiFailure>()));
    expect(() => store.arrival(DateTime(2026, 11, 1), 1, 30), throwsA(isA<ApiFailure>()));
  });
}
