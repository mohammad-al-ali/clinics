import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Radii of the system.
abstract final class GlassRadius {
  static const double sm = 12, md = 16, lg = 24, xl = 32;
}

/// A Material theme built from one brand [hue] for the given [brightness].
///
/// [fontFamily] must be registered by the app. [bodySize] is the body text size; the default 17
/// suits faces that draw small, such as Amiri.
ThemeData glassTheme({
  required Brightness brightness, double hue = 266, double chroma = 0.20, String? fontFamily, double bodySize = 17,
}) {
  final g = GlassTokens.from(brightness: brightness, hue: hue, chroma: chroma);
  final primary = g.isDark ? g.brand : g.brandStrong;
  TextStyle text(double size, FontWeight weight, {Color? color, double height = 1.5}) =>
      TextStyle(fontFamily: fontFamily, fontSize: size, fontWeight: weight, color: color ?? g.ink, height: height);

  final scheme = ColorScheme.fromSeed(seedColor: g.brandStrong, brightness: brightness).copyWith(
    primary: primary, onPrimary: g.onBrand,
    primaryContainer: g.brandSoft, onPrimaryContainer: g.brandStrong,
    secondary: primary, onSecondary: g.onBrand,
    secondaryContainer: g.brandSoft, onSecondaryContainer: g.brandStrong,
    surface: g.surface, onSurface: g.ink, onSurfaceVariant: g.ink2,
    surfaceContainerLowest: g.surface, surfaceContainerLow: g.surface, surfaceContainer: g.surface,
    surfaceContainerHigh: g.surface, surfaceContainerHighest: g.glassSunken,
    outline: g.ink3, outlineVariant: g.stroke2,
    error: g.danger, onError: g.isDark ? g.onBrand : Colors.white,
    errorContainer: g.dangerSoft, onErrorContainer: g.danger,
    inverseSurface: g.ink, onInverseSurface: g.background, surfaceTint: Colors.transparent,
  );

  final textTheme = TextTheme(
    displaySmall: text(bodySize + 19, FontWeight.w700, height: 1.4),
    headlineMedium: text(bodySize + 14, FontWeight.w700, height: 1.4),
    headlineSmall: text(bodySize + 10, FontWeight.w700, height: 1.45),
    titleLarge: text(bodySize + 6, FontWeight.w700, height: 1.45),
    titleMedium: text(bodySize + 2, FontWeight.w700),
    titleSmall: text(bodySize, FontWeight.w700),
    bodyLarge: text(bodySize + 1, FontWeight.w400),
    bodyMedium: text(bodySize, FontWeight.w400),
    bodySmall: text(bodySize - 2, FontWeight.w400, color: g.ink2),
    labelLarge: text(bodySize, FontWeight.w700),
    labelMedium: text(bodySize - 2, FontWeight.w700),
    labelSmall: text(bodySize - 3.5, FontWeight.w400, color: g.ink2),
  );

  OutlineInputBorder field(Color color, [double width = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(GlassRadius.md), borderSide: BorderSide(color: color, width: width));
  const pill = StadiumBorder();

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: fontFamily,
    colorScheme: scheme,
    textTheme: textTheme,
    extensions: [g],
    // Pages are transparent: GlassBackdrop paints behind each route.
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: g.surface,
    dividerColor: g.stroke2,
    splashFactory: InkSparkle.splashFactory,
    iconTheme: IconThemeData(color: g.ink2),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent, foregroundColor: g.ink, elevation: 0, scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent, centerTitle: true, titleTextStyle: textTheme.titleLarge,
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      backgroundColor: primary, foregroundColor: g.onBrand, minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 20), shape: pill, textStyle: textTheme.labelLarge,
      elevation: 3, shadowColor: g.glowColor,
    )),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      backgroundColor: g.glassStrong, foregroundColor: g.ink, minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 20), shape: pill, textStyle: textTheme.labelLarge,
      side: BorderSide(color: g.stroke),
    )),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(
      foregroundColor: g.brandStrong, minimumSize: const Size(0, 44), shape: pill, textStyle: textTheme.labelLarge,
    )),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(
      foregroundColor: g.ink, minimumSize: const Size(44, 44),
    )),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: primary, foregroundColor: g.onBrand, shape: pill, elevation: 4,
      extendedTextStyle: textTheme.labelLarge,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: g.glass, selectedColor: primary, disabledColor: g.glassSunken,
      checkmarkColor: g.onBrand, shape: pill, side: BorderSide(color: g.stroke),
      labelStyle: textTheme.bodySmall!.copyWith(color: g.ink2, fontSize: bodySize - 1),
      secondaryLabelStyle: textTheme.bodySmall!.copyWith(color: g.onBrand, fontSize: bodySize - 1),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(style: ButtonStyle(
      textStyle: WidgetStatePropertyAll(textTheme.bodySmall!.copyWith(fontSize: bodySize - 1)),
      side: WidgetStatePropertyAll(BorderSide(color: g.stroke2)),
      backgroundColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? g.brandSoft : g.glassSunken),
      foregroundColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? g.brandStrong : g.ink2),
    )),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: g.glassStrong,
      border: field(g.stroke), enabledBorder: field(g.stroke),
      focusedBorder: field(g.brand, 2), errorBorder: field(g.danger), focusedErrorBorder: field(g.danger, 2),
      hintStyle: textTheme.bodyMedium!.copyWith(color: g.ink3),
      labelStyle: textTheme.bodyMedium!.copyWith(color: g.ink2),
      prefixIconColor: g.ink2, suffixIconColor: g.ink2,
    ),
    cardTheme: CardThemeData(
      color: g.glass, elevation: 0, margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GlassRadius.lg), side: BorderSide(color: g.stroke)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: g.brandStrong, textColor: g.ink,
      titleTextStyle: textTheme.bodyLarge, subtitleTextStyle: textTheme.bodySmall,
    ),
    dividerTheme: DividerThemeData(color: g.stroke2, thickness: 1, space: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: g.surface, surfaceTintColor: Colors.transparent, elevation: 0,
      indicatorColor: g.brandSoft,
      iconTheme: WidgetStateProperty.resolveWith((states) =>
          IconThemeData(color: states.contains(WidgetState.selected) ? g.brandStrong : g.ink3)),
      labelTextStyle: WidgetStateProperty.resolveWith((states) => text(
          bodySize - 3.5, states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400,
          color: states.contains(WidgetState.selected) ? g.brandStrong : g.ink3)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent, indicatorColor: g.brandSoft,
      selectedIconTheme: IconThemeData(color: g.brandStrong), unselectedIconTheme: IconThemeData(color: g.ink3),
      selectedLabelTextStyle: text(bodySize - 1, FontWeight.w700, color: g.brandStrong),
      unselectedLabelTextStyle: text(bodySize - 1, FontWeight.w400, color: g.ink2),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: g.surface, surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: textTheme.titleLarge, contentTextStyle: textTheme.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: g.surface, surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: g.surface, surfaceTintColor: Colors.transparent, textStyle: textTheme.bodyMedium,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(GlassRadius.md)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: g.ink, behavior: SnackBarBehavior.floating,
      contentTextStyle: textTheme.bodyMedium!.copyWith(color: g.background),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(GlassRadius.md)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: g.brand, linearTrackColor: g.glassSunken),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? primary : g.glassSunken),
      trackOutlineColor: WidgetStatePropertyAll(g.stroke2),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? primary : Colors.transparent),
      checkColor: WidgetStatePropertyAll(g.onBrand), side: BorderSide(color: g.ink3, width: 1.5),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: g.ink, borderRadius: BorderRadius.circular(8)),
      textStyle: textTheme.labelSmall!.copyWith(color: g.background),
    ),
  );
}
