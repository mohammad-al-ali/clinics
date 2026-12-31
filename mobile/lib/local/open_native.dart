import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/clinic.db');

/// Opens the phone's own copy, encrypted with [key] (64 hexadecimal digits).
Future<QueryExecutor> openLocalFile(String key) async => encryptedDatabase(await _file(), key);

Future<void> deleteLocalFile() async {
  final file = await _file();
  for (final suffix in const ['', '-wal', '-shm', '-journal']) {
    final part = File('${file.path}$suffix');
    if (await part.exists()) await part.delete();
  }
}

/// Refuses to store anything when the build of SQLite has no cipher, rather than writing patients in the clear.
QueryExecutor encryptedDatabase(File file, String key) {
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) throw ArgumentError('The key is 64 hexadecimal digits.');
  return NativeDatabase.createInBackground(file, setup: (database) {
    try {
      if (database.select('PRAGMA cipher').isEmpty) throw StateError('no cipher');
      database
        ..execute("PRAGMA key = 'raw:$key'")
        ..select('SELECT COUNT(*) FROM sqlite_master')
        ..execute('PRAGMA journal_mode = WAL');
    } on Object {
      // The error of SQLite names the statement, and with it the key: it stops here.
      throw StateError('The local copy cannot be opened.');
    }
  });
}
