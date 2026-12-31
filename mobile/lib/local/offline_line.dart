import 'package:material_ui/material_ui.dart';

import '../kit.dart';
import '../theme.dart';
import '../ui.dart';
import 'synced_store.dart';

/// A thin line above every screen while it shows the phone's own copy, with the time of that copy.
class OfflineLine extends StatelessWidget {
  const OfflineLine({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DateTime?>(valueListenable: readingCopy, child: child,
    builder: (context, at, child) => Column(
      // Stretched: the screens must have the whole width, not one of their choosing.
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (at == null) const SizedBox.shrink() else _line(context, at.toLocal()),
      // Always here, so the screens keep their state when the line comes and goes.
      Expanded(key: const ValueKey('app'), child: MediaQuery.removePadding(context: context, removeTop: at != null,
          child: child!)),
    ]));

  Widget _line(BuildContext context, DateTime at) {
    final g = context.glass;
    final now = DateTime.now();
    final today = at.year == now.year && at.month == now.month && at.day == now.day;
    final when = today ? displayTime(context, at) : longDate(at);
    return Material(color: Color.alphaBlend(g.warnSoft, g.background), child: SafeArea(bottom: false, child: Semantics(liveRegion: true,
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: Row(
        mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.cloud_off_rounded, size: 18, color: g.warn),
          const SizedBox(width: 8),
          Flexible(child: Text(context.strings.offlineLine(when), textAlign: TextAlign.center,
              style: TextStyle(color: g.warn, fontSize: 13.5, fontWeight: FontWeight.w600))),
        ])))));
  }
}
