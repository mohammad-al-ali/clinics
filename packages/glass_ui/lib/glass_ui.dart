/// Glass design system: one brand hue, light and dark themes, a few glass widgets.
///
/// ```dart
/// MaterialApp(
///   theme: glassTheme(brightness: Brightness.light, hue: 266, chroma: 0.20, fontFamily: 'Tajawal'),
///   darkTheme: glassTheme(brightness: Brightness.dark, hue: 266, chroma: 0.20, fontFamily: 'Tajawal'),
///   home: const GlassBackdrop(child: HomePage()),
/// );
/// ```
/// Push pages with [GlassPageRoute] and read colours with `context.glass`.
library;

export 'src/oklch.dart';
export 'src/theme.dart';
export 'src/tokens.dart';
export 'src/widgets.dart';
