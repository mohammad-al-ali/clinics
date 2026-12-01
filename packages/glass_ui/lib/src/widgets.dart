import 'dart:ui' show ImageFilter;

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

/// A frosted panel: translucent fill, light edge, soft shadow.
///
/// [blur] turns on a real backdrop blur. It is costly, so keep it for a few fixed surfaces such
/// as navigation; the translucent fill alone reads as glass over the backdrop.
class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.child, this.padding = EdgeInsets.zero,
    this.radius = GlassRadius.lg, this.strong = false, this.sunken = false, this.blur = false,
    this.selected = false, this.onTap});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// A more opaque fill, for controls and panels that hold a lot of text.
  final bool strong;

  /// A recessed fill with no shadow, for a group inside another surface.
  final bool sunken;
  final bool blur;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final shape = BorderRadius.circular(radius);
    Widget panel = DecoratedBox(
      decoration: BoxDecoration(
        color: selected ? g.brandSoft : sunken ? g.glassSunken : strong ? g.glassStrong : g.glass,
        borderRadius: shape,
        border: Border.all(color: selected ? g.brand : sunken ? g.stroke2 : g.stroke),
        boxShadow: sunken || blur ? null : g.shadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: shape,
        clipBehavior: onTap == null ? Clip.none : Clip.antiAlias,
        child: onTap == null ? Padding(padding: padding, child: child)
            : InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
    if (blur) {
      panel = ClipRRect(borderRadius: shape,
          child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22), child: panel));
    }
    return panel;
  }
}

/// The one loud surface of a screen: a brand-filled panel for the most important thing.
class GlassHero extends StatelessWidget {
  const GlassHero({super.key, required this.child, this.padding = const EdgeInsets.all(20),
    this.radius = GlassRadius.lg});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: g.fill, borderRadius: BorderRadius.circular(radius), boxShadow: g.glow),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(children: [
          // A soft light across the top half.
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.center,
            colors: [Colors.white.withValues(alpha: 0.22), Colors.white.withValues(alpha: 0)],
          )))),
          Padding(
            padding: padding,
            child: IconTheme.merge(
              data: IconThemeData(color: g.onBrand),
              child: DefaultTextStyle.merge(
                style: theme.textTheme.bodyMedium!.copyWith(color: g.onBrand),
                child: child,
              ),
            ),
          ),
        ]),
      ),
    );
  }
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

/// The filled brand button with the gradient and glow. Use one per screen.
class GlassButton extends StatelessWidget {
  const GlassButton({super.key, required this.label, required this.onPressed, this.icon, this.expand = false});

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final enabled = onPressed != null;
    final style = Theme.of(context).textTheme.labelLarge!.copyWith(color: g.onBrand);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: g.fill, borderRadius: BorderRadius.circular(999),
            boxShadow: enabled ? g.glow : null),
        child: Material(
          type: MaterialType.transparency,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[Icon(icon, size: 20, color: g.onBrand), const SizedBox(width: 8)],
                    Flexible(child: Text(label, style: style, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
