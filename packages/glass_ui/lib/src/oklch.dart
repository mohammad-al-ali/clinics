import 'dart:math' as math;
import 'dart:ui';

/// A colour from OKLCH: [lightness] 0–1, [chroma] about 0–0.37, [hue] in degrees.
///
/// Chroma is reduced until the colour fits sRGB, so any hue gives a displayable colour of the
/// requested lightness. That is what lets one brand hue drive a whole palette.
Color oklch(double lightness, double chroma, double hue, [double opacity = 1]) {
  var c = chroma;
  for (var i = 0; i < 24; i++) {
    final rgb = _linearRgb(lightness, c, hue);
    if (rgb.every((v) => v >= -0.0005 && v <= 1.0005)) return _toColor(rgb, opacity);
    c *= 0.92;
  }
  return _toColor(_linearRgb(lightness, 0, hue), opacity);
}

List<double> _linearRgb(double l, double c, double h) {
  final radians = h * math.pi / 180;
  final a = c * math.cos(radians), b = c * math.sin(radians);
  final l_ = l + 0.3963377774 * a + 0.2158037573 * b;
  final m_ = l - 0.1055613458 * a - 0.0638541728 * b;
  final s_ = l - 0.0894841775 * a - 1.2914855480 * b;
  final lc = l_ * l_ * l_, mc = m_ * m_ * m_, sc = s_ * s_ * s_;
  return [
    4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc,
    -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc,
    -0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc,
  ];
}

Color _toColor(List<double> linear, double opacity) {
  int channel(double v) {
    final x = v.clamp(0.0, 1.0);
    final encoded = x <= 0.0031308 ? 12.92 * x : 1.055 * math.pow(x, 1 / 2.4) - 0.055;
    return (encoded * 255).round().clamp(0, 255);
  }
  return Color.fromRGBO(channel(linear[0]), channel(linear[1]), channel(linear[2]), opacity);
}
