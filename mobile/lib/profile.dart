import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'beta.dart';
import 'clinic.dart';
import 'floating.dart';
import 'kit.dart';
import 'main.dart' show clinicDataRevision;
import 'theme.dart';

/// «حسابي»: who is signed in, the look of the app, the PIN, and sign-out.
class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.store, this.signOut, this.pickPhoto = pickAccountPhoto});

  final ClinicStore store;

  /// Injected so tests need no device.
  final Future<Uint8List?> Function(ImageSource source) pickPhoto;

  /// Null in the demo, which has no sign-in.
  final VoidCallback? signOut;

  Future<void> _confirmSignOut(BuildContext context) async {
    final strings = context.strings;
    final leave = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(strings.signOutQuestion),
      content: Text(strings.signOutHint),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(strings.cancel)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(strings.leave)),
      ],
    ));
    if (leave == true) signOut?.call();
  }

  Future<void> _changePin(BuildContext context) async {
    final changed = await showDialog<bool>(context: context, builder: (_) => ChangePinDialog(store: store));
    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.strings.pinChanged)));
    }
  }

  Future<void> _changePhoto(BuildContext context) async {
    final strings = context.strings;
    final choice = await showModalBottomSheet<_PhotoChoice>(context: context, builder: (sheet) => SafeArea(
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 12), child: SettingCard(children: [
        SettingRow(icon: Icons.photo_camera_rounded, title: strings.takePhoto,
            onTap: () => Navigator.pop(sheet, _PhotoChoice.camera)),
        SettingRow(icon: Icons.photo_library_rounded, title: strings.choosePhoto,
            onTap: () => Navigator.pop(sheet, _PhotoChoice.gallery)),
        if (store.photo.value != null) SettingRow(icon: Icons.delete_rounded, tone: GlassTone.danger,
            title: strings.removePhoto, onTap: () => Navigator.pop(sheet, _PhotoChoice.remove)),
      ])),
    ));
    if (choice == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));
    try {
      if (choice == _PhotoChoice.remove) {
        await store.setPhoto(null);
        say(strings.photoRemoved);
        return;
      }
      final bytes = await pickPhoto(choice == _PhotoChoice.camera ? ImageSource.camera : ImageSource.gallery);
      if (bytes == null) return;
      await store.setPhoto(bytes);
      say(strings.photoSaved);
    } on ApiFailure catch (failure) {
      say(failure.message);
    } on PlatformException {
      // No camera, no permission, or a file the device cannot read.
      say(strings.photoFailed);
    }
  }

  Future<void> _edit(BuildContext context) async {
    final saved = await showDialog<bool>(context: context, builder: (_) => EditAccountDialog(store: store));
    if (saved == true && context.mounted) {
      // Every screen that shows the name reads it again.
      clinicDataRevision.value++;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.strings.detailsSaved)));
    }
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<int>(valueListenable: clinicDataRevision, builder: (context, _, _) => _page(context));

  Widget _page(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final me = store.me;
    final role = me.isClinicDoctor ? strings.clinicDoctor : me.jobTitle ?? strings.staffMember;
    return Scaffold(body: HeaderPage(
      maxWidth: 620,
      header: Column(children: [
        Row(children: [
          HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back, onTap: () => Navigator.maybePop(context)),
          Expanded(child: Semantics(header: true, child: Text(strings.myAccount, textAlign: TextAlign.center,
              style: TextStyle(color: g.onBrand, fontSize: 20, fontWeight: FontWeight.w700)))),
          const SizedBox(width: 44),
        ]),
        const SizedBox(height: 14),
        Pressable(radius: 50, onTap: () => _changePhoto(context), child: Tooltip(message: strings.changePhoto,
          child: SizedBox(width: 104, height: 100, child: Stack(alignment: Alignment.topCenter, children: [
            AccountAvatar(store: store, size: 96),
            PositionedDirectional(end: 0, bottom: 0, child: Container(width: 36, height: 36,
                decoration: BoxDecoration(shape: BoxShape.circle, color: g.surface,
                    border: Border.all(color: g.brand, width: 2)),
                child: Icon(Icons.photo_camera_rounded, size: 18, color: g.isDark ? g.brandStrong : g.brand))),
          ])),
        )),
        const SizedBox(height: 12),
        Text(me.name, textAlign: TextAlign.center, style: TextStyle(color: g.onBrand, fontSize: 22,
            fontWeight: FontWeight.w700, height: 1.3)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(color: g.onBrand.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(99)),
          child: Text(role, style: TextStyle(color: g.onBrand, fontSize: 14, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 8),
        Text(me.clinicName, textAlign: TextAlign.center,
            style: TextStyle(color: g.onBrand.withValues(alpha: 0.9), fontSize: 14.5)),
      ]),
      children: [
        TrialDaysLeft(store, padding: const EdgeInsets.only(bottom: 14)),
        // Who I am, then how I sign in; the look of the app is under «المزيد».
        SectionTitle(strings.myDetails, action: strings.editDetails, onAction: () => _edit(context)),
        SettingCard(children: [
          SettingRow(icon: Icons.person_rounded, title: strings.myName, subtitle: me.name,
              onTap: () => _edit(context)),
          SettingRow(icon: Icons.local_hospital_rounded, title: strings.clinicNameLabel, subtitle: me.clinicName,
              onTap: me.isClinicDoctor ? () => _edit(context) : null),
          SettingRow(icon: Icons.badge_rounded, title: strings.roleLabel, subtitle: role),
          if (me.phone != null) SettingRow(icon: Icons.call_rounded, title: strings.signInPhone,
              subtitle: strings.signInPhoneHint,
              trailing: Text(me.phone!, textDirection: TextDirection.ltr,
                  style: TextStyle(color: g.ink2, fontSize: 15))),
        ]),
        const SizedBox(height: 6),
        SectionTitle(strings.securityTitle),
        SettingCard(children: [
          SettingRow(icon: Icons.lock_rounded, title: strings.changePin, onTap: () => _changePin(context)),
        ]),
        if (signOut != null) ...[
          const SizedBox(height: 14),
          SettingCard(children: [SettingRow(icon: Icons.logout_rounded, tone: GlassTone.danger, title: strings.signOut,
              onTap: () => _confirmSignOut(context))]),
        ],
      ],
    ));
  }
}

enum _PhotoChoice { camera, gallery, remove }

/// A picture for the account, shrunk on the device: it is shown at most 96 px wide, and a small one
/// travels quickly on a slow connection.
Future<Uint8List?> pickAccountPhoto(ImageSource source) async {
  final image = await ImagePicker().pickImage(source: source, maxWidth: 512, maxHeight: 512, imageQuality: 85);
  return image?.readAsBytes();
}

/// «المظهر والألوان» under «المزيد»: light or dark, the app's colour, and the language.
class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return Scaffold(body: HeaderPage(
      maxWidth: 620,
      header: HeaderBar(
        title: strings.appearanceTitle,
        leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
            onTap: () => Navigator.maybePop(context)),
      ),
      children: [
        const SettingCard(children: [_ModeRow()]),
        const SizedBox(height: 14),
        Container(decoration: floating(g), padding: const EdgeInsets.all(16), child: const BrandColorPicker()),
        const SizedBox(height: 14),
        SettingCard(children: [
          SettingRow(icon: Icons.language_rounded, title: strings.language,
              trailing: Text(strings.languageName, style: TextStyle(color: g.ink2, fontSize: 15))),
        ]),
      ],
    ));
  }
}

/// The caller's own name, and for the clinic's doctor the clinic's name. The phone is the sign-in number and
/// is not changed here.
class EditAccountDialog extends StatefulWidget {
  const EditAccountDialog({super.key, required this.store});

  final ClinicStore store;

  @override
  State<EditAccountDialog> createState() => _EditAccountDialogState();
}

class _EditAccountDialogState extends State<EditAccountDialog> {
  late final name = TextEditingController(text: widget.store.me.name);
  late final clinic = TextEditingController(text: widget.store.me.clinicName);
  bool busy = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    clinic.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final me = widget.store.me;
    final newName = name.text.trim(), newClinic = clinic.text.trim();
    if (busy) return;
    if (newName.isEmpty || (me.isClinicDoctor && newClinic.isEmpty)) {
      setState(() => error = context.strings.nameRequired);
      return;
    }
    final nameChanged = newName != me.name, clinicChanged = me.isClinicDoctor && newClinic != me.clinicName;
    if (!nameChanged && !clinicChanged) {
      Navigator.pop(context);
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      await widget.store.updateAccount(name: nameChanged ? newName : null, clinicName: clinicChanged ? newClinic : null);
      if (mounted) Navigator.pop(context, true);
    } on ApiFailure catch (failure) {
      if (mounted) setState(() { busy = false; error = failure.message; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return AlertDialog(
      title: Text(strings.editMyDetails),
      content: SizedBox(width: 360, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 4),
        TextField(key: const ValueKey('account-name'), controller: name, enabled: !busy, maxLength: 80,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: strings.myName, counterText: '',
                prefixIcon: const Icon(Icons.person_rounded))),
        if (widget.store.me.isClinicDoctor) ...[
          const SizedBox(height: 12),
          TextField(key: const ValueKey('account-clinic'), controller: clinic, enabled: !busy, maxLength: 120,
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(labelText: strings.clinicNameLabel, counterText: '',
                  prefixIcon: const Icon(Icons.local_hospital_rounded))),
        ],
        if (error != null) ...[const SizedBox(height: 12), Notice(error!, error: true)],
      ]))),
      actions: [
        TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: Text(strings.cancel)),
        FilledButton(key: const ValueKey('account-save'), onPressed: busy ? null : _save, child: Text(strings.save)),
      ],
    );
  }
}

/// Light, dark, or the device setting. Applies at once.
class _ModeRow extends StatelessWidget {
  const _ModeRow();

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const IconBubble(Icons.dark_mode_rounded),
          const SizedBox(width: 12),
          Text(strings.appearance, style: TextStyle(color: context.glass.ink, fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 12),
        ListenableBuilder(listenable: appearance, builder: (context, _) => SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: ThemeMode.system, label: Text(strings.themeAuto)),
            ButtonSegment(value: ThemeMode.light, label: Text(strings.themeLight)),
            ButtonSegment(value: ThemeMode.dark, label: Text(strings.themeDark)),
          ],
          selected: {appearance.mode},
          onSelectionChanged: (choice) => appearance.mode = choice.first,
        )),
      ]),
    );
  }
}

/// The app's colour (D67): ready colours and a wheel for any other. Applies at once.
class BrandColorPicker extends StatelessWidget {
  const BrandColorPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final names = [strings.colorBlue, strings.colorViolet, strings.colorPink, strings.colorRed, strings.colorOrange,
      strings.colorGreen, strings.colorTeal, strings.colorSky];
    final solidNames = [strings.colorEmerald, strings.colorTurquoise, strings.colorSapphire, strings.colorIndigo,
      strings.colorPurple, strings.colorRuby, strings.colorCrimson, strings.colorAmber];
    return ListenableBuilder(listenable: appearance, builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          const IconBubble(Icons.palette_rounded),
          const SizedBox(width: 12),
          Text(strings.appColor, style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 12),
        Text(strings.solidColors, style: TextStyle(color: g.ink2, fontSize: 13.5, fontWeight: FontWeight.w700)),
        Row(children: [
          for (final (index, hue) in solidHues.indexed)
            Expanded(child: _Swatch(hue: hue, name: solidNames[index], solid: true)),
        ]),
        const SizedBox(height: 8),
        Text(strings.gradientColors, style: TextStyle(color: g.ink2, fontSize: 13.5, fontWeight: FontWeight.w700)),
        Row(children: [
          for (final (index, hue) in brandHues.indexed) Expanded(child: _Swatch(hue: hue, name: names[index])),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          HueWheel(hue: appearance.hue, onChanged: (hue) => appearance.hue = hue),
          const SizedBox(width: 16),
          Expanded(child: Text(strings.colorWheelHint, style: TextStyle(color: g.ink2, fontSize: 14, height: 1.6))),
        ]),
      ],
    ));
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.hue, required this.name, this.solid = false});

  /// One flat colour, not the two-colour fill.
  final bool solid;
  final double hue;
  final String name;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final selected = appearance.hue == hue && appearance.solid == solid;
    final colors = GlassTokens.from(brightness: g.brightness, hue: hue, solid: solid);
    return Pressable(radius: 24, label: name, selected: selected, onTap: () => appearance.pick(hue, solid: solid),
      child: ExcludeSemantics(child: SizedBox(height: 48, child: Center(child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: selected ? 36 : 30, height: selected ? 36 : 30,
        decoration: BoxDecoration(shape: BoxShape.circle, gradient: colors.fill,
            border: Border.all(color: selected ? g.ink : Colors.transparent, width: 2.5)),
        child: selected ? Icon(Icons.check_rounded, size: 19, color: g.onBrand) : null,
      )))),
    );
  }
}

/// A ring of every hue. Drag or tap to choose; the arrow keys and screen readers move it in steps.
class HueWheel extends StatefulWidget {
  const HueWheel({super.key, required this.hue, required this.onChanged, this.size = 132});

  final double hue;
  final ValueChanged<double> onChanged;
  final double size;

  @override
  State<HueWheel> createState() => _HueWheelState();
}

class _HueWheelState extends State<HueWheel> {
  static const _step = 5.0;
  bool focused = false;

  /// Whole degrees: finer steps cannot be seen, and each one repaints the whole app.
  void _pick(Offset at) {
    final centre = widget.size / 2;
    final angle = math.atan2(at.dy - centre, at.dx - centre) * 180 / math.pi;
    final hue = (angle % 360).roundToDouble() % 360;
    if (hue != widget.hue) {
      // A light tick every few degrees, as on the time wheel (D73).
      if (hue ~/ 15 != widget.hue ~/ 15) HapticFeedback.selectionClick();
      widget.onChanged(hue);
    }
  }

  void _move(double by) => widget.onChanged((widget.hue + by) % 360);

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    String percent(double hue) => '${((hue % 360) / 3.6).round()}%';
    return Semantics(
      container: true, slider: true, label: context.strings.colorWheel, value: percent(widget.hue),
      increasedValue: percent(widget.hue + _step), decreasedValue: percent(widget.hue - _step),
      onIncrease: () => _move(_step), onDecrease: () => _move(-_step),
      child: Focus(
        onFocusChange: (value) => setState(() => focused = value),
        onKeyEvent: (_, event) {
          if (event is KeyUpEvent) return KeyEventResult.ignored;
          final by = switch (event.logicalKey) {
            LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowDown => _step,
            LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowUp => -_step,
            _ => 0.0,
          };
          if (by == 0) return KeyEventResult.ignored;
          _move(by);
          return KeyEventResult.handled;
        },
        // Pan wins over the page's scrolling because it starts at once on the ring.
        child: RawGestureDetector(
          gestures: {
            _EagerPan: GestureRecognizerFactoryWithHandlers<_EagerPan>(_EagerPan.new, (pan) => pan
              ..onDown = ((details) => _pick(details.localPosition))
              ..onUpdate = ((details) => _pick(details.localPosition))),
          },
          child: CustomPaint(size: Size.square(widget.size),
              painter: _WheelPainter(hue: widget.hue, tokens: g, focused: focused)),
        ),
      ),
    );
  }
}

/// A pan that claims the pointer on touch, so dragging the wheel never scrolls the page.
class _EagerPan extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _WheelPainter extends CustomPainter {
  const _WheelPainter({required this.hue, required this.tokens, required this.focused});

  final double hue;
  final GlassTokens tokens;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    final g = tokens;
    const width = 24.0;
    final centre = size.center(Offset.zero);
    final radius = size.width / 2 - width / 2 - 3;
    final ring = Rect.fromCircle(center: centre, radius: radius);
    canvas.drawCircle(centre, radius, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = SweepGradient(colors: [
        for (var degree = 0; degree <= 360; degree += 15) oklch(0.62, g.chroma, degree.toDouble()),
      ]).createShader(ring));
    if (focused) {
      canvas.drawCircle(centre, size.width / 2 - 1, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = g.brand);
    }
    // The chosen colour in the middle, as buttons will show it.
    final core = Rect.fromCircle(center: centre, radius: radius - width / 2 - 9);
    canvas.drawCircle(centre, core.width / 2, Paint()..shader = g.fill.createShader(core, textDirection: TextDirection.rtl));
    final angle = hue * math.pi / 180;
    final knob = centre + Offset(math.cos(angle), math.sin(angle)) * radius;
    canvas.drawCircle(knob, 15, Paint()..color = Colors.white);
    canvas.drawCircle(knob, 11, Paint()..color = oklch(0.55, g.chroma, hue));
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.hue != hue || old.tokens != tokens || old.focused != focused;
}

/// The caller's own PIN: the current one, then the new one. The server checks both again.
class ChangePinDialog extends StatefulWidget {
  const ChangePinDialog({super.key, required this.store});

  final ClinicStore store;

  @override
  State<ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends State<ChangePinDialog> {
  final current = TextEditingController(), pin = TextEditingController();
  bool show = false, busy = false;
  String? error;

  @override
  void dispose() {
    current.dispose();
    pin.dispose();
    super.dispose();
  }

  String? get _problem => pinProblem(pin.text, widget.store.me.phone);
  bool get _ready => current.text.isNotEmpty && pin.text.isNotEmpty && _problem == null;

  Future<void> _save() async {
    if (busy || !_ready) return;
    setState(() { busy = true; error = null; });
    try {
      await widget.store.changeOwnPin(current.text, pin.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiFailure catch (failure) {
      if (mounted) setState(() { busy = false; error = failure.message; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return AlertDialog(
      title: Text(strings.changePin),
      content: SizedBox(width: 360, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 4),
        // An account from before D61 may still hold a longer password here, letters included.
        TextField(controller: current, enabled: !busy, obscureText: !show, autofocus: true,
            textDirection: TextDirection.ltr, autocorrect: false, enableSuggestions: false, maxLength: 72,
            textInputAction: TextInputAction.next, onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: strings.currentPin, counterText: '', suffixIcon: IconButton(
                tooltip: show ? strings.hidePin : strings.showPin, onPressed: () => setState(() => show = !show),
                icon: Icon(show ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 20)))),
        const SizedBox(height: 12),
        TextField(controller: pin, enabled: !busy, obscureText: !show, keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr, autocorrect: false, enableSuggestions: false,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
            onChanged: (_) => setState(() {}), onSubmitted: (_) => _save(),
            decoration: InputDecoration(labelText: strings.newPin, hintText: strings.pinHint, errorMaxLines: 2,
                errorText: pin.text.length == 8 ? _problem : null)),
        if (error != null) ...[const SizedBox(height: 12), Notice(error!, error: true)],
      ]))),
      actions: [
        TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: Text(strings.cancel)),
        FilledButton(onPressed: busy || !_ready ? null : _save, child: Text(strings.save)),
      ],
    );
  }
}
