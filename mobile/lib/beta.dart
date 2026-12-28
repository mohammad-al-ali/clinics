// What the closed beta shows (D91): the fictional-data warning, and how long the trial still runs.
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'clinic.dart';
import 'floating.dart';
import 'kit.dart';
import 'l10n/strings.dart';
import 'theme.dart';
import 'update_policy.dart';

/// From this many days left the trial line turns amber and says whom to contact.
const _trialSoonDays = 3;

/// Whole days from [now] to [endsAt], rounded up, so an end later today counts as 1. 0 once it has passed.
int trialDaysLeft(DateTime endsAt, DateTime now) {
  final left = endsAt.difference(now);
  return left <= Duration.zero ? 0 : (left.inMicroseconds / Duration.microsecondsPerDay).ceil();
}

/// «متبقٍّ N يومًا من الفترة التجريبية» in the Arabic form [days], at least 1, asks for.
String trialDaysText(Strings strings, int days) => switch (days) {
  1 => strings.trialDaysOne,
  2 => strings.trialDaysTwo,
  <= 10 => strings.trialDaysFew('$days'),
  _ => strings.trialDaysMany('$days'),
};

/// Set from the licence: a clinic with a plan is no longer on trial (D106).
final clinicHasPlan = ValueNotifier<bool>(false);

/// Tells a tester not to type a real patient's data. Nothing outside a beta build, or once the clinic has a plan.
class BetaWarning extends StatelessWidget {
  const BetaWarning({super.key, this.padding = EdgeInsets.zero});

  /// Around the warning, only when it shows.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(valueListenable: clinicHasPlan,
      builder: (context, hasPlan, _) => !isBetaBuild || hasPlan ? const SizedBox.shrink() : Padding(padding: padding,
          child: _Note(icon: Icons.warning_amber_rounded, text: context.strings.betaWarning, amber: true)));
}

/// The days left while the signed-in clinic's trial runs, and nothing otherwise. The device's clock is enough
/// here: only the server enforces the end.
class TrialDaysLeft extends StatelessWidget {
  const TrialDaysLeft(this.store, {super.key, this.now, this.onlySoon = false,
      this.padding = EdgeInsets.zero});

  final ClinicStore store;

  /// Replaces the device's clock in tests.
  final DateTime? now;

  /// Shows nothing until the last few days, for a screen that should stay quiet.
  final bool onlySoon;

  /// Around the line, only when it shows.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    if (store case ApiClinicStore(:final trialEndsAt?)) {
      final days = trialDaysLeft(trialEndsAt, now ?? DateTime.now());
      final soon = days <= _trialSoonDays;
      if (days > 0 && (soon || !onlySoon)) {
        final strings = context.strings;
        return Padding(padding: padding, child: _Note(icon: Icons.hourglass_bottom_rounded,
            text: trialDaysText(strings, days), detail: soon ? strings.trialContact : null, amber: soon));
      }
    }
    return const SizedBox.shrink();
  }
}

/// An icon and a line or two: in the amber of the allergy warnings, or quietly on a plain card.
class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, required this.amber, this.detail});

  final IconData icon;
  final String text;
  final String? detail;
  final bool amber;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final tone = g.tone(amber ? GlassTone.warn : GlassTone.brand);
    // The warning is on several screens, so it is one thin line; the trial line keeps the roomier card.
    if (amber && detail == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: Color.alphaBlend(tone.background, g.surface),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tone.foreground.withValues(alpha: 0.5))),
        child: Row(children: [
          Icon(icon, size: 16, color: tone.foreground),
          const SizedBox(width: 8),
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart,
              child: Text(text, maxLines: 1,
                  style: TextStyle(color: g.ink, fontSize: 13, fontWeight: FontWeight.w700, height: 1.4)))),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      // Opaque, so it also reads on the brand header.
      decoration: !amber ? floating(g, radius: 16) : BoxDecoration(
          color: Color.alphaBlend(tone.background, g.surface), borderRadius: BorderRadius.circular(16),
          border: Border.all(width: 1.5, color: tone.foreground.withValues(alpha: 0.5))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 20, color: tone.foreground)),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: TextStyle(color: g.ink, fontSize: 14.5,
              fontWeight: amber ? FontWeight.w700 : FontWeight.w500, height: 1.5)),
          if (detail case final more?) Text(more, style: TextStyle(color: g.ink, fontSize: 14, height: 1.5)),
        ])),
      ]),
    );
  }
}
