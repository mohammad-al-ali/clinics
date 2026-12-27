import 'package:material_ui/material_ui.dart';

import 'oklch.dart';

/// The meaning a tag, notice, or tooth state carries. Always shown with an icon and a word too.
enum GlassTone { neutral, brand, ok, warn, danger }

/// Every colour of the system for one brightness, derived from a brand hue and its chroma.
///
/// The bold colourful direction of D65: a tinted flat background, solid surfaces separated by colour
/// and a hairline, and a saturated two-colour brand fill that carries white text. There is no glow
/// or shadow anywhere (D70). The brand is any hue the user picks (D67); the lightness of each role is
/// fixed here so that text stays readable in both themes.
///
/// Mirrors `design/mockups/screens.css`. Read it with `context.glass`.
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
  /// blue.
  factory GlassTokens.from({required Brightness brightness, double hue = 266, double chroma = 0.20,
      bool solid = false}) {
    const clear = Color(0x00000000);
    if (brightness == Brightness.light) {
      final line = oklch(0.915, 0.016, hue);
      return GlassTokens(
        brightness: brightness, hue: hue, chroma: chroma,
        brand: oklch(0.52, chroma, hue),
        brandStrong: oklch(0.42, chroma * 0.85, hue),
        brandSoft: oklch(0.93, chroma * 0.22, hue),
        fillStart: oklch(0.52, chroma, hue),
        // A solid brand is one flat colour: both ends of the fill are the same.
        fillEnd: solid ? oklch(0.52, chroma, hue) : oklch(0.50, chroma, _fillEndHue(hue)),
        onBrand: Colors.white,
        background: oklch(0.968, 0.01, hue),
        surface: Colors.white,
        blobs: const [clear, clear, clear],
        ink: oklch(0.22, 0.04, hue),
        ink2: oklch(0.45, 0.04, hue),
        ink3: oklch(0.56, 0.035, hue),
        glass: Colors.white,
        glassStrong: Colors.white,
        glassSunken: oklch(0.94, 0.014, hue),
        stroke: line,
        stroke2: line,
        shadowColor: clear,
        glowColor: clear,
        ok: oklch(0.47, 0.12, 155), okSoft: oklch(0.93, 0.055, 155),
        warn: oklch(0.50, 0.12, 65), warnSoft: oklch(0.94, 0.06, 85),
        danger: oklch(0.50, 0.19, 25), dangerSoft: oklch(0.94, 0.04, 25),
      );
    }
    final surface = oklch(0.225, 0.037, hue);
    final line = oklch(0.30, 0.04, hue);
    return GlassTokens(
      brightness: brightness, hue: hue, chroma: chroma,
      brand: oklch(0.60, chroma, hue),
      brandStrong: oklch(0.86, chroma * 0.4, hue),
      brandSoft: oklch(0.31, chroma * 0.42, hue),
      fillStart: oklch(0.60, chroma, hue),
      fillEnd: solid ? oklch(0.60, chroma, hue) : oklch(0.52, chroma, _fillEndHue(hue)),
      onBrand: Colors.white,
      background: oklch(0.165, 0.03, hue),
      surface: surface,
      blobs: const [clear, clear, clear],
      ink: oklch(0.96, 0.01, hue),
      ink2: oklch(0.78, 0.03, hue),
      ink3: oklch(0.67, 0.035, hue),
      glass: surface,
      glassStrong: surface,
      glassSunken: oklch(0.19, 0.033, hue),
      stroke: line,
      stroke2: line,
      shadowColor: clear,
      glowColor: clear,
      ok: oklch(0.84, 0.14, 155), okSoft: oklch(0.84, 0.14, 155, 0.15),
      warn: oklch(0.86, 0.13, 85), warnSoft: oklch(0.86, 0.13, 85, 0.15),
      danger: oklch(0.78, 0.15, 22), dangerSoft: oklch(0.78, 0.15, 22, 0.17),
    );
  }

  final Brightness brightness;
  final double hue;

  /// How saturated the brand is; each brand colour has its own.
  final double chroma;

  /// Bright brand: rings, progress, chart fills, solid buttons.
  final Color brand;

  /// Brand that reads as text and icons on a surface.
  final Color brandStrong;
  final Color brandSoft;

  /// The two ends of the filled brand gradient (primary button, hero panel).
  final Color fillStart, fillEnd;
  final Color onBrand;

  /// The flat colour under the backdrop, and the opaque colour of dialogs, sheets, and menus.
  final Color background, surface;

  /// Kept for the backdrop painter; all clear since the background is flat (D70).
  final List<Color> blobs;
  final Color ink, ink2, ink3;

  /// Card fills ([glass], [glassStrong], both the surface colour now) and the recessed fill of fields.
  final Color glass, glassStrong, glassSunken;

  /// The hairline that separates a surface from the background.
  final Color stroke, stroke2;

  /// Clear: nothing casts a shadow or glows (D70). Kept so older call sites still compile.
  final Color shadowColor, glowColor;
  final Color ok, okSoft, warn, warnSoft, danger, dangerSoft;

  bool get isDark => brightness == Brightness.dark;

  LinearGradient get fill => LinearGradient(
      begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd, colors: [fillStart, fillEnd]);

  /// Always empty (D70).
  List<BoxShadow> get shadow => const [];

  /// Always empty (D70).
  List<BoxShadow> get glow => const [];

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

/// Where the brand fill ends: further round the wheel, so blue runs into violet. Warm hues run back
/// towards red instead, because forwards they would turn olive.
double _fillEndHue(double hue) => hue % 360 >= 20 && hue % 360 < 125 ? hue - 32 : hue + 38;

extension GlassContext on BuildContext {
  /// The glass tokens of the current theme.
  GlassTokens get glass => Theme.of(this).extension<GlassTokens>()!;
}
