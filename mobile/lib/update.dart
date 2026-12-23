import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'floating.dart';
import 'kit.dart';
import 'theme.dart';
import 'transport_native.dart' if (dart.library.js_interop) 'transport_web.dart';
import 'ui.dart';
import 'update_download.dart';
import 'update_policy.dart';

export 'update_policy.dart';

enum UpdateStatus { unknown, current, optional, mandatory }

/// Reads the policy from the server. Replaced in tests. Null means the check failed (it never means "update").
abstract interface class UpdateSource {
  Future<UpdatePolicy?> fetch(int build);
}

/// `GET /api/app/policy`: public, so it needs no session and works on the sign-in screen.
class HttpUpdateSource implements UpdateSource {
  HttpUpdateSource({Uri? origin, http.Client? client, ClientIdentity? identity, this.timeout = const Duration(seconds: 8)})
      : origin = origin ?? defaultOrigin(),
        identity = identity ?? ClientIdentity.device,
        _client = client ?? http.Client();

  /// Null in a native build made without CLINICS_API_BASE: there is nothing to ask.
  final Uri? origin;
  final ClientIdentity? identity;
  final Duration timeout;
  final http.Client _client;

  @override
  Future<UpdatePolicy?> fetch(int build) => _fetch(build).timeout(timeout);

  Future<UpdatePolicy?> _fetch(int build) async {
    final base = origin;
    if (base == null) return null;
    final who = identity;
    final url = base.resolve('/api/app/policy').replace(queryParameters: {
      'app': 'doctor', 'build': '$build', if (who != null) 'installId': await who.installId.get(),
    });
    final response = await _client.get(url, headers: {'Accept': 'application/json', ...?await who?.headers()});
    // 429, 5xx, a proxy's page: all are a failed check, never a verdict.
    if (response.statusCode != 200) return null;
    return UpdatePolicy.parse(jsonDecode(utf8.decode(response.bodyBytes)), apiHost: base.host);
  }
}

/// Holds what the server last said about this build: current, optional or mandatory update, and a maintenance window.
///
/// A failed or unreadable check never blocks anything: without a connection the doctor keeps working. Only a policy
/// that was read, or a 426 the server itself sent, blocks. A build that reports no number (the web, a local build)
/// is never blocked and never prompted; it only hears of maintenance.
class UpdateService extends ChangeNotifier {
  UpdateService({required this.source, int? build, Future<bool> Function(Uri)? open, this.downloader})
      : build = build ?? reportedBuild,
        _open = open ?? ((url) => launchUrl(url, mode: LaunchMode.externalApplication)) {
    downloader?.addListener(_downloadChanged);
  }

  final UpdateSource source;
  final int build;
  final Future<bool> Function(Uri) _open;

  /// The in-app download (D94). Null on the web and in most tests, where «تحديث» opens the link.
  final ApkDownloader? downloader;

  /// The card was hidden while the file was on its way; it returns when there is something to install.
  bool _hiddenWhileBusy = false;

  UpdateStatus status = UpdateStatus.unknown;
  UpdateReason? reason;

  /// The build to move to; set whenever [status] is optional or mandatory and the server's link is one the app may open.
  UpdateOffer? offer;
  DateTime? _mandatoryFrom;
  bool checking = false;

  /// The last check could not reach the server or read the answer.
  bool failed = false;
  DateTime? lastChecked;

  /// The maintenance window the server announced, or null.
  MaintenanceNotice? maintenance;

  /// A retry found the window still running.
  bool maintenanceRetried = false;

  /// The optional update the doctor chose to postpone, until the app restarts.
  int? _postponed;

  /// Whether this build takes part in updates at all.
  bool get active => build > 0;
  bool get blocking => status == UpdateStatus.mandatory;
  bool get offerOptional => status == UpdateStatus.optional && offer != null && offer!.build != _postponed;

  /// The soonest time an announced mandatory release starts to bind this build; only while the update is optional.
  DateTime? get mandatoryFrom => status == UpdateStatus.optional ? _mandatoryFrom : null;

  /// Something covers the app: rechecked every time the app comes back.
  bool get holding => blocking || maintenance != null;
  bool get showMaintenance => maintenance != null && !blocking;

  Future<void> check() async {
    if (checking || (!active && !holding)) return;
    checking = true;
    notifyListeners();
    try {
      final found = await source.fetch(build);
      failed = found == null;
      if (found != null) _apply(found);
    } on Exception {
      failed = true;
    } finally {
      checking = false;
      lastChecked = DateTime.now();
      notifyListeners();
    }
  }

  void _apply(UpdatePolicy policy) {
    maintenance = policy.maintenance;
    if (maintenance == null) maintenanceRetried = false;
    if (!active) return;
    final found = policy.latest;
    // A policy that points nowhere the app may open leaves nothing to install, so it blocks nobody.
    if (policy.state == UpdateState.current || found == null) {
      status = UpdateStatus.current;
      offer = null;
      _mandatoryFrom = null;
    } else {
      status = policy.state == UpdateState.mandatory ? UpdateStatus.mandatory : UpdateStatus.optional;
      offer = found;
      _mandatoryFrom = policy.mandatoryFrom;
    }
    reason = policy.reason;
    downloader?.show(offer, build);
  }

  /// The server answered 426 to a request of this build. [policy] is its body; without a usable link the screen
  /// still blocks (the server refuses everything anyway) but has nothing to open.
  void refuse(UpdatePolicy? policy) {
    if (!active) return;
    status = UpdateStatus.mandatory;
    offer = policy?.latest;
    reason = policy?.reason;
    _mandatoryFrom = null;
    failed = false;
    downloader?.show(offer, build);
    notifyListeners();
  }

  /// The server answered 503 MAINTENANCE.
  void startMaintenance(MaintenanceNotice notice) {
    if (maintenance == null) maintenanceRetried = false;
    maintenance = notice;
    notifyListeners();
  }

  /// Asks again; the window clears only when the server says it is over.
  Future<void> retryMaintenance() async {
    await check();
    if (maintenance != null && !failed) {
      maintenanceRetried = true;
      notifyListeners();
    }
  }

  void postpone() {
    _postponed = offer?.build;
    final download = downloader;
    if (download != null) {
      // Nothing may pop up over the doctor's work once the card is put away.
      download.autoInstall = false;
      _hiddenWhileBusy = download.busy;
    }
    notifyListeners();
  }

  /// Whether «تحديث» downloads inside the app.
  bool get inApp => downloader != null && offer != null && ApkDownloader.supports(offer!);

  /// Starts, continues or installs the in-app download; without one, opens the link.
  Future<bool> install() {
    if (!inApp) return openInBrowser();
    _postponed = null;
    _hiddenWhileBusy = false;
    downloader!
      ..autoInstall = true
      ..start();
    notifyListeners();
    return Future.value(true);
  }

  /// Opens the APK link in the browser, which downloads it; Android then asks before installing.
  Future<bool> openInBrowser() => offer == null ? Future.value(false) : _open(offer!.apkUrl);

  /// The app is on screen again: a waiting download tries at once.
  void resumed() => downloader?.resumed();

  void _downloadChanged() {
    if (!_hiddenWhileBusy || downloader!.stage != DownloadStage.ready) return;
    _hiddenWhileBusy = false;
    _postponed = null;
    notifyListeners();
  }
}

/// Gives screens the service without passing it through every constructor.
class UpdateScope extends InheritedNotifier<UpdateService> {
  const UpdateScope({super.key, required UpdateService service, required super.child}) : super(notifier: service);

  static UpdateService? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateScope>()?.notifier;

  /// Without listening, for callbacks.
  static UpdateService? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<UpdateScope>()?.notifier;
}

/// Checks on start and when the app returns after a few hours, blocks a mandatory update, offers an optional one on a
/// card the doctor can postpone, and covers the app while the server is in maintenance.
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.service, required this.child});

  /// Null turns the gate off (the demo and most tests).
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
    service.resumed();
    final last = service.lastChecked;
    // A mandatory update or a maintenance window is checked on every return, so a fix lifts it at once.
    if (last == null || service.holding || DateTime.now().difference(last) > UpdateGate.recheckAfter) {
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
        if (service.showMaintenance) Positioned.fill(child: _MaintenanceScreen(service: service)),
        if (service.blocking) Positioned.fill(child: _RequiredScreen(service: service)),
      ]);
    }));
  }
}

/// «الثلاثاء 15/12/2026» and «3:30 مساءً», in the phone's own time zone.
String _when(BuildContext context, DateTime moment) {
  final local = moment.toLocal();
  return '${fullDate(local)} ${clockText(context, TimeOfDay.fromDateTime(local))}';
}

String _megabytes(int bytes) => (bytes / (1024 * 1024)).clamp(0.1, double.infinity).toStringAsFixed(1);

class _OptionalCard extends StatelessWidget {
  const _OptionalCard({required this.service});
  final UpdateService service;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final offer = service.offer!;
    final from = service.mandatoryFrom;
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
                Text(strings.updateOptionalTitle(offer.versionName),
                    style: TextStyle(fontWeight: FontWeight.w700, color: g.ink, fontSize: 16)),
                if (offer.notesAr != null) Text(offer.notesAr!, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: g.ink2, fontSize: 13.5)),
                if (offer.sizeBytes != null) Text(strings.updateSize(_megabytes(offer.sizeBytes!)),
                    style: TextStyle(color: g.ink3, fontSize: 13)),
              ])),
            ]),
            if (from != null) Padding(padding: const EdgeInsets.only(top: 10),
                child: Notice(strings.updateMandatoryFrom(fullDate(from.toLocal()),
                    clockText(context, TimeOfDay.fromDateTime(from.toLocal()))))),
            if (service.inApp)
              ListenableBuilder(listenable: service.downloader!, builder: (context, _) => _CardDownload(service: service))
            else ...[
              const SizedBox(height: 12),
              _Pair(
                PillButton(strings.updateLater, height: 44, onTap: service.postpone),
                PillButton(strings.updateButton, height: 44, filled: true, onTap: service.install),
              ),
            ],
          ]),
        ),
      ),
    ));
  }
}

class _Pair extends StatelessWidget {
  const _Pair(this.first, this.second);

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) =>
      Row(children: [Expanded(child: first), const SizedBox(width: 10), Expanded(child: second)]);
}

/// The optional card's part of the in-app download: where it stands, and what can be done now.
class _CardDownload extends StatelessWidget {
  const _CardDownload({required this.service});
  final UpdateService service;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final download = service.downloader!;
    Widget quiet(String label) => PillButton(label, height: 44, onTap: service.postpone);
    Widget primary(String label) => PillButton(label, height: 44, filled: true, onTap: service.install);
    final buttons = switch (download.stage) {
      DownloadStage.idle => _Pair(quiet(strings.updateLater), primary(strings.updateButton)),
      DownloadStage.downloading || DownloadStage.verifying => _Pair(quiet(strings.updateHide),
          PillButton(strings.cancel, height: 44, onTap: download.cancel)),
      DownloadStage.waiting => _Pair(quiet(strings.updateHide), primary(strings.updateRetryNow)),
      DownloadStage.ready => _Pair(quiet(strings.updateLater), primary(strings.updateInstall)),
      DownloadStage.failed => _Pair(quiet(strings.updateLater), primary(strings.updateRetryNow)),
    };
    final stopped = download.stage == DownloadStage.waiting || download.stage == DownloadStage.failed
        || download.stage == DownloadStage.ready;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _DownloadStatus(download: download),
      const SizedBox(height: 12),
      buttons,
      if (stopped) Wrap(alignment: WrapAlignment.center, children: [
        if (download.stage == DownloadStage.waiting)
          TextButton(onPressed: download.cancel, child: Text(strings.updateStop)),
        TextButton(onPressed: service.openInBrowser, child: Text(strings.updateFromBrowser)),
      ]),
    ]);
  }
}

String _downloaded(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

/// The progress bar and the sentence about it, on the card and on the blocking screen.
class _DownloadStatus extends StatelessWidget {
  const _DownloadStatus({required this.download});
  final ApkDownloader download;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final total = download.total;
    final received = download.received;
    final stage = download.stage;
    final small = TextStyle(color: g.ink3, fontSize: 13);

    if (stage == DownloadStage.idle) {
      if (received == 0 || total == null) return const SizedBox.shrink();
      return Padding(padding: const EdgeInsets.only(top: 10),
          child: Text(strings.updateResumeNote(_downloaded(received), _downloaded(total)),
              textAlign: TextAlign.center, style: small));
    }

    final bar = stage == DownloadStage.downloading || stage == DownloadStage.waiting;
    final note = switch ((stage, download.problem)) {
      (DownloadStage.verifying, _) => strings.updateVerifying,
      (DownloadStage.waiting, DownloadProblem.server) => strings.updateWaitingServer,
      (DownloadStage.waiting, _) => strings.updateWaitingConnection,
      (DownloadStage.failed, DownloadProblem.storage) => strings.updateStorageFailed,
      (DownloadStage.failed, DownloadProblem.mismatch) => strings.updateMismatch,
      (DownloadStage.failed, _) => strings.updateServerFailed,
      (DownloadStage.ready, DownloadProblem.install) => strings.updateInstallFailed,
      (DownloadStage.ready, _) => download.needsPermission ? strings.updateAllowInstall : strings.updateReady,
      _ => null,
    };
    return Padding(padding: const EdgeInsets.only(top: 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (bar && total != null && total > 0) ...[
        LinearProgressIndicator(value: (received / total).clamp(0.0, 1.0), minHeight: 8,
            borderRadius: BorderRadius.circular(4)),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: Text(strings.updateProgress(_downloaded(received), _downloaded(total)), style: small)),
          // Left to right, so the percent sign stays after the number.
          Text('${received * 100 ~/ total}%', textDirection: TextDirection.ltr, style: small),
        ]),
      ],
      if (note != null) Padding(padding: const EdgeInsets.only(top: 6),
          child: Notice(note, error: stage == DownloadStage.failed || download.problem == DownloadProblem.install)),
    ]));
  }
}

/// The blocking screen's part of the in-app download. The browser stays one tap away whatever happens.
class _RequiredDownload extends StatelessWidget {
  const _RequiredDownload({required this.service});
  final UpdateService service;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final download = service.downloader!;
    Widget primary(String label) => PillButton(label, filled: true, onTap: service.install);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _DownloadStatus(download: download),
      const SizedBox(height: 12),
      switch (download.stage) {
        DownloadStage.idle => primary(strings.updateNowButton),
        DownloadStage.downloading || DownloadStage.verifying => PillButton(strings.updateStop, onTap: download.cancel),
        DownloadStage.waiting || DownloadStage.failed => primary(strings.updateRetryNow),
        DownloadStage.ready => primary(strings.updateInstall),
      },
      if (download.stage == DownloadStage.idle) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(strings.updateInAppHint, textAlign: TextAlign.center,
              style: TextStyle(color: g.ink3, fontSize: 13))),
      if (download.stage == DownloadStage.waiting)
        TextButton(onPressed: download.cancel, child: Text(strings.updateStop)),
      TextButton(onPressed: service.openInBrowser, child: Text(strings.updateFromBrowser)),
      const SizedBox(height: 6),
    ]);
  }
}

/// A full-height page over the app: an icon, a title, a text, and the buttons below.
class _CoverScreen extends StatelessWidget {
  const _CoverScreen({required this.icon, required this.title, required this.body, required this.children});

  final IconData icon;
  final String title;
  final String body;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Material(
      // Opaque: this screen covers the whole app.
      color: g.background,
      child: SafeArea(child: Center(child: SingleChildScrollView(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: IconBubble(icon, size: 84)),
          const SizedBox(height: 20),
          Semantics(header: true, child: Text(title, textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: g.ink))),
          const SizedBox(height: 8),
          Text(body, textAlign: TextAlign.center,
              style: TextStyle(color: g.ink2, fontSize: 15.5, height: 1.5, fontWeight: FontWeight.w400)),
          const SizedBox(height: 24),
          ...children,
        ])),
      )))),
    );
  }
}

class _RequiredScreen extends StatelessWidget {
  const _RequiredScreen({required this.service});
  final UpdateService service;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final offer = service.offer;
    return _CoverScreen(
      icon: Icons.system_update_alt_rounded,
      title: strings.updateRequiredTitle,
      body: offer == null ? strings.updateRequiredNoLink : strings.updateRequiredBody(offer.versionName),
      children: [
        if (offer?.notesAr case final notes?) Padding(padding: const EdgeInsets.only(bottom: 14),
            child: Text(notes, textAlign: TextAlign.center, style: TextStyle(color: g.ink2, fontSize: 14.5))),
        if (offer?.sizeBytes case final size?) Padding(padding: const EdgeInsets.only(bottom: 14),
            child: Text(strings.updateSize(_megabytes(size)), textAlign: TextAlign.center,
                style: TextStyle(color: g.ink3, fontSize: 13.5))),
        if (service.inApp)
          ListenableBuilder(listenable: service.downloader!,
              builder: (context, _) => _RequiredDownload(service: service))
        else if (offer != null) ...[
          PillButton(strings.updateNowButton, filled: true, onTap: service.install),
          Padding(padding: const EdgeInsets.only(top: 8, bottom: 10), child: Text(strings.updateDownloadHint,
              textAlign: TextAlign.center, style: TextStyle(color: g.ink3, fontSize: 13))),
        ],
        PillButton(service.checking ? strings.updateCheckingShort : strings.updateRecheck,
            onTap: service.checking ? null : service.check),
        if (service.failed && !service.checking) Padding(padding: const EdgeInsets.only(top: 10),
            child: Text(strings.updateCheckFailed, textAlign: TextAlign.center,
                style: TextStyle(color: g.ink3, fontSize: 13))),
      ],
    );
  }
}

class _MaintenanceScreen extends StatelessWidget {
  const _MaintenanceScreen({required this.service});
  final UpdateService service;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final notice = service.maintenance!;
    final until = notice.until;
    return _CoverScreen(
      icon: Icons.build_circle_rounded,
      title: strings.maintenanceTitle,
      body: notice.message ?? strings.maintenanceBody,
      children: [
        if (until != null) Padding(padding: const EdgeInsets.only(bottom: 16),
            child: Text(strings.maintenanceUntil(_when(context, until)), textAlign: TextAlign.center,
                style: TextStyle(color: g.ink2, fontSize: 14.5))),
        PillButton(service.checking ? strings.updateCheckingShort : strings.retry, filled: true,
            onTap: service.checking ? null : service.retryMaintenance),
        if (!service.checking && (service.failed || service.maintenanceRetried)) Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(service.failed ? strings.updateCheckFailed : strings.maintenanceStill,
                textAlign: TextAlign.center, style: TextStyle(color: g.ink3, fontSize: 13))),
      ],
    );
  }
}
