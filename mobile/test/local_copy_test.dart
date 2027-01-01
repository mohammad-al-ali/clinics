import 'dart:io';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/local/database.dart';
import 'package:clinics_mobile/local/local_copy.dart';
import 'package:clinics_mobile/local/open_native.dart';
import 'package:clinics_mobile/local/synced_store.dart';
import 'package:clinics_mobile/prescriptions.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'offline_support.dart';

/// Today at this clock time in the clinic (UTC+3), as the server writes it.
String _at(int hour, {int days = 0}) {
  final now = DateTime.now().toUtc().add(const Duration(hours: 3));
  return DateTime.utc(now.year, now.month, now.day + days, hour - 3).toIso8601String();
}

String _day([int days = 0]) => _at(12, days: days).substring(0, 10);

Map<String, Object?> _patient(String id, String name, int hour, {String? birthDate}) => {
  'id': id, 'name': name, 'phone': '+96394400000$id', 'createdAt': _at(hour, days: -3), 'version': 0,
  if (birthDate != null) ...{'birthDate': birthDate, 'sex': 'FEMALE'},
};

Map<String, Object?> _entry(String id, String patient, String kind, String amount, int hour,
    {String currency = 'SYP', String? visit, String? reverses, int days = 0}) => {
  'id': id, 'patientId': patient, 'kind': kind, 'amount': amount, 'currency': currency, 'date': _day(days),
  'createdAt': _at(hour, days: days), 'visitId': ?visit, 'reversesId': ?reverses,
};

void _fill(FakeServer server) {
  server.items.addAll({
    'PATIENT': [_patient('1', 'فاطمة الاختبار', 9, birthDate: '1990-01-01'), _patient('2', 'سليم التجربة', 10),
      _patient('3', 'هدى المثال', 11)],
    'MEDICAL_HISTORY': [{'patientId': '1', 'alerts': ['ALLERGY_PENICILLIN'], 'conditions': <String>[], 'version': 1}],
    'APPOINTMENT': [
      {'id': 'b', 'patientId': '2', 'arrivalAt': _at(12), 'status': 'BOOKED', 'reason': 'فحص', 'version': 0,
        'createdAt': _at(8, days: -1)},
      {'id': 'a', 'patientId': '1', 'arrivalAt': _at(9), 'status': 'ARRIVED', 'reason': 'تنظيف', 'version': 0,
        'createdAt': _at(8, days: -1)},
    ],
    'VISIT': [{'id': 'v1', 'patientId': '1', 'occurredAt': _at(9), 'createdAt': _at(9), 'planItemId': 'p1',
      'procedures': [{'description': 'سحب عصب', 'toothCode': '36'}]}],
    'TREATMENT_PLAN': [{'patientId': '1', 'items': [{'id': 'p1', 'description': 'سحب عصب', 'status': 'IN_PROGRESS',
      'sortOrder': 0, 'version': 1, 'plannedVisits': 3, 'estimate': {'amount': '90000.00', 'currency': 'SYP'},
      'createdAt': _at(8), 'updatedAt': _at(8)}]}],
    'LEDGER_ENTRY': [
      _entry('e1', '1', 'CHARGE', '50000.00', 9, visit: 'v1'),
      _entry('e2', '1', 'PAYMENT', '20000.00', 10),
      _entry('e3', '1', 'PAYMENT', '5000.00', 11),
      _entry('e4', '1', 'PAYMENT', '5000.00', 12, reverses: 'e3'),
      _entry('e5', '2', 'CHARGE', '70.00', 13, currency: 'USD', days: -1),
      _entry('e6', '3', 'PAYMENT', '10.00', 14, currency: 'USD', days: -1),
    ],
    'EXPENSE': [
      {'id': 'x1', 'amount': '4000.00', 'currency': 'SYP', 'category': 'مواد', 'date': _day(), 'createdAt': _at(9),
        'version': 0, 'cancelled': false},
      {'id': 'x2', 'amount': '9000.00', 'currency': 'SYP', 'category': 'إيجار', 'date': _day(), 'createdAt': _at(10),
        'version': 1, 'cancelled': true},
    ],
  });
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeServer server;
  late LocalCopy copy;
  setUp(() async {
    server = FakeServer()..signedIn = true;
    _fill(server);
    copy = LocalCopy(LocalDatabase(NativeDatabase.memory()));
    await copy.load();
  });
  tearDown(() => copy.close());

  Future<int> rows([String? kind]) async =>
      (await copy.db.select(copy.db.items).get()).where((row) => kind == null || row.kind == kind).length;

  test('the file is encrypted, and another key does not open it', () async {
    final folder = await Directory.systemTemp.createTemp('clinics');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/clinic.db');
    final kept = LocalCopy(LocalDatabase(encryptedDatabase(file, 'ab' * 32)));
    await kept.load();
    await kept.pull(server.api, server.me);
    await kept.close();
    final raw = String.fromCharCodes(await file.readAsBytes());
    expect(raw.length, greaterThan(4000));
    expect(raw, isNot(contains('SQLite format 3')));
    expect(raw, isNot(contains('+963944')));

    final other = LocalDatabase(encryptedDatabase(file, 'cd' * 32));
    await expectLater(other.select(other.facts).get(), throwsA(predicate((error) => !'$error'.contains('cdcd'))));
    await other.close();
    final again = LocalCopy(LocalDatabase(encryptedDatabase(file, 'ab' * 32)));
    await again.load();
    expect(again.ready, isTrue);
    expect(await again.one('PATIENT', '1'), isNotNull);
    await again.close();
  });

  test('a dropped first download goes on from its page, and what changed meanwhile arrives', () async {
    server.failAt = 2; // The second page of the patients.
    await expectLater(copy.pull(server.api, server.me), throwsA(isA<ApiFailure>()));
    expect(copy.ready, isFalse);
    expect(await rows('PATIENT'), 2);
    // Renamed between the two halves, after its page was read.
    server.change('PATIENT', _patient('1', 'فاطمة الجديدة', 9));
    server.asked.clear();
    await copy.pull(server.api, server.me);
    expect(copy.ready, isTrue);
    expect(copy.synced.value, isNotNull);
    expect(server.asked.where((path) => path.contains('kind=PATIENT')).single, contains('after=2'));
    expect(await rows('PATIENT'), 3);
    expect((await copy.one('PATIENT', '1'))!['name'], 'فاطمة الجديدة');
  });

  test('fewer permissions, or another clinic, leave nothing behind', () async {
    await copy.pull(server.api, server.me);
    expect(await rows('LEDGER_ENTRY'), 6);
    server..role = 'STAFF'..permissions = secretaryKeys;
    await copy.pull(server.api, server.me);
    for (final kind in ['LEDGER_ENTRY', 'EXPENSE', 'TREATMENT_PLAN', 'VISIT', 'MEDICAL_HISTORY']) {
      expect(await rows(kind), 0, reason: kind);
    }
    expect(await rows('PATIENT'), 3);
    server..clinic = 'c2'..items.clear();
    await copy.pull(server.api, server.me);
    expect(await rows(), 0);
  });

  test('only someone who is not alone in the clinic has to connect after seven days', () async {
    var now = DateTime.now();
    final timed = LocalCopy(LocalDatabase(NativeDatabase.memory()), now: () => now);
    addTearDown(timed.close);
    await timed.load();
    await timed.pull(server.api, server.me);
    now = now.add(const Duration(days: 8));
    expect(timed.overdue, isFalse, reason: 'the only doctor is never locked out');
    server.colleagues = true;
    await timed.pull(server.api, server.me);
    now = now.add(const Duration(days: 6));
    expect(timed.overdue, isFalse);
    now = now.add(const Duration(days: 1));
    expect(timed.overdue, isTrue);
    await timed.used();
    now = now.subtract(const Duration(days: 5));
    expect(timed.overdue, isTrue, reason: 'a clock set back buys no time');
  });

  group('without a connection', () {
    late SyncedClinicStore store;
    setUp(() async {
      await copy.pull(server.api, server.me);
      store = SyncedClinicStore(server.api, server.me, copy);
      server.down = true;
    });
    tearDown(() => store.close());

    test('patients and the day are read as the server gives them', () async {
      expect([for (final each in await store.search('')) each.id], ['3', '2', '1']);
      expect(readingCopy.value, isNotNull);
      expect([for (final each in await store.search('فاطمه')) each.id], ['1'], reason: 'ة and ه are one letter');
      expect([for (final each in await store.search('944000002')) each.id], ['2']);
      final day = await store.today(store.now());
      expect([for (final each in day) each.id], ['a', 'b']);
      expect(day.first.visitRecorded, isTrue);
      expect(day.first.patient.name, 'فاطمة الاختبار');
      expect(day.last.visitRecorded, isFalse);
      // Older than the phone keeps: a failure, never an empty day.
      await expectLater(store.today(store.now().subtract(const Duration(days: 90))), throwsA(isA<ApiFailure>()));
    });

    test('money and the plan add up as on the server', () async {
      expect(await store.balances('1'), {Currency.syp: '30000.00', Currency.usd: '0.00'});
      final ledger = await store.ledger('1');
      expect([for (final each in ledger) each.id], ['e4', 'e3', 'e2', 'e1']);
      expect([for (final each in ledger) each.reversed], [false, true, false, false]);
      final owed = await store.outstanding();
      expect([for (final each in owed.patients) each.patientId], ['1', '2']);
      expect(owed.totals, {Currency.syp: '30000.00', Currency.usd: '70.00'});
      expect([for (final each in (await store.outstanding(credit: true)).patients) each.amount], ['-10.00']);
      final item = (await store.treatmentPlan('1')).single;
      expect((item.visitsDone, item.charged?.amount, item.nextShare?.amount), (1, '50000.00', '20000.00'));
      final summary = await store.expenseSummary(store.now(), store.now());
      expect(summary.expenses[Currency.syp], '4000.00', reason: 'a cancelled expense is not counted');
      expect(summary.income?[Currency.syp], '20000.00');
      expect(summary.net?[Currency.syp], '16000.00');
      final today = await store.activity(store.now(), store.now());
      expect((today.booked, today.arrived, today.visits), (1, 1, 1));
      expect(today.collected[Currency.syp], '20000.00');
    });

    test('a return of the connection brings the changes and clears the line', () async {
      await store.search('');
      expect(store.offline, isTrue);
      server.asked.clear();
      await store.getPatient('1');
      expect(server.asked, isEmpty, reason: 'nobody waits for a server that is known to be away');
      server..down = false..change('PATIENT', _patient('4', 'رنا الجديدة', 12));
      expect(await store.sync(), isTrue);
      expect(store.offline, isFalse);
      expect(readingCopy.value, isNull);
      expect(await rows('PATIENT'), 4);
    });
  });

  group('changes made without a connection', () {
    late SyncedClinicStore store;
    setUp(() async {
      await copy.pull(server.api, server.me);
      store = SyncedClinicStore(server.api, server.me, copy);
      server.down = true;
    });
    tearDown(() => store.close());

    test('are shown at once, and sent in order with the ids chosen here', () async {
      final patient = await store.createPatient(const PatientDetails(name: 'رنا الجديدة', sex: Sex.female));
      await store.book(store.now(), patient: patient, reason: 'فحص');
      await store.recordVisit('1', occurredAt: store.now(), notes: 'مراجعة', fee: const Money('1000', Currency.syp));
      await store.recordPayment(patient.id, amount: '500', currency: Currency.syp);
      expect(copy.waiting, 4);
      expect((await store.getPatient(patient.id)).name, 'رنا الجديدة');
      expect((await store.today(store.now())).length, 3);
      expect(await store.balances('1'), containsPair(Currency.syp, '31000.00'));
      expect(await store.balances(patient.id), containsPair(Currency.syp, '-500.00'));

      server.down = false;
      expect(await store.sync(), isTrue);
      expect(copy.waiting, 0);
      expect([for (final each in server.writes) each.path], ['/api/patients', '/api/appointments',
        '/api/patients/1/visits', '/api/patients/${patient.id}/payments']);
      expect(server.writes.first.key, patient.id);
      expect(server.writes[1].body['patientId'], patient.id);
    });

    test('that are refused come off the phone, with what was built on them, and the rest is sent', () async {
      final patient = await store.createPatient(const PatientDetails(name: 'رنا الجديدة', sex: Sex.female));
      await store.book(store.now(), patient: patient);
      await store.recordPayment('1', amount: '500', currency: Currency.syp);
      server..down = false..refuses['/api/patients'] = 'IDEMPOTENCY_CONFLICT';
      await store.sync();
      expect([for (final each in copy.changes.value) each.refused], ['IDEMPOTENCY_CONFLICT', 'BLOCKED']);
      expect(await copy.one('PATIENT', patient.id), isNull);
      expect(await rows('APPOINTMENT'), 2);
      expect(server.writes.single.path, '/api/patients/1/payments');
      await copy.discard(copy.changes.value.first.seq);
      expect(copy.changes.value, hasLength(1));
    });

    test('number a prescription with the phone code and warn from the history on the phone', () async {
      await store.saveMedicalHistory('1', conditions: const [], version: 1,
          allergies: const [{'class': 'ALLERGY_OTHER', 'note': 'ibuprofen'}]);
      const lines = [PrescriptionLine(medicine: 'Ibuprofen 400')];
      expect((await store.checkPrescription('1', lines)).single.line, 0);
      final written = await store.issuePrescription('1', 'rx1', lines: lines);
      expect((written.phoneCode, written.phoneNumber, written.warnings.length), (2, 1, 1));
      expect((await store.issuePrescription('1', 'rx1', lines: lines)).phoneNumber, 1);
      expect((await store.issuePrescription('1', 'rx2', lines: lines)).phoneNumber, 2);
    });

    test('keep an edit of the history and a tooth over what the phone had', () async {
      await store.saveMedicalHistory('1', conditions: const [], details: 'ملاحظة', version: 1);
      await store.saveTooth('1', '36', state: ToothState.crown, version: 0);
      expect((await store.medicalHistory('1')).details, 'ملاحظة');
      expect((await store.toothChart('1')).teeth.single.version, 1);
    });
  });

  test('a secretary books without a connection, and takes no money', () async {
    server..role = 'STAFF'..permissions = secretaryKeys;
    await copy.pull(server.api, server.me);
    server.down = true;
    final store = SyncedClinicStore(server.api, server.me, copy);
    addTearDown(store.close);
    await store.book(store.now(), name: 'مريض جديد');
    expect(copy.waiting, 1);
    await expectLater(store.recordPayment('1', amount: '5', currency: Currency.syp), throwsA(isA<ApiFailure>()));
  });

  test('a refusal of the server is shown, not covered by the copy', () async {
    await copy.pull(server.api, server.me);
    final store = SyncedClinicStore(server.api, server.me, copy);
    addTearDown(store.close);
    await expectLater(store.getPatient('1'),
        throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'ACCESS_DENIED')));
    expect(store.offline, isFalse);
  });

  test('a secretary has no money on the phone, connected or not', () async {
    server..role = 'STAFF'..permissions = secretaryKeys;
    await copy.pull(server.api, server.me);
    server.down = true;
    final store = SyncedClinicStore(server.api, server.me, copy);
    addTearDown(store.close);
    await expectLater(store.balances('1'), throwsA(isA<ApiFailure>()));
    await expectLater(store.outstanding(), throwsA(isA<ApiFailure>()));
    expect((await store.today(store.now())).length, 2);
  });
}
