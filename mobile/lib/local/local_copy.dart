import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

import '../api.dart';
import '../clinic.dart' show foldName;
import 'database.dart';

/// The kinds of the sync feed (SyncKind in openapi.yaml) and the name of each in the answer of the changes.
const syncKinds = {
  'PATIENT': 'patients', 'APPOINTMENT': 'appointments', 'MEDICAL_HISTORY': 'medicalHistories', 'VISIT': 'visits',
  'LEDGER_ENTRY': 'ledgerEntries', 'TOOTH_CHART': 'toothCharts', 'DIAGNOSIS_FORM': 'diagnosisForms',
  'PRESCRIPTION': 'prescriptions', 'TREATMENT_PLAN': 'treatmentPlans', 'EXPENSE': 'expenses',
  'EXPENSE_CATEGORY': 'expenseCategories', 'CLINIC_LIST': 'clinicLists', 'PRICE_LIST': 'priceList',
  'LETTERHEAD': 'letterhead',
};

/// One item for the whole clinic.
const _single = {'EXPENSE_CATEGORY', 'CLINIC_LIST', 'PRICE_LIST', 'LETTERHEAD'};

/// One item for each patient, known by the patient's id.
const _byPatient = {'MEDICAL_HISTORY', 'TOOTH_CHART', 'DIAGNOSIS_FORM', 'TREATMENT_PLAN'};

/// How long someone who is not alone in the clinic may work without the server (D78, D113).
const offlineLimit = Duration(days: 7);

/// The appointments a phone keeps (D78); the server's first copy has the same window.
const daysBack = 30, daysAhead = 365;

/// What this phone keeps of one account's clinic: the first download in pages, then what changed after it.
/// Nothing is written here but what the server sent.
class LocalCopy {
  LocalCopy(this.db, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final LocalDatabase db;
  final DateTime Function() _now;

  final Map<String, String> _facts = {};

  /// How much of the first download is done, 0 to 1; null when none is running.
  final ValueNotifier<double?> progress = ValueNotifier(null);

  /// When the server last answered a pull.
  final ValueNotifier<DateTime?> synced = ValueNotifier(null);

  Future<void> load() async {
    _facts
      ..clear()
      ..addEntries([for (final fact in await db.select(db.facts).get()) MapEntry(fact.name, fact.value)]);
    final at = int.tryParse(_facts['synced'] ?? '');
    synced.value = at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
  }

  String? fact(String name) => _facts[name];

  Future<void> _set(Map<String, String?> facts) async {
    for (final MapEntry(key: name, :value) in facts.entries) {
      if (value == null) {
        await (db.delete(db.facts)..where((row) => row.name.equals(name))).go();
        _facts.remove(name);
      } else {
        await db.into(db.facts).insertOnConflictUpdate(LocalFact(name: name, value: value));
        _facts[name] = value;
      }
    }
  }

  /// The whole first download arrived, so the copy can stand in for the server.
  bool get ready => _facts['cursor'] != null;

  /// The answer of `/api/auth/me` this copy belongs to, or null before the first one.
  Map<String, dynamic>? get me =>
      _facts['me'] == null ? null : Map<String, dynamic>.from(jsonDecode(_facts['me']!) as Map);

  static String _owner(Map<String, dynamic> me) => '${me['id']} ${me['accountId']}';

  bool belongsTo(Map<String, dynamic> me) {
    final mine = this.me;
    return mine != null && _owner(mine) == _owner(me);
  }

  /// The doctor of a clinic with nobody else in it is never locked out (D113).
  bool get alone => me?['role'] == 'DOCTOR' && _facts['staff'] == 'no';

  /// Too long since the server was heard. A clock set back does not buy more time.
  bool get overdue {
    final last = synced.value;
    if (alone || last == null) return false;
    final seen = DateTime.fromMillisecondsSinceEpoch(int.tryParse(_facts['seen'] ?? '') ?? 0);
    final now = _now().isAfter(seen) ? _now() : seen;
    return now.difference(last) >= offlineLimit;
  }

  /// Remembers that the phone was used now, for [overdue].
  Future<void> used() async {
    final seen = int.tryParse(_facts['seen'] ?? '') ?? 0;
    final now = _now().millisecondsSinceEpoch;
    if (now > seen) await _set({'seen': '$now'});
  }

  Future<void>? _pulling;
  bool _closed = false;
  bool get closed => _closed;

  Future<dynamic> _get(ClinicApi api, String path, {bool raw = false}) async {
    final answer = await api.request('GET', path, raw: raw, timeout: const Duration(seconds: 60));
    if (_closed) throw const ApiFailure('SESSION_CHANGED', '');
    return answer;
  }

  /// Brings the copy up to date for the account of [me]. One at a time; a second call joins the first.
  Future<void> pull(ClinicApi api, Map<String, dynamic> me) =>
      _pulling ??= _pull(api, me).whenComplete(() { _pulling = null; progress.value = null; });

  Future<void> _pull(ClinicApi api, Map<String, dynamic> me) async {
    final permissions = [for (final key in me['permissions'] as List? ?? const []) key as String]..sort();
    final access = '${_owner(me)} ${permissions.join(',')}';
    // Another account, or other permissions: what this one may not see goes first (D33).
    if (_facts['access'] != access) await _clear(access);
    await _set({'me': jsonEncode(me)});
    if (!ready) await _download(api, permissions);
    await _changes(api, permissions);
    await _extras(api, permissions);
    final now = _now().millisecondsSinceEpoch;
    await _set({'synced': '$now', 'seen': '$now'});
    synced.value = DateTime.fromMillisecondsSinceEpoch(now);
  }

  Future<void> _clear(String access) => db.transaction(() async {
    await db.delete(db.items).go();
    await db.delete(db.facts).go();
    _facts.clear();
    synced.value = null;
    await _set({'access': access});
  });

  /// The first copy. The place reached is kept with every page, so a lost connection goes on from there.
  Future<void> _download(ClinicApi api, List<String> permissions) async {
    final kinds = syncKinds.keys.toList();
    for (var index = int.tryParse(_facts['first.kind'] ?? '') ?? 0; index < kinds.length; index++) {
      final kind = kinds[index];
      progress.value = index / kinds.length;
      String? after = _facts['first.after'];
      while (true) {
        final Map page;
        try {
          page = await _get(api, Uri(path: '/api/sync/snapshot', queryParameters: {
            'kind': kind, 'limit': '500', 'after': ?after,
          }).toString()) as Map;
        } on ApiFailure catch (failure) {
          // Not for this account, or a server that does not know the kind yet.
          if (failure.code == 'ACCESS_DENIED' || failure.code == 'VALIDATION_FAILED') break;
          rethrow;
        }
        after = page['next'] as String?;
        await db.transaction(() async {
          await _store(kind, page['items'] as List);
          await _set({
            // The changes after the first page of all are read again at the end.
            if (_facts['first.cursor'] == null) 'first.cursor': '${page['cursor']}',
            'first.kind': '$index', 'first.after': after,
          });
        });
        if (after == null) break;
      }
      await _set({'first.kind': '${index + 1}', 'first.after': null});
    }
    await _set({'cursor': _facts['first.cursor'] ?? '0', 'first.kind': null, 'first.after': null, 'first.cursor': null});
  }

  Future<void> _changes(ClinicApi api, List<String> permissions) async {
    var again = false;
    while (true) {
      final answer = await _get(api, '/api/sync/changes?after=${_facts['cursor']}&limit=500') as Map;
      final kinds = (answer['kinds'] as List).cast<String>().join(',');
      if (_facts['kinds'] != null && _facts['kinds'] != kinds && !again) {
        // The server opened or closed a kind for this account: start over with what it may see now.
        again = true;
        final me = _facts['me'];
        await _clear(_facts['access']!);
        await _set({'me': me});
        await _download(api, permissions);
        continue;
      }
      await db.transaction(() async {
        for (final MapEntry(key: kind, value: name) in syncKinds.entries) {
          final items = answer[name];
          if (items != null) await _store(kind, items is List ? items : [items]);
        }
        await _set({'cursor': '${answer['cursor']}', 'kinds': kinds});
      });
      if (answer['more'] != true) break;
    }
    // An appointment that left the window is read online, as on a new phone.
    final oldest = _now().subtract(const Duration(days: daysBack + 1)).microsecondsSinceEpoch;
    await (db.delete(db.items)..where((row) => row.kind.equals('APPOINTMENT') & row.at.isSmallerThanValue(oldest))).go();
  }

  /// What the reads need and the feed does not carry. None of it is worth failing a pull for.
  Future<void> _extras(ClinicApi api, List<String> permissions) async {
    Future<void> attempt(Future<void> Function() read) async {
      try {
        await read();
      } on ApiFailure catch (failure) {
        if (failure.uncertain || _closed) rethrow;
      }
    }
    if (permissions.contains('VISITS_READ')) {
      await attempt(() async => _set({'templates': jsonEncode(await _get(api, '/api/diagnosis/templates'))}));
    }
    if (permissions.contains('STAFF_MANAGE')) {
      await attempt(() async {
        final staff = await _get(api, '/api/staff') as List;
        final others = staff.any((row) => (row as Map)['isClinicDoctor'] != true && row['status'] != 'DISABLED');
        await _set({'staff': others ? 'yes' : 'no'});
      });
    }
    final head = await one('LETTERHEAD', 'clinic');
    final logo = head?['logoId'] as String?;
    if (logo == null) {
      if (fact('logo.id') != null) await _set({'logo.id': null, 'logo': null});
    } else if (logo != fact('logo.id')) {
      await attempt(() async {
        final bytes = await _get(api, '/api/letterhead/logo', raw: true) as Uint8List;
        await _set({'logo': base64Encode(bytes), 'logo.id': logo});
      });
    }
  }

  static int? _micros(Object? instant) => instant is String ? DateTime.parse(instant).microsecondsSinceEpoch : null;

  Future<void> _store(String kind, List<dynamic> items) => db.batch((batch) {
    batch.insertAllOnConflictUpdate(db.items, [
      for (final Map item in items.cast<Map>()) LocalItem(
        kind: kind,
        id: _single.contains(kind) ? 'clinic' : (_byPatient.contains(kind) ? item['patientId'] : item['id']) as String,
        patient: item['patientId'] as String?,
        at: _micros(switch (kind) {
          'APPOINTMENT' => item['arrivalAt'],
          'VISIT' => item['occurredAt'],
          'PRESCRIPTION' => item['issuedAt'],
          _ => item['createdAt'],
        }),
        day: item['date'] as String?,
        words: kind == 'PATIENT' ? '${foldName(item['name'] as String)} ${item['phone'] ?? ''}' : null,
        reverses: item['reversesId'] as String?,
        json: jsonEncode(item),
      ),
    ]);
  });

  // What the reads are made of.

  static Map<String, dynamic> decode(LocalItem row) => Map<String, dynamic>.from(jsonDecode(row.json) as Map);

  Future<Map<String, dynamic>?> one(String kind, String id) async {
    final row = await (db.select(db.items)..where((row) => row.kind.equals(kind) & row.id.equals(id))).getSingleOrNull();
    return row == null ? null : decode(row);
  }

  /// The items of [kind] with these ids, by id.
  Future<Map<String, Map<String, dynamic>>> byId(String kind, Iterable<String> ids) async {
    final found = <String, Map<String, dynamic>>{};
    final wanted = ids.toSet().toList();
    for (var from = 0; from < wanted.length; from += 500) {
      final part = wanted.skip(from).take(500);
      for (final row in await (db.select(db.items)..where((row) => row.kind.equals(kind) & row.id.isIn(part))).get()) {
        found[row.id] = decode(row);
      }
    }
    return found;
  }

  /// The items of [kind], newest first unless [oldestFirst]. [from] is included and [to] is not; the days both are.
  Future<List<Map<String, dynamic>>> list(String kind, {String? patient, DateTime? from, DateTime? to, String? firstDay,
      String? lastDay, String? words, bool oldestFirst = false, int? limit, int offset = 0}) async {
    final mode = oldestFirst ? OrderingMode.asc : OrderingMode.desc;
    final query = db.select(db.items)
      ..where((row) {
        var where = row.kind.equals(kind);
        if (patient != null) where = where & row.patient.equals(patient);
        if (from != null) where = where & row.at.isBiggerOrEqualValue(from.microsecondsSinceEpoch);
        if (to != null) where = where & row.at.isSmallerThanValue(to.microsecondsSinceEpoch);
        if (firstDay != null) where = where & row.day.isBiggerOrEqualValue(firstDay);
        if (lastDay != null) where = where & row.day.isSmallerOrEqualValue(lastDay);
        if (words != null) where = where & row.words.like(words, escapeChar: '!');
        return where;
      })
      ..orderBy([
        if (firstDay != null) (row) => OrderingTerm(expression: row.day, mode: mode),
        (row) => OrderingTerm(expression: row.at, mode: mode),
        (row) => OrderingTerm(expression: row.id, mode: mode),
      ]);
    if (limit != null) query.limit(limit, offset: offset);
    return [for (final row in await query.get()) decode(row)];
  }

  /// The ids of the ledger entries that another entry undoes.
  Future<Set<String>> reversed({String? patient}) async {
    final query = db.selectOnly(db.items)..addColumns([db.items.reverses]);
    query.where(db.items.kind.equals('LEDGER_ENTRY') & db.items.reverses.isNotNull());
    if (patient != null) query.where(db.items.patient.equals(patient));
    return {for (final row in await query.get()) row.read(db.items.reverses)!};
  }

  Future<void> close() async {
    _closed = true;
    try {
      // An answer still on its way is not waited for; it finds the copy closed.
      await _pulling?.timeout(const Duration(seconds: 1));
    } on Object {
      // It was only an update.
    }
    await db.close();
  }
}
