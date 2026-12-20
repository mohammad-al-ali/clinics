import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'floating.dart';
import 'kit.dart';
import 'quick_actions.dart';
import 'theme.dart';

/// The raised round + button of the bar.
///
/// - A tap does [onTap] (a new appointment on a role that may book).
/// - Press and hold opens the quick actions in a half circle above the button. Without lifting the finger, slide it
///   onto one and let go to choose it; let go anywhere else to close them. If the finger is lifted over the button
///   itself, the half circle stays open and an action is chosen with a tap (also for a mouse, a keyboard user's
///   switch, and a screen reader, which gets a «long press» action).
/// - A role that may not book has no [onTap]: a tap opens the half circle.
class QuickAddButton extends StatefulWidget {
  const QuickAddButton({super.key, required this.actions, this.onTap, this.size = 60});

  final List<QuickAction> actions;
  final VoidCallback? onTap;
  final double size;

  /// How long the finger must rest before the half circle opens: short enough to feel immediate.
  static const holdTime = Duration(milliseconds: 320);

  @override
  State<QuickAddButton> createState() => _QuickAddButtonState();
}

class _QuickAddButtonState extends State<QuickAddButton> {
  final _portal = OverlayPortalController();
  final _highlight = ValueNotifier<int?>(null);
  late List<GlobalKey> _tiles = _keys();
  Rect _button = Rect.zero;

  /// How far from a tile's centre a finger still counts as on it.
  static const _reach = 56.0;

  /// True while the finger that opened the half circle is still down. Once it is lifted over the button it stays
  /// open and its tiles take taps.
  bool _fingerDown = false;

  List<GlobalKey> _keys() => [for (final _ in widget.actions) GlobalKey()];

  @override
  void didUpdateWidget(QuickAddButton old) {
    super.didUpdateWidget(old);
    if (old.actions.length != widget.actions.length) _tiles = _keys();
  }

  @override
  void dispose() {
    _highlight.dispose();
    super.dispose();
  }

  Rect _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return Rect.zero;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _show({required bool fingerDown}) {
    if (_portal.isShowing || widget.actions.isEmpty) return;
    final box = context.findRenderObject() as RenderBox;
    _button = box.localToGlobal(Offset.zero) & box.size;
    HapticFeedback.mediumImpact();
    _fingerDown = fingerDown;
    _highlight.value = null;
    _portal.show();
  }

  void _close() {
    if (!_portal.isShowing) return;
    _portal.hide();
    _highlight.value = null;
    _fingerDown = false;
  }

  /// The tile nearest to [point], if the finger is within reach of its centre. Tiles are round and close together,
  /// so the nearest one wins rather than the first whose box contains the point.
  int? _hit(Offset point) {
    int? best;
    var bestDistance = _reach;
    for (var i = 0; i < _tiles.length; i++) {
      final rect = _rectOf(_tiles[i]);
      if (rect.isEmpty) continue;
      final distance = (rect.center - point).distance;
      if (distance <= bestDistance) {
        best = i;
        bestDistance = distance;
      }
    }
    return best;
  }

  void _hover(Offset point) {
    if (!_fingerDown) return;
    final index = _hit(point);
    if (index != _highlight.value) {
      if (index != null) HapticFeedback.selectionClick();
      _highlight.value = index;
    }
  }

  void _release(Offset point) {
    if (!_fingerDown) return;
    final index = _hit(point);
    if (index != null) {
      _choose(index);
    } else if (_button.inflate(10).contains(point)) {
      // Lifted over the button without choosing: keep the half circle for a tap.
      _fingerDown = false;
      _highlight.value = null;
    } else {
      _close();
    }
  }

  void _choose(int index) {
    final action = widget.actions[index];
    HapticFeedback.lightImpact();
    _close();
    action.run();
  }

  void _tap() {
    final onTap = widget.onTap;
    if (onTap != null) {
      onTap();
    } else {
      _show(fingerDown: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final size = widget.size;
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (_) => _Arc(
        actions: widget.actions, keys: _tiles, button: _button, size: size, highlight: _highlight,
        onChoose: _choose, onClose: _close,
      ),
      child: Semantics(
        hint: widget.onTap == null ? null : strings.quickAddHint,
        onLongPress: () => _show(fingerDown: false),
        child: RawGestureDetector(
          gestures: {
            LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(duration: QuickAddButton.holdTime),
              (recognizer) => recognizer
                ..onLongPressStart = ((_) => _show(fingerDown: true))
                ..onLongPressMoveUpdate = ((details) => _hover(details.globalPosition))
                ..onLongPressEnd = ((details) => _release(details.globalPosition))
                ..onLongPressCancel = _close,
            ),
          },
          child: Pressable(
            radius: size / 2, onTap: _tap, label: strings.newAppointment,
            // The tooltip explains the button to a mouse; the long press is the half circle's, so the tooltip's own is off.
            child: Tooltip(
              message: widget.onTap == null ? strings.quickAddMenu : strings.newAppointment,
              triggerMode: TooltipTriggerMode.manual,
              child: Container(
                width: size, height: size,
                decoration: BoxDecoration(gradient: g.fill, shape: BoxShape.circle,
                    border: Border.all(color: g.background, width: 4)),
                child: Icon(Icons.add_rounded, size: 30, color: g.onBrand),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dimmed screen, the actions on a half circle above the button, and the button turned into a ×.
class _Arc extends StatelessWidget {
  const _Arc({required this.actions, required this.keys, required this.button, required this.size,
    required this.highlight, required this.onChoose, required this.onClose});

  final List<QuickAction> actions;
  final List<GlobalKey> keys;
  final Rect button;
  final double size;
  final ValueNotifier<int?> highlight;
  final ValueChanged<int> onChoose;
  final VoidCallback onClose;

  /// The distance of each action's centre from the button's centre, before it is cut down to fit the screen.
  static const radius = 118.0;
  static const tileWidth = 84.0;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final screen = MediaQuery.sizeOf(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // The half circle is centred a little above the button, so that the labels of the two lowest actions clear it.
    final centre = button.center - const Offset(0, 34);
    // The outermost tiles must stay on the screen: shrink the half circle on a narrow one.
    final widest = math.cos(math.pi / (2 * actions.length));
    final room = math.min(centre.dx, screen.width - centre.dx) - tileWidth / 2 - 6;
    final reach = math.min(radius, room / widest);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
      child: Focus(
        autofocus: true,
        child: Semantics(
          scopesRoute: true, explicitChildNodes: true, label: strings.quickAddMenu,
          child: Stack(children: [
            Positioned.fill(child: GestureDetector(
              behavior: HitTestBehavior.opaque, onTap: onClose, excludeFromSemantics: true,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 140),
                builder: (context, t, _) => ColoredBox(color: Colors.black.withValues(alpha: 0.42 * t)),
              ),
            )),
            Positioned.fill(child: ValueListenableBuilder<int?>(
              valueListenable: highlight,
              builder: (context, active, _) => Stack(key: const Key('quick-add-tray'), children: [
                for (final (i, action) in actions.indexed)
                  _place(i, action, active == i, origin: button.center, centre: centre, reach: reach, rtl: rtl),
              ]),
            )),
            // The button, turned to a ×, so the finger stays on something that looks like what it holds.
            Positioned.fromRect(rect: button, child: IgnorePointer(child: Container(
              decoration: BoxDecoration(gradient: g.fill, shape: BoxShape.circle,
                  border: Border.all(color: g.background, width: 4)),
              child: Transform.rotate(angle: math.pi / 4, child: Icon(Icons.add_rounded, size: 30, color: g.onBrand)),
            ))),
          ]),
        ),
      ),
    );
  }

  /// Action [i] of the list on the half circle, spread evenly from the start edge. The first action is nearest the
  /// start of the line: on the right in Arabic, as everywhere else.
  Widget _place(int i, QuickAction action, bool active,
      {required Offset origin, required Offset centre, required double reach, required bool rtl}) {
    final fraction = (i + 0.5) / actions.length;
    final angle = math.pi * (rtl ? fraction : 1 - fraction); // 0 points right, pi points left
    final target = centre + Offset(math.cos(angle), -math.sin(angle)) * reach;
    return TweenAnimationBuilder<double>(
      key: ValueKey(i),
      tween: Tween(begin: 0, end: 1), duration: Duration(milliseconds: 190 + 25 * i), curve: Curves.easeOutBack,
      builder: (context, t, _) {
        final at = Offset.lerp(origin, target, t)!;
        return Positioned(
          left: at.dx - tileWidth / 2, top: at.dy - _Tile.bubble / 2, width: tileWidth,
          child: Opacity(opacity: t.clamp(0.0, 1.0),
              child: _Tile(key: keys[i], action: action, active: active, onTap: () => onChoose(i))),
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.action, required this.active, required this.onTap});

  final QuickAction action;
  final bool active;
  final VoidCallback onTap;

  static const bubble = 58.0;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Semantics(
      button: true, label: action.label, selected: active, excludeSemantics: true, onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque, onTap: onTap,
        child: AnimatedScale(
          scale: active ? 1.14 : 1, duration: const Duration(milliseconds: 120), curve: Curves.easeOut,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: bubble, height: bubble, alignment: Alignment.center,
              decoration: floating(g, radius: bubble / 2, selected: active),
              child: IconBubble(action.icon, tone: action.tone, size: 40),
            ),
            const SizedBox(height: 5),
            // On the dimmed screen, so white in both themes.
            FittedBox(fit: BoxFit.scaleDown, child: Text(action.label, maxLines: 1,
                style: TextStyle(color: Colors.white, fontSize: 13.5, height: 1.2,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600))),
          ]),
        ),
      ),
    );
  }
}
