import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Radii of the system.
abstract final class GlassRadius {
  static const double sm = 12, md = 16, lg = 24, xl = 32;
}

/// A Material theme built from one brand [hue] for the given [brightness].
///
/// [fontFamily] must be registered by the app. [bodySize] is the body text size; 16 suits Tajawal, the
/// app's typeface (D65).
ThemeData glassTheme({
  required Brightness brightness, double hue = 266, double chroma = 0.20, String? fontFamily, double bodySize = 17,
  bool solid = false,
}) {
  final g = GlassTokens.from(brightness: brightness, hue: hue, chroma: chroma, solid: solid);
  final primary = g.brand;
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

  // Fields are a recessed fill with no outline; focus and errors draw one (D65).
  OutlineInputBorder field(Color color, [double width = 1.5]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(GlassRadius.md), borderSide: BorderSide(color: color, width: width));
  const flat = Colors.transparent;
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
    splashFactory: InkRipple.splashFactory,
    shadowColor: flat,
    iconTheme: IconThemeData(color: g.ink2),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent, foregroundColor: g.ink, elevation: 0, scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent, centerTitle: true, titleTextStyle: textTheme.titleLarge,
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      backgroundColor: primary, foregroundColor: g.onBrand, minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 20), shape: pill, textStyle: textTheme.labelLarge,
      elevation: 0, shadowColor: flat,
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
      backgroundColor: primary, foregroundColor: g.onBrand, shape: pill, elevation: 0, focusElevation: 0,
      hoverElevation: 0, highlightElevation: 0, extendedTextStyle: textTheme.labelLarge,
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
      filled: true, fillColor: g.glassSunken,
      border: field(flat), enabledBorder: field(flat), disabledBorder: field(flat),
      focusedBorder: field(g.brand), errorBorder: field(g.danger), focusedErrorBorder: field(g.danger, 2),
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
      backgroundColor: g.surface, surfaceTintColor: Colors.transparent, elevation: 0, shadowColor: flat,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28), side: BorderSide(color: g.stroke)),
      titleTextStyle: textTheme.titleLarge, contentTextStyle: textTheme.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: g.background, surfaceTintColor: Colors.transparent, elevation: 0, modalElevation: 0,
      shadowColor: flat, modalBackgroundColor: g.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: g.surface, surfaceTintColor: Colors.transparent, textStyle: textTheme.bodyMedium, elevation: 0,
      shadowColor: flat,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GlassRadius.md + 2), side: BorderSide(color: g.stroke)),
    ),
    // Until the app's own calendar and time wheel replace them (D73, D74), the stock pickers at least
    // take the app's shape and colours.
    datePickerTheme: DatePickerThemeData(
      backgroundColor: g.surface, surfaceTintColor: Colors.transparent, elevation: 0, shadowColor: flat,
      headerBackgroundColor: primary, headerForegroundColor: g.onBrand,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28), side: BorderSide(color: g.stroke)),
      dayShape: const WidgetStatePropertyAll(CircleBorder()),
      todayBorder: BorderSide(color: primary, width: 2),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: g.surface, elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28), side: BorderSide(color: g.stroke)),
      hourMinuteShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(GlassRadius.md)),
      dayPeriodShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(GlassRadius.md)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: g.ink, behavior: SnackBarBehavior.floating, elevation: 0,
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
