import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:timezone/timezone.dart' as tz;

import '../api.dart';
import '../clinic.dart';
import '../codes.dart';
import '../diagnosis.dart';
import '../expenses.dart';
import '../l10n/app_strings.dart';
import 'package:uuid/uuid.dart';
import '../letterhead.dart';
import '../money.dart';
import '../prescriptions.dart';
import '../price_list.dart';
import 'allergy_check.dart';
import 'changes.dart';
import 'local_copy.dart';

/// Set while the screens show the phone's own copy: when that copy last heard from the server. The app draws a line
/// that says so, because a reader must know that a newer change may be missing.
final readingCopy = ValueNotifier<DateTime?>(null);

/// How many changes wait on this phone, and how many the server refused.
final phoneChanges = ValueNotifier<({int waiting, int refused})>((waiting: 0, refused: 0));

/// The clinic of the signed-in account with a copy on this phone (OFFLINE_SYNC.md). A read asks the server and falls
/// back to the copy when there is no answer; without a connection the copy answers at once. Writes still need the
/// server. What the copy does not hold, files and older appointments for example, fails as it does online.
class SyncedClinicStore extends ApiClinicStore {
  SyncedClinicStore(ClinicApi api, this.clinic, this.copy, {bool offline = false, this.reconnect,
    this.onPinChanged}) : super(api, clinic) {
    copy.changes.addListener(_count);
    _count();
    if (offline) _lost();
  }

  void _count() {
    if (_closed) return;
    final waiting = copy.waiting;
    phoneChanges.value = (waiting: waiting, refused: copy.changes.value.length - waiting);
  }

  final Map<String, dynamic> clinic;
  final LocalCopy copy;

  /// Opens the session again after the app was opened without the server. Null when there is one.
  Future<void> Function()? reconnect;

  /// The PIN also opens the copy, so it follows a new one.
  final Future<void> Function(String pin)? onPinChanged;

  @override
  Future<void> changeOwnPin(String current, String pin) async {
    await super.changeOwnPin(current, pin);
    await onPinChanged?.call(pin);
  }

  /// How long a screen waits for the server before it shows the copy.
  static const patience = Duration(seconds: 4);

  bool _offline = false;
  bool _closed = false;
  bool get offline => _offline;

  /// Whether the copy may stand in for the server now.
  bool get _usable => copy.ready && !copy.overdue && !_closed;

  /// The phone says it has no network, so nobody waits for the server.
  void networkLost() => _lost();

  void _lost() {
    if (!_usable) return;
    _offline = true;
    readingCopy.value = copy.synced.value;
  }

  void _found() {
    if (_closed) return;
    _offline = false;
    readingCopy.value = null;
  }

  Future<bool>? _syncing;

  /// Brings the copy up to date; false when the server did not answer. Called when the app opens or returns, after a
  /// save, when the network is back, and from time to time.
  Future<bool> sync() => _syncing ??= () async {
    if (_closed) return false;
    try {
      await reconnect?.call();
      if (_closed) return false;
      reconnect = null;
      final sent = copy.waiting > 0;
      await copy.pull(api, clinic);
      final was = _offline || sent;
      _found();
      return was;
    } on ApiFailure catch (failure) {
      if (failure.uncertain) _lost();
      return false;
    } on Object {
      // Locked or signed out in the middle of it.
      if (!_closed && !copy.closed) rethrow;
      return false;
    }
  }().whenComplete(() => _syncing = null);

  /// Asked for by the person: like [sync], and the screens are told to read again.
  Future<void> syncNow() async {
    if (await sync()) onSynced?.call();
  }

  /// Set by the app, to refresh what is on screen.
  void Function()? onSynced;

  /// The session is over: nothing here speaks for the screens any more.
  void close() {
    _closed = true;
    copy.changes.removeListener(_count);
    readingCopy.value = null;
    phoneChanges.value = (waiting: 0, refused: 0);
  }

  Future<T> _read<T>(Future<T> Function() ask, Future<T?> Function() local) async {
    if (!_usable) return ask();
    // While a change waits, the server does not know all that the phone does.
    if (_offline || copy.waiting > 0) {
      final kept = await local();
      return kept ?? await ask();
    }
    try {
      return await ask().timeout(patience);
    } on ApiFailure catch (failure) {
      if (!failure.uncertain) rethrow;
      final kept = await local();
      if (kept == null) rethrow;
      _lost();
      return kept;
    } on TimeoutException {
      final kept = await local();
      if (kept == null) throw ApiFailure('NETWORK', appStrings.apiNoConnection, uncertain: true);
      _lost();
      return kept;
    }
  }

  static String _date(DateTime day) => '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  tz.TZDateTime _start(DateTime day, [int days = 0]) => tz.TZDateTime(location, day.year, day.month, day.day + days);

  // Changes. The server is tried first, as always; without an answer the change waits on the phone.

  /// Whether a change of this kind may wait: the copy must stand in for the server, and the account may make it.
  bool _mayQueue(String permission) => _usable && can(permission);

  /// Sends [change], or keeps it. A refusal of the server is thrown to the form, as without a copy.
  /// Answers with what the server said, or null when the change waits.
  Future<Object?> _write(Change change) async {
    if (!_offline && copy.waiting == 0) {
      try {
        final answer = await api.request(change.method, change.path, body: change.body, headers: change.headers,
            timeout: const Duration(seconds: 8));
        await copy.show(change);
        return answer;
      } on ApiFailure catch (failure) {
        if (!failure.uncertain) rethrow;
        _lost();
      }
    }
    await copy.queue(change);
    if (!_offline) unawaited(sync());
    return null;
  }

  static const _uuid = Uuid();

  static String _stamp() => DateTime.now().toUtc().toIso8601String();

  static String? _text(String? value) => value == null || value.trim().isEmpty ? null : value.trim();

  static Map<String, dynamic> _without(Map<String, dynamic> item) => {
    for (final MapEntry(:key, :value) in item.entries) if (value != null) key: value,
  };

  @override
  Future<Patient> createPatient(PatientDetails details) async {
    if (!_mayQueue('PATIENTS_WRITE')) return super.createPatient(details);
    final id = _uuid.v4();
    final body = details.toJson();
    final item = _without({...body, 'id': id, 'createdAt': _stamp(), 'version': 0});
    final answer = await _write(Change(ChangeKind.patient, 'POST', '/api/patients', body,
        [Effect('PATIENT', id, null, item)], key: id, who: details.name.trim()));
    return Patient.fromJson(answer as Map<String, dynamic>? ?? _patient(item, null));
  }

  @override
  Future<Patient> updatePatient(Patient patient, PatientDetails details) async {
    final before = _mayQueue('PATIENTS_WRITE') ? await copy.one('PATIENT', patient.id) : null;
    if (before == null) return super.updatePatient(patient, details);
    final body = {...details.toJson(), 'version': patient.version};
    const edited = {'name', 'phone', 'sex', 'birthDate', 'birthDateEstimated', 'address', 'occupation',
      'referralSource', 'notes'};
    final after = _without({
      for (final MapEntry(:key, :value) in before.entries) if (!edited.contains(key)) key: value,
      ...body, 'version': patient.version + 1,
    });
    final answer = await _write(Change(ChangeKind.patientEdit, 'PUT', '/api/patients/${patient.id}', body,
        [Effect('PATIENT', patient.id, before, after)], who: details.name.trim()));
    return Patient.fromJson(answer as Map<String, dynamic>?
        ?? _patient(after, await copy.one('MEDICAL_HISTORY', patient.id)));
  }

  @override
  Future<Arrival> book(DateTime at, {Patient? patient, String? name, String? phone, String? reason,
      String? note}) async {
    if (!_mayQueue('APPOINTMENTS_WRITE') || patient == null && !can('PATIENTS_WRITE')) {
      return super.book(at, patient: patient, name: name, phone: phone, reason: reason, note: note);
    }
    final id = _uuid.v4();
    final patientId = patient?.id ?? _uuid.v4();
    final who = patient?.name ?? name!.trim();
    final body = {
      if (patient != null) 'patientId': patient.id
      else 'newPatient': {'id': patientId, 'name': who, 'phone': ?_text(phone)},
      'arrivalAt': at.toUtc().toIso8601String(), 'reason': ?_text(reason), 'note': ?_text(note),
    };
    final item = _without({'id': id, 'patientId': patientId, 'arrivalAt': body['arrivalAt'], 'status': 'BOOKED',
      'version': 0, 'reason': _text(reason), 'note': _text(note), 'createdAt': _stamp()});
    final answer = await _write(Change(ChangeKind.booking, 'POST', '/api/appointments', body, [
      if (patient == null) Effect('PATIENT', patientId, null,
          _without({'id': patientId, 'name': who, 'phone': _text(phone), 'createdAt': _stamp(), 'version': 0})),
      Effect('APPOINTMENT', id, null, item),
    ], key: id, who: who));
    if (answer is Map) return Arrival.fromJson(answer, local);
    return Arrival.fromJson({...item, 'patientName': who, 'patientPhone': patient?.phone ?? _text(phone),
      'patientProfileIncomplete': patient == null}, local);
  }

  Future<Arrival> _edit(Arrival arrival, ChangeKind what, String method, String path, Map<String, Object?> body,
      Map<String, dynamic> changes, Future<Arrival> Function() online) async {
    final before = _mayQueue('APPOINTMENTS_WRITE') ? await copy.one('APPOINTMENT', arrival.id) : null;
    if (before == null) return online();
    final after = _without({...before, ...changes, 'version': arrival.version + 1});
    final answer = await _write(Change(what, method, path, body, [Effect('APPOINTMENT', arrival.id, before, after)],
        who: arrival.patient.name));
    if (answer is Map) return Arrival.fromJson(answer, local);
    return Arrival.fromJson({...after, 'patientName': arrival.patient.name, 'patientPhone': arrival.patient.phone,
      'patientProfileIncomplete': arrival.profileIncomplete, 'visitRecorded': arrival.visitRecorded}, local);
  }

  @override
  Future<Arrival> changeStatus(Arrival arrival, ArrivalStatus status, {String? statusNote}) => _edit(arrival,
      ChangeKind.status, 'PATCH', '/api/appointments/${arrival.id}/status',
      {'status': status.wire, 'version': arrival.version, 'statusNote': ?_text(statusNote)},
      {'status': status.wire, 'statusNote': _text(statusNote)},
      () => super.changeStatus(arrival, status, statusNote: statusNote));

  @override
  Future<Arrival> reschedule(Arrival arrival, DateTime at) => _edit(arrival, ChangeKind.schedule, 'PUT',
      '/api/appointments/${arrival.id}/schedule',
      {'arrivalAt': at.toUtc().toIso8601String(), 'version': arrival.version},
      {'arrivalAt': at.toUtc().toIso8601String()}, () => super.reschedule(arrival, at));

  Future<LedgerEntry> _money(ChangeKind what, String kind, String patientId, String path, String amount,
      Currency currency, DateTime? date, Map<String, Object?> more) async {
    final id = _uuid.v4();
    final body = {'amount': amount, 'currency': currency.wire, ...more, if (date != null) 'date': _date(date)};
    final item = _without({'id': id, 'patientId': patientId, 'kind': kind, 'amount': fromCents(toCents(amount)),
      'currency': currency.wire, 'date': _date(date ?? now()), 'method': more['method'], 'note': more['note'],
      'createdAt': _stamp()});
    final patient = await copy.one('PATIENT', patientId);
    final answer = await _write(Change(what, 'POST', path, body, [Effect('LEDGER_ENTRY', id, null, item)], key: id,
        who: patient?['name'] as String?));
    return LedgerEntry.fromJson(answer as Map? ?? {...item, 'reversed': false});
  }

  @override
  Future<LedgerEntry> recordPayment(String patientId, {required String amount, required Currency currency,
      PaymentMethod method = PaymentMethod.cash, DateTime? date, String? note}) {
    if (!_mayQueue('FINANCE_WRITE')) {
      return super.recordPayment(patientId, amount: amount, currency: currency, method: method, date: date, note: note);
    }
    return _money(ChangeKind.payment, 'PAYMENT', patientId, '/api/patients/$patientId/payments', amount, currency, date,
        {'method': method.wire, 'note': ?_text(note)});
  }

  @override
  Future<LedgerEntry> addCharge(String patientId, {required String amount, required Currency currency, DateTime? date,
      String? note}) {
    if (!_mayQueue('FINANCE_WRITE')) {
      return super.addCharge(patientId, amount: amount, currency: currency, date: date, note: note);
    }
    return _money(ChangeKind.charge, 'CHARGE', patientId, '/api/patients/$patientId/charges', amount, currency, date,
        {'note': ?_text(note)});
  }

  // Prescriptions.

  /// The body of each prescription tried, by its id and words, so that trying again sends the same number.
  final _written = <String, Change>{};

  @override
  Future<List<PrescriptionWarning>> checkPrescription(String patientId, List<PrescriptionLine> lines) =>
      _read(() => super.checkPrescription(patientId, lines), () async {
        if (!can('MEDICAL_READ')) return null;
        final found = allergyWarnings([for (final line in lines) line.medicine],
            await copy.one('MEDICAL_HISTORY', patientId));
        return [for (final each in found) ?PrescriptionWarning.tryParse(each)];
      });

  /// A phone numbers what it writes with its own code, connected or not, and checks allergies against its copy.
  @override
  Future<Prescription> issuePrescription(String patientId, String id, {required List<PrescriptionLine> lines,
      String? note, String? visitId}) async {
    final code = copy.phoneCode;
    if (code == null || !_mayQueue('PRESCRIPTIONS_WRITE') || !can('MEDICAL_READ') || !can('PRESCRIPTIONS_READ')) {
      return super.issuePrescription(patientId, id, lines: lines, note: note, visitId: visitId);
    }
    final words = {
      'visitId': ?visitId,
      'lines': [for (final line in lines) line.toJson()],
      'note': ?_text(note),
    };
    final found = allergyWarnings([for (final line in lines) line.medicine],
        await copy.one('MEDICAL_HISTORY', patientId));
    final fingerprint = '$id ${jsonEncode(words)}';
    var change = _written[fingerprint];
    if (change == null) {
      final number = await copy.takePrescriptionNumber();
      final at = _stamp();
      final item = _without({'id': id, 'patientId': patientId, 'visitId': visitId, 'number': 0, 'phoneCode': code,
        'phoneNumber': number, 'status': 'ISSUED', 'issuedAt': at, 'note': _text(note), 'warningCount': found.length,
        'lines': words['lines']});
      change = _written[fingerprint] = Change(ChangeKind.prescription, 'POST', '/api/patients/$patientId/prescriptions',
          {...words, 'phone': {'code': code, 'number': number}, 'issuedAt': at},
          [Effect('PRESCRIPTION', id, null, item)], key: id, who: await _nameOf(patientId));
    }
    final answer = await _write(change);
    return Prescription.fromJson(answer as Map? ?? {...change.effects.single.after!, 'warnings': found}, local);
  }

  Future<String?> _nameOf(String patientId) async => (await copy.one('PATIENT', patientId))?['name'] as String?;

  /// A visit and its fee go together. The tooth chart and the plan it touches are read again once the server has it.
  @override
  Future<DentalVisit> recordVisit(String patientId, {required DateTime occurredAt,
      List<VisitItem> procedures = const [], String? notes, Money? fee, String? planItemId}) async {
    if (!_mayQueue('VISITS_WRITE') || fee != null && !can('FINANCE_WRITE')) {
      return super.recordVisit(patientId, occurredAt: occurredAt, procedures: procedures, notes: notes, fee: fee,
          planItemId: planItemId);
    }
    final id = _uuid.v4();
    final feeId = _uuid.v4();
    final at = occurredAt.toUtc().toIso8601String();
    final body = {
      'planItemId': ?planItemId,
      'occurredAt': at,
      'notes': ?_text(notes),
      if (procedures.isNotEmpty) 'procedures': [for (final item in procedures) item.toJson()],
      if (fee != null) ...{'fee': fee.toJson(), 'feeEntryId': feeId},
    };
    final item = _without({'id': id, 'patientId': patientId, 'occurredAt': at, 'createdAt': _stamp(),
      'notes': _text(notes), 'procedures': [for (final each in procedures) each.toJson()], 'planItemId': planItemId});
    final answer = await _write(Change(ChangeKind.visit, 'POST', '/api/patients/$patientId/visits', body, [
      Effect('VISIT', id, null, item),
      if (fee != null) Effect('LEDGER_ENTRY', feeId, null, {'id': feeId, 'patientId': patientId, 'kind': 'CHARGE',
        'amount': fromCents(toCents('${fee.toJson()['amount']}')), 'currency': '${fee.toJson()['currency']}',
        'date': _date(occurredAt), 'visitId': id, 'createdAt': _stamp()}),
    ], key: id, who: await _nameOf(patientId)));
    return DentalVisit.fromJson(answer as Map? ?? item, local);
  }

  @override
  Future<MedicalHistory> saveMedicalHistory(String patientId, {required List<MedicalCondition> conditions,
      String? medications, String? details, required int version, List<String> otherConditions = const [],
      List<Map<String, dynamic>> allergies = const []}) async {
    if (!_mayQueue('MEDICAL_WRITE') || !can('MEDICAL_READ')) {
      return super.saveMedicalHistory(patientId, conditions: conditions, medications: medications, details: details,
          version: version, otherConditions: otherConditions, allergies: allergies);
    }
    final ticked = [for (final condition in conditions) condition.wire];
    final body = {
      'conditions': ticked,
      'medications': ?_text(medications),
      'details': ?_text(details),
      if (otherConditions.isNotEmpty) 'otherConditions': otherConditions,
      if (allergies.isNotEmpty) 'allergies': allergies,
      'version': version,
    };
    final before = await copy.one('MEDICAL_HISTORY', patientId);
    // What the interview raised stays raised until the server works the alerts out again.
    final raised = {
      for (final code in before?['alerts'] as List? ?? const [])
        if (!(before?['conditions'] as List? ?? const []).contains(code)) code,
    };
    final after = _without({
      'answers': before?['answers'] ?? {}, 'steps': before?['steps'] ?? {}, 'medicines': before?['medicines'] ?? [],
      'patientId': patientId, 'conditions': ticked, 'alerts': [...ticked, ...raised.where((c) => !ticked.contains(c))],
      'allergies': allergies, 'medications': _text(medications), 'details': _text(details),
      'otherConditions': otherConditions, 'reviewedAt': _stamp(), 'version': version + 1,
    });
    final answer = await _write(Change(ChangeKind.medical, 'PUT', '/api/patients/$patientId/medical-history', body,
        [Effect('MEDICAL_HISTORY', patientId, before, after)], who: await _nameOf(patientId)));
    return MedicalHistory.fromJson(answer as Map<String, dynamic>? ?? {...after, 'recorded': true});
  }

  @override
  Future<Tooth> saveTooth(String patientId, String tooth, {required ToothState state,
      List<ToothSurface> surfaces = const [], String? note, required int version}) async {
    if (!_mayQueue('VISITS_WRITE') || !can('VISITS_READ')) {
      return super.saveTooth(patientId, tooth, state: state, surfaces: surfaces, note: note, version: version);
    }
    final marked = [for (final surface in ToothSurface.values) if (surfaces.contains(surface)) surface.wire];
    final body = {'state': state.wire, 'surfaces': marked, 'note': ?_text(note), 'version': version};
    final before = await copy.one('TOOTH_CHART', patientId);
    final saved = _without({'tooth': tooth, 'state': state.wire, 'surfaces': marked, 'note': _text(note),
      'updatedAt': _stamp(), 'version': version + 1});
    final after = {'patientId': patientId, 'teeth': [
      for (final each in before?['teeth'] as List? ?? const []) if ((each as Map)['tooth'] != tooth) each,
      saved,
    ]};
    final answer = await _write(Change(ChangeKind.tooth, 'PUT', '/api/patients/$patientId/tooth-chart/$tooth', body,
        [Effect('TOOTH_CHART', patientId, before, after)], who: await _nameOf(patientId)));
    final result = Tooth.tryParse(answer as Map? ?? saved, local);
    if (result == null) throw ApiFailure('RESPONSE', appStrings.apiUnexpectedResponse, uncertain: true);
    return result;
  }

  @override
  Future<PlanItem> savePlanItem(String patientId, PlanItem item) async {
    if (!_mayQueue('VISITS_WRITE') || !can('VISITS_READ')) return super.savePlanItem(patientId, item);
    final body = item.toJson();
    final before = await copy.one('TREATMENT_PLAN', patientId);
    final saved = _without({...body, 'id': item.id, 'version': item.version + 1});
    final items = [...before?['items'] as List? ?? const []];
    final index = items.indexWhere((each) => (each as Map)['id'] == item.id);
    index < 0 ? items.add(saved) : items[index] = saved;
    final answer = await _write(Change(ChangeKind.plan, 'PUT',
        '/api/patients/$patientId/treatment-plan/items/${item.id}', body,
        [Effect('TREATMENT_PLAN', patientId, before, {'patientId': patientId, 'items': items})],
        who: await _nameOf(patientId)));
    return pricedPlanItem(PlanItem.fromJson(answer as Map? ?? {...saved, 'visitsDone': item.visitsDone}));
  }

  // Patients and appointments.

  Map<String, dynamic> _patient(Map<String, dynamic> patient, Map<String, dynamic>? history) => {
    ...patient, 'alerts': history?['alerts'], 'medicalHistoryRecorded': history != null,
  };

  /// Null when a patient's name is missing, as for an account that may not read patients: the server names them.
  Future<List<Arrival>?> _arrivals(List<Map<String, dynamic>> rows, {Set<String> visited = const {}}) async {
    final ids = [for (final row in rows) row['patientId'] as String];
    final patients = await copy.byId('PATIENT', ids);
    final histories = await copy.byId('MEDICAL_HISTORY', ids);
    if (ids.any((id) => !patients.containsKey(id))) return null;
    return [
      for (final row in rows) Arrival.fromJson({
        ...row,
        'patientName': patients[row['patientId']]!['name'], 'patientPhone': patients[row['patientId']]!['phone'],
        'patientAlerts': histories[row['patientId']]?['alerts'],
        'patientProfileIncomplete': patients[row['patientId']]!['sex'] == null
            || patients[row['patientId']]!['birthDate'] == null,
        'visitRecorded': visited.contains(row['patientId']),
      }, local),
    ];
  }

  /// Whether the copy has every appointment of these days. An empty day would otherwise read as a free one.
  bool _covers(DateTime from, DateTime to) {
    final today = _start(now());
    return !_start(from).isBefore(_start(today, 1 - daysBack)) && !_start(to).isAfter(_start(today, daysAhead - 1));
  }

  @override
  Future<List<Arrival>> today(DateTime day) => _read(() => super.today(day), () async {
    if (!_covers(day, day)) return null;
    final from = _start(day), to = _start(day, 1);
    final visits = await copy.list('VISIT', from: from, to: to);
    return _arrivals(await copy.list('APPOINTMENT', from: from, to: to, oldestFirst: true),
        visited: {for (final visit in visits) visit['patientId'] as String});
  });

  @override
  Future<Arrival> getAppointment(String id) => _read(() => super.getAppointment(id), () async {
    final row = await copy.one('APPOINTMENT', id);
    return row == null ? null : (await _arrivals([row]))?.first;
  });

  @override
  Future<List<Arrival>> patientAppointments(String patientId, {required bool upcoming}) =>
      _read(() => super.patientAppointments(patientId, upcoming: upcoming), () async => _arrivals(await copy.list(
          'APPOINTMENT', patient: patientId, from: upcoming ? now() : null, to: upcoming ? null : now(),
          oldestFirst: upcoming, limit: 50)));

  @override
  Future<List<String>> appointmentReasons() => _read(super.appointmentReasons, () async =>
      _mostUsed([for (final row in await copy.list('APPOINTMENT')) row['reason']], 100));

  /// The names by how often they are there; the first of equals is the one used last, as the rows are newest first.
  static List<String> _mostUsed(Iterable<Object?> names, int limit) {
    final uses = <String, int>{};
    for (final name in names) {
      if (name is String && name.trim().isNotEmpty) uses.update(name, (count) => count + 1, ifAbsent: () => 1);
    }
    final order = uses.keys.toList();
    final place = {for (final (index, name) in order.indexed) name: index};
    order.sort((a, b) => uses[a] == uses[b] ? place[a]!.compareTo(place[b]!) : uses[b]!.compareTo(uses[a]!));
    return order.take(limit).toList();
  }

  @override
  Future<List<Patient>> search(String query, {int page = 0}) => _read(() => super.search(query, page: page), () async {
    final typed = foldName(query).replaceAll('!', '!!').replaceAll('%', '!%').replaceAll('_', '!_').replaceAll(' ', '%');
    final rows = await copy.list('PATIENT', words: typed.isEmpty ? null : '%$typed%', limit: 20, offset: page * 20);
    final histories = await copy.byId('MEDICAL_HISTORY', [for (final row in rows) row['id'] as String]);
    return [for (final row in rows) Patient.fromJson(_patient(row, histories[row['id']]))];
  });

  @override
  Future<Patient> getPatient(String id) => _read(() => super.getPatient(id), () async {
    final row = await copy.one('PATIENT', id);
    return row == null ? null : Patient.fromJson(_patient(row, await copy.one('MEDICAL_HISTORY', id)));
  });

  // The record.

  @override
  Future<MedicalHistory> medicalHistory(String patientId) => _read(() => super.medicalHistory(patientId), () async {
    if (!can('MEDICAL_READ')) return null;
    final row = await copy.one('MEDICAL_HISTORY', patientId);
    return row == null ? MedicalHistory.none : MedicalHistory.fromJson({...row, 'recorded': true});
  });

  @override
  Future<List<DentalVisit>> visits(String patientId, {int page = 0}) =>
      _read(() => super.visits(patientId, page: page), () async => [
        for (final row in await copy.list('VISIT', patient: patientId, limit: 20, offset: page * 20))
          DentalVisit.fromJson(row, local),
      ]);

  @override
  Future<ToothChart> toothChart(String patientId) => _read(() => super.toothChart(patientId), () async =>
      ToothChart.fromJson(await copy.one('TOOTH_CHART', patientId) ?? const {}, local));

  @override
  Future<List<PlanItem>> treatmentPlan(String patientId) => _read(() => super.treatmentPlan(patientId), () async {
    final plan = await copy.one('TREATMENT_PLAN', patientId);
    if (plan == null) return const [];
    final sessions = <String, String>{
      for (final visit in await copy.list('VISIT', patient: patientId))
        if (visit['planItemId'] case final String item) visit['id'] as String: item,
    };
    final undone = await copy.reversed(patient: patientId);
    final fees = await copy.list('LEDGER_ENTRY', patient: patientId);
    return [
      for (final item in (plan['items'] as List).cast<Map>()) pricedPlanItem(PlanItem.fromJson({
        ...item,
        'visitsDone': sessions.values.where((id) => id == item['id']).length,
        if (item['estimate'] case final Map estimate) 'charged': {
          'currency': estimate['currency'],
          'amount': fromCents([
            for (final fee in fees)
              if (sessions[fee['visitId']] == item['id'] && fee['kind'] == 'CHARGE' && fee['reversesId'] == null
                  && !undone.contains(fee['id']) && fee['currency'] == estimate['currency'])
                toCents(fee['amount'] as String),
          ].fold(0, (sum, each) => sum + each)),
        },
      })),
    ];
  });

  @override
  Future<List<DiagnosisTemplate>> diagnosisTemplates() => _read(super.diagnosisTemplates, () async {
    final kept = copy.fact('templates');
    return kept == null ? null : [for (final row in jsonDecode(kept) as List) ?DiagnosisTemplate.tryParse(row)];
  });

  Future<List<Map>> _forms(String patientId) async =>
      ((await copy.one('DIAGNOSIS_FORM', patientId))?['forms'] as List? ?? const []).cast<Map>();

  @override
  Future<List<DiagnosisFormSummary>> diagnosisForms(String patientId) =>
      _read(() => super.diagnosisForms(patientId), () async => [
        for (final form in await _forms(patientId)) DiagnosisFormSummary.fromJson(form, local),
      ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)));

  @override
  Future<DiagnosisForm> diagnosisForm(String patientId, String formId) =>
      _read(() => super.diagnosisForm(patientId, formId), () async {
        for (final form in await _forms(patientId)) {
          if (form['id'] == formId) return DiagnosisForm.fromJson({...form, 'patientId': patientId}, local);
        }
        return null;
      });

  @override
  Future<List<Prescription>> prescriptions(String patientId, {int page = 0}) =>
      _read(() => super.prescriptions(patientId, page: page), () async {
        final all = [for (final row in await copy.list('PRESCRIPTION', patient: patientId)) Prescription.fromJson(row, local)]
          ..sort((a, b) => b.issuedAt.compareTo(a.issuedAt));
        return all.skip(page * 20).take(20).toList();
      });

  @override
  Future<Prescription> prescription(String patientId, String prescriptionId) =>
      _read(() => super.prescription(patientId, prescriptionId), () async {
        final row = await copy.one('PRESCRIPTION', prescriptionId);
        return row == null ? null : Prescription.fromJson(row, local);
      });

  @override
  Future<List<String>> medicineSuggestions({String query = '', int limit = 20}) =>
      _read(() => super.medicineSuggestions(query: query, limit: limit), () async {
        final typed = foldMedicine(query);
        return _mostUsed([
          for (final row in await copy.list('PRESCRIPTION'))
            if (row['status'] == 'ISSUED') for (final line in row['lines'] as List) (line as Map)['medicine'],
        ].where((name) => typed.isEmpty || name is String && foldMedicine(name).contains(typed)), limit);
      });

  // Money. The copy holds entries only for an account with FINANCE_READ (D33).

  /// As the server signs it: a charge and a refund raise what the patient owes, a payment lowers it, a reversal undoes.
  static int _signed(Map<String, dynamic> entry) =>
      toCents(entry['amount'] as String) * (entry['kind'] == 'PAYMENT' ? -1 : 1) * (entry['reversesId'] == null ? 1 : -1);

  static Map<Currency, String> _texts(Map<Currency, int> cents) =>
      {for (final currency in Currency.values) currency: fromCents(cents[currency] ?? 0)};

  static void _add(Map<Currency, int> cents, Object? currency, int amount) {
    if (Currency.parse(currency) case final known?) cents.update(known, (sum) => sum + amount, ifAbsent: () => amount);
  }

  @override
  Future<Map<Currency, String>> balances(String patientId) => _read(() => super.balances(patientId), () async {
    if (!can('FINANCE_READ')) return null;
    final cents = <Currency, int>{};
    for (final entry in await copy.list('LEDGER_ENTRY', patient: patientId)) {
      _add(cents, entry['currency'], _signed(entry));
    }
    return _texts(cents);
  });

  @override
  Future<List<LedgerEntry>> ledger(String patientId, {int page = 0}) =>
      _read(() => super.ledger(patientId, page: page), () async {
        if (!can('FINANCE_READ')) return null;
        final undone = await copy.reversed(patient: patientId);
        return [
          for (final row in await copy.list('LEDGER_ENTRY', patient: patientId, limit: 20, offset: page * 20))
            LedgerEntry.fromJson({...row, 'reversed': undone.contains(row['id'])}),
        ];
      });

  @override
  Future<Outstanding> outstanding({bool credit = false}) => _read(() => super.outstanding(credit: credit), () async {
    if (!can('FINANCE_READ') || !can('PATIENTS_READ')) return null;
    final sums = <(String, Currency), int>{};
    final last = <(String, Currency), String>{};
    for (final entry in await copy.list('LEDGER_ENTRY')) {
      final currency = Currency.parse(entry['currency']);
      if (currency == null) continue;
      final key = (entry['patientId'] as String, currency);
      sums.update(key, (sum) => sum + _signed(entry), ifAbsent: () => _signed(entry));
      final day = entry['date'] as String;
      last.update(key, (known) => known.compareTo(day) < 0 ? day : known, ifAbsent: () => day);
    }
    sums.removeWhere((_, sum) => credit ? sum >= 0 : sum <= 0);
    final totals = <Currency, int>{};
    sums.forEach((key, sum) => totals.update(key.$2, (total) => total + sum, ifAbsent: () => sum));
    final order = sums.entries.toList()..sort((a, b) => b.value.abs().compareTo(a.value.abs()));
    final names = await copy.byId('PATIENT', [for (final row in order.take(100)) row.key.$1]);
    return Outstanding(totals: _texts(totals), patients: [
      for (final MapEntry(key: (id, currency), value: sum) in order.take(100))
        if (names[id] case final patient?) PatientBalance(patientId: id, name: patient['name'] as String,
            phone: patient['phone'] as String?, currency: currency, amount: fromCents(sum),
            lastEntry: DateTime.parse(last[(id, currency)]!)),
    ]);
  });

  Future<Map<Currency, String>> _collected(DateTime from, DateTime to) async {
    final cents = <Currency, int>{};
    for (final entry in await copy.list('LEDGER_ENTRY', firstDay: _date(from), lastDay: _date(to))) {
      if (entry['kind'] != 'CHARGE') _add(cents, entry['currency'], -_signed(entry));
    }
    return _texts(cents);
  }

  @override
  Future<List<ReceivedPayment>> receivedPayments(DateTime from, DateTime to, {int page = 0}) =>
      _read(() => super.receivedPayments(from, to, page: page), () async {
        if (!can('FINANCE_READ') || !can('PATIENTS_READ')) return null;
        final rows = [
          for (final row in await copy.list('LEDGER_ENTRY', firstDay: _date(from), lastDay: _date(to)))
            if (row['kind'] != 'CHARGE') row,
        ].skip(page * ClinicStore.listPage).take(ClinicStore.listPage).toList();
        final names = await copy.byId('PATIENT', [for (final row in rows) row['patientId'] as String]);
        final undone = await copy.reversed();
        return [
          for (final row in rows) ReceivedPayment.fromJson({
            ...row, 'patientName': names[row['patientId']]?['name'] ?? '', 'reversal': row['reversesId'] != null,
            'reversed': undone.contains(row['id']),
          }),
        ];
      });

  @override
  Future<List<Expense>> expenses(DateTime from, DateTime to, {int page = 0}) =>
      _read(() => super.expenses(from, to, page: page), () async => !can('EXPENSES_READ') ? null : [
        for (final row in await copy.list('EXPENSE', firstDay: _date(from), lastDay: _date(to),
            limit: ClinicStore.listPage, offset: page * ClinicStore.listPage)) Expense.fromJson(row, local),
      ]);

  @override
  Future<ExpenseSummary> expenseSummary(DateTime from, DateTime to) =>
      _read(() => super.expenseSummary(from, to), () async {
        if (!can('EXPENSES_READ')) return null;
        final spent = <Currency, int>{};
        final categories = <String, Map<Currency, int>>{};
        for (final row in await copy.list('EXPENSE', firstDay: _date(from), lastDay: _date(to))) {
          if (row['cancelled'] == true) continue;
          final cents = toCents(row['amount'] as String);
          _add(spent, row['currency'], cents);
          _add(categories.putIfAbsent(row['category'] as String, () => {}), row['currency'], cents);
        }
        final income = can('FINANCE_READ') ? await _collected(from, to) : null;
        return ExpenseSummary(
          expenses: _texts(spent),
          categories: [for (final name in categories.keys.toList()..sort()) (name: name, totals: _texts(categories[name]!))],
          income: income,
          net: income == null ? null : _texts({
            for (final currency in Currency.values) currency: toCents(income[currency]!) - (spent[currency] ?? 0),
          }),
        );
      });

  @override
  Future<List<ExpenseCategory>> expenseCategories() => _read(super.expenseCategories, () async {
    final kept = await copy.one('EXPENSE_CATEGORY', 'clinic');
    return kept == null ? null : [for (final row in kept['categories'] as List) ExpenseCategory.fromJson(row as Map)];
  });

  /// Only for days the copy holds whole, and for an account that holds every kind counted here.
  @override
  Future<ClinicActivity> activity(DateTime from, DateTime to) => _read(() => super.activity(from, to), () async {
    final counted = ['APPOINTMENTS_READ', 'PATIENTS_READ', 'VISITS_READ', 'FINANCE_READ', 'STATISTICS_READ'].every(can);
    if (!counted || !_covers(from, to)) return null;
    final start = _start(from), end = _start(to, 1);
    final arrivals = await copy.list('APPOINTMENT', from: start, to: end);
    int count(ArrivalStatus status) => arrivals.where((row) => row['status'] == status.wire).length;
    return ClinicActivity(from: from, to: to, booked: count(ArrivalStatus.booked), arrived: count(ArrivalStatus.arrived),
        cancelled: count(ArrivalStatus.cancelled), noShow: count(ArrivalStatus.noShow),
        visits: (await copy.list('VISIT', from: start, to: end)).length,
        newPatients: (await copy.list('PATIENT', from: start, to: end)).length, collected: await _collected(from, to));
  });

  // What the clinic set up.

  @override
  Future<PriceList> priceList() => _read(super.priceList, () async {
    final kept = await copy.one('PRICE_LIST', 'clinic');
    return kept == null ? null : PriceList.fromJson(kept);
  });

  @override
  Future<ClinicList> clinicList(ListKind kind) => _read(() => super.clinicList(kind), () async {
    final name = kind.name.replaceAllMapped(RegExp('[A-Z]'), (match) => '_${match[0]}').toUpperCase();
    final list = ((await copy.one('CLINIC_LIST', 'clinic'))?['lists'] as Map?)?[name];
    return list is Map ? ClinicList.fromJson(list) : null;
  });

  @override
  Future<Letterhead> letterhead() => _read(super.letterhead, () async {
    final kept = await copy.one('LETTERHEAD', 'clinic');
    return kept == null ? null : Letterhead.fromJson(kept);
  });

  @override
  Future<Uint8List?> clinicLogo(Letterhead letterhead) async {
    final kept = copy.fact('logo');
    if (kept != null && letterhead.logoId != null && copy.fact('logo.id') == letterhead.logoId) return base64Decode(kept);
    return super.clinicLogo(letterhead);
  }
}
