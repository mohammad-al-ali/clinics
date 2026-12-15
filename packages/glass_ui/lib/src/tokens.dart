import 'package:material_ui/material_ui.dart';

import 'oklch.dart';

/// The meaning a tag, notice, or tooth state carries. Always shown with an icon and a word too.
enum GlassTone { neutral, brand, ok, warn, danger }

/// Every colour of the system for one brightness, derived from a brand hue and its chroma.
///
/// Each brand colour brings its own [chroma], so a royal blue stays deep and a turquoise stays calm
/// (D62, the owner's choice of the prototype's colours on 2026-12-04). Filled brand surfaces (hero,
/// primary pill) are saturated in both themes and carry white text.
///
/// Mirrors `design-system/tokens.css`. Read it with `context.glass`.
@immutable
class GlassTokens extends ThemeExtension<GlassTokens> {
  const GlassTokens({
    required this.brightness, required this.hue, this.chroma = 0.20,
    required this.brand, required this.brandStrong, required this.brandSoft,
    required this.fillStart, required this.fillEnd, required this.onBrand,
    required this.background, required this.surface, required this.blobs,
    required this.ink, required this.ink2, required this.ink3,
    required this.glass, required this.glassStrong, required this.glassSunken,
    required this.stroke, required this.stroke2, required this.shadowColor, required this.glowColor,
    required this.ok, required this.okSoft, required this.warn, required this.warnSoft,
    required this.danger, required this.dangerSoft,
  });

  /// [hue] is the brand hue in OKLCH degrees and [chroma] its saturation, such as 266 and 0.20 for royal
  /// blue or 165 and 0.10 for emerald.
  factory GlassTokens.from({
    required Brightness brightness, double hue = 266, double chroma = 0.20,
    double nightHue = 258,
  }) {
    if (brightness == Brightness.light) {
      return GlassTokens(
        brightness: brightness, hue: hue, chroma: chroma,
        brand: oklch(0.58, chroma, hue),
        brandStrong: oklch(0.46, chroma, hue),
        brandSoft: oklch(0.94, chroma * 0.22, hue),
        fillStart: oklch(0.50, chroma, hue),
        fillEnd: oklch(0.42, chroma, hue + 8),
        onBrand: Colors.white,
        background: oklch(0.972, 0.006, hue),
        surface: Colors.white,
        blobs: [
          oklch(0.92, chroma * 0.35, hue, 0.8),
          oklch(0.93, chroma * 0.25, hue + 20, 0.7),
          oklch(0.96, chroma * 0.15, hue, 0.6),
        ],
        ink: oklch(0.22, 0.03, hue),
        ink2: oklch(0.45, 0.03, hue),
        ink3: oklch(0.56, 0.025, hue),
        glass: const Color(0x8Fffffff),
        glassStrong: const Color(0xCCffffff),
        glassSunken: oklch(0.5, 0.04, hue, 0.07),
        stroke: const Color(0xE6ffffff),
        stroke2: oklch(0.5, 0.04, hue, 0.14),
        shadowColor: oklch(0.45, 0.08, hue, 0.13),
        glowColor: oklch(0.50, chroma, hue, 0.36),
        ok: oklch(0.47, 0.12, 155), okSoft: oklch(0.93, 0.055, 155),
        warn: oklch(0.50, 0.12, 65), warnSoft: oklch(0.94, 0.06, 85),
        danger: oklch(0.50, 0.19, 25), dangerSoft: oklch(0.94, 0.04, 25),
      );
    }
    return GlassTokens(
      brightness: brightness, hue: hue, chroma: chroma,
      brand: oklch(0.56, chroma, hue),
      brandStrong: oklch(0.80, chroma * 0.65, hue),
      brandSoft: oklch(0.32, chroma * 0.45, hue),
      fillStart: oklch(0.54, chroma, hue),
      fillEnd: oklch(0.44, chroma, hue + 10),
      onBrand: Colors.white,
      background: oklch(0.16, 0.03, hue),
      surface: oklch(0.21, 0.035, hue),
      blobs: [
        oklch(0.42, 0.13, nightHue, 0.75),
        oklch(0.50, chroma * 1.2, hue, 0.38),
        oklch(0.55, 0.15, nightHue + 15, 0.35),
      ],
      ink: oklch(0.97, 0.01, nightHue),
      ink2: oklch(0.83, 0.03, nightHue),
      ink3: oklch(0.72, 0.035, nightHue),
      glass: oklch(0.85, 0.07, nightHue, 0.09),
      glassStrong: oklch(0.85, 0.07, nightHue, 0.17),
      glassSunken: const Color(0x3D000000),
      stroke: oklch(0.92, 0.05, nightHue, 0.22),
      stroke2: oklch(0.92, 0.05, nightHue, 0.11),
      shadowColor: const Color(0x73000000),
      glowColor: oklch(0.54, chroma, hue, 0.45),
      ok: oklch(0.84, 0.14, 155), okSoft: oklch(0.84, 0.14, 155, 0.15),
      warn: oklch(0.86, 0.13, 85), warnSoft: oklch(0.86, 0.13, 85, 0.15),
      danger: oklch(0.78, 0.15, 22), dangerSoft: oklch(0.78, 0.15, 22, 0.17),
    );
  }

  final Brightness brightness;
  final double hue;

  /// How saturated the brand is; each brand colour has its own.
  final double chroma;

  /// Bright brand: rings, progress, chart fills, glows.
  final Color brand;

  /// Brand that reads as text and icons on a surface.
  final Color brandStrong;
  final Color brandSoft;

  /// The two ends of the filled brand gradient (primary button, hero panel).
  final Color fillStart, fillEnd;
  final Color onBrand;

  /// The flat colour under the backdrop, and the opaque colour of dialogs, sheets, and menus.
  final Color background, surface;

  /// Three soft lights painted over [background]: top start, bottom end, top end.
  final List<Color> blobs;
  final Color ink, ink2, ink3;
  final Color glass, glassStrong, glassSunken;
  final Color stroke, stroke2;
  final Color shadowColor, glowColor;
  final Color ok, okSoft, warn, warnSoft, danger, dangerSoft;

  bool get isDark => brightness == Brightness.dark;

  LinearGradient get fill => LinearGradient(
      begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd, colors: [fillStart, fillEnd]);

  List<BoxShadow> get shadow => [BoxShadow(color: shadowColor, blurRadius: 34, offset: const Offset(0, 14))];

  List<BoxShadow> get glow => isDark
      ? [BoxShadow(color: glowColor, blurRadius: 30)]
      : [BoxShadow(color: glowColor, blurRadius: 24, offset: const Offset(0, 10))];

  /// Text colour and soft background for a [tone].
  ({Color foreground, Color background}) tone(GlassTone tone) => switch (tone) {
    GlassTone.neutral => (foreground: ink2, background: glassSunken),
    GlassTone.brand => (foreground: brandStrong, background: brandSoft),
    GlassTone.ok => (foreground: ok, background: okSoft),
    GlassTone.warn => (foreground: warn, background: warnSoft),
    GlassTone.danger => (foreground: danger, background: dangerSoft),
  };

  @override
  GlassTokens copyWith() => this;

  @override
  GlassTokens lerp(GlassTokens? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return GlassTokens(
      brightness: t < 0.5 ? brightness : other.brightness, hue: t < 0.5 ? hue : other.hue,
      chroma: t < 0.5 ? chroma : other.chroma,
      brand: mix(brand, other.brand), brandStrong: mix(brandStrong, other.brandStrong),
      brandSoft: mix(brandSoft, other.brandSoft),
      fillStart: mix(fillStart, other.fillStart), fillEnd: mix(fillEnd, other.fillEnd),
      onBrand: mix(onBrand, other.onBrand),
      background: mix(background, other.background), surface: mix(surface, other.surface),
      blobs: [for (var i = 0; i < blobs.length; i++) mix(blobs[i], other.blobs[i])],
      ink: mix(ink, other.ink), ink2: mix(ink2, other.ink2), ink3: mix(ink3, other.ink3),
      glass: mix(glass, other.glass), glassStrong: mix(glassStrong, other.glassStrong),
      glassSunken: mix(glassSunken, other.glassSunken),
      stroke: mix(stroke, other.stroke), stroke2: mix(stroke2, other.stroke2),
      shadowColor: mix(shadowColor, other.shadowColor), glowColor: mix(glowColor, other.glowColor),
      ok: mix(ok, other.ok), okSoft: mix(okSoft, other.okSoft),
      warn: mix(warn, other.warn), warnSoft: mix(warnSoft, other.warnSoft),
      danger: mix(danger, other.danger), dangerSoft: mix(dangerSoft, other.dangerSoft),
    );
  }
}

extension GlassContext on BuildContext {
  /// The glass tokens of the current theme.
  GlassTokens get glass => Theme.of(this).extension<GlassTokens>()!;
}
