import 'dart:async';
import 'dart:convert';


import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';

/// Build identity, set by the release job (docs/RELEASES.md). A build made by hand has build 0, so it
/// never counts as out of date and never shows update prompts.
const appBuild = int.fromEnvironment('CLINICS_BUILD');
const appVersion = String.fromEnvironment('CLINICS_VERSION', defaultValue: 'تجريبي');

/// Where version.json is published. Empty turns update checks off.
const updateUrl = String.fromEnvironment('CLINICS_UPDATE_URL');

/// What version.json says about the newest build.
class UpdateInfo {
  const UpdateInfo({required this.versionName, required this.versionCode, required this.minSupportedVersionCode,
    required this.apkUrl, this.sha256, this.sizeBytes, this.notes});

  /// Null when the document is not usable. The APK link must be https on the same host as version.json, so
  /// a changed document cannot send the doctor to another site.
  static UpdateInfo? parse(Object? json, Uri source) {
    if (json is! Map || json['schema'] != 1) return null;
    final code = json['versionCode'];
    final minimum = json['minSupportedVersionCode'];
    final name = json['versionName'];
    final link = Uri.tryParse(json['apkUrl'] is String ? json['apkUrl'] as String : '');
    if (code is! int || minimum is! int || name is! String || link == null) return null;
    if (link.scheme != 'https' || link.host != source.host) return null;
    return UpdateInfo(versionName: name, versionCode: code, minSupportedVersionCode: minimum, apkUrl: link,
        sha256: json['sha256'] as String?, sizeBytes: json['sizeBytes'] as int?, notes: json['notes'] as String?);
  }

  final String versionName;
  final int versionCode;

  /// Builds older than this must update before use.
  final int minSupportedVersionCode;
  final Uri apkUrl;
  final String? sha256;
  final int? sizeBytes;
  final String? notes;
}

enum UpdateStatus { unknown, current, optional, required }

/// Fetches version.json. Replaced in tests.
abstract interface class UpdateSource {
  Future<UpdateInfo?> fetch();
}

class HttpUpdateSource implements UpdateSource {
  HttpUpdateSource(this.base, {http.Client? client}) : _client = client ?? http.Client();

  final Uri base;
  final http.Client _client;

  Uri get document => base.replace(path: '${base.path.replaceAll(RegExp(r'/+$'), '')}/version.json');

  @override
  Future<UpdateInfo?> fetch() async {
    // A changing query keeps a proxy or the browser cache from serving an old document.
    final url = document.replace(queryParameters: {'t': '${DateTime.now().millisecondsSinceEpoch}'});
    final response = await _client.get(url, headers: {'Cache-Control': 'no-cache'}).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;
    return UpdateInfo.parse(jsonDecode(utf8.decode(response.bodyBytes)), document);
  }
}

/// Decides whether this build is current, should update, or must update.
///
/// A failed check never blocks the app: without a connection the doctor keeps working. Only a document
/// that was read and says this build is below `minSupportedVersionCode` blocks.
class UpdateService extends ChangeNotifier {
  UpdateService({required this.source, this.build = appBuild, Future<bool> Function(Uri)? open})
      : _open = open ?? ((url) => launchUrl(url, mode: LaunchMode.externalApplication));

  final UpdateSource source;
  final int build;
  final Future<bool> Function(Uri) _open;

  UpdateStatus status = UpdateStatus.unknown;
  UpdateInfo? info;
  bool checking = false;

  /// The last check could not reach the server or read the document.
  bool failed = false;
  DateTime? lastChecked;

  /// The optional update the doctor chose to postpone, until the app restarts.
  int? _postponed;

  bool get blocking => status == UpdateStatus.required;
  bool get offerOptional => status == UpdateStatus.optional && info?.versionCode != _postponed;

  Future<void> check() async {
    if (checking || build <= 0) return;
    checking = true;
    notifyListeners();
    try {
      final found = await source.fetch();
      failed = found == null;
      if (found != null) {
        info = found;
        status = build < found.minSupportedVersionCode ? UpdateStatus.required
            : build < found.versionCode ? UpdateStatus.optional : UpdateStatus.current;
      }
    } on Exception {
      failed = true;
    } finally {
      checking = false;
      lastChecked = DateTime.now();
      notifyListeners();
    }
  }

  void postpone() {
    _postponed = info?.versionCode;
    notifyListeners();
  }

  /// Opens the APK link in the browser, which downloads it; Android then asks before installing.
  Future<bool> install() => info == null ? Future.value(false) : _open(info!.apkUrl);
}

/// Gives screens the service without passing it through every constructor.
class UpdateScope extends InheritedNotifier<UpdateService> {
  const UpdateScope({super.key, required UpdateService service, required super.child}) : super(notifier: service);

  static UpdateService? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateScope>()?.notifier;
}

/// Checks on start and when the app returns after a few hours, blocks a required update, and offers an
/// optional one on a card the doctor can postpone.
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.service, required this.child});

  /// Null turns the gate off (web, the demo, and tests).
  final UpdateService? service;
  final Widget child;

  static const recheckAfter = Duration(hours: 6);

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(widget.service?.check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final service = widget.service;
    if (state != AppLifecycleState.resumed || service == null) return;
    final last = service.lastChecked;
    // A required update is checked on every return, so a fixed build unblocks at once.
    if (last == null || service.blocking || DateTime.now().difference(last) > UpdateGate.recheckAfter) {
      unawaited(service.check());
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = widget.service;
    if (service == null) return widget.child;
    return UpdateScope(service: service, child: ListenableBuilder(listenable: service, builder: (context, _) {
      return Stack(children: [
        Positioned.fill(child: widget.child),
        if (service.offerOptional) PositionedDirectional(top: 0, start: 0, end: 0, child: SafeArea(
          child: Padding(padding: const EdgeInsets.all(12), child: _OptionalCard(service: service)))),
        if (service.blocking) Positioned.fill(child: _RequiredScreen(service: service)),
      ]);
    }));
  }
}

class _OptionalCard extends StatelessWidget {
  const _OptionalCard({required this.service});
  final UpdateService service;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Material(
        elevation: 6, borderRadius: BorderRadius.circular(16), color: g.surface, shadowColor: g.shadowColor,
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 8, 8), child: Row(children: [
          Icon(Icons.system_update_alt_rounded, color: g.brandStrong),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('يتوفر إصدار جديد ${service.info!.versionName}',
                style: TextStyle(fontWeight: FontWeight.w800, color: g.ink, decoration: TextDecoration.none, fontSize: 15)),
            if (service.info!.notes != null) Text(service.info!.notes!, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: g.ink2, fontSize: 13, decoration: TextDecoration.none, fontWeight: FontWeight.w400)),
          ])),
          TextButton(onPressed: service.postpone, child: const Text('لاحقًا')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: service.install, child: const Text('تحديث')),
        ])),
      ),
    ));
  }
}

class _RequiredScreen extends StatelessWidget {
  const _RequiredScreen({required this.service});
  final UpdateService service;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Material(
      // Opaque: this screen covers the whole app.
      color: g.background,
      child: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Icon(Icons.system_update_alt_rounded, size: 56, color: g.brandStrong),
          const SizedBox(height: 16),
          Text('تحديث مطلوب', textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: g.ink, decoration: TextDecoration.none)),
          const SizedBox(height: 8),
          Text('هذه النسخة لم تعد مدعومة. ثبّت الإصدار ${service.info!.versionName} لتتابع العمل. بياناتك محفوظة على الخادم ولن تضيع.',
              textAlign: TextAlign.center,
              style: TextStyle(color: g.ink2, fontSize: 15, height: 1.5, decoration: TextDecoration.none, fontWeight: FontWeight.w400)),
          const SizedBox(height: 24),
          FilledButton(onPressed: service.install, child: const Text('تحديث الآن')),
          const SizedBox(height: 8),
          TextButton(onPressed: service.checking ? null : service.check,
              child: Text(service.checking ? 'جارٍ التحقق' : 'ثبّتُّ التحديث، تحقق مجددًا')),
        ])),
      ))),
    );
  }
}
