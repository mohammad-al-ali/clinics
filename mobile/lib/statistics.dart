import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'clinic.dart';
import 'codes.dart';
import 'floating.dart';
import 'kit.dart';
import 'l10n/app_strings.dart';
import 'main.dart' show clinicNow;
import 'money.dart';
import 'theme.dart';
import 'ui.dart';
import 'notices.dart';

/// The ranges the statistics screen offers. Weeks start on Saturday, as in the week strip.
enum StatsPeriod {
  today('TODAY'),
  thisWeek('THIS_WEEK'),
  thisMonth('THIS_MONTH'),
  lastMonth('LAST_MONTH'),
  custom('');

  const StatsPeriod(this.wire);
  final String wire;

  String get label => switch (this) {
    StatsPeriod.today => appStrings.today,
    StatsPeriod.thisWeek => appStrings.statsThisWeek,
    StatsPeriod.thisMonth => appStrings.statsThisMonth,
    StatsPeriod.lastMonth => appStrings.statsLastMonth,
    StatsPeriod.custom => appStrings.statsCustomRange,
  };

  static StatsPeriod? parse(Object? value) {
    for (final period in values) {
      if (period.wire.isNotEmpty && period.wire == value) return period;
    }
    return null;
  }

  /// Inclusive days for [now], or null for a custom range.
  (DateTime, DateTime)? range(DateTime now) {
    final day = DateTime(now.year, now.month, now.day);
    return switch (this) {
      StatsPeriod.today => (day, day),
      StatsPeriod.thisWeek => (day.subtract(Duration(days: (day.weekday - 6 + 7) % 7)), day),
      StatsPeriod.thisMonth => (DateTime(day.year, day.month), day),
      StatsPeriod.lastMonth => (DateTime(day.year, day.month - 1), DateTime(day.year, day.month, 0)),
      StatsPeriod.custom => null,
    };
  }
}

class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key, required this.store, this.period});

  final ClinicStore store;

  /// Asked for by the assistant; otherwise this month.
  final StatsPeriod? period;

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  late StatsPeriod period = widget.period ?? StatsPeriod.thisMonth;
  late DateTime today = clinicNow(widget.store);
  late (DateTime, DateTime) days = period.range(today)!;
  late Future<ClinicActivity> activity = _load();

  Future<ClinicActivity> _load() => Future.sync(() => widget.store.activity(days.$1, days.$2));

  void choose(StatsPeriod value) {
    final range = value.range(today);
    if (range == null) {
      pickRange();
      return;
    }
    setState(() { period = value; days = range; activity = _load(); });
  }

  Future<void> pickRange() async {
    final picked = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: today,
        initialDateRange: DateTimeRange(start: days.$1, end: days.$2));
    if (picked == null || !mounted) return;
    if (picked.duration.inDays >= 93) {
      Notices.of(context).showSnackBar(SnackBar(content: Text(context.strings.statsMaxRange)));
      return;
    }
    setState(() { period = StatsPeriod.custom; days = (picked.start, picked.end); activity = _load(); });
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return AssistantScope(
      screen: AssistantScreen.statistics,
      child: Scaffold(
        backgroundColor: g.background,
        body: HeaderPage(
          maxWidth: 760,
          header: HeaderBar(
            title: strings.statsTitle,
            subtitle: days.$1 == days.$2 ? fullDate(days.$1) : '${longDate(days.$1)} – ${longDate(days.$2)}',
            leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
                onTap: () => Navigator.maybePop(context)),
          ),
          children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final value in StatsPeriod.values) _PeriodPill(
                label: value.label, selected: period == value, onTap: () => choose(value)),
            ]),
            const SizedBox(height: 16),
            FutureBuilder<ClinicActivity>(future: activity, builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
              }
              if (snapshot.hasError) {
                return StateCard(icon: Icons.error_outline_rounded, tone: GlassTone.danger,
                    title: snapshot.error is ApiFailure ? snapshot.error.toString() : strings.statsLoadFailed,
                    action: strings.retry, onAction: () => setState(() => activity = _load()));
              }
              final data = snapshot.data!;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SectionTitle(strings.statsAppointments),
                _Tiles([
                  _Stat(strings.statAll, data.appointments, Icons.event_rounded, GlassTone.brand),
                  _Stat(strings.statArrived, data.arrived, Icons.check_circle_rounded, GlassTone.ok),
                  _Stat(strings.statWaiting, data.booked, Icons.schedule_rounded, GlassTone.warn),
                  _Stat(strings.statNoShow, data.noShow, Icons.person_off_rounded, GlassTone.danger),
                  _Stat(strings.statCancelled, data.cancelled, Icons.event_busy_rounded, GlassTone.neutral),
                ]),
                const SizedBox(height: 8),
                SectionTitle(strings.statsActivity),
                _Tiles([
                  _Stat(strings.statVisits, data.visits, Icons.medical_services_rounded, GlassTone.brand),
                  _Stat(strings.statNewPatients, data.newPatients, Icons.person_add_rounded, GlassTone.ok),
                ]),
                const SizedBox(height: 8),
                SectionTitle(strings.statsCollected),
                for (final currency in Currency.values) Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    decoration: floating(g, radius: 22), padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      IconBubble(Icons.payments_rounded, size: 40, tone: currency == Currency.usd ? GlassTone.ok : GlassTone.brand),
                      const SizedBox(width: 12),
                      Expanded(child: Text(currency.label, style: TextStyle(color: g.ink2, fontSize: 15.5))),
                      Text(formatMoney(data.collected[currency] ?? '0.00', currency), textDirection: TextDirection.ltr,
                          style: TextStyle(color: g.ink, fontSize: 19, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
                Padding(padding: const EdgeInsetsDirectional.only(start: 6, top: 2),
                    child: Text(strings.statsPerCurrency, style: TextStyle(color: g.ink2, fontSize: 13.5))),
                const SizedBox(height: 12),
              ]);
            }),
          ],
        ),
      ),
    );
  }
}

/// One period to look at: a pill that takes the brand tint when chosen.
class _PeriodPill extends StatelessWidget {
  const _PeriodPill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Pressable(radius: 22, selected: selected, onTap: onTap, child: Container(
      constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: floating(g, radius: 22, selected: selected, color: selected ? g.brandSoft : null),
      child: Text(label, style: TextStyle(color: selected ? g.brandStrong : g.ink2, fontSize: 15.5,
          fontWeight: FontWeight.w700)),
    ));
  }
}

class _Stat {
  const _Stat(this.label, this.value, this.icon, this.tone);
  final String label;
  final int value;
  final IconData icon;
  final GlassTone tone;
}

/// Tiles three to a row, each read aloud as «label: value».
class _Tiles extends StatelessWidget {
  const _Tiles(this.stats);
  final List<_Stat> stats;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    const gap = 10.0;
    final width = (box.maxWidth - gap * 2) / 3;
    return Wrap(spacing: gap, runSpacing: gap, children: [
      for (final stat in stats) SizedBox(width: width, child: Semantics(
        label: '${stat.label}: ${stat.value}', excludeSemantics: true,
        child: StatTile(icon: stat.icon, value: '${stat.value}', label: stat.label, tone: stat.tone),
      )),
    ]);
  });
}
