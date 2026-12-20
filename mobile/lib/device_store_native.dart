import 'dart:io';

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
