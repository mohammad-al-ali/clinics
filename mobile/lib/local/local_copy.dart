import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

import '../api.dart';
import 'package:uuid/uuid.dart';

import '../clinic.dart' show foldName;
import 'changes.dart';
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

  /// The changes still to be sent, and those the server refused, oldest first.
  final ValueNotifier<List<QueuedChange>> changes = ValueNotifier(const []);

  int get waiting => changes.value.where((each) => each.refused == null).length;

  /// Told how many changes exist only on this phone, whenever that number may have changed.
  void Function(int unsent)? onUnsent;

  Future<void> load() async {
    _facts
      ..clear()
      ..addEntries([for (final fact in await db.select(db.facts).get()) MapEntry(fact.name, fact.value)]);
    final at = int.tryParse(_facts['synced'] ?? '');
    synced.value = at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
    await _reread();
  }

  Future<void> _reread() async {
    changes.value = await (db.select(db.outbox)..orderBy([(row) => OrderingTerm(expression: row.seq)])).get();
    onUnsent?.call(changes.value.length);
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
    // Our own changes first, so what is read back already has them.
    await push(api);
    if (!ready) await _download(api, permissions);
    await _changes(api, permissions);
    await _extras(api, permissions);
    // A change made while this pull ran must not be painted over by what the server said before it arrived.
    await db.transaction(() async {
      for (final row in changes.value) {
        if (row.refused == null) await _apply(Effect.decode(row.effects), forward: true);
      }
    });
    final now = _now().millisecondsSinceEpoch;
    await _set({'synced': '$now', 'seen': '$now'});
    synced.value = DateTime.fromMillisecondsSinceEpoch(now);
  }

  Future<void> _clear(String access) => db.transaction(() async {
    // The changes made here stay: they are sent, or refused, whatever the copy holds.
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
    if (permissions.contains('PRESCRIPTIONS_WRITE')) await attempt(() => _register(api));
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

  // Changes made on this phone.

  /// Which permission lets this account hold a kind; what it may not read is never written here.
  static const _readBy = {'PATIENT': 'PATIENTS_READ', 'APPOINTMENT': 'APPOINTMENTS_READ', 'LEDGER_ENTRY': 'FINANCE_READ',
    'VISIT': 'VISITS_READ', 'TOOTH_CHART': 'VISITS_READ', 'TREATMENT_PLAN': 'VISITS_READ', 'MEDICAL_HISTORY': 'MEDICAL_READ',
    'PRESCRIPTION': 'PRESCRIPTIONS_READ'};

  /// This phone's short code in the clinic, for the prescriptions it numbers; null until the server gave one.
  int? get phoneCode => int.tryParse(_facts['phone.code'] ?? '');

  /// The next number of this phone. It is taken before the prescription is sent, so one is never given twice.
  Future<int> takePrescriptionNumber() async {
    final number = int.parse(_facts['phone.seq'] ?? '0') + 1;
    await _set({'phone.seq': '$number'});
    return number;
  }

  /// A copy that was erased forgot its count too, so it registers as a new phone and gets a new code.
  Future<void> _register(ClinicApi api) async {
    if (phoneCode != null) return;
    final answer = await api.request('POST', '/api/phones', body: {'deviceId': const Uuid().v4()}) as Map;
    if (!_closed) await _set({'phone.code': '${answer['code']}', 'phone.seq': '0'});
  }

  Future<void> _apply(List<Effect> effects, {required bool forward}) async {
    final held = me?['permissions'] as List? ?? const [];
    for (final effect in forward ? effects : effects.reversed) {
      if (!held.contains(_readBy[effect.kind])) continue;
      final item = forward ? effect.after : effect.before;
      if (item == null) {
        await (db.delete(db.items)..where((row) => row.kind.equals(effect.kind) & row.id.equals(effect.id))).go();
      } else {
        await _store(effect.kind, [item]);
      }
    }
  }

  /// Shows what a change the server already took did, without waiting for the next pull.
  Future<void> show(Change change) => db.transaction(() => _apply(change.effects, forward: true));

  /// Keeps a change to be sent later, and shows it at once.
  Future<void> queue(Change change) async {
    await db.transaction(() async {
      await db.into(db.outbox).insert(OutboxCompanion.insert(method: change.method, path: change.path,
          body: jsonEncode(change.body), key: Value(change.key), effects: Effect.encode(change.effects),
          what: change.what.name, who: Value(change.who)));
      await _apply(change.effects, forward: true);
    });
    await _reread();
  }

  Future<void>? _pushing;

  /// Sends the waiting changes in the order they were made, and stops at the first that finds no server.
  Future<void> push(ClinicApi api) => _pushing ??= _push(api).whenComplete(() => _pushing = null);

  /// Not about this change: it is tried again later.
  static const _later = {'AUTHENTICATION_REQUIRED', 'HTTP_401', 'SESSION_CHANGED', 'LICENSE_BLOCKED', 'LICENSE_READ_ONLY',
    'UPGRADE_REQUIRED', 'TOO_MANY_ATTEMPTS', 'HTTP_429', 'CONFIG', 'LEGAL_ACCEPTANCE_REQUIRED'};

  Future<void> _push(ClinicApi api) async {
    while (!_closed) {
      final row = await (db.select(db.outbox)
            ..where((row) => row.refused.isNull())
            ..orderBy([(row) => OrderingTerm(expression: row.seq)])
            ..limit(1))
          .getSingleOrNull();
      if (row == null) return;
      try {
        final answer = await api.request(row.method, row.path, body: jsonDecode(row.body),
            headers: {'Idempotency-Key': ?row.key});
        if (_closed) return;
        if (_unseenWarning(row, answer)) {
          // It is stored: nothing comes off the phone, and the doctor is asked to look again.
          await (db.update(db.outbox)..where((each) => each.seq.equals(row.seq)))
              .write(const OutboxCompanion(refused: Value(newWarning)));
        } else {
          await (db.delete(db.outbox)..where((each) => each.seq.equals(row.seq))).go();
        }
      } on ApiFailure catch (failure) {
        if (failure.uncertain || _closed || _later.contains(failure.code)) rethrow;
        await _refuse(row, failure.code);
      }
      await _reread();
    }
  }

  static const newWarning = 'NEW_WARNING';

  /// The server knows an allergy the phone did not, when the prescription was written.
  bool _unseenWarning(QueuedChange row, Object? answer) {
    if (row.what != ChangeKind.prescription.name || answer is! Map) return false;
    final seen = Effect.decode(row.effects).first.after?['warningCount'] as int? ?? 0;
    return (answer['warnings'] as List? ?? const []).length > seen;
  }

  /// The server will not take [first]. It, and what was built on what it would have created, come off the copy.
  Future<void> _refuse(QueuedChange first, String code) => db.transaction(() async {
    final rows = await (db.select(db.outbox)
          ..where((row) => row.refused.isNull() & row.seq.isBiggerOrEqualValue(first.seq))
          ..orderBy([(row) => OrderingTerm(expression: row.seq)]))
        .get();
    final lost = <String>{};
    final refused = <QueuedChange>[];
    for (final row in rows) {
      final blocked = lost.any((id) => row.path.contains(id) || row.body.contains(id));
      if (row.seq != first.seq && !blocked) continue;
      refused.add(row);
      lost.addAll([for (final effect in Effect.decode(row.effects)) if (effect.before == null) effect.id]);
    }
    for (final row in refused.reversed) {
      await _apply(Effect.decode(row.effects), forward: false);
      await (db.update(db.outbox)..where((each) => each.seq.equals(row.seq)))
          .write(OutboxCompanion(refused: Value(row.seq == first.seq ? code : 'BLOCKED')));
    }
  });

  /// The person read why, and lets the change go.
  Future<void> discard(int seq) async {
    await (db.delete(db.outbox)..where((row) => row.seq.equals(seq))).go();
    await _reread();
  }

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
