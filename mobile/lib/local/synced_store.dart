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
import '../letterhead.dart';
import '../money.dart';
import '../prescriptions.dart';
import '../price_list.dart';
import 'local_copy.dart';

/// Set while the screens show the phone's own copy: when that copy last heard from the server. The app draws a line
/// that says so, because a reader must know that a newer change may be missing.
final readingCopy = ValueNotifier<DateTime?>(null);

/// The clinic of the signed-in account with a copy on this phone (OFFLINE_SYNC.md). A read asks the server and falls
/// back to the copy when there is no answer; without a connection the copy answers at once. Writes still need the
/// server. What the copy does not hold, files and older appointments for example, fails as it does online.
class SyncedClinicStore extends ApiClinicStore {
  SyncedClinicStore(ClinicApi api, this.clinic, this.copy, {bool offline = false, this.reconnect,
    this.onPinChanged}) : super(api, clinic) {
    if (offline) _lost();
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
      await copy.pull(api, clinic);
      final was = _offline;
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

  /// The session is over: nothing here speaks for the screens any more.
  void close() {
    _closed = true;
    readingCopy.value = null;
  }

  Future<T> _read<T>(Future<T> Function() ask, Future<T?> Function() local) async {
    if (!_usable) return ask();
    if (_offline) {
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
          ..sort((a, b) => b.number.compareTo(a.number));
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
