// When this device asks for the code again (D106). Chosen per device, kept on it, and never «never».
import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'local/phone_copy.dart';

/// 0 is at every opening; the rest is how long the device may be left unused, in minutes.
const lockChoices = [0, 15, 60, 43200];
const _month = 43200;

class DeviceLock extends ChangeNotifier {
  DeviceLock(this._read, this._write, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final Future<String?> Function() _read;
  final Future<void> Function(String) _write;
  final DateTime Function() _now;

  /// The phone's own copy of the clinic (OFFLINE_SYNC.md); null where none is kept.
  PhoneCopy? phone;

  /// The fingerprint was turned on or off: the screens and the remembered sign-in follow it.
  Future<void> phoneChanged() async {
    notifyListeners();
    await onChoose?.call(minutes);
  }

  int minutes = 15;

  /// The phone or email last signed in with, so a remembered device asks for the code only.
  String? _identifier;
  String? get identifier => minutes > 0 ? _identifier : null;

  /// Whether the clinic last signed into here has a plan, for the screens shown before signing in.
  bool hasPlan = false;
  DateTime? _used;
  DateTime? _saved;

  /// Set by the signed-in app, to tell the server of a new choice.
  Future<void> Function(int minutes)? onChoose;

  Future<void> load() async {
    final text = await _read();
    if (text == null) return;
    try {
      final saved = jsonDecode(text) as Map;
      if (lockChoices.contains(saved['minutes'])) minutes = saved['minutes'] as int;
      _identifier = saved['identifier'] as String?;
      hasPlan = saved['hasPlan'] == true;
      final used = saved['used'];
      if (used is int) _used = DateTime.fromMillisecondsSinceEpoch(used);
    } on Object {
      // A damaged file leaves the defaults.
    }
  }

  /// Left unused longer than chosen. The thirty days are the server's to count.
  bool get lapsed => minutes > 0 && minutes < _month && _used != null && _now().difference(_used!).inMinutes >= minutes;

  /// The device is in use. Written at most every half minute.
  void touch() {
    final now = _now();
    _used = now;
    if (_saved == null || now.difference(_saved!).inSeconds >= 30) unawaited(_save());
  }

  Future<void> signedIn({required bool hasPlan}) {
    this.hasPlan = hasPlan;
    _used = _now();
    return _save();
  }

  Future<void> keepIdentifier(String value) {
    _identifier = value;
    return _save();
  }

  Future<void> choose(int value) async {
    minutes = value;
    _used = _now();
    notifyListeners();
    await _save();
    await onChoose?.call(value);
  }

  Future<void> _save() {
    _saved = _now();
    return _write(jsonEncode({'minutes': minutes, 'identifier': identifier, 'hasPlan': hasPlan,
      'used': _used?.millisecondsSinceEpoch}));
  }
}

/// Hands the lock to the settings screens.
class DeviceLockScope extends InheritedNotifier<DeviceLock> {
  const DeviceLockScope({super.key, required DeviceLock lock, required super.child}) : super(notifier: lock);

  static DeviceLock? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DeviceLockScope>()?.notifier;
}
