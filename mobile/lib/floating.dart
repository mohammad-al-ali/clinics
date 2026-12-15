import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

// The floating look of D62, approved with the staff screen (D63): cards that float on the backdrop
// with a soft wide shadow instead of an outline, large corners, filled icons in a few clear colours,
// and feedback on press. Colours come from `context.glass`.

/// A few clear colours for icons. They mark kinds of things and do not follow the brand colour.
enum IconTint {
  sky(0.68, 0.14, 250),
  coral(0.68, 0.17, 22),
  amber(0.79, 0.15, 75),
  teal(0.72, 0.12, 180),
  violet(0.64, 0.16, 285),
  slate(0.66, 0.03, 265);

  const IconTint(this.lightness, this.chroma, this.hue);

  final double lightness, chroma, hue;

  Color get color => oklch(lightness, chroma, hue);
}

/// The colour that fills a primary pill: the theme's primary colour.
Color pillFill(GlassTokens g) => g.isDark ? g.brand : g.brandStrong;

/// A surface that floats: no outline in the light theme, a soft wide shadow tinted by the brand.
/// The border keeps one width so that selecting a card never moves its content.
BoxDecoration floating(GlassTokens g, {double radius = 26, bool selected = false, Color? color}) => BoxDecoration(
  color: color ?? g.surface,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(width: 2, color: selected ? g.brandStrong : g.isDark ? g.stroke2 : Colors.transparent),
  boxShadow: g.isDark
      ? [BoxShadow(color: g.shadowColor, blurRadius: 20, offset: const Offset(0, 8))]
      : [
          BoxShadow(color: g.brandStrong.withValues(alpha: 0.10), blurRadius: 30, offset: const Offset(0, 12)),
          BoxShadow(color: g.ink.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 1)),
        ],
);

/// Feedback on press: the child sinks a little while the finger is down, with a light haptic tick.
/// It is a button for screen readers, takes keyboard focus, and activates with Enter or Space. Without
/// [onTap] it is shown as it is and does nothing. Texts inside become the button's label.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.label, this.selected, this.radius = 26});

  final Widget child;
  final VoidCallback? onTap;

  /// Read before the texts inside, for a child that has none or not enough.
  final String? label;

  /// For choices such as a filter or a template: read out as selected or not.
  final bool? selected;

  /// The corners of the keyboard focus ring.
  final double radius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool down = false, focused = false;

  void _set(bool value) {
    if (widget.onTap != null && down != value) setState(() => down = value);
  }

  void _activate() {
    HapticFeedback.selectionClick();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      container: true, button: enabled, enabled: enabled ? true : null, selected: widget.selected,
      label: widget.label,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (value) => setState(() => focused = value),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          _activate();
          return null;
        })},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _set(true),
          onTapUp: (_) => _set(false),
          onTapCancel: () => _set(false),
          onTap: enabled ? _activate : null,
          child: AnimatedScale(
            scale: down ? 0.96 : 1, duration: const Duration(milliseconds: 120), curve: Curves.easeOut,
            child: AnimatedOpacity(
              opacity: down ? 0.82 : 1, duration: const Duration(milliseconds: 120),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(widget.radius),
                  border: focused ? Border.all(color: context.glass.brand, width: 2.5) : null,
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A pill button. A filled one is the screen's main action; an unfilled one floats. Without [onTap]
/// it is shown faded and does nothing.
class PillButton extends StatelessWidget {
  const PillButton(this.label, {super.key, this.onTap, this.filled = false, this.icon, this.height = 54,
    this.lifted = false, this.fill});

  final String label;
  final VoidCallback? onTap;
  final bool filled;
  final IconData? icon;
  final double height;

  /// A wide brand glow under a filled pill that floats over the page.
  final bool lifted;

  /// Another fill for a filled pill, such as the danger colour for an action that removes something.
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final fill = this.fill ?? pillFill(g);
    final ink = filled ? g.onBrand : g.ink;
    return Opacity(opacity: onTap == null ? 0.4 : 1, child: Pressable(
      onTap: onTap, radius: height / 2,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: filled
            ? BoxDecoration(color: fill, borderRadius: BorderRadius.circular(height / 2), boxShadow: lifted
                ? [BoxShadow(color: fill.withValues(alpha: g.isDark ? 0.35 : 0.38), blurRadius: 26,
                    offset: const Offset(0, 12))]
                : null)
            : floating(g, radius: height / 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (icon != null) ...[Icon(icon, size: 22, color: ink), const SizedBox(width: 10)],
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: ink, fontSize: height >= 60 ? 19 : 17, fontWeight: FontWeight.w700))),
        ]),
      ),
    ));
  }
}

/// A switch read out with [label], since a bare switch has no name of its own.
class LabelledSwitch extends StatelessWidget {
  const LabelledSwitch({super.key, required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(child: Semantics(label: label,
      child: Switch(value: value, onChanged: onChanged)));
}
