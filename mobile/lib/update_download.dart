/// The in-app update download (D94): what the screens see of it, and what it needs from the phone. The transfer
/// itself is in update_download_native.dart, so the web build never imports dart:io.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'update_policy.dart';

/// [waiting]: the transfer stopped and will start again by itself. [ready]: the file is complete and checked.
enum DownloadStage { idle, downloading, waiting, verifying, ready, failed }

enum DownloadProblem { connection, server, storage, mismatch, install }

/// What only the phone can do (UpdateChannel.kt). Replaced in tests.
abstract interface class UpdatePlatform {
  /// The app-private folder that keeps the partial and finished files.
  Future<String> directory();

  /// SHA-256 of a file in that folder as lower-case hex, read in pieces.
  Future<String> sha256(String path);

  /// Whether Android lets this app ask to install a package.
  Future<bool> canInstall();
  Future<void> openInstallSettings();

  /// Opens Android's installer, which asks the user to confirm. Does nothing while the app is not on screen.
  Future<void> install(String path);
}

class ChannelUpdatePlatform implements UpdatePlatform {
  const ChannelUpdatePlatform();

  static const _channel = MethodChannel('clinics/update');

  @override
  Future<String> directory() => _text('directory');

  @override
  Future<String> sha256(String path) => _text('sha256', path);

  Future<String> _text(String method, [String? argument]) async {
    final value = await _channel.invokeMethod<String>(method, argument);
    if (value == null) throw PlatformException(code: method);
    return value;
  }

  @override
  Future<bool> canInstall() async => await _channel.invokeMethod<bool>('canInstall') ?? false;

  @override
  Future<void> openInstallSettings() => _channel.invokeMethod<void>('openInstallSettings');

  @override
  Future<void> install(String path) => _channel.invokeMethod<void>('install', path);
}

/// One download at a time, of the build the server offers.
abstract class ApkDownloader extends ChangeNotifier {
  DownloadStage get stage;

  /// Why it is [DownloadStage.waiting] or [DownloadStage.failed]; on [DownloadStage.ready], that the installer
  /// did not open.
  DownloadProblem? get problem;

  /// Bytes kept on the phone, and the size of the whole file when known.
  int get received;
  int? get total;

  /// The finished file waits for the user to allow installs from this app.
  bool get needsPermission;

  /// Whether the installer opens as soon as the file is checked. Off while the user keeps the card hidden.
  bool autoInstall = true;

  bool get busy => stage == DownloadStage.downloading || stage == DownloadStage.waiting || stage == DownloadStage.verifying;

  /// Without the file's SHA-256 nothing could be checked, so such an offer only opens in the browser.
  static bool supports(UpdateOffer offer) => _sha.hasMatch(offer.sha256 ?? '');

  static final _sha = RegExp(r'^[0-9a-fA-F]{64}$');

  /// The build now offered, or null. Removes the files of other builds and of builds up to [installedBuild].
  void show(UpdateOffer? offer, int installedBuild);

  /// Starts, continues, retries at once, or installs a finished file.
  void start();

  /// Stops the transfer. The bytes received stay for the next time.
  void cancel();

  void install();

  /// The app is on screen again.
  void resumed();
}
