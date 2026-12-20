import 'dart:async';
import 'dart:convert';


import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'floating.dart';
import 'kit.dart';
import 'theme.dart';

/// Build identity, set by the release job (docs/RELEASES.md). A build made by hand has build 0, so it
/// never counts as out of date and never shows update prompts.
const appBuild = int.fromEnvironment('CLINICS_BUILD');
const appVersion = String.fromEnvironment('CLINICS_VERSION', defaultValue: '0.1.0');

/// True only for a build made on purpose with --dart-define=CLINICS_DEMO=true: in-memory fictional data and no
/// sign-in. A build without the define is the connected app, so a forgotten flag can never ship the demo.
const isDemoBuild = bool.fromEnvironment('CLINICS_DEMO');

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
    final strings = context.strings;
    return Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      // The card floats over the app with no page of its own, so it brings its own Material for the text.
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          decoration: floating(g, radius: 26), padding: const EdgeInsets.all(14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const IconBubble(Icons.system_update_alt_rounded, size: 42),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(strings.updateOptionalTitle(service.info!.versionName),
                    style: TextStyle(fontWeight: FontWeight.w700, color: g.ink, fontSize: 16)),
                if (service.info!.notes != null) Text(service.info!.notes!, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: g.ink2, fontSize: 13.5)),
              ])),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: PillButton(strings.updateLater, height: 44, onTap: service.postpone)),
              const SizedBox(width: 10),
              Expanded(child: PillButton(strings.updateButton, height: 44, filled: true, onTap: service.install)),
            ]),
          ]),
        ),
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
    final strings = context.strings;
    return Material(
      // Opaque: this screen covers the whole app.
      color: g.background,
      child: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Center(child: IconBubble(Icons.system_update_alt_rounded, size: 84)),
          const SizedBox(height: 20),
          Text(strings.updateRequiredTitle, textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: g.ink)),
          const SizedBox(height: 8),
          Text(strings.updateRequiredBody(service.info!.versionName), textAlign: TextAlign.center,
              style: TextStyle(color: g.ink2, fontSize: 15.5, height: 1.5, fontWeight: FontWeight.w400)),
          const SizedBox(height: 24),
          PillButton(strings.updateNowButton, filled: true, onTap: service.install),
          const SizedBox(height: 10),
          PillButton(service.checking ? strings.updateCheckingShort : strings.updateRecheck,
              onTap: service.checking ? null : service.check),
        ])),
      ))),
    );
  }
}
