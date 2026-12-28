// The app's one way of telling the user something in passing (D106): a card that drops from the top, leaves by
// itself after 3 seconds, or 6 when it has a button, and is never shown twice at once. A newer one takes its place
// and the older ones move down, narrower and fainter.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

const noticeTime = Duration(seconds: 3);
const noticeActionTime = Duration(seconds: 6);

/// At most this many are on the screen; the oldest goes first.
const _visible = 3;

/// Where a screen sends its notices: `Notices.of(context)`, taken before an await. It accepts the same [SnackBar]
/// a `ScaffoldMessenger` would (its text and its action), so a screen reads the usual way.
class Notices {
  Notices._(this._host, this._fallback);

  factory Notices.of(BuildContext context) {
    final host = context.findAncestorStateOfType<NoticeHostState>();
    // A screen shown on its own, without the app around it, falls back to the plain snack bar.
    return Notices._(host, host == null ? ScaffoldMessenger.of(context) : null);
  }

  final NoticeHostState? _host;
  final ScaffoldMessengerState? _fallback;

  void showSnackBar(SnackBar bar) {
    final host = _host;
    if (host == null) {
      _fallback?.showSnackBar(bar);
      return;
    }
    final content = bar.content;
    host.show(content is Text ? content.data ?? '' : '',
        actionLabel: bar.action?.label, onAction: bar.action?.onPressed);
  }
}

/// Holds the notices above every screen and dialog. Placed once, in the app's builder.
class NoticeHost extends StatefulWidget {
  const NoticeHost({super.key, required this.child});

  final Widget child;

  @override
  State<NoticeHost> createState() => NoticeHostState();
}

class _Entry {
  _Entry(this.id, this.text, this.actionLabel, this.onAction);

  final int id;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  Timer? timer;
}

class NoticeHostState extends State<NoticeHost> {
  /// Newest first.
  final List<_Entry> _entries = [];
  int _next = 0;

  void show(String text, {String? actionLabel, VoidCallback? onAction}) {
    if (!mounted || text.isEmpty) return;
    setState(() {
      // The same notice again only starts its time over, and comes back to the front.
      final same = _entries.indexWhere((e) => e.text == text && e.actionLabel == actionLabel);
      final entry = same < 0 ? _Entry(_next++, text, actionLabel, onAction)
          : _Entry(_entries[same].id, text, actionLabel, onAction);
      if (same >= 0) _entries.removeAt(same).timer?.cancel();
      _entries.insert(0, entry);
      while (_entries.length > _visible) {
        _entries.removeLast().timer?.cancel();
      }
      entry.timer = Timer(actionLabel == null ? noticeTime : noticeActionTime, () => _remove(entry));
    });
  }

  void _remove(_Entry entry) {
    entry.timer?.cancel();
    if (mounted) setState(() => _entries.remove(entry));
  }

  @override
  void dispose() {
    for (final entry in _entries) {
      entry.timer?.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
    // Filled, so the screens keep the whole window: the stack must not hand them loose constraints.
    Positioned.fill(child: widget.child),
    if (_entries.isNotEmpty) Positioned(
      top: MediaQuery.paddingOf(context).top + 8, left: 10, right: 10,
      child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Stack(alignment: Alignment.topCenter, children: [
          // Drawn oldest first, so the newest lies on top.
          for (var depth = _entries.length - 1; depth >= 0; depth--)
            AnimatedPadding(
              key: ValueKey(_entries[depth].id),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              padding: EdgeInsets.only(top: depth * 14.0, left: depth * 16.0, right: depth * 16.0),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: const [1.0, 0.72, 0.48][depth],
                child: _Card(entry: _entries[depth], front: depth == 0, onClose: () => _remove(_entries[depth])),
              ),
            ),
        ]),
      )),
    ),
  ]);
}

class _Card extends StatelessWidget {
  const _Card({required this.entry, required this.front, required this.onClose});

  final _Entry entry;
  final bool front;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      builder: (context, t, child) => Transform.translate(offset: Offset(0, (t - 1) * 24), child: child),
      child: Semantics(liveRegion: front, container: true, child: Material(
        color: colors.inverseSurface,
        elevation: front ? 6 : 2,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onClose,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
              child: Row(children: [
                Expanded(child: Text(entry.text, style: TextStyle(color: colors.onInverseSurface, fontSize: 15))),
                if (entry.actionLabel != null) TextButton(
                  onPressed: () {
                    onClose();
                    entry.onAction?.call();
                  },
                  child: Text(entry.actionLabel!,
                      style: TextStyle(color: colors.inversePrimary, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          ),
        ),
      )),
    );
  }
}
