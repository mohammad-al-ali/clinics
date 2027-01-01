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
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([readingCopy, phoneChanges]),
    child: child, builder: (context, child) {
      final at = readingCopy.value;
      final refused = phoneChanges.value.refused > 0;
      final shown = at != null || refused;
      return Column(
      // Stretched: the screens must have the whole width, not one of their choosing.
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!shown) const SizedBox.shrink() else _line(context, at?.toLocal(), refused),
      // Always here, so the screens keep their state when the line comes and goes.
      Expanded(key: const ValueKey('app'), child: MediaQuery.removePadding(context: context, removeTop: shown,
          child: child!)),
    ]);
    });

  Widget _line(BuildContext context, DateTime? at, bool refused) {
    final g = context.glass;
    final now = DateTime.now();
    var words = context.strings.refusedLine;
    if (at != null && !refused) {
      final today = at.year == now.year && at.month == now.month && at.day == now.day;
      words = context.strings.offlineLine(today ? displayTime(context, at) : longDate(at));
      final waiting = phoneChanges.value.waiting;
      if (waiting > 0) words = '$words · ${context.strings.syncWaiting(waiting)}';
    }
    return Material(color: Color.alphaBlend(g.warnSoft, g.background), child: SafeArea(bottom: false, child: Semantics(liveRegion: true,
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: Row(
        mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.cloud_off_rounded, size: 18, color: g.warn),
          const SizedBox(width: 8),
          Flexible(child: Text(words, textAlign: TextAlign.center,
              style: TextStyle(color: g.warn, fontSize: 13.5, fontWeight: FontWeight.w600))),
        ])))));
  }
}
