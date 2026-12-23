import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'device_store_native.dart' if (dart.library.js_interop) 'device_store_web.dart';

/// Build identity, set by the release job (docs/RELEASES.md). A build made by hand has build 0, so it
/// never counts as out of date and never shows update prompts.
const appBuild = int.fromEnvironment('CLINICS_BUILD');
const appVersion = String.fromEnvironment('CLINICS_VERSION', defaultValue: '0.1.0');

/// True only for a build made on purpose with --dart-define=CLINICS_DEMO=true: in-memory fictional data and no
/// sign-in. A build without the define is the connected app, so a forgotten flag can never ship the demo.
const isDemoBuild = bool.fromEnvironment('CLINICS_DEMO');

/// True for a build of the closed beta (--dart-define=CLINICS_BETA=true, D91): it warns against real patient data.
/// Not const, so tests can set it.
bool isBetaBuild = const bool.fromEnvironment('CLINICS_BETA');

/// The build the app reports to the server. The web always loads the newest build, so it reports none (0), and
/// the server never refuses a request that carries no build.
const reportedBuild = kIsWeb ? 0 : appBuild;

/// Hosts, besides the API server's own, that an update link may point to: comma separated, from
/// --dart-define=CLINICS_UPDATE_HOSTS. github.com is always allowed.
const _extraUpdateHosts = String.fromEnvironment('CLINICS_UPDATE_HOSTS');

Set<String> trustedUpdateHosts([String extra = _extraUpdateHosts]) =>
    {'github.com', ...extra.split(',').map((host) => host.trim().toLowerCase()).where((host) => host.isNotEmpty)};

/// Whether the doctor may be sent to [link] to download an update: https, no credentials, the usual port, and a
/// host that is the API server's or one of [hosts]. Anything else is never opened.
bool isTrustedUpdateLink(Uri? link, {String? apiHost, Set<String>? hosts}) {
  if (link == null || link.scheme != 'https' || link.userInfo.isNotEmpty) return false;
  if (link.hasPort && link.port != 443) return false;
  final host = link.host.toLowerCase();
  if (host.isEmpty) return false;
  return host == apiHost?.toLowerCase() || (hosts ?? trustedUpdateHosts()).contains(host);
}

enum UpdateState { current, optional, mandatory }

enum UpdateReason { belowMinimum, buildRevoked, mandatoryRelease }

/// The newest build the server offers this install (`latest` of the policy).
class UpdateOffer {
  const UpdateOffer({required this.build, required this.versionName, required this.apkUrl, this.notesAr,
    this.sha256, this.sizeBytes});

  final int build;
  final String versionName;
  final String? notesAr;
  final Uri apkUrl;

  /// What the in-app download (D94) checks the file against; without it the link only opens in the browser.
  final String? sha256;
  final int? sizeBytes;
}

/// The owner's maintenance window. Both fields can be absent in a refusal the server worded oddly.
class MaintenanceNotice {
  const MaintenanceNotice({this.message, this.until});

  final String? message;
  final DateTime? until;

  static MaintenanceNotice? parse(Object? json) {
    if (json is! Map) return null;
    final message = json['message'];
    final until = json['until'];
    return MaintenanceNotice(message: message is String && message.trim().isNotEmpty ? message.trim() : null,
        until: until is String ? DateTime.tryParse(until) : null);
  }
}

/// The server's answer to "what must this build do" (`GET /api/app/policy`, and the body of a 426).
class UpdatePolicy {
  const UpdatePolicy({required this.state, this.reason, this.minBuild = 0, this.mandatoryFrom, this.latest,
    this.maintenance, this.serverTime});

  /// Null when the document cannot be read, which the caller treats like a failed check.
  /// [latest] is left out when its link is not one the app may open (see [isTrustedUpdateLink]).
  static UpdatePolicy? parse(Object? json, {String? apiHost, Set<String>? hosts}) {
    if (json is! Map) return null;
    final state = switch (json['state']) {
      'CURRENT' => UpdateState.current,
      'OPTIONAL' => UpdateState.optional,
      'MANDATORY' => UpdateState.mandatory,
      _ => null,
    };
    if (state == null) return null;
    final reason = switch (json['reason']) {
      'BELOW_MINIMUM' => UpdateReason.belowMinimum,
      'BUILD_REVOKED' => UpdateReason.buildRevoked,
      'MANDATORY_RELEASE' => UpdateReason.mandatoryRelease,
      _ => null,
    };
    final from = json['mandatoryFrom'];
    final time = json['serverTime'];
    return UpdatePolicy(
      state: state, reason: reason,
      minBuild: json['minBuild'] is int ? json['minBuild'] as int : 0,
      mandatoryFrom: from is String ? DateTime.tryParse(from) : null,
      serverTime: time is String ? DateTime.tryParse(time) : null,
      latest: _offer(json['latest'], apiHost, hosts),
      maintenance: MaintenanceNotice.parse(json['maintenance']),
    );
  }

  static UpdateOffer? _offer(Object? json, String? apiHost, Set<String>? hosts) {
    if (json is! Map) return null;
    final build = json['build'];
    final name = json['versionName'];
    final link = json['apkUrl'];
    if (build is! int || name is! String || name.trim().isEmpty || link is! String) return null;
    final url = Uri.tryParse(link);
    if (!isTrustedUpdateLink(url, apiHost: apiHost, hosts: hosts)) return null;
    final notes = json['notesAr'];
    final hash = json['sha256'];
    final size = json['sizeBytes'];
    return UpdateOffer(build: build, versionName: name.trim(), apkUrl: url!,
        notesAr: notes is String && notes.trim().isNotEmpty ? notes.trim() : null,
        sha256: hash is String ? hash : null, sizeBytes: size is int && size > 0 ? size : null);
  }

  final UpdateState state;
  final UpdateReason? reason;
  final int minBuild;

  /// While [state] is optional: when an announced mandatory release starts to bind this build.
  final DateTime? mandatoryFrom;
  final UpdateOffer? latest;
  final MaintenanceNotice? maintenance;
  final DateTime? serverTime;
}

/// The random id of this install, made once and kept on the device. It places the install in a staged
/// rollout and says nothing about who owns it.
class InstallId {
  InstallId({Future<String?> Function()? read, Future<void> Function(String id)? write, Random? random})
      : _read = read ?? readInstallId,
        _write = write ?? writeInstallId,
        _random = random ?? Random.secure();

  final Future<String?> Function() _read;
  final Future<void> Function(String id) _write;
  final Random _random;
  Future<String>? _value;

  static final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  /// The same value for every call of this object, and for the next run of the app when storage works.
  Future<String> get() => _value ??= _load();

  Future<String> _load() async {
    try {
      final saved = (await _read())?.trim().toLowerCase();
      if (saved != null && _uuid.hasMatch(saved)) return saved;
    } on Exception {
      // Unreadable storage: make a new one below.
    }
    final id = _generate();
    try {
      await _write(id);
    } on Exception {
      // Kept for this run only.
    }
    return id;
  }

  String _generate() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}

/// What the app tells the server about itself on every request (openapi.yaml, "Updates").
class ClientIdentity {
  ClientIdentity({required this.build, required this.installId, this.app = 'DOCTOR'});

  /// Null for the web and for a build made by hand (build 0): they send nothing, so the server never refuses them
  /// for their build.
  static final ClientIdentity? device = reportedBuild > 0 ? ClientIdentity(build: reportedBuild, installId: InstallId()) : null;

  final int build;
  final String app;
  final InstallId installId;

  Future<Map<String, String>> headers() async => {
    'X-Clinics-Build': '$build',
    'X-Clinics-App': app,
    'X-Clinics-Install': await installId.get(),
  };
}
