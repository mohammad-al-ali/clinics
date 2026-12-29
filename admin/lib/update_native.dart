import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'update.dart';

/// Only Android installs an APK.
UpdateInstaller? platformInstaller() => Platform.isAndroid ? _ApkInstaller() : null;

/// The download starts again from the beginning after a failure: the admin APK is small and has one user at a time.
class _ApkInstaller implements UpdateInstaller {
  static const _channel = MethodChannel('clinics/update');

  @override
  Future<void> run(AppUpdate update, void Function(double) progress) async {
    final folder = (await _channel.invokeMethod<String>('directory'))!;
    final file = File('$folder/admin-${update.build}.apk');
    if (!await _matches(file, update)) {
      await _download(file, update, progress);
      if (!await _matches(file, update)) {
        file.deleteSync();
        throw const FileSystemException('The downloaded file is not the one described.');
      }
    }
    progress(1);
    if (!(await _channel.invokeMethod<bool>('canInstall') ?? false)) {
      await _channel.invokeMethod<void>('openInstallSettings');
      throw const InstallNotAllowed();
    }
    await _channel.invokeMethod<void>('install', file.path);
  }

  Future<bool> _matches(File file, AppUpdate update) async =>
      file.existsSync() && file.lengthSync() == update.sizeBytes &&
      await _channel.invokeMethod<String>('sha256', file.path) == update.sha256;

  Future<void> _download(File file, AppUpdate update, void Function(double) progress) async {
    if (update.apkUrl.scheme != 'https') throw const FileSystemException('Not an https address.');
    final client = http.Client();
    final sink = file.openWrite();
    try {
      // Redirects are not followed, so the file only ever comes from the https address given.
      final response = await client.send(http.Request('GET', update.apkUrl)..followRedirects = false)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) throw const HttpException('The file is not there.');
      var received = 0;
      var shown = 0;
      await for (final chunk in response.stream.timeout(const Duration(seconds: 60))) {
        received += chunk.length;
        if (received > update.sizeBytes) throw const HttpException('More than the described size.');
        sink.add(chunk);
        final percent = received * 100 ~/ update.sizeBytes;
        if (percent != shown) progress((shown = percent) / 100);
      }
    } finally {
      await sink.close();
      client.close();
    }
  }
}
