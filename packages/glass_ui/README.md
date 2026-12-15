# glass_ui

The Flutter side of the [glass design system](../../design-system/README.md):
one brand hue, matching light and dark themes, and a few glass widgets. It has
no dependency on the clinic app, so another app can use it as it is.

Status: built on 2026-11-26. `flutter test` passes (15 tests, including text
contrast for seven hues in both themes). Not yet checked on a low-end phone.

## Use it

```yaml
dependencies:
  glass_ui:
    path: ../packages/glass_ui   # or copy the folder into the other project
```

```dart
MaterialApp(
  theme: glassTheme(brightness: Brightness.light, hue: 266, chroma: 0.20, fontFamily: 'Tajawal'),
  darkTheme: glassTheme(brightness: Brightness.dark, hue: 266, chroma: 0.20, fontFamily: 'Tajawal'),
  home: const GlassBackdrop(child: HomePage()),
);
```

- Change `hue` (OKLCH degrees) to rebrand: 188 teal-mint, 250 blue, 295 violet, 150 green.
- The app registers its own font; pass its family name, or omit it.
- Pages are transparent. Push them with `GlassPageRoute` so each one paints the backdrop.
- Read colours with `context.glass` (`GlassTokens`). Do not hard-code colours.

## What is in it

| API | Purpose |
| --- | --- |
| `oklch()` | OKLCH to sRGB, with chroma reduced to fit the gamut |
| `GlassTokens` | Every colour for one brightness, as a `ThemeExtension` |
| `glassTheme()` | A Material 3 `ThemeData` with buttons, fields, chips, navigation, dialogs |
| `GlassBackdrop`, `GlassPageRoute` | The background with three soft lights |
| `GlassSurface` | Frosted panel; `strong`, `sunken`, `selected`, optional real `blur` |
| `GlassHero` | The one brand-filled panel of a screen |
| `GlassButton` | The gradient primary button; one per screen |
| `GlassTag`, `GlassTone` | Status labels: neutral, brand, ok, warn, danger |

## Limits

- `GlassSurface(blur: true)` uses `BackdropFilter`, which is costly. Keep it for a few fixed surfaces.
- Token values mirror `design-system/tokens.css`. Change both together.
