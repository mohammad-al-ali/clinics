/// The resumable transfer (D94). File calls are the synchronous ones on purpose: they are short, keep the order of
/// write, close, check and rename obvious, and work under a widget test's fake clock.
library;

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'update_download.dart';
import 'update_policy.dart';

/// Only Android installs an APK; everywhere else «تحديث» opens the link.
ApkDownloader? deviceDownloader() =>
    Platform.isAndroid ? FileApkDownloader(platform: const ChannelUpdatePlatform()) : null;

class _Failure implements Exception {
  const _Failure(this.problem, {this.retry = true});

  final DownloadProblem problem;
  final bool retry;
}

/// Keeps `update-<build>-<sha256>.part` while bytes arrive and renames it to `.apk` once size and SHA-256 match.
/// The bytes on disk are dropped only when they are proven useless: a wrong hash, a server that starts over (200),
/// or one that has no byte at their end (416).
class FileApkDownloader extends ApkDownloader {
  FileApkDownloader({required this.platform, http.Client? client, this.idleTimeout = const Duration(seconds: 60),
    this.retryDelays = const [Duration(seconds: 2), Duration(seconds: 5), Duration(seconds: 10),
      Duration(seconds: 20), Duration(seconds: 30), Duration(seconds: 60)]})
      : _client = client ?? http.Client();

  final UpdatePlatform platform;
  final http.Client _client;

  /// How long nothing may arrive. There is no limit on the whole download: slow lines are normal.
  final Duration idleTimeout;
  final List<Duration> retryDelays;

  static final _fileName = RegExp(r'^update-(\d+)-[0-9a-f]{64}\.(part|apk)$');
  static final _contentRange = RegExp(r'^bytes (\d+)-\d+/(\d+|\*)$');
  static const _redirects = {301, 302, 303, 307, 308};

  UpdateOffer? _offer;
  DownloadStage _stage = DownloadStage.idle;
  DownloadProblem? _problem;
  int _received = 0;
  int? _total;
  int _step = 0;
  bool _needsPermission = false;
  String? _directory;

  /// Moves on at every new run and every stop, so a late answer of an old run is ignored.
  int _run = 0;
  void Function()? _stopTransfer;
  Completer<void>? _wake;

  @override
  DownloadStage get stage => _stage;
  @override
  DownloadProblem? get problem => _problem;
  @override
  int get received => _received;
  @override
  int? get total => _total;
  @override
  bool get needsPermission => _needsPermission;

  static String _key(UpdateOffer offer) => 'update-${offer.build}-${offer.sha256!.toLowerCase()}';

  Future<String> _folder() async => _directory ??= await platform.directory();

  @override
  void show(UpdateOffer? offer, int installedBuild) {
    final next = offer != null && ApkDownloader.supports(offer) ? offer : null;
    final before = _offer;
    final same = next != null && before != null && _key(next) == _key(before);
    _offer = next;
    if (!same) {
      _halt();
      _stage = DownloadStage.idle;
      _problem = null;
      _received = 0;
      _total = next?.sizeBytes;
      _needsPermission = false;
      notifyListeners();
    }
    unawaited(_look(installedBuild));
  }

  /// Clears old files, then picks up what an earlier run of the app left.
  Future<void> _look(int installedBuild) async {
    try {
      final folder = Directory(await _folder());
      if (!folder.existsSync()) return;
      final offer = _offer;
      for (final file in folder.listSync().whereType<File>()) {
        final name = file.uri.pathSegments.last;
        final match = _fileName.firstMatch(name);
        if (match == null) continue;
        if (int.parse(match[1]!) <= installedBuild || (offer != null && !name.startsWith('${_key(offer)}.'))) {
          file.deleteSync();
        }
      }
      if (offer == null || _stage != DownloadStage.idle) return;
      final apk = File('${folder.path}/${_key(offer)}.apk');
      final part = File('${folder.path}/${_key(offer)}.part');
      if (apk.existsSync()) {
        _received = apk.lengthSync();
        _total = _received;
        _stage = DownloadStage.ready;
      } else if (part.existsSync()) {
        _received = part.lengthSync();
      }
      notifyListeners();
    } on Exception {
      // Nothing to show yet; a download will say what is wrong.
    }
  }

  @override
  void start() {
    final offer = _offer;
    if (offer == null) return;
    switch (_stage) {
      case DownloadStage.ready:
        install();
      case DownloadStage.waiting:
        _wakeUp();
      case DownloadStage.downloading || DownloadStage.verifying:
        return;
      case DownloadStage.idle || DownloadStage.failed:
        unawaited(_download(offer, ++_run));
    }
  }

  @override
  void cancel() {
    if (!busy) return;
    _halt();
    _enter(DownloadStage.idle);
  }

  void _halt() {
    _run++;
    _stopTransfer?.call();
    _stopTransfer = null;
    _wakeUp();
  }

  void _wakeUp() {
    final wake = _wake;
    if (wake != null && !wake.isCompleted) wake.complete();
  }

  void _enter(DownloadStage stage, [DownloadProblem? problem]) {
    _stage = stage;
    _problem = problem;
    notifyListeners();
  }

  /// Tells the screens only when the bar would move.
  void _progress(int have, int? total) {
    final step = total == null || total <= 0 ? have >> 17 : have * 200 ~/ total;
    final changed = step != _step || total != _total;
    _received = have;
    _total = total;
    _step = step;
    if (changed) notifyListeners();
  }

  /// Tries until the file is here and checked, the user stops it, or trying again cannot help.
  Future<void> _download(UpdateOffer offer, int run) async {
    _enter(DownloadStage.downloading);
    var failures = 0;
    while (run == _run) {
      var before = _received;
      DownloadProblem problem;
      try {
        final folder = await _folder();
        if (run != _run) return;
        Directory(folder).createSync(recursive: true);
        final apk = File('$folder/${_key(offer)}.apk');
        if (apk.existsSync()) {
          _finished(apk);
          return;
        }
        final part = File('$folder/${_key(offer)}.part');
        before = part.existsSync() ? part.lengthSync() : 0;
        await _receive(offer, part, run);
        if (run != _run) return;
        await _check(offer, part, apk, run);
        return;
      } on _Failure catch (failure) {
        if (run != _run) return;
        if (!failure.retry) {
          _enter(DownloadStage.failed, failure.problem);
          return;
        }
        problem = failure.problem;
      } on FileSystemException {
        if (run == _run) _enter(DownloadStage.failed, DownloadProblem.storage);
        return;
      } on Exception {
        if (run != _run) return;
        problem = DownloadProblem.connection;
      }
      // Drops a request that never answered before another one is made.
      _stopTransfer?.call();
      // The line works if anything arrived, so the delays start small again.
      if (_received > before) failures = 0;
      final delay = retryDelays[failures < retryDelays.length ? failures : retryDelays.length - 1];
      failures++;
      final wake = _wake = Completer<void>();
      final timer = Timer(delay, _wakeUp);
      _enter(DownloadStage.waiting, problem);
      await wake.future;
      timer.cancel();
      if (run != _run) return;
      _enter(DownloadStage.downloading);
    }
  }

  /// Appends to [part] from where it ends. Returns when the server has sent everything.
  Future<void> _receive(UpdateOffer offer, File part, int run) async {
    final size = offer.sizeBytes;
    var have = part.existsSync() ? part.lengthSync() : 0;
    if (size != null && have > size) {
      part.deleteSync();
      have = 0;
    }
    _progress(have, size);
    if (size != null && have == size) return;

    final abort = Completer<void>();
    final done = Completer<void>();
    void stop() {
      if (!abort.isCompleted) abort.complete();
      if (!done.isCompleted) done.complete();
    }
    _stopTransfer = stop;

    var response = await _get(offer.apkUrl, have, abort.future);
    if (response.statusCode == 416 && have > 0) {
      // There is no byte where the kept ones end, so they are not the start of this file.
      _discard(response);
      part.deleteSync();
      have = 0;
      _progress(0, size);
      response = await _get(offer.apkUrl, 0, abort.future);
    }
    if (run != _run) {
      _discard(response);
      return;
    }
    final int? expected;
    final FileMode mode;
    switch (response.statusCode) {
      case 206:
        final range = _contentRange.firstMatch(response.headers['content-range'] ?? '');
        final whole = range == null ? null : int.tryParse(range[2]!);
        if (range == null || int.parse(range[1]!) != have || (size != null && whole != null && whole != size)) {
          _discard(response);
          throw const _Failure(DownloadProblem.server);
        }
        expected = size ?? whole;
        mode = FileMode.append;
      case 200:
        // A network's sign-in or block page also answers 200; it must not wipe the bytes kept here.
        final length = response.contentLength;
        if ((response.headers['content-type'] ?? '').startsWith('text/html')
            || (have > 0 && size != null && length != null && length != size)) {
          _discard(response);
          throw const _Failure(DownloadProblem.server);
        }
        expected = size ?? length;
        mode = FileMode.write;
        have = 0;
      case final status:
        _discard(response);
        throw _Failure(DownloadProblem.server, retry: status >= 500 || status == 408 || status == 429);
    }

    final file = part.openSync(mode: mode);
    StreamSubscription<List<int>>? body;
    try {
      _progress(have, expected);
      body = response.stream.timeout(idleTimeout).listen(
        (chunk) {
          if (run != _run || done.isCompleted) return;
          try {
            file.writeFromSync(chunk);
          } on FileSystemException catch (error, trace) {
            done.completeError(error, trace);
            return;
          }
          have += chunk.length;
          _progress(have, expected);
        },
        onError: (Object error, StackTrace trace) {
          if (!done.isCompleted) done.completeError(error, trace);
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
        cancelOnError: true,
      );
      await done.future;
    } finally {
      unawaited(body?.cancel());
      file.closeSync();
    }
    if (run == _run && expected != null && have < expected) throw const _Failure(DownloadProblem.connection);
  }

  /// Always asks the address of the policy: where GitHub redirects to is signed and expires. Redirects are followed
  /// by hand, so that each one is https and carries the Range again.
  Future<http.StreamedResponse> _get(Uri url, int from, Future<void> abort) async {
    var target = url;
    for (var hop = 0; hop <= 5; hop++) {
      if (target.scheme != 'https' || target.userInfo.isNotEmpty) {
        throw const _Failure(DownloadProblem.server, retry: false);
      }
      final request = http.AbortableRequest('GET', target, abortTrigger: abort)
        ..followRedirects = false
        // A compressed answer would make the offsets meaningless.
        ..headers['Accept-Encoding'] = 'identity';
      if (from > 0) request.headers['Range'] = 'bytes=$from-';
      final response = await _client.send(request).timeout(idleTimeout);
      if (!_redirects.contains(response.statusCode)) return response;
      _discard(response);
      final location = response.headers['location'];
      if (location == null) break;
      target = target.resolve(location);
    }
    throw const _Failure(DownloadProblem.server);
  }

  /// Lets go of a body nobody will read, which closes its connection.
  void _discard(http.StreamedResponse response) =>
      unawaited(response.stream.listen(null, onError: (Object _) {}).cancel());

  Future<void> _check(UpdateOffer offer, File part, File apk, int run) async {
    _enter(DownloadStage.verifying);
    final String hash;
    try {
      hash = await platform.sha256(part.path);
    } on Exception {
      throw const _Failure(DownloadProblem.storage, retry: false);
    }
    if (run != _run) return;
    final size = offer.sizeBytes;
    if ((size != null && part.lengthSync() != size) || hash.toLowerCase() != offer.sha256!.toLowerCase()) {
      part.deleteSync();
      _received = 0;
      throw const _Failure(DownloadProblem.mismatch, retry: false);
    }
    part.renameSync(apk.path);
    _finished(apk);
  }

  void _finished(File apk) {
    _received = apk.lengthSync();
    _total = _received;
    _enter(DownloadStage.ready);
    if (autoInstall) install();
  }

  @override
  void install() => unawaited(_install());

  Future<void> _install() async {
    final offer = _offer;
    final folder = _directory;
    if (offer == null || folder == null || _stage != DownloadStage.ready) return;
    final apk = File('$folder/${_key(offer)}.apk');
    if (!apk.existsSync()) {
      _received = 0;
      _enter(DownloadStage.idle);
      return;
    }
    try {
      final allowed = await platform.canInstall();
      _needsPermission = !allowed;
      _enter(DownloadStage.ready);
      if (allowed) {
        await platform.install(apk.path);
      } else {
        await platform.openInstallSettings();
      }
    } on Exception {
      _enter(DownloadStage.ready, DownloadProblem.install);
    }
  }

  @override
  void resumed() {
    if (_stage == DownloadStage.waiting) _wakeUp();
    if (_needsPermission) unawaited(_askAgain());
  }

  Future<void> _askAgain() async {
    try {
      if (!await platform.canInstall()) return;
      _needsPermission = false;
      notifyListeners();
    } on Exception {
      // «تثبيت» asks again.
    }
  }
}
