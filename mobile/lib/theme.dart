import 'package:flutter/material.dart';

// Tokens from docs/DESIGN_SYSTEM.md. `accent` is deepened from the reference
// coral so a white icon on it reaches 3:1; `accentSoft` is decoration only.
const primary = Color(0xff2660d9);
const primaryDeep = Color(0xff1e4fbf);
const primarySoft = Color(0xffe6f0fe);
const accent = Color(0xfff2634e);
const accentSoft = Color(0xffff7a66);
const canvas = Color(0xfff4f8fc);
const ink = Color(0xff1b1d28);
const inkMuted = Color(0xff6b7280);
const hairline = Color(0xffe6eaf1);
const danger = Color(0xffd64545);
// Status colors for tags; each text color reaches 4.5:1 on its soft background.
const success = Color(0xff1f7a4d);
const successSoft = Color(0xffe3f4ea);
const caution = Color(0xffb45309);
const cautionSoft = Color(0xfffff4e5);
const neutralText = Color(0xff4b5563);
const neutralSoft = Color(0xfff1f3f6);
const onPrimaryMuted = Color(0xd9ffffff);

const cardShadow = [BoxShadow(color: Color(0x142660d9), blurRadius: 24, offset: Offset(0, 8))];

enum WindowClass { compact, medium, expanded }

/// Layout is chosen from the available width, never from the device type.
WindowClass windowClass(double width) => width < 600
    ? WindowClass.compact
    : width < 1024 ? WindowClass.medium : WindowClass.expanded;

ThemeData clinicsTheme() => ThemeData(
  useMaterial3: true,
  fontFamily: 'Noto Sans Arabic',
  colorScheme: ColorScheme.fromSeed(seedColor: primary).copyWith(
    primary: primary, onPrimary: Colors.white, surface: Colors.white, onSurface: ink,
    outlineVariant: hairline, error: danger,
  ),
  scaffoldBackgroundColor: canvas,
  appBarTheme: const AppBarTheme(backgroundColor: primary, foregroundColor: Colors.white,
    surfaceTintColor: Colors.transparent, centerTitle: true,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: Radius.circular(20))),
    titleTextStyle: TextStyle(
      fontFamily: 'Noto Sans Arabic', color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700,
    )),
  filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
    minimumSize: const Size(0, 52), shape: const StadiumBorder(),
  )),
  outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
    minimumSize: const Size(0, 48), shape: const StadiumBorder(),
    side: const BorderSide(color: hairline),
  )),
  floatingActionButtonTheme: const FloatingActionButtonThemeData(
    backgroundColor: primary, foregroundColor: Colors.white, shape: StadiumBorder(),
  ),
  chipTheme: const ChipThemeData(
    selectedColor: primary, checkmarkColor: Colors.white, shape: StadiumBorder(),
    secondaryLabelStyle: TextStyle(fontFamily: 'Noto Sans Arabic', color: Colors.white),
  ),
  navigationBarTheme: NavigationBarThemeData(
    backgroundColor: Colors.white, surfaceTintColor: Colors.transparent, indicatorColor: primarySoft,
    iconTheme: WidgetStateProperty.resolveWith((states) =>
        IconThemeData(color: states.contains(WidgetState.selected) ? primary : inkMuted)),
    labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(fontFamily: 'Noto Sans Arabic',
        fontSize: 12, fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
        color: states.contains(WidgetState.selected) ? primary : inkMuted)),
  ),
  navigationRailTheme: const NavigationRailThemeData(
    backgroundColor: Colors.white, indicatorColor: primarySoft,
    selectedIconTheme: IconThemeData(color: primary), unselectedIconTheme: IconThemeData(color: inkMuted),
    selectedLabelTextStyle: TextStyle(fontFamily: 'Noto Sans Arabic', color: primary, fontWeight: FontWeight.w700),
    unselectedLabelTextStyle: TextStyle(fontFamily: 'Noto Sans Arabic', color: inkMuted),
  ),
  // Floating, and lifted above the assistant microphone so messages are never covered.
  snackBarTheme: const SnackBarThemeData(backgroundColor: ink, behavior: SnackBarBehavior.floating,
    insetPadding: EdgeInsets.fromLTRB(16, 0, 16, 92)),
  inputDecorationTheme: InputDecorationTheme(
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: hairline)),
    filled: true,
    fillColor: Colors.white,
  ),
);

class InitialAvatar extends StatelessWidget {
  const InitialAvatar({super.key, required this.name, this.radius = 22});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CircleAvatar(
    radius: radius, backgroundColor: primarySoft,
    child: Text(name.trim().isEmpty ? '؟' : name.trim().characters.first,
      style: TextStyle(color: primary, fontWeight: FontWeight.w800, fontSize: radius * 0.8)),
  ));
}

/// A tinted one-line notice; [error] switches it to the danger color.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.error = false});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) => Semantics(liveRegion: true, child: Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: error ? const Color(0xfffdecec) : primarySoft,
      borderRadius: BorderRadius.circular(12)),
    child: Text(text, style: TextStyle(color: error ? danger : ink)),
  ));
}

/// Blue header with a convex lower edge and two decorative shapes.
class CurvedHeader extends StatelessWidget {
  const CurvedHeader({super.key, required this.child, this.curve = 24});

  final Widget child;
  final double curve;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: _HeaderCurve(curve),
    child: ColoredBox(
      color: primary,
      child: Stack(children: [
        const PositionedDirectional(top: -70, end: -50,
          child: ExcludeSemantics(child: _Blob(size: 170, color: accentSoft))),
        const PositionedDirectional(bottom: -120, start: -70,
          child: ExcludeSemantics(child: _Blob(size: 260, color: primaryDeep))),
        Padding(padding: EdgeInsets.only(bottom: curve), child: child),
      ]),
    ),
  );
}

class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _HeaderCurve extends CustomClipper<Path> {
  const _HeaderCurve(this.curve);

  final double curve;

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height - curve)
    ..quadraticBezierTo(size.width / 2, size.height + curve, 0, size.height - curve)
    ..close();

  @override
  bool shouldReclip(_HeaderCurve old) => old.curve != curve;
}
