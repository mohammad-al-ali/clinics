import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/appearance.txt');

/// The look saved on this device, or null.
Future<String?> readAppearance() async {
  try {
    final file = await _file();
    return await file.exists() ? await file.readAsString() : null;
  } on Exception {
    return null;
  }
}

Future<void> writeAppearance(String text) async {
  try {
    await (await _file()).writeAsString(text);
  } on Exception {
    // The choice still applies until the app closes.
  }
}

Future<File> _installFile() async => File('${(await getApplicationSupportDirectory()).path}/install.txt');

/// The random id of this install (InstallId in update_policy.dart), or null before it was made.
Future<String?> readInstallId() async {
  try {
    final file = await _installFile();
    return await file.exists() ? await file.readAsString() : null;
  } on Exception {
    return null;
  }
}

/// Throws when the id cannot be kept; the caller then uses it for this run only.
Future<void> writeInstallId(String id) async => (await _installFile()).writeAsString(id, flush: true);

/// The token that remembers this device (D106), encrypted with a key that never leaves the phone's key store
/// (SecretChannel.kt). Without that channel nothing is kept, and the code is asked at the next opening.
const _secret = MethodChannel('clinics/secret');

Future<String?> readRemembered() async {
  try {
    return await _secret.invokeMethod<String>('read');
  } on Exception {
    return null;
  }
}

Future<void> writeRemembered(String? value) async {
  try {
    await _secret.invokeMethod<void>('write', value);
  } on Exception {
    // The session still works until the app closes.
  }
}

Future<File> _lockFile() async => File('${(await getApplicationSupportDirectory()).path}/lock.txt');

/// How this device asks for the code (device_lock.dart), or null before anything was chosen.
Future<String?> readLock() async {
  try {
    final file = await _lockFile();
    return await file.exists() ? await file.readAsString() : null;
  } on Exception {
    return null;
  }
}

Future<void> writeLock(String text) async {
  try {
    await (await _lockFile()).writeAsString(text);
  } on Exception {
    // It applies until the app closes.
  }
}
