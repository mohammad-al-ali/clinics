import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'floating.dart';
import 'kit.dart';
import 'l10n/strings.dart';
import 'quick_actions.dart';
import 'theme.dart';

/// The raised round + button of the bar.
///
/// - A tap does [onTap] (a new appointment on a role that may book).
/// - Press and hold opens a tray with the four quick actions above the button. Without lifting the finger, slide it
///   onto one and let go to choose it; let go anywhere else to close the tray. If the finger is lifted over the
///   button itself, the tray stays open and an action is chosen with a tap (also for a mouse, a keyboard user's
///   switch, and a screen reader, which gets a «long press» action).
/// - A role that may not book has no [onTap]: a tap opens the tray.
class QuickAddButton extends StatefulWidget {
  const QuickAddButton({super.key, required this.actions, this.onTap, this.size = 60});

  final List<QuickAction> actions;
  final VoidCallback? onTap;
  final double size;

  /// How long the finger must rest before the tray opens: short enough to feel immediate.
  static const holdTime = Duration(milliseconds: 320);

  @override
  State<QuickAddButton> createState() => _QuickAddButtonState();
}

class _QuickAddButtonState extends State<QuickAddButton> {
  final _portal = OverlayPortalController();
  final _highlight = ValueNotifier<int?>(null);
  late List<GlobalKey> _tiles = _keys();
  Rect _button = Rect.zero;

  /// True once the finger was lifted over the button: the tray stays and its tiles take taps.
  bool _open = false;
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
    setState(() {
      _fingerDown = fingerDown;
      _open = !fingerDown;
    });
    _highlight.value = null;
    _portal.show();
  }

  void _close() {
    if (!_portal.isShowing) return;
    _portal.hide();
    _highlight.value = null;
    setState(() {
      _open = false;
      _fingerDown = false;
    });
  }

  /// The tile under [point], with a little give so a thumb does not have to be exact.
  int? _hit(Offset point) {
    for (var i = 0; i < _tiles.length; i++) {
      if (_rectOf(_tiles[i]).inflate(6).contains(point)) return i;
    }
    return null;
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
      // Lifted over the button without choosing: keep the tray for a tap.
      setState(() {
        _fingerDown = false;
        _open = true;
      });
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
      overlayChildBuilder: (_) => _Tray(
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
            // The tooltip explains the button to a mouse; the long press is the tray's, so the tooltip's own is off.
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

/// The dimmed screen, the tray of actions above the button, and the button turned into a ×.
class _Tray extends StatelessWidget {
  const _Tray({required this.actions, required this.keys, required this.button, required this.size,
    required this.highlight, required this.onChoose, required this.onClose});

  final List<QuickAction> actions;
  final List<GlobalKey> keys;
  final Rect button;
  final double size;
  final ValueNotifier<int?> highlight;
  final ValueChanged<int> onChoose;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final screen = MediaQuery.sizeOf(context);
    final width = math.min(screen.width - 24, 96.0 * actions.length + 20);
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
            Positioned(
              bottom: screen.height - button.top + 14,
              left: (screen.width - width) / 2, width: width,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 170), curve: Curves.easeOutBack,
                builder: (context, t, child) => Opacity(opacity: t.clamp(0, 1),
                    child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: child)),
                child: Container(
                  key: const Key('quick-add-tray'),
                  decoration: floating(g, radius: 28),
                  padding: const EdgeInsets.all(10),
                  child: ValueListenableBuilder<int?>(
                    valueListenable: highlight,
                    builder: (context, active, _) => Row(children: [
                      for (final (i, action) in actions.indexed)
                        Expanded(child: _Tile(key: keys[i], action: action, active: active == i, onTap: () => onChoose(i))),
                    ]),
                  ),
                ),
              ),
            ),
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
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.action, required this.active, required this.onTap});

  final QuickAction action;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Semantics(
      button: true, label: action.label, selected: active, excludeSemantics: true, onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque, onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120), curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
          decoration: BoxDecoration(
            color: active ? g.brand.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(width: 1.5, color: active ? g.brand : Colors.transparent),
          ),
          child: AnimatedScale(
            scale: active ? 1.08 : 1, duration: const Duration(milliseconds: 120), curve: Curves.easeOut,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              IconBubble(action.icon, tone: action.tone, size: 46),
              const SizedBox(height: 7),
              FittedBox(fit: BoxFit.scaleDown, child: Text(action.label, maxLines: 1,
                  style: TextStyle(color: g.ink, fontSize: 13.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500))),
            ]),
          ),
        ),
      ),
    );
  }
}
