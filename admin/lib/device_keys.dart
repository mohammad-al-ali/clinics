import 'dart:convert';

import 'package:flutter/services.dart';

/// The phone that is trusted for one administrator: what the app must remember to sign in with the fingerprint.
/// Nothing in it is a secret (the private key never leaves the phone's key store), so it may live in the app's
/// private storage.
class TrustedPhone {
  const TrustedPhone({required this.deviceId, required this.adminId, required this.username});

  /// The ids as the server issued them, lower case.
  final String deviceId, adminId;

  /// Shown on the sign-in screen so the owner knows whose fingerprint it is.
  final String username;

  Map<String, String> toMap() => {'deviceId': deviceId, 'adminId': adminId, 'username': username};

  static TrustedPhone? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final deviceId = raw['deviceId'];
    final adminId = raw['adminId'];
    final username = raw['username'];
    if (deviceId is! String || adminId is! String || username is! String) return null;
    if (deviceId.isEmpty || adminId.isEmpty) return null;
    return TrustedPhone(deviceId: deviceId, adminId: adminId, username: username);
  }
}

enum DeviceKeyFailure {
  /// The person closed the fingerprint window or it did not match.
  cancelled,

  /// New biometrics were added to the phone, so the key can no longer be used.
  invalidated,

  /// No fingerprint support, or this build has no native side.
  unavailable,

  /// Anything else the phone's key store reported.
  failed,
}

class DeviceKeyException implements Exception {
  const DeviceKeyException(this.reason);
  final DeviceKeyFailure reason;

  @override
  String toString() => 'DeviceKeyException(${reason.name})';
}

/// What the phone signs for the server (docs/ADMIN_ACCESS.md): five lines joined by a line feed, no trailing line
/// feed, UTF-8. The purpose line stops a login signature being replayed as a step-up.
String deviceProofMessage({required String purpose, required String deviceId, required String adminId,
  required String challenge}) =>
    ['clinics-admin-device-v1', purpose, deviceId.toLowerCase(), adminId.toLowerCase(), challenge].join('\n');

/// The fingerprint-protected key of this phone and the small record that says which administrator it is trusted for.
///
/// The key is an ECDSA P-256 key that only a fresh strong biometric check may use. [createKey] and [sign] therefore
/// show the system's fingerprint window. The native side is not part of this app yet: [PlatformDeviceKeys] reports
/// [isAvailable] as false without it, and the app then shows no fingerprint option at all.
abstract class DeviceKeys {
  const DeviceKeys();

  /// True when the phone has a strong biometric enrolled and this build can use it.
  Future<bool> isAvailable();

  /// A name for the phone, such as its model; empty when unknown.
  Future<String> phoneModel();

  /// Makes (or replaces) the key after a biometric check and returns its public key, the base64 of the X.509
  /// SubjectPublicKeyInfo encoding. Throws [DeviceKeyException].
  Future<String> createKey();

  /// Signs [message] (UTF-8) with SHA256withECDSA after a biometric check and returns the DER signature in base64.
  /// Throws [DeviceKeyException].
  Future<String> sign(String message);

  Future<void> deleteKey();

  Future<TrustedPhone?> trusted();
  Future<void> saveTrusted(TrustedPhone phone);
  Future<void> forgetTrusted();

  /// Whether the owner pressed "not now" on the one-time offer, so it is not made again at every sign-in.
  Future<bool> offerDeclined();
  Future<void> declineOffer();

  /// Removes the key and the record: the phone stops being trusted on this side.
  Future<void> forget() async {
    await deleteKey();
    await forgetTrusted();
  }
}

/// Talks to the Android side over a method channel. Every method mirrors one of [DeviceKeys]:
///
/// - `isAvailable` -> bool
/// - `phoneModel` -> String
/// - `createKey` -> String (base64 public key); fingerprint window first
/// - `sign` {message: String} -> String (base64 DER signature); fingerprint window first
/// - `deleteKey` -> null
/// - `readTrusted` -> null or {deviceId, adminId, username}
/// - `saveTrusted` {deviceId, adminId, username} -> null
/// - `forgetTrusted` -> null
/// - `offerDeclined` -> bool
/// - `declineOffer` -> null
///
/// A failure is a PlatformException whose code is CANCELLED, KEY_INVALIDATED, UNAVAILABLE, or anything else.
class PlatformDeviceKeys extends DeviceKeys {
  PlatformDeviceKeys({MethodChannel? channel}) : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'clinics_admin/device_keys';

  final MethodChannel _channel;

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      throw const DeviceKeyException(DeviceKeyFailure.unavailable);
    } on PlatformException catch (failure) {
      throw DeviceKeyException(switch (failure.code) {
        'CANCELLED' => DeviceKeyFailure.cancelled,
        'KEY_INVALIDATED' => DeviceKeyFailure.invalidated,
        'UNAVAILABLE' => DeviceKeyFailure.unavailable,
        _ => DeviceKeyFailure.failed,
      });
    }
  }

  @override
  Future<bool> isAvailable() async {
    try {
      return await _call<bool>('isAvailable') ?? false;
    } on DeviceKeyException {
      return false;
    }
  }

  @override
  Future<String> phoneModel() async {
    try {
      return await _call<String>('phoneModel') ?? '';
    } on DeviceKeyException {
      return '';
    }
  }

  @override
  Future<String> createKey() async {
    final key = await _call<String>('createKey');
    if (key == null || key.isEmpty) throw const DeviceKeyException(DeviceKeyFailure.failed);
    return key;
  }

  @override
  Future<String> sign(String message) async {
    final signature = await _call<String>('sign', {'message': message});
    if (signature == null || signature.isEmpty) throw const DeviceKeyException(DeviceKeyFailure.failed);
    return signature;
  }

  @override
  Future<void> deleteKey() async {
    try {
      await _call<void>('deleteKey');
    } on DeviceKeyException {
      // A key that cannot be reached is as good as gone: it cannot sign for this app either.
    }
  }

  @override
  Future<TrustedPhone?> trusted() async {
    try {
      return TrustedPhone.fromMap(await _call<Map>('readTrusted'));
    } on DeviceKeyException {
      return null;
    }
  }

  @override
  Future<void> saveTrusted(TrustedPhone phone) async {
    await _call<void>('saveTrusted', phone.toMap());
  }

  @override
  Future<void> forgetTrusted() async {
    try {
      await _call<void>('forgetTrusted');
    } on DeviceKeyException {
      // Nothing was stored without the native side.
    }
  }

  @override
  Future<bool> offerDeclined() async {
    try {
      return await _call<bool>('offerDeclined') ?? false;
    } on DeviceKeyException {
      return false;
    }
  }

  @override
  Future<void> declineOffer() async {
    try {
      await _call<void>('declineOffer');
    } on DeviceKeyException {
      // Without the native side nothing is offered anyway.
    }
  }
}

/// A stand-in that keeps everything in memory: the review build and the tests use it. It signs nothing real; its
/// "signature" is a digest of the public key and the message that [signatureFor] also computes, so the invented
/// server can check that the exact message was signed with the key that was enrolled.
class DemoDeviceKeys extends DeviceKeys {
  DemoDeviceKeys({this.available = true, this.model = 'هاتف تجريبي', this.prompt});

  /// Whether the pretend phone has a fingerprint to offer.
  bool available;
  String model;

  /// Stands for the system's fingerprint window. Receives what it is for (`enrol`, `login`, or `step-up`) and answers
  /// whether the person confirmed. Null confirms at once.
  Future<bool> Function(String purpose)? prompt;

  /// The next fingerprint window is closed without a match.
  bool cancelNext = false;

  /// The next signing finds the key invalidated, as if a new fingerprint had been added to the phone.
  bool invalidateNext = false;

  String? _publicKey;
  TrustedPhone? _trusted;
  bool _declined = false;
  int _made = 0;

  /// The public key now held, or null.
  String? get publicKey => _publicKey;

  static String signatureFor(String publicKey, String message) {
    var first = 0x811c9dc5;
    var second = 0x1b873593;
    for (final unit in utf8.encode('$publicKey\n$message')) {
      first = ((first ^ unit) * 0x01000193) & 0xffffffff;
      second = ((second + unit) * 0x85ebca6b ^ (second >> 7)) & 0xffffffff;
    }
    return base64.encode(utf8.encode('demo-signature-${first.toRadixString(16)}-${second.toRadixString(16)}'));
  }

  Future<void> _confirm(String purpose) async {
    if (!available) throw const DeviceKeyException(DeviceKeyFailure.unavailable);
    if (cancelNext) {
      cancelNext = false;
      throw const DeviceKeyException(DeviceKeyFailure.cancelled);
    }
    final confirmed = await prompt?.call(purpose) ?? true;
    if (!confirmed) throw const DeviceKeyException(DeviceKeyFailure.cancelled);
  }

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<String> phoneModel() async => model;

  @override
  Future<String> createKey() async {
    await _confirm('enrol');
    _made++;
    return _publicKey = base64.encode(utf8.encode('demo-p256-public-key-$_made'));
  }

  @override
  Future<String> sign(String message) async {
    final key = _publicKey;
    if (key == null) throw const DeviceKeyException(DeviceKeyFailure.failed);
    if (invalidateNext) {
      invalidateNext = false;
      throw const DeviceKeyException(DeviceKeyFailure.invalidated);
    }
    await _confirm(message.split('\n')[1]);
    return signatureFor(key, message);
  }

  @override
  Future<void> deleteKey() async => _publicKey = null;

  @override
  Future<TrustedPhone?> trusted() async => _trusted;

  @override
  Future<void> saveTrusted(TrustedPhone phone) async => _trusted = phone;

  @override
  Future<void> forgetTrusted() async => _trusted = null;

  @override
  Future<bool> offerDeclined() async => _declined;

  @override
  Future<void> declineOffer() async => _declined = true;
}
