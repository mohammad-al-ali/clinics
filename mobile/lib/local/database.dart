// The clinic's data on this phone (OFFLINE_SYNC.md). Every item is kept as the server sent it, with only the columns that
// the reads look things up by, so a field the server adds later needs no migration here.
import 'package:drift/drift.dart';

part 'database.g.dart';

/// One item of the sync feed. [kind] is the server's name of it, such as PATIENT.
@DataClassName('LocalItem')
@TableIndex(name: 'items_patient', columns: {#kind, #patient})
@TableIndex(name: 'items_at', columns: {#kind, #at})
@TableIndex(name: 'items_day', columns: {#kind, #day})
class Items extends Table {
  TextColumn get kind => text()();
  TextColumn get id => text()();
  TextColumn get patient => text().nullable()();

  /// The instant the item is ordered by, in microseconds since 1970.
  IntColumn get at => integer().nullable()();

  /// The clinic's day of an item that has one, YYYY-MM-DD.
  TextColumn get day => text().nullable()();

  /// What a search looks in: a patient's folded name and phone.
  TextColumn get words => text().nullable()();

  /// Set on a ledger entry that undoes another one.
  TextColumn get reverses => text().nullable()();
  TextColumn get json => text()();

  @override
  Set<Column<Object>> get primaryKey => {kind, id};
}

/// Single values: the cursor, the account the copy belongs to, and when it last heard from the server.
@DataClassName('LocalFact')
class Facts extends Table {
  TextColumn get name => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {name};
}

@DriftDatabase(tables: [Items, Facts])
class LocalDatabase extends _$LocalDatabase {
  LocalDatabase(super.executor);

  @override
  int get schemaVersion => 1;
}
