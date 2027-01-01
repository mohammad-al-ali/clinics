import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'assistant/assistant_client.dart';
import 'assistant/assistant_controller.dart';
import 'beta.dart';
import 'brand_mark.dart';
import 'clinic.dart' show normalizePhone, pinProblem;
import 'dial_codes.dart';
import 'dial_picker.dart';
import 'floating.dart';
import 'kit.dart';
import 'legal.dart';
import 'l10n/strings.dart';
import 'pickers.dart';
import 'pin_suggestion.dart';
import 'theme.dart';
import 'update.dart';
import 'notices.dart';
import 'device_lock.dart';
import 'local/local_copy.dart';
import 'local/phone_copy.dart';
import 'local/synced_store.dart';
import 'local/unlock_pages.dart';
import 'main.dart' show clinicDataRevision;

class SessionGate extends StatefulWidget {
  const SessionGate({super.key, required this.builder, this.api, this.lock});

  /// When this device asks for the code again (D106). Null in most tests: the code at every opening.
  final DeviceLock? lock;

  /// Replaced in tests; the app makes its own.
  final ClinicApi? api;
  final Widget Function(ApiClinicStore store, VoidCallback signOut) builder;
  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> with WidgetsBindingObserver {
  late final ClinicApi api;
  ApiClinicStore? store;
  bool loading = true;
  String? error;

  /// The last session ended by itself, so the sign-in screen says why it is back.
  bool expired = false;

  /// What the server said of the clinic's licence at the last check (D81).
  ClinicLicense license = const ClinicLicense('', null);
  String? supportWhatsapp;

  /// The user chose to read the records of a clinic that may no longer write.
  bool browsing = false;

  /// The phone's own copy of the clinic (OFFLINE_SYNC.md), or null where none is kept.
  PhoneCopy? get phone => widget.lock?.phone;

  /// The copy is closed and waits for the fingerprint or the PIN.
  bool locked = false;

  /// The server ended the session, so only the PIN opens it.
  bool pinOnly = false;

  /// The person chose to sign in with another account; the copy stays until one does.
  bool otherAccount = false;

  /// Too long without the server for someone who is not alone in the clinic.
  bool overdue = false;

  /// The first sign-in on this phone: the fingerprint is offered once.
  bool settingUp = false;
  String? notice;

  /// Typed while the server could not be reached; signs in when it can. In memory only.
  String? _pin;

  /// A new PIN the server took, while the copy with unsent changes still opens with the old one.
  String? _newPin;
  StreamSubscription<bool>? _network;
  Timer? _saved;
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    api = (widget.api ?? ClinicApi())
      ..onExpired = expire
      ..onLicense = licenseRefused
      ..onUpgrade = upgradeRequired
      ..onMaintenance = maintenanceStarted;
    final lock = widget.lock;
    if (lock != null) {
      WidgetsBinding.instance.addObserver(this);
      GestureBinding.instance.pointerRouter.addGlobalRoute(_touched);
      idleCheck = Timer.periodic(const Duration(seconds: 30), (_) => _tick());
      _network = lock.phone?.changed?.listen(_networkChanged);
      if (lock.phone != null) clinicDataRevision.addListener(_dataSaved);
      lock.onChoose = (minutes) async { if (store != null) await _apply(minutes); };
    }
    _start();
  }

  /// Whether an update or a maintenance screen covered the app at the last build.
  bool _covered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = UpdateScope.maybeOf(context)?.holding ?? false;
    // The first screen failed while something covered the app and the cover is gone: ask again, once.
    if (_covered && !covered && error != null && !loading) scheduleMicrotask(() { if (mounted) restore(); });
    _covered = covered;
  }

  /// The server refused a request because this build must update (426): the update screen takes over.
  void upgradeRequired(UpdatePolicy? policy) {
    if (mounted) UpdateScope.read(context)?.refuse(policy);
  }

  /// The server is in maintenance (503): a calm screen takes over until a retry finds it over.
  void maintenanceStarted(MaintenanceNotice notice) {
    if (mounted) UpdateScope.read(context)?.startMaintenance(notice);
  }

  void expire({bool signedOut = false}) {
    if (!mounted) return;
    AssistantHost.maybeOf(context)?.detach();
    api.resumable = false;
    clinicHasPlan.value = widget.lock?.hasPlan ?? false;
    Navigator.of(context).popUntil((route) => route.isFirst);
    final ended = (expired || store != null || (phone?.isOpen ?? false)) && !signedOut;
    _close();
    if (phone case final phone? when phone.isOpen && !signedOut) {
      unawaited(phone.lock());
      locked = pinOnly = true;
      notice = context.strings.sessionNeedsPin;
    }
    // Several requests can fail together when a session ends; the later ones keep the reason.
    setState(() { expired = ended; store = null; loading = overdue = settingUp = false; error = null; });
  }

  /// The server refused a request for the licence, so what this screen knew is out of date: ask again and
  /// show the activation screen. A clinic the user is knowingly only reading keeps its place.
  void licenseRefused(String code) {
    if (!mounted || loading || store == null) return;
    if (code == 'LICENSE_READ_ONLY' && browsing) return;
    AssistantHost.maybeOf(context)?.detach();
    Navigator.of(context).popUntil((route) => route.isFirst);
    restore();
  }

  /// The microphone appears only if the server reports the assistant as enabled.
  void _attachAssistant() {
    final signedIn = store;
    if (signedIn != null) unawaited(AssistantHost.maybeOf(context)?.attach(ApiAssistantClient(api), signedIn));
  }

  /// What the signed-in account still has to accept.
  LegalDocuments pendingLegal = LegalDocuments.none;

  static const _noServer = ApiFailure('NETWORK', '', uncertain: true);

  Future<bool> _connected() async => await phone?.network?.call() ?? true;

  /// Asks the server who is signed in, after signing in with a PIN typed while there was no connection.
  Future<(Map<String, dynamic>, LegalDocuments)> _ask() async {
    if ((_pin, phone?.owner) case (final pin?, final owner?)) {
      try {
        await api.login(owner.identifier, pin);
      } on ApiFailure catch (failure) {
        if (failure.code == 'INVALID_CREDENTIALS') await _refused();
        rethrow;
      }
      _pin = null;
      await _remember();
    }
    final clinic = await api.current();
    return (clinic, await api.pendingLegal());
  }

  /// The PIN opens the copy and the server refuses it: it was changed, or the account was stopped. The copy goes.
  Future<void> _refused() async {
    _pin = null;
    if ((phone?.unsent ?? 0) > 0) return _keep(context.strings.unsentKept);
    await phone?.wipe();
    if (!mounted) return;
    final reason = context.strings.pinChangedElsewhere;
    expire(signedOut: true);
    setState(() { locked = otherAccount = false; notice = reason; });
  }

  Future<void> restore() async {
    setState(() { loading = true; error = null; overdue = false; });
    var copy = phone?.copy;
    final usable = copy != null && copy.ready && copy.me != null;
    try {
      if (usable && !await _connected()) throw _noServer;
      final asked = _ask();
      final (clinic, pending) = await (usable
          ? asked.timeout(const Duration(seconds: 8), onTimeout: () => throw _noServer) : asked);
      if (copy != null && copy.me != null && !copy.belongsTo(clinic)) {
        if (phone!.unsent > 0) {
          await _turnAway();
          return;
        }
        await phone!.wipe();
        copy = null;
      }
      await _enter(clinic, pending, copy);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      if (failure.uncertain && copy != null && usable && phone?.copy == copy) {
        if (copy.overdue) {
          setState(() { loading = false; overdue = true; });
        } else {
          await _enter(copy.me!, LegalDocuments.none, copy, offline: true);
        }
        return;
      }
      setState(() {
        loading = false;
        // An ended session and a refused PIN have a screen of their own.
        error = const {'AUTHENTICATION_REQUIRED', 'HTTP_401', 'INVALID_CREDENTIALS'}.contains(failure.code) ? null
            : failure.message.isEmpty ? context.strings.apiNoConnection : failure.message;
      });
    }
  }

  Future<void> _enter(Map<String, dynamic> clinic, LegalDocuments pending, LocalCopy? copy, {bool offline = false}) async {
    if (!mounted) return;
    final found = ClinicLicense.of(clinic);
    clinicHasPlan.value = found.status == 'ACTIVE';
    await widget.lock?.signedIn(hasPlan: clinicHasPlan.value);
    // Locked while the answer was on its way.
    if (!mounted || copy != null && phone?.copy != copy) return;
    _close();
    final signedIn = (copy == null ? ApiClinicStore(api, clinic)
        : SyncedClinicStore(api, clinic, copy, offline: offline, reconnect: offline ? _reconnect : null,
            onPinChanged: phone?.changePin))
      ..trialEndsAt = found.trialEndsAt;
    if (signedIn case final SyncedClinicStore synced) synced.onSynced = _refresh;
    setState(() {
      store = signedIn; loading = false; expired = false; browsing = false;
      locked = pinOnly = otherAccount = false;
      notice = null;
      pendingLegal = pending;
      license = found;
      supportWhatsapp = clinic['supportWhatsapp'] as String?;
    });
    if (offline) return;
    if (!license.needsActivation) _attachAssistant();
    // Nothing is copied before the person accepted the terms and the clinic may use the app.
    if (pending.isEmpty && !license.needsActivation) unawaited(_sync());
  }

  /// The store of a session that ended no longer speaks for the screens.
  void _close() {
    if (store case final SyncedClinicStore open) open.close();
  }

  /// The first answer of the server after the app was opened without it.
  Future<void> _reconnect() async {
    final open = store;
    final (clinic, pending) = await _ask();
    if (!mounted || store != open || open is! SyncedClinicStore) throw const ApiFailure('SESSION_CHANGED', '');
    final now = ClinicLicense.of(clinic);
    Set<String> keys(Map<String, dynamic> from) => {for (final key in from['permissions'] as List? ?? const []) key as String};
    final before = keys(open.clinic), after = keys(clinic);
    if (!pending.isEmpty || now.needsActivation != license.needsActivation || clinic['role'] != open.clinic['role']
        || !open.copy.belongsTo(clinic) || before.length != after.length || !before.containsAll(after)) {
      // What this person may do changed meanwhile, so the app starts again with it.
      Navigator.of(context).popUntil((route) => route.isFirst);
      unawaited(restore());
      throw const ApiFailure('SESSION_CHANGED', '');
    }
    _attachAssistant();
  }

  bool _refreshing = false;

  Future<void> _sync() async {
    final open = store;
    if (open is! SyncedClinicStore || !await open.sync() || !mounted || store != open) return;
    // Back from the copy: the screens read the server again.
    _refresh();
  }

  void _refresh() {
    _refreshing = true;
    clinicDataRevision.value++;
    _refreshing = false;
  }

  /// Closes the copy and asks for the PIN again, keeping what only this phone has.
  Future<void> _keep(String reason) async {
    _close();
    await phone?.lock();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() { store = null; loading = false; locked = pinOnly = true; otherAccount = settingUp = false; notice = reason; });
  }

  /// Another account may not take the place of changes that were never sent.
  Future<void> _turnAway() async {
    final reason = context.strings.otherAccountUnsent;
    try {
      await api.logout();
    } on ApiFailure {
      // The session ends by itself.
    }
    await _keep(reason);
  }

  void _networkChanged(bool connected) {
    if (store case final SyncedClinicStore open) connected ? unawaited(_sync()) : open.networkLost();
  }

  void _dataSaved() {
    if (_refreshing || store is! SyncedClinicStore) return;
    _saved?.cancel();
    _saved = Timer(const Duration(seconds: 2), () { if (mounted) unawaited(_sync()); });
  }

  void _tick() {
    unawaited(_lockIfLapsed());
    // Every five minutes while open, and every half minute while looking for the server.
    if (store case final SyncedClinicStore open when open.offline || ++_ticks % 10 == 0) unawaited(_sync());
  }

  Timer? idleCheck;

  void _touched(PointerEvent event) {
    if (event is PointerDownEvent && store != null) _lockIfLapsed(then: widget.lock!.touch);
  }

  
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lock = widget.lock;
    if (lock == null) return;
    if (state == AppLifecycleState.resumed) {
      unawaited(_lockIfLapsed(then: () => unawaited(_sync())));
    } else if (state == AppLifecycleState.paused && store != null) {
      // Android may close the app from here on, so the time without a code starts now.
      unawaited(phone?.hold(lock.minutes));
    }
  }

  /// Left longer than this device allows: the session ends and only the code is asked.
  Future<void> _lockIfLapsed({VoidCallback? then}) async {
    if (store == null) return;
    if (!widget.lock!.lapsed) {
      then?.call();
      return;
    }
    if (phone case final phone? when phone.isOpen) {
      // The copy is what is locked. The session stays, for the fingerprint to come back to.
      AssistantHost.maybeOf(context)?.detach();
      Navigator.of(context).popUntil((route) => route.isFirst);
      _close();
      unawaited(phone.lock());
      setState(() { store = null; locked = true; pinOnly = settingUp = false; notice = null; });
      return;
    }
    try {
      await api.logout();
    } on ApiFailure {
      // Offline: the screen still locks, and the time it was left stays as it is.
    }
    expire();
  }

  /// The first opening: a device left too long forgets its session before asking for one.
  Future<void> _start() async {
    final lock = widget.lock;
    if (lock != null) {
      await lock.load();
      clinicHasPlan.value = lock.hasPlan;
      api.resumable = lock.minutes > 0;
      final phone = lock.phone;
      await phone?.load();
      if (phone != null && phone.exists) {
        api.resumable = lock.minutes > 0 || phone.biometric;
        final open = lock.minutes > 0 && !lock.lapsed && await phone.openHeld();
        if (!mounted) return;
        if (open) return await restore();
        if (phone.exists) return setState(() { locked = true; loading = false; });
      }
      if (lock.lapsed) {
        try {
          await api.logout();
        } on ApiFailure {
          // Offline: the sign-in screen is shown all the same.
        }
        if (mounted) setState(() => loading = false);
        return;
      }
    }
    if (mounted) await restore();
  }

  /// After the code was typed: the device is remembered, if it is to be, and the phone gets its own copy.
  Future<void> _signedIn(String identifier, String pin) async {
    final lock = widget.lock;
    if (lock != null) {
      lock.touch();
      if (!await _keepCopy(identifier, pin)) return;
      await _remember();
    }
    await restore();
  }

  static String _account(String identifier) =>
      normalizePhone(identifier) ?? identifier.trim().toLowerCase();

  /// False when the sign-in has to stop here.
  Future<bool> _keepCopy(String identifier, String pin) async {
    final phone = this.phone;
    if (phone == null || !phone.supported) return true;
    final Map<String, dynamic> clinic;
    try {
      clinic = await api.current();
    } on ApiFailure {
      // restore() shows what is wrong; the copy is made at the next sign-in.
      return true;
    }
    try {
      if (phone.exists) await phone.open(pin, trusted: true);
      if (phone.copy?.belongsTo(clinic) ?? false) return true;
    } on VaultRefusal {
      // Made with another PIN, by another account for example.
    }
    if (phone.exists && phone.unsent > 0 && mounted) {
      if (_account(identifier) == _account(phone.owner?.identifier ?? '')) {
        _newPin = pin;
        await _keep(context.strings.oldPinNeeded);
      } else {
        await _turnAway();
      }
      return false;
    }
    try {
      await phone.create(pin, (identifier: identifier, name: clinic['accountName'] as String? ?? clinic['name'] as String,
          clinic: clinic['name'] as String));
      settingUp = phone.canBiometric;
    } on Object {
      // Without a copy the app works as before, with the server.
    }
    return true;
  }

  /// With the fingerprint on, the copy does the locking and the session waits behind it.
  Future<void> _remember() async {
    final lock = widget.lock;
    if (lock != null && (lock.minutes > 0 || (phone?.biometric ?? false))) await _apply(lock.minutes);
  }

  Future<void> _apply(int minutes) async {
    final kept = (phone?.biometric ?? false) ? 43200 : minutes;
    try {
      kept > 0 ? await api.remember(kept) : await api.forget();
    } on ApiFailure {
      // The code is asked sooner than chosen, never later.
    }
  }

  // Opening the copy.

  /// Null when it opened, or when the sign-in screen took over with its own notice.
  Future<String?> _unlockWithPin(String pin) async {
    final strings = context.strings;
    final phone = this.phone!;
    final owner = phone.owner!;
    if (await _connected()) {
      try {
        await api.login(owner.identifier, pin).timeout(const Duration(seconds: 8), onTimeout: () => throw _noServer);
        try {
          await phone.open(pin, trusted: true);
        } on VaultRefusal {
          if (phone.unsent > 0) {
            _newPin = pin;
            return strings.oldPinNeeded;
          }
          // The PIN was changed on another device, so the copy starts again under the new one.
          try {
            await phone.create(pin, owner);
            settingUp = phone.canBiometric;
          } on Object {
            // Without a copy the app works with the server.
          }
        }
        widget.lock!.touch();
        await _remember();
        if (mounted) await restore();
        return null;
      } on ApiFailure catch (failure) {
        if (!failure.uncertain) {
          if (failure.code != 'INVALID_CREDENTIALS') return failure.message;
          final wrong = await _openCopy(pin, strings);
          if (wrong != null || !phone.isOpen) return wrong;
          if (_newPin case final next?) {
            // The old PIN opened the copy; the new one takes its place.
            try {
              await api.login(owner.identifier, next);
              await phone.changePin(next);
              _newPin = null;
              await _remember();
              if (mounted) await restore();
              return null;
            } on ApiFailure catch (again) {
              return again.message;
            }
          }
          await _refused();
          return null;
        }
      }
    }
    final wrong = await _openCopy(pin, strings);
    if (wrong != null || !phone.isOpen) return wrong;
    _pin = pin;
    widget.lock!.touch();
    if (mounted) await restore();
    return null;
  }

  Future<String?> _openCopy(String pin, Strings strings) async {
    try {
      await phone!.open(pin);
      return null;
    } on VaultRefusal catch (refusal) {
      final wait = refusal.wait;
      final words = wait <= 0 ? null : wait < 60 ? strings.waitSeconds(wait) : strings.waitMinutes((wait / 60).ceil());
      if (refusal.code == 'wrong' || refusal.code == 'wait') {
        return words == null ? strings.pinWrong : strings.pinWrongWait(words);
      }
      if (phone!.exists) return strings.apiRequestFailed;
      if (mounted) setState(() {
        locked = false;
        notice = refusal.code == 'wiped' ? strings.phoneCopyErased : strings.phoneCopyGone;
      });
      return null;
    }
  }

  Future<String?> _unlockWithBiometric() async {
    final strings = context.strings;
    try {
      await phone!.openWithBiometric(title: strings.fingerprintPrompt, cancel: strings.enterWithPin);
    } on VaultRefusal catch (refusal) {
      if (!phone!.exists && mounted) setState(() { locked = false; notice = strings.phoneCopyGone; });
      return biometricProblem(strings, refusal);
    }
    api.resumable = true;
    widget.lock!.touch();
    if (mounted) await restore();
    return null;
  }

  Future<void> logout() async {
    if (store case final SyncedClinicStore open) {
      await open.sync();
      if (!mounted) return;
      if (open.copy.changes.value.isNotEmpty) {
        Notices.of(context).showSnackBar(SnackBar(content: Text(context.strings.signOutUnsent)));
        return;
      }
    }
    try {
      await api.logout();
      if (phone?.exists ?? false) await phone!.wipe();
      _pin = null;
      expire(signedOut: true);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      Notices.of(context).showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    idleCheck?.cancel();
    _saved?.cancel();
    unawaited(_network?.cancel());
    clinicDataRevision.removeListener(_dataSaved);
    _close();
    if (widget.lock != null) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_touched);
      widget.lock!.onChoose = null;
    }
    api.onExpired = null;
    api.onLicense = null;
    api.onUpgrade = null;
    api.onMaintenance = null;
    api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const _Connecting();
    if (store case final signedIn?) {
      // The current terms come before anything else of the app (D103).
      if (!pendingLegal.isEmpty) {
        return LegalAcceptance(documents: pendingLegal, onSignOut: logout, onAccept: () async {
          try {
            await api.acceptLegal(pendingLegal);
          } on ApiFailure catch (failure) {
            // A newer version was published meanwhile: show it.
            if (failure.code != 'LEGAL_VERSION_STALE') rethrow;
          }
          await restore();
        });
      }
      if (!license.needsActivation || browsing) {
        if (settingUp && phone?.copy != null) {
          return PhoneSetupPage(phone: phone!, name: signedIn.me.name, onDone: (on) {
            setState(() => settingUp = false);
            if (on) unawaited(widget.lock!.phoneChanged());
          });
        }
        return widget.builder(signedIn, logout);
      }
      return ActivationScreen(api: api, license: license, supportWhatsapp: supportWhatsapp,
          isDoctor: signedIn.me.isClinicDoctor, onActivated: restore, onSignOut: logout,
          onBrowse: license.readOnly ? () { setState(() => browsing = true); _attachAssistant(); } : null);
    }
    final owner = phone?.owner;
    if (overdue && owner != null) return ConnectPage(owner: owner, onRetry: restore, unsent: phone!.unsent);
    if (error case final message?) return _BrandPage(card: StateCard(icon: Icons.wifi_off_rounded,
        tone: GlassTone.warn, title: context.strings.connectionFailed, hint: message,
        action: context.strings.retry, onAction: restore));
    if (locked && !otherAccount && owner != null) {
      // Another reason is another page: it opens on the PIN and says why.
      return UnlockPage(key: ValueKey((pinOnly, notice)), phone: phone!, owner: owner, onPin: _unlockWithPin, onBiometric: _unlockWithBiometric,
          notice: notice, pinOnly: pinOnly, onForgot: () => showForgotPin(context),
          onOther: () => setState(() { otherAccount = true; notice = null; }));
    }
    return AuthForm(key: ValueKey(notice), api: api, lock: widget.lock, onLogin: _signedIn,
        notice: notice ?? (expired ? context.strings.sessionExpired : null),
        blank: otherAccount, backTo: locked && otherAccount ? owner?.name : null,
        onBack: () => setState(() => otherAccount = false));

  }
}

/// The app's mark on the brand colour.
class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Container(width: 76, height: 76,
      decoration: BoxDecoration(color: g.onBrand.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(26),
          border: Border.all(color: g.onBrand.withValues(alpha: 0.85), width: 2)),
      child: const Center(child: BrandMark(size: 52)));
  }
}

/// Shown while the saved session is checked.
class _Connecting extends StatelessWidget {
  const _Connecting();

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Scaffold(body: Container(
      decoration: BoxDecoration(gradient: g.fill), alignment: Alignment.center,
      child: Semantics(label: context.strings.connecting, child: Column(mainAxisSize: MainAxisSize.min, children: [
        const _Logo(),
        const SizedBox(height: 28),
        SizedBox.square(dimension: 28, child: CircularProgressIndicator(color: g.onBrand, strokeWidth: 3)),
      ])),
    ));
  }
}

/// The screens before sign-in: the app's mark on the brand header and one card that rises into it.
class _BrandPage extends StatelessWidget {
  const _BrandPage({required this.card, this.below = const []});

  final Widget card;
  final List<Widget> below;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return Scaffold(body: HeaderPage(
      maxWidth: 480,
      header: Padding(padding: const EdgeInsets.only(top: 28, bottom: 16), child: Column(children: [
        const _Logo(),
        const SizedBox(height: 10),
        Text(strings.appName, textAlign: TextAlign.center, style: TextStyle(color: g.onBrand, fontSize: 24,
            fontWeight: FontWeight.w700, height: 1.35)),
        Text(strings.appTagline, textAlign: TextAlign.center,
            style: TextStyle(color: g.onBrand.withValues(alpha: 0.88), fontSize: 14.5)),
      ])),
      overlap: card,
      children: [
        ...below,
      ],
    ));
  }
}

/// What the server says of the clinic's licence in `/api/auth/me` (D81). An answer without one needs nothing.
class ClinicLicense {
  const ClinicLicense(this.status, this.enforcement, [this.endsAt]);

  factory ClinicLicense.of(Map clinic) {
    final license = clinic['license'];
    return license is Map
        ? ClinicLicense(license['status'] as String? ?? '', license['enforcement'] as String?,
            DateTime.tryParse(license['endsAt'] as String? ?? ''))
        : const ClinicLicense('', null);
  }

  final String status;

  /// Null while the clinic may work; READ_ONLY or BLOCK otherwise.
  final String? enforcement;

  /// When the current period ends or ended; null without one, and from an older server.
  final DateTime? endsAt;

  /// The end of a running trial, which the app counts down to; null for every other licence.
  DateTime? get trialEndsAt => status == 'TRIAL' && enforcement == null ? endsAt : null;

  bool get needsActivation => enforcement != null;
  bool get readOnly => enforcement == 'READ_ONLY';

  /// The owner stopped the clinic, as against a period that ran out.
  bool get stopped => status == 'SUSPENDED' || status == 'REVOKED';
}

/// Shown instead of the app when the clinic needs activating (D81): why, the support number on WhatsApp, and for
/// the clinic's doctor the field for the code the owner gives him.
class ActivationScreen extends StatefulWidget {
  const ActivationScreen({super.key, required this.api, required this.license, required this.isDoctor,
    required this.onActivated, required this.onSignOut, this.supportWhatsapp, this.onBrowse, this.open});

  final ClinicApi api;
  final ClinicLicense license;
  final bool isDoctor;

  /// Absent from a server older than D81; the button is then left out.
  final String? supportWhatsapp;
  final Future<void> Function() onActivated;
  final VoidCallback onSignOut;

  /// Present when the clinic may still read its records.
  final VoidCallback? onBrowse;

  /// Opens a link outside the app; replaced in tests.
  final Future<bool> Function(Uri url)? open;

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final form = GlobalKey<FormState>();
  final code = TextEditingController();
  bool busy = false;
  String? problem;

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() { busy = true; problem = null; });
    try {
      await widget.api.activate(code.text);
      await widget.onActivated();
    } on ApiFailure catch (failure) {
      if (mounted) setState(() { busy = false; problem = failure.message; });
    }
  }

  Future<void> contact(String number) async {
    final failed = context.strings.cannotOpenApp;
    final url = Uri.parse('https://wa.me/${number.replaceAll(RegExp('[^0-9]'), '')}');
    final opened = await (widget.open ?? (url) => launchUrl(url, mode: LaunchMode.externalApplication))(url);
    if (!opened && mounted) Notices.of(context).showSnackBar(SnackBar(content: Text(failed)));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final number = widget.supportWhatsapp;
    return _BrandPage(
      card: Container(
        decoration: floating(g),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Form(key: form, child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.lock_clock_rounded, size: 40, color: g.brandStrong),
            const SizedBox(height: 10),
            Semantics(header: true, child: Text(strings.activationNeeded, textAlign: TextAlign.center,
                style: TextStyle(color: g.ink, fontSize: 20, fontWeight: FontWeight.w700))),
            const SizedBox(height: 8),
            Text('${widget.license.stopped ? strings.activationStopped : strings.activationExpired} '
                '${widget.isDoctor ? strings.activationContact : strings.activationStaff}',
                textAlign: TextAlign.center, style: TextStyle(color: g.ink2, fontSize: 15.5, height: 1.6)),
            if (number != null) ...[
              const SizedBox(height: 14),
              PillButton(strings.activationSupport, icon: Icons.chat_rounded, onTap: () => contact(number)),
              const SizedBox(height: 6),
              // A phone number reads left to right inside Arabic text.
              Text(number, textAlign: TextAlign.center, textDirection: TextDirection.ltr,
                  style: TextStyle(color: g.ink2, fontSize: 16, fontWeight: FontWeight.w600)),
            ],
            if (widget.isDoctor) ...[
              const SizedBox(height: 18),
              FieldBlock(label: strings.activationCode, child: Semantics(label: strings.activationCode,
                child: TextFormField(
                  key: const ValueKey('activation-code'), controller: code, enabled: !busy, maxLength: 40,
                  textDirection: TextDirection.ltr, textAlign: TextAlign.center, autocorrect: false,
                  enableSuggestions: false, textCapitalization: TextCapitalization.characters,
                  keyboardType: TextInputType.visiblePassword, textInputAction: TextInputAction.done,
                  inputFormatters: [TextInputFormatter.withFunction((old, value) =>
                      value.copyWith(text: foldArabic(value.text).toUpperCase()))],
                  onFieldSubmitted: (_) => submit(),
                  style: const TextStyle(fontSize: 19, letterSpacing: 1.5, fontWeight: FontWeight.w600),
                  decoration: const InputDecoration(counterText: '', hintText: 'XXXX-XXXX-XXXX'), // i18n-ignore: the code's shape
                  validator: (value) => value!.trim().isEmpty ? strings.activationCodeRequired : null,
                ))),
              if (problem case final text?) Padding(padding: const EdgeInsets.only(top: 12),
                  child: Notice(text, error: true)),
              const SizedBox(height: 14),
              PillButton(busy ? strings.activating : strings.activate, filled: true, onTap: busy ? null : submit),
            ],
          ],
        )),
      ),
      below: [
        if (widget.onBrowse case final browse?) ...[
          const SizedBox(height: 14),
          PillButton(strings.activationReadOnly, onTap: busy ? null : browse),
        ],
        const SizedBox(height: 6),
        TextButton(onPressed: busy ? null : widget.onSignOut, child: Text(strings.signOut)),
      ],
    );
  }
}

/// Sign-in and the doctor's registration, in one card.
void showForgotPin(BuildContext context) => unawaited(showDialog<void>(context: context, builder: (dialog) => AlertDialog(
  title: Text(dialog.strings.forgotPin),
  content: SizedBox(width: 360, child: SingleChildScrollView(child: Text(dialog.strings.forgotPinHelp))),
  actions: [FilledButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.strings.understood))],
)));

class AuthForm extends StatefulWidget {

  const AuthForm({super.key, required this.api, required this.onLogin, this.notice, this.lock,
    this.blank = false, this.backTo, this.onBack});
  final DeviceLock? lock;

  /// Another account signs in, so the last number is not offered.
  final bool blank;

  /// Whose copy waits behind this screen, and the way back to it.
  final String? backTo;
  final VoidCallback? onBack;
  final ClinicApi api;

  /// Called once the server accepted the phone or email and the PIN.
  final Future<void> Function(String identifier, String pin) onLogin;

  /// Why the sign-in screen is shown, such as an ended session.
  final String? notice;

  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  /// A new key for each of the two forms, so one does not open with the other's errors.
  GlobalKey<FormState> form = GlobalKey<FormState>();
  final identifier = TextEditingController();
  final password = TextEditingController();
  final clinic = TextEditingController();
  final name = TextEditingController();
  final confirm = TextEditingController();
  /// The country part of the phone, as in WhatsApp (D101). It also sets the clinic's time zone.
  DialCode dial = syriaDialCode;
  late bool byEmail = false;
  /// The support number of a closed registration, shown with its message.
  String? support;
  /// The documents a new doctor agrees to (D103); empty until loaded, or when none is published.
  LegalDocuments legal = LegalDocuments.none;
  bool agreed = false;
  bool registration = false;
  bool busy = false;
  bool show = false;
  /// The number is already there on a remembered device, so only the code is typed (D106).
  
  void initState() {
    super.initState();
    identifier.text = widget.blank ? '' : widget.lock?.identifier ?? '';
  }

  String get timezone => byEmail ? 'Asia/Damascus' : dial.zone;

  /// What the server is sent: the typed email, or the number behind its country code. A number typed with its
  /// own code is taken as it is.
  String get account {
    final text = identifier.text.trim();
    if (!registration || byEmail) return text;
    final digits = foldArabic(text).replaceAll(RegExp(r'[\s\-().]'), '');
    if (digits.startsWith('+') || digits.startsWith('00')) return digits;
    return '+${dial.code}${digits.startsWith('0') ? digits.substring(1) : digits}';
  }

  late String? message = widget.notice;
  bool failed = false;

  @override
  void dispose() {
    identifier.dispose();
    password.dispose();
    clinic.dispose();
    name.dispose();
    confirm.dispose();
    super.dispose();
  }

  /// Switches between the two forms. The phone or email stays, and the PIN does not.
  void _switch({String? notice}) => setState(() {
    registration = !registration;
    form = GlobalKey<FormState>();
    password.clear();
    confirm.clear();
    byEmail = registration && identifier.text.contains('@');
    agreed = false;
    if (registration) unawaited(_loadLegal());
    show = busy = failed = false;
    support = null;
    message = notice;
  });

  Future<void> _loadLegal() async {
    try {
      final found = await widget.api.legal();
      if (mounted) setState(() => legal = found);
    } on Exception {
      // The server asks again when the account is created.
    }
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    if (registration && !legal.isEmpty && !agreed) {
      setState(() { failed = true; message = context.strings.legalMustAgree; });
      return;
    }
    final created = context.strings.accountCreated;
    setState(() { busy = true; message = null; support = null; });
    try {
      if (registration) {
        final id = account;
        await widget.api.register(id, password.text, clinic.text, timezone, name: name.text,
            acceptedTerms: legal.terms?.version, acceptedPrivacy: legal.privacy?.version);
        // Straight in, so the code just chosen is not typed again (D100).
        try {
          await widget.api.login(id, password.text);
          await widget.lock?.keepIdentifier(id);
          final pin = password.text;
          password.clear();
          await widget.onLogin(id, pin);
        } on ApiFailure {
          identifier.text = id;
          if (mounted) _switch(notice: created);
        }
      } else {
        await widget.api.login(identifier.text, password.text);
        await widget.lock?.keepIdentifier(identifier.text.trim());
        final pin = password.text;
        password.clear();
        await widget.onLogin(identifier.text.trim(), pin);
      }
    } on ApiFailure catch (failure) {
      if (mounted) setState(() { busy = false; failed = true; message = failure.message; support = failure.supportWhatsapp; });
      // The documents were published or changed since the form opened.
      if (failure.code == 'LEGAL_ACCEPTANCE_REQUIRED' && mounted) {
        setState(() => agreed = false);
        unawaited(_loadLegal());
      }
    }
  }

  /// A suggested PIN goes into both fields once the doctor took it from the window that shows it.
  Future<void> _suggestPin() async {
    final pin = await askSuggestedPin(context,
        phoneDigits: foldArabic(account).replaceAll(RegExp('[^0-9]'), ''));
    if (pin != null && mounted) setState(() => password.text = confirm.text = pin);
  }

  Future<void> _chooseDial() async {
    final chosen = await askForDialCode(context, selected: dial);
    if (chosen != null && mounted) setState(() => dial = chosen);
  }

  Future<void> _askSupport(String number) async {
    final failedText = context.strings.cannotOpenApp;
    final opened = await launchUrl(Uri.parse('https://wa.me/${number.replaceAll(RegExp('[^0-9]'), '')}'),
        mode: LaunchMode.externalApplication);
    if (!opened && mounted) Notices.of(context).showSnackBar(SnackBar(content: Text(failedText)));
  }

  String? _identifierProblem(String? value) {
    final text = value!.trim();
    if (text.contains('@')) return null;
    return RegExp(r'[0-9٠-٩۰-۹]{9}').hasMatch(text.replaceAll(RegExp(r'[\s\-+().]'), '')) // i18n-ignore: digit matching
        ? null : context.strings.phoneOrEmailInvalid;
  }

  /// Sign-in accepts any stored secret, since accounts older than D61 keep a long password; a new account
  /// must choose an eight-digit PIN that is not easy to guess.
  String? _pinProblem(String? value) {
    if (value == null || value.isEmpty) return context.strings.pinRequired;
    if (!registration) return null;
    return pinProblem(value, foldArabic(account).replaceAll(RegExp('[^0-9]'), ''));
  }

  Widget _phoneField(Strings strings) => _field('auth-identifier', strings.phoneNumber, identifier,
      icon: Icons.call_rounded, maxLength: 20, hint: switch (dial.code) { '963' => '944 000 000', '964' => '770 000 0000', _ => null },
      latin: true, keyboard: TextInputType.phone, autofill: const [AutofillHints.telephoneNumber],
      validator: (value) => normalizePhone(account) == null ? strings.phoneNumberInvalid : null);

  Widget _field(String key, String label, TextEditingController controller, {required IconData icon,
    required FormFieldValidator<String> validator, int? maxLength, String? hint, String? helper, Widget? suffix,
    bool obscure = false, bool latin = false, TextInputType? keyboard, List<TextInputFormatter>? formatters,
    Iterable<String>? autofill, bool last = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: FieldBlock(label: label, child: Semantics(label: label, child: TextFormField(
        key: ValueKey(key), controller: controller, enabled: !busy, maxLength: maxLength, obscureText: obscure,
        keyboardType: keyboard, inputFormatters: formatters, autofillHints: autofill,
        textDirection: latin ? TextDirection.ltr : null, autocorrect: !latin, enableSuggestions: !latin,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        onFieldSubmitted: last ? (_) => submit() : null,
        style: const TextStyle(fontSize: 17),
        decoration: InputDecoration(counterText: '', hintText: hint,
            hintTextDirection: latin ? TextDirection.ltr : null, helperText: helper, helperMaxLines: 2,
            errorMaxLines: 2, prefixIcon: Icon(icon, color: context.glass.brandStrong), suffixIcon: suffix),
        validator: validator,
      ))),
    );

  Widget _card(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return Container(
      decoration: floating(g),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
      child: AutofillGroup(child: Form(key: form, child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const BetaWarning(padding: EdgeInsets.only(bottom: 14)),
          Semantics(header: true, child: Text(registration ? strings.createDoctorAccount : strings.signIn,
              style: TextStyle(color: g.ink, fontSize: 20, fontWeight: FontWeight.w700))),
          const SizedBox(height: 14),
          if (registration) ...[
            // Required (D63), so the staff list and the audit trail never show a phone number instead.
            _field('auth-name', strings.yourName, name, icon: Icons.person_rounded, maxLength: 80,
                autofill: const [AutofillHints.name],
                validator: (value) => value!.trim().isEmpty ? strings.yourNameRequired : null),
            _field('auth-clinic', strings.clinicName, clinic, icon: Icons.local_hospital_rounded, maxLength: 160,
                validator: (value) => value!.trim().isEmpty ? strings.clinicNameRequired : null),
          ],
          if (registration && !byEmail)
            // Left to right: the code, then the number, as the phone is read.
            Row(textDirection: TextDirection.ltr, crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 116, child: Padding(padding: const EdgeInsets.only(bottom: 14),
                child: FieldBlock(label: strings.dialCode, child: InkWell(
                  key: const ValueKey('auth-dial'), borderRadius: BorderRadius.circular(16),
                  onTap: busy ? null : _chooseDial,
                  child: InputDecorator(
                    decoration: const InputDecoration(suffixIcon: Icon(Icons.arrow_drop_down_rounded)),
                    child: Text('+${dial.code}', textDirection: TextDirection.ltr, maxLines: 1,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                )))),
              const SizedBox(width: 8),
              Expanded(child: _phoneField(strings)),
            ])
          else
            // One field for both identifiers (D60): the server reads an `@` as an email, else a phone.
            _field('auth-identifier', registration ? strings.emailAddress : strings.phoneOrEmail, identifier,
                icon: registration ? Icons.mail_rounded : Icons.call_rounded, maxLength: 254,
                hint: registration ? 'name@example.com' : '0944 000 000', latin: true,
                keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.username],
                validator: _identifierProblem),
          if (registration) Align(alignment: AlignmentDirectional.centerStart, child: TextButton(
              onPressed: busy ? null : () => setState(() { byEmail = !byEmail; identifier.clear(); }),
              child: Text(byEmail ? strings.usePhone : strings.useEmail))),
          _field('auth-pin', strings.pin, password, icon: Icons.lock_rounded, latin: true, obscure: !show,
              last: !registration,
              helper: registration ? strings.pinRules : null,
              keyboard: registration ? TextInputType.number : TextInputType.visiblePassword,
              formatters: registration
                  ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)] : null,
              autofill: [registration ? AutofillHints.newPassword : AutofillHints.password],
              suffix: IconButton(tooltip: show ? strings.hidePin : strings.showPin,
                  onPressed: () => setState(() => show = !show),
                  icon: Icon(show ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 22)),
              validator: _pinProblem),
          if (registration) ...[
            _field('auth-pin-confirm', strings.pinConfirm, confirm, icon: Icons.lock_rounded, latin: true,
                obscure: !show, last: true, keyboard: TextInputType.number,
                formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
                autofill: const [AutofillHints.newPassword],
                validator: (value) => value != password.text ? strings.pinMismatch : null),
            Align(alignment: AlignmentDirectional.centerStart, child: TextButton(
                key: const ValueKey('auth-pin-suggest'),
                onPressed: busy ? null : _suggestPin, child: Text(strings.suggestPin))),
          ],
          if (registration && !legal.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 10),
              child: LegalAgreement(documents: legal, agreed: agreed,
                  onChanged: busy ? null : (value) => setState(() => agreed = value))),
          if (message case final text?) Padding(padding: const EdgeInsets.only(bottom: 14),
              child: Notice(text, error: failed)),
          if (support case final number?) Padding(padding: const EdgeInsets.only(bottom: 14), child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                PillButton(strings.activationSupport, icon: Icons.chat_rounded, onTap: () => _askSupport(number)),
                const SizedBox(height: 6),
                // A phone number reads left to right inside Arabic text.
                Text(number, textAlign: TextAlign.center, textDirection: TextDirection.ltr,
                    style: TextStyle(color: g.ink2, fontSize: 16, fontWeight: FontWeight.w600)),
              ])),
          PillButton(busy ? strings.connecting : registration ? strings.createTheAccount : strings.enter,
              filled: true, onTap: busy ? null : submit),
          if (!registration) Padding(padding: const EdgeInsets.only(top: 6),
              child: TextButton(onPressed: () => showForgotPin(context), child: Text(strings.forgotPin))),
        ],
      ))),
    );
  }

  @override
  Widget build(BuildContext context) => _BrandPage(card: _card(context), below: [
    const SizedBox(height: 14),
    PillButton(registration ? context.strings.haveAccount : context.strings.createAccount,
        onTap: busy ? null : _switch),
    if (widget.backTo case final name?) Padding(padding: const EdgeInsets.only(top: 6), child: TextButton(
        onPressed: busy ? null : widget.onBack, child: Text(context.strings.backToAccount(name)))),
  ]);
}
