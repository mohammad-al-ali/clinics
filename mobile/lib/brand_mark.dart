import 'package:material_ui/material_ui.dart';

/// The app's mark (D102): a tooth cut open to show its layers. The white outer one is the enamel, «مينا».
/// The same drawing as the launcher icon (scripts/make_launcher_icons.py), without its background.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: CustomPaint(size: Size.square(size), painter: const _MarkPainter()));
}

/// The tooth's outline alone in one colour: a faint shape behind a header.
class ToothShape extends StatelessWidget {
  const ToothShape({super.key, required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: CustomPaint(size: Size.square(size), painter: _ShapePainter(color)));
}

class _ShapePainter extends CustomPainter {
  const _ShapePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 54;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(unit)
      ..translate(-54, -54)
      ..drawPath(_MarkPainter._layer(1.15, 1.15, 54), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ShapePainter old) => old.color != color;
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  // The outline on the icon's 108-unit canvas: the start, then cubic curves of three points each.
  static const _outline = <double>[
    54, 38,
    50, 33.5, 43, 32, 38.5, 35.5, 34, 39, 33, 45, 34.5, 51, 36, 57, 38, 60, 39, 66,
    40, 72, 41, 76, 44.5, 76, 48, 76, 48.5, 70, 50, 65, 51, 61, 52.5, 60, 54, 60,
    55.5, 60, 57, 61, 58, 65, 59.5, 70, 60, 76, 63.5, 76, 67, 76, 68, 72, 69, 66,
    70, 60, 72, 57, 73.5, 51, 75, 45, 74, 39, 69.5, 35.5, 65, 32, 58, 33.5, 54, 38,
  ];

  /// The outline scaled about (54, 54) and moved so its centre sits at [centreY].
  static Path _layer(double scaleX, double scaleY, double centreY) {
    double x(int i) => 54 + (_outline[i] - 54) * scaleX;
    double y(int i) => centreY + (_outline[i] - 54) * scaleY;
    final path = Path()..moveTo(x(0), y(1));
    for (var i = 2; i < _outline.length; i += 6) {
      path.cubicTo(x(i), y(i + 1), x(i + 2), y(i + 3), x(i + 4), y(i + 5));
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    // The enamel spans about 48 x 51 units around (54, 54); 54 units fill the box.
    final unit = size.shortestSide / 54;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(unit)
      ..translate(-54, -54)
      ..drawPath(_layer(1.15, 1.15, 54), Paint()..color = const Color(0xFFFFFFFF))
      ..drawPath(_layer(0.72, 0.62, 49.6), Paint()..color = const Color(0xFF5DCAA5))
      ..drawOval(Rect.fromCenter(center: const Offset(54, 45.6), width: 15.8, height: 10.5),
          Paint()..color = const Color(0xFFD85A30));
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => false;
}
