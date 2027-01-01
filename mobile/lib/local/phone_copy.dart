import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show QueryExecutor;
import 'package:flutter/services.dart';

import 'database.dart';
import 'local_copy.dart';

/// Whose copy it is, for the screen that asks for the fingerprint or the PIN.
typedef CopyOwner = ({String identifier, String name, String clinic});

/// A refusal of the vault: `wrong` or `wait` with the seconds to wait, `wiped`, `cancelled`, `changed`, `locked`,
/// `unavailable`, `missing`, `vault`.
class VaultRefusal implements Exception {
  const VaultRefusal(this.code, {this.wait = 0, this.wrong = 0});
  final String code;
  final int wait;
  final int wrong;
}

/// The phone's own copy of the clinic: whether there is one, how it is opened, and when it is erased. The key comes from
/// VaultChannel.kt, which holds it behind the PIN and the fingerprint. Where that is missing (the browser, an iPhone,
/// an Android older than 8, most tests) nothing is kept and the app works as it does without a copy.
class PhoneCopy {
  PhoneCopy({required this.openFile, required this.deleteFile, this.network, this.changed, DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final Future<QueryExecutor> Function(String key) openFile;
  final Future<void> Function() deleteFile;

  /// Whether the phone has a network now; null when it cannot say.
  final Future<bool> Function()? network;

  /// The phone's network came or went.
  final Stream<bool>? changed;
  final DateTime Function() _now;

  static const _vault = MethodChannel('clinics/vault');

  bool supported = false;
  bool exists = false;
  bool canBiometric = false;
  bool biometric = false;
  int wait = 0;
  int wrong = 0;
  CopyOwner? owner;

  /// Changes that exist only on this phone; known while the copy is closed too.
  int unsent = 0;

  LocalCopy? copy;
  String? _key;

  bool get isOpen => copy != null;

  Future<T?> _ask<T>(String method, [Map<String, Object?>? arguments]) async {
    try {
      return await _vault.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      throw const VaultRefusal('unavailable');
    } on PlatformException catch (refused) {
      final details = refused.details;
      final found = details is Map ? details : const {};
      throw VaultRefusal(refused.code, wait: (found['wait'] as num? ?? 0).toInt(), wrong: (found['wrong'] as num? ?? 0).toInt());
    }
  }

  Future<void> refresh() async {
    try {
      final Map status = await _ask<Map>('status') ?? const {};
      supported = status['supported'] == true;
      exists = supported && status['exists'] == true;
      canBiometric = status['canBiometric'] == true;
      biometric = status['biometric'] == true;
      wait = (status['wait'] as num? ?? 0).toInt();
      wrong = (status['wrong'] as num? ?? 0).toInt();
      unsent = (status['unsent'] as num? ?? 0).toInt();
      final text = status['owner'];
      if (text is String) {
        final Map read = jsonDecode(text) as Map;
        owner = (identifier: read['identifier'] as String, name: read['name'] as String, clinic: read['clinic'] as String);
      } else {
        owner = null;
      }
    } on VaultRefusal {
      supported = exists = false;
    }
  }

  Future<void> load() async {
    await refresh();
    // A file that no key opens any more.
    if (supported && !exists) await deleteFile();
  }

  Future<void> _openWith(String key) async {
    final opened = LocalCopy(LocalDatabase(await openFile(key)), now: _now);
    try {
      await opened.load();
      await opened.used();
    } on Object {
      // Damaged, or not made with this key: it is only a copy, so it is made again from the server.
      await opened.close();
      await wipe();
      throw const VaultRefusal('missing');
    }
    _key = key;
    copy = opened;
    opened.onUnsent = _note;
    _note(opened.changes.value.length);
  }

  void _note(int count) {
    unsent = count;
    unawaited(() async {
      try {
        await _ask<void>('note', {'unsent': count});
      } on VaultRefusal {
        // Asked again at the next change.
      }
    }());
  }

  /// A new copy for the account that just signed in with [pin]; an older one is erased first.
  Future<void> create(String pin, CopyOwner owner) async {
    await wipe();
    final key = await _ask<String>('create', {'pin': pin, 'owner': jsonEncode({'identifier': owner.identifier,
      'name': owner.name, 'clinic': owner.clinic})});
    if (key == null) throw const VaultRefusal('vault');
    await _openWith(key);
    await refresh();
  }

  /// Opens with the PIN. [trusted] once the server accepted it, so it does not count as a guess.
  Future<void> open(String pin, {bool trusted = false}) async {
    try {
      final key = await _ask<String>('open', {'pin': pin, 'trusted': trusted});
      if (key == null) throw const VaultRefusal('vault');
      if (!isOpen) await _openWith(key);
    } on VaultRefusal catch (refused) {
      if (refused.code == 'wiped') await wipe();
      await refresh();
      rethrow;
    }
    await refresh();
  }

  /// The person changed the PIN here, so it opens the copy from now on.
  Future<void> changePin(String pin) async {
    if (_key == null) return;
    try {
      await _ask<void>('changePin', {'key': _key, 'pin': pin});
    } on VaultRefusal {
      // The next sign-in with the new PIN makes the copy again.
    }
  }

  /// Opens with the fingerprint or face. [title] and [cancel] are the words of Android's own window.
  Future<void> openWithBiometric({required String title, required String cancel}) async {
    try {
      final key = await _ask<String>('openBiometric', {'title': title, 'cancel': cancel});
      if (key == null) throw const VaultRefusal('vault');
      if (!isOpen) await _openWith(key);
    } finally {
      await refresh();
    }
  }

  Future<void> stopBiometric() async {
    try {
      await _ask<void>('stopBiometric');
    } on VaultRefusal {
      // Nothing was open.
    }
  }

  /// Opens without asking, inside the time the person chose (D106).
  Future<bool> openHeld() async {
    try {
      final key = await _ask<String>('openHeld');
      if (key == null) return false;
      await _openWith(key);
      return true;
    } on VaultRefusal {
      return false;
    }
  }

  /// Lets the app open without asking for [minutes] from now; 0 is not at all.
  Future<void> hold(int minutes) async {
    if (_key == null) return;
    try {
      await _ask<void>('hold', {'key': _key, 'minutes': minutes});
    } on VaultRefusal {
      // The PIN is asked sooner than chosen, never later.
    }
  }

  Future<void> setBiometric(bool on, {String title = '', String cancel = ''}) async {
    try {
      if (on) {
        if (_key == null) throw const VaultRefusal('missing');
        await _ask<void>('biometricOn', {'key': _key, 'title': title, 'cancel': cancel});
      } else {
        await _ask<void>('biometricOff');
      }
    } finally {
      await refresh();
    }
  }

  Future<void> lock() async {
    // Let go of first, so opening again right away is not undone below.
    _key = null;
    final open = copy;
    copy = null;
    try {
      await _ask<void>('hold', {'key': null, 'minutes': 0});
    } on VaultRefusal {
      // The time it may stay open runs out by itself.
    }
    await open?.close();
    await refresh();
  }

  /// Erases the copy and its key. The server keeps everything.
  Future<void> wipe() async {
    _key = null;
    final open = copy;
    copy = null;
    await open?.close();
    try {
      await _ask<void>('wipe');
    } on VaultRefusal {
      // Without its key the file is unreadable, and it is deleted next.
    }
    await deleteFile();
    exists = biometric = false;
    owner = null;
    wait = wrong = unsent = 0;
  }
}
