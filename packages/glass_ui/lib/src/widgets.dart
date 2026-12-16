import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'tokens.dart';

/// The page background: a flat colour with three soft lights. Glass needs it behind.
///
/// Put one behind every route. [GlassPageRoute] does that.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return CustomPaint(
      painter: _BackdropPainter(g.background, g.blobs, Directionality.of(context)),
      child: child,
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter(this.background, this.blobs, this.direction);

  final Color background;
  final List<Color> blobs;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    // Positions follow tokens.css: top start, bottom end, top end. "Start" is the right in RTL.
    final rtl = direction == TextDirection.rtl;
    double x(double startFraction) => size.width * (rtl ? 1 - startFraction : startFraction);
    void light(Color color, Offset center, double radius) {
      final shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, Paint()..shader = shader);
    }
    final reach = size.longestSide;
    light(blobs[0], Offset(x(0.08), 0), reach * 0.55);
    light(blobs[1], Offset(x(1), size.height), reach * 0.5);
    light(blobs[2], Offset(x(0.85), size.height * 0.1), reach * 0.38);
  }

  @override
  bool shouldRepaint(_BackdropPainter old) =>
      old.background != background || old.blobs != blobs || old.direction != direction;
}

/// A page route whose page sits on a [GlassBackdrop], so every screen is opaque during transitions.
class GlassPageRoute<T> extends MaterialPageRoute<T> {
  GlassPageRoute({required WidgetBuilder builder, super.settings, super.fullscreenDialog})
      : super(builder: (context) => GlassBackdrop(child: builder(context)));
}

/// A small status label. Never colour alone: it always carries text, and usually an icon.
class GlassTag extends StatelessWidget {
  const GlassTag(this.text, {super.key, this.icon, this.tone = GlassTone.neutral});

  final String text;
  final IconData? icon;
  final GlassTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.glass.tone(tone);
    final style = Theme.of(context).textTheme.labelSmall!
        .copyWith(color: colors.foreground, fontWeight: FontWeight.w700, height: 1.4);
    return DecoratedBox(
      decoration: BoxDecoration(color: colors.background, borderRadius: BorderRadius.circular(999)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 15, color: colors.foreground), const SizedBox(width: 4)],
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
        ]),
      ),
    );
  }
}
