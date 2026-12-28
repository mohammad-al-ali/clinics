import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:glass_ui/glass_ui.dart';

import 'l10n/app_strings.dart';

// Colours, theme, and glass widgets come from the reusable package (docs/DESIGN_SYSTEM.md).
// Read colours with `context.glass`; nothing in the app hard-codes one.
export 'package:glass_ui/glass_ui.dart';

/// The brand colour of a new installation: royal blue, as an OKLCH hue.
const defaultHue = 266.0;

/// The ready brand colours of «حسابي» as OKLCH hues; the wheel offers every other one (D67).
const brandHues = [defaultHue, 300.0, 345.0, 25.0, 55.0, 150.0, 190.0, 230.0];

/// The look the user chose: light, dark, or the device setting, and the brand colour. Kept on the
/// device, not in the account; a device that cannot keep it starts with the defaults.
/// The strong flat colours of «المظهر»: emerald, teal, sapphire, indigo, purple, ruby, crimson, amber.
const solidHues = [162.0, 200.0, 250.0, 280.0, 315.0, 5.0, 28.0, 65.0];

class Appearance extends ChangeNotifier {
  ThemeMode _mode = ThemeMode.system;
  double _hue = defaultHue;

  /// Set by [load]; tests leave it out, so nothing is written.
  Future<void> Function(String text)? _write;

  ThemeMode get mode => _mode;
  double get hue => _hue;

  /// One flat brand colour instead of the two-colour fill.
  bool get solid => _solid;
  bool _solid = false;

  /// Picks a colour and how it fills, in one change.
  void pick(double hue, {required bool solid}) {
    final next = hue % 360;
    if (next == _hue && solid == _solid) return;
    _hue = next;
    _solid = solid;
    _changed();
  }

  set mode(ThemeMode value) {
    if (value == _mode) return;
    _mode = value;
    _changed();
  }

  /// Any hue in degrees; 360 is 0.
  set hue(double value) {
    final hue = value % 360;
    if (hue == _hue) return;
    _hue = hue;
    _changed();
  }

  void _changed() {
    notifyListeners();
    unawaited(_write?.call('${_mode.name} ${_hue.round()}${_solid ? ' solid' : ''}'));
  }

  /// Restores the saved look, then saves every later change.
  Future<void> load(Future<String?> Function() read, Future<void> Function(String text) write) async {
    final saved = (await read())?.split(' ');
    if (saved != null && (saved.length == 2 || saved.length == 3)) {
      _solid = saved.length == 3 && saved[2] == 'solid';
      _mode = ThemeMode.values.asNameMap()[saved[0]] ?? _mode;
      _hue = (double.tryParse(saved[1]) ?? _hue) % 360;
      notifyListeners();
    }
    _write = write;
  }
}

final appearance = Appearance();

enum WindowClass { compact, medium, expanded }

/// Layout is chosen from the available width, never from the device type.
WindowClass windowClass(double width) => width < 600
    ? WindowClass.compact
    : width < 1024 ? WindowClass.medium : WindowClass.expanded;

ThemeData clinicsTheme(Brightness brightness, {double hue = defaultHue, bool solid = false}) {
  final base = glassTheme(brightness: brightness, hue: hue, solid: solid, fontFamily: 'Tajawal', bodySize: 16);
  // Floating, and lifted above the assistant microphone so messages are never covered.
  return base.copyWith(snackBarTheme: base.snackBarTheme.copyWith(
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 92)));
}

class InitialAvatar extends StatelessWidget {
  const InitialAvatar({super.key, required this.name, this.radius = 22});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return ExcludeSemantics(child: CircleAvatar(
      radius: radius, backgroundColor: g.brandSoft,
      child: Text(name.trim().isEmpty ? appStrings.unknownInitial : name.trim().characters.first,
        style: TextStyle(color: g.brandStrong, fontWeight: FontWeight.w700, fontSize: radius * 0.85, height: 1.2)),
    ));
  }
}

/// A tinted one-line notice; [error] switches it to the danger color.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.error = false});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Semantics(liveRegion: true, child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: error ? g.dangerSoft : g.brandSoft,
        borderRadius: BorderRadius.circular(GlassRadius.sm)),
      child: Text(text, style: TextStyle(color: error ? g.danger : g.ink)),
    ));
  }
}
