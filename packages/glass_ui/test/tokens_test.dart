import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_ui/glass_ui.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// What a translucent [top] looks like over an opaque [under].
Color _over(Color top, Color under) => Color.alphaBlend(top, under);

void main() {
  // The promise of the system: any brand hue gives readable text in both themes.
  for (final brightness in Brightness.values) {
    for (final hue in [0.0, 70.0, 150.0, 188.0, 250.0, 295.0, 350.0]) {
      test('${brightness.name} theme at hue $hue keeps text readable', () {
        final g = GlassTokens.from(brightness: brightness, hue: hue);
        final panel = _over(g.glassStrong, g.background);
        expect(_contrast(g.ink, panel), greaterThanOrEqualTo(7), reason: 'primary text');
        expect(_contrast(g.ink2, panel), greaterThanOrEqualTo(4.5), reason: 'secondary text');
        expect(_contrast(g.ink3, panel), greaterThanOrEqualTo(4.5), reason: 'placeholder text');
        expect(_contrast(g.brandStrong, panel), greaterThanOrEqualTo(4.5), reason: 'brand text');
        expect(_contrast(g.onBrand, g.fillEnd), greaterThanOrEqualTo(4.5), reason: 'text on the filled button');
        expect(_contrast(g.onBrand, g.fillStart), greaterThanOrEqualTo(3), reason: 'bold text on the light end');
        for (final tone in GlassTone.values) {
          final colors = g.tone(tone);
          expect(_contrast(colors.foreground, _over(colors.background, panel)), greaterThanOrEqualTo(4.5),
              reason: '${tone.name} tag');
        }
      });
    }
  }

  test('oklch matches known sRGB values', () {
    expect(oklch(1, 0, 0).toARGB32(), 0xffffffff);
    expect(oklch(0, 0, 0).toARGB32(), 0xff000000);
    // Pure sRGB red is oklch(0.628 0.2577 29.23).
    final red = oklch(0.628, 0.2577, 29.23);
    expect((red.r * 255).round(), closeTo(255, 2));
    expect((red.g * 255).round(), closeTo(0, 4));
    expect((red.b * 255).round(), closeTo(0, 4));
  });
}
