import 'package:material_ui/material_ui.dart';
import 'package:glass_ui/glass_ui.dart';

// Colours, theme, and glass widgets come from the reusable package (docs/DESIGN_SYSTEM.md).
// Read colours with `context.glass`; nothing in the app hard-codes one.
export 'package:glass_ui/glass_ui.dart';

/// The brand colours offered in المزيد: an OKLCH hue and its own chroma, the colours of the approved
/// prototype (D62). The first is the default.
const brandHues = <({double hue, double chroma, String name})>[
  (hue: 266, chroma: 0.20, name: 'أزرق ملكي'),
  (hue: 165, chroma: 0.10, name: 'أخضر زمردي'),
  (hue: 300, chroma: 0.18, name: 'بنفسجي'),
  (hue: 8, chroma: 0.17, name: 'وردي'),
  (hue: 205, chroma: 0.09, name: 'فيروزي'),
];

/// The chroma that goes with a hue from [brandHues].
double chromaOf(double hue) => brandHues.firstWhere((b) => b.hue == hue, orElse: () => brandHues.first).chroma;

/// The look the user chose: light, dark, or the device setting, and the brand colour.
/// Kept in memory; it returns to the defaults when the app restarts.
class Appearance extends ChangeNotifier {
  ThemeMode _mode = ThemeMode.system;
  double _hue = brandHues.first.hue;

  ThemeMode get mode => _mode;
  double get hue => _hue;

  set mode(ThemeMode value) {
    if (value == _mode) return;
    _mode = value;
    notifyListeners();
  }

  set hue(double value) {
    if (value == _hue) return;
    _hue = value;
    notifyListeners();
  }
}

final appearance = Appearance();

enum WindowClass { compact, medium, expanded }

/// Layout is chosen from the available width, never from the device type.
WindowClass windowClass(double width) => width < 600
    ? WindowClass.compact
    : width < 1024 ? WindowClass.medium : WindowClass.expanded;

ThemeData clinicsTheme(Brightness brightness, {double hue = 266}) {
  final base = glassTheme(brightness: brightness, hue: hue, chroma: chromaOf(hue), fontFamily: 'Tajawal',
      bodySize: 16);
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
      child: Text(name.trim().isEmpty ? '؟' : name.trim().characters.first,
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

/// The brand panel at the top of a screen: the one loud surface (title, date, week strip).
/// Text and icons inside it use `context.glass.onBrand`.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.child, this.margin = const EdgeInsets.fromLTRB(12, 8, 12, 0),
    this.radius = GlassRadius.lg});

  final Widget child;
  final EdgeInsetsGeometry margin;
  final double radius;

  @override
  Widget build(BuildContext context) => Padding(
    padding: margin,
    child: GlassHero(padding: EdgeInsets.zero, radius: radius, child: child),
  );
}
