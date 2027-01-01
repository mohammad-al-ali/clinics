import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../floating.dart';
import '../kit.dart';
import '../l10n/strings.dart';
import '../pickers.dart' show FieldBlock;
import '../theme.dart';
import 'local_copy.dart';
import 'phone_copy.dart';

/// The page around the screens below: who it is, on the brand colour, over one card and its buttons.
class _DoorPage extends StatelessWidget {
  const _DoorPage({required this.header, required this.card, required this.children});

  final Widget header;
  final Widget card;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(body: HeaderPage(
    maxWidth: 480,
    header: Padding(padding: const EdgeInsets.only(top: 28, bottom: 16), child: Center(child: header)),
    overlap: Container(width: double.infinity, decoration: floating(context.glass),
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 20), child: card),
    children: children,
  ));
}

class _Owner extends StatelessWidget {
  const _Owner(this.owner);
  final CopyOwner owner;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Column(children: [
      InitialAvatar(name: owner.name, radius: 34),
      const SizedBox(height: 10),
      Text(owner.name, textAlign: TextAlign.center,
          style: TextStyle(color: g.onBrand, fontSize: 21, fontWeight: FontWeight.w700, height: 1.35)),
      if (owner.clinic.isNotEmpty) Text(owner.clinic, textAlign: TextAlign.center,
          style: TextStyle(color: g.onBrand.withValues(alpha: 0.88), fontSize: 14.5)),
    ]);
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.icon, {this.tone = GlassTone.brand});
  final IconData icon;
  final GlassTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.glass.tone(tone);
    return Container(width: 84, height: 84, decoration: BoxDecoration(color: colors.background, shape: BoxShape.circle),
        child: Icon(icon, size: 46, color: colors.foreground));
  }
}

TextStyle _title(BuildContext context) =>
    TextStyle(color: context.glass.ink, fontSize: 19, fontWeight: FontWeight.w700, height: 1.4);
TextStyle _body(BuildContext context) => TextStyle(color: context.glass.ink2, fontSize: 15, height: 1.6);

/// Why the fingerprint did not work, or null when the person closed the window.
String? biometricProblem(Strings strings, VaultRefusal refusal) => switch (refusal.code) {
  'cancelled' => null,
  'changed' => strings.fingerprintChanged,
  'locked' => strings.fingerprintLocked,
  _ => strings.fingerprintUnavailable,
};

/// Once, after the first sign-in on a phone: the fingerprint, while the clinic's data is being copied.
class PhoneSetupPage extends StatefulWidget {
  const PhoneSetupPage({super.key, required this.phone, required this.name, required this.onDone});

  final PhoneCopy phone;
  final String name;

  /// Called with whether the fingerprint was turned on.
  final void Function(bool on) onDone;

  @override
  State<PhoneSetupPage> createState() => _PhoneSetupPageState();
}

class _PhoneSetupPageState extends State<PhoneSetupPage> {
  bool busy = false;
  String? problem;

  Future<void> _turnOn() async {
    final strings = context.strings;
    setState(() { busy = true; problem = null; });
    try {
      await widget.phone.setBiometric(true, title: strings.fingerprintPrompt, cancel: strings.cancel);
      if (mounted) widget.onDone(true);
    } on VaultRefusal catch (refusal) {
      if (mounted) setState(() { busy = false; problem = biometricProblem(strings, refusal); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final copy = widget.phone.copy;
    return _DoorPage(
      header: Text(strings.phoneWelcome(widget.name), textAlign: TextAlign.center,
          style: TextStyle(color: g.onBrand, fontSize: 23, fontWeight: FontWeight.w700)),
      card: Column(children: [
        const _Badge(Icons.fingerprint_rounded),
        const SizedBox(height: 16),
        Text(strings.fingerprintOffer, textAlign: TextAlign.center, style: _title(context)),
        const SizedBox(height: 6),
        Text(strings.fingerprintOfferHint, textAlign: TextAlign.center, style: _body(context)),
        if (problem case final text?) Padding(padding: const EdgeInsets.only(top: 14), child: Notice(text, error: true)),
      ]),
      children: [
        const SizedBox(height: 14),
        if (copy != null) _CopyProgress(copy: copy),
        const SizedBox(height: 18),
        PillButton(strings.fingerprintTurnOn, filled: true, icon: Icons.fingerprint_rounded, onTap: busy ? null : _turnOn),
        const SizedBox(height: 10),
        PillButton(strings.notNow, onTap: busy ? null : () => widget.onDone(false)),
      ],
    );
  }
}

class _CopyProgress extends StatelessWidget {
  const _CopyProgress({required this.copy});
  final LocalCopy copy;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([copy.progress, copy.synced]),
    builder: (context, _) {
      final g = context.glass;
      final strings = context.strings;
      final done = copy.synced.value != null;
      return Container(width: double.infinity, decoration: floating(g), padding: const EdgeInsets.all(16), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(done ? strings.phoneReady : strings.phonePreparing,
              style: TextStyle(color: g.ink, fontSize: 15.5, fontWeight: FontWeight.w600, height: 1.5)),
          const SizedBox(height: 10),
          ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(minHeight: 8,
              value: done ? 1 : copy.progress.value ?? 0, color: g.brand, backgroundColor: g.brandSoft)),
          if (!done) Padding(padding: const EdgeInsets.only(top: 10),
              child: Text(strings.phonePreparingHint, style: _body(context).copyWith(fontSize: 14))),
        ]));
    });
}

/// Opens the app on a phone that keeps a copy: the fingerprint when it is on, and always the PIN.
class UnlockPage extends StatefulWidget {
  const UnlockPage({super.key, required this.phone, required this.owner, required this.onPin, required this.onBiometric,
    required this.onOther, required this.onForgot, this.notice, this.pinOnly = false});

  final PhoneCopy phone;
  final CopyOwner owner;

  /// Tries the PIN; answers with what is wrong, or null when the app opened.
  final Future<String?> Function(String pin) onPin;
  final Future<String?> Function() onBiometric;
  final VoidCallback onOther;
  final VoidCallback onForgot;
  final String? notice;

  /// The server wants the PIN itself, so the fingerprint is not offered.
  final bool pinOnly;

  @override
  State<UnlockPage> createState() => _UnlockPageState();
}

class _UnlockPageState extends State<UnlockPage> {
  final pin = TextEditingController();
  late bool typing = widget.pinOnly || !widget.phone.biometric;
  late String? problem = widget.notice;
  bool failed = false;
  bool busy = false;
  bool show = false;
  DateTime? _until;
  Timer? _tick;

  bool get _finger => widget.phone.biometric && !widget.pinOnly;
  int get _left => _until == null ? 0 : (_until!.difference(DateTime.now()).inMilliseconds / 1000).ceil();

  @override
  void initState() {
    super.initState();
    _wait();
    if (_finger) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _useFinger(); });
  }

  @override
  void dispose() {
    _tick?.cancel();
    pin.dispose();
    super.dispose();
  }

  void _wait() {
    _tick?.cancel();
    if (widget.phone.wait <= 0) {
      _until = null;
      return;
    }
    _until = DateTime.now().add(Duration(seconds: widget.phone.wait));
    _tick = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {});
      if (_left <= 0) timer.cancel();
    });
  }

  Future<void> _useFinger() async {
    if (busy) return;
    setState(() { busy = true; problem = null; });
    final wrong = await widget.onBiometric();
    if (!mounted) return;
    setState(() {
      busy = false;
      failed = wrong != null;
      problem = wrong;
      if (!_finger || wrong != null) typing = true;
    });
  }

  Future<void> _submit() async {
    if (busy || _left > 0) return;
    if (pin.text.isEmpty) {
      setState(() { failed = true; problem = context.strings.pinRequired; });
      return;
    }
    setState(() { busy = true; problem = null; });
    final wrong = await widget.onPin(pin.text);
    if (!mounted) return;
    pin.clear();
    setState(() { busy = false; failed = wrong != null; problem = wrong; _wait(); });
  }

  static String _clock(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return _DoorPage(
      header: _Owner(widget.owner),
      card: typing ? _pin(context) : Column(children: [
        Pressable(radius: 42, onTap: busy ? null : _useFinger, child: const _Badge(Icons.fingerprint_rounded)),
        const SizedBox(height: 16),
        Text(strings.fingerprintTouch, textAlign: TextAlign.center, style: _title(context)),
      ]),
      children: [
        const SizedBox(height: 18),
        if (typing) ...[
          PillButton(busy ? strings.connecting : _left > 0 ? strings.enterAfter(_clock(_left)) : strings.enter,
              key: const ValueKey('unlock-enter'), filled: true, onTap: busy || _left > 0 ? null : _submit),
          const SizedBox(height: 10),
          if (_finger) ...[
            PillButton(strings.fingerprintUse, icon: Icons.fingerprint_rounded, onTap: busy ? null : () {
              setState(() => typing = false);
              _useFinger();
            }),
            const SizedBox(height: 10),
          ],
        ] else ...[
          PillButton(strings.enterWithPin, icon: Icons.lock_rounded, onTap: () {
            unawaited(widget.phone.stopBiometric());
            setState(() => typing = true);
          }),
          const SizedBox(height: 10),
        ],
        PillButton(strings.otherAccount, onTap: busy && typing ? null : () {
          // The fingerprint window may still be waiting.
          if (!typing) unawaited(widget.phone.stopBiometric());
          widget.onOther();
        }),
        if (typing) Padding(padding: const EdgeInsets.only(top: 6),
            child: TextButton(onPressed: widget.onForgot, child: Text(strings.forgotPin))),
      ],
    );
  }

  Widget _pin(BuildContext context) {
    final strings = context.strings;
    final g = context.glass;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FieldBlock(label: strings.pin, child: Semantics(label: strings.pin, child: TextField(
        key: const ValueKey('unlock-pin'), controller: pin, enabled: !busy && _left <= 0, obscureText: !show,
        autofocus: true, textDirection: TextDirection.ltr, autocorrect: false, enableSuggestions: false,
        // Accounts older than D61 keep a longer password, so the keyboard has letters too.
        keyboardType: TextInputType.visiblePassword, autofillHints: const [AutofillHints.password],
        textInputAction: TextInputAction.done, onSubmitted: (_) => _submit(), style: const TextStyle(fontSize: 17),
        decoration: InputDecoration(prefixIcon: Icon(Icons.lock_rounded, color: g.brandStrong),
            suffixIcon: IconButton(tooltip: show ? strings.hidePin : strings.showPin,
                onPressed: () => setState(() => show = !show),
                icon: Icon(show ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 22))),
      ))),
      if (problem case final text?) Padding(padding: const EdgeInsets.only(top: 14), child: Notice(text, error: failed)),
      if (widget.phone.wrong > 0) Padding(padding: const EdgeInsets.only(top: 12),
          child: Text(widget.phone.unsent > 0 ? strings.pinWrongUnsentNote : strings.pinWrongNote, style: _body(context).copyWith(fontSize: 14))),
    ]);
  }
}

/// Someone who is not alone in the clinic, on a phone that has not reached the server for seven days (D113).
class ConnectPage extends StatelessWidget {
  const ConnectPage({super.key, required this.owner, required this.onRetry, this.unsent = 0});

  final int unsent;

  final CopyOwner owner;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _DoorPage(
    header: _Owner(owner),
    card: Column(children: [
      const _Badge(Icons.wifi_off_rounded, tone: GlassTone.warn),
      const SizedBox(height: 16),
      Text(context.strings.connectToContinue, textAlign: TextAlign.center, style: _title(context)),
      const SizedBox(height: 6),
      Text(context.strings.connectToContinueHint, textAlign: TextAlign.center, style: _body(context)),
      if (unsent > 0) Padding(padding: const EdgeInsets.only(top: 14),
          child: Notice(context.strings.syncWaiting(unsent))),
    ]),
    children: [
      const SizedBox(height: 18),
      PillButton(context.strings.retry, filled: true, icon: Icons.refresh_rounded, onTap: onRetry),
    ],
  );
}
