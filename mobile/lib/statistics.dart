import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'clinic.dart';
import 'codes.dart';
import 'main.dart' show clinicNow;
import 'money.dart';
import 'theme.dart';
import 'ui.dart';

/// The ranges the statistics screen offers. Weeks start on Saturday, as in the week strip.
enum StatsPeriod {
  today('TODAY', 'اليوم'),
  thisWeek('THIS_WEEK', 'هذا الأسبوع'),
  thisMonth('THIS_MONTH', 'هذا الشهر'),
  lastMonth('LAST_MONTH', 'الشهر الماضي'),
  custom('', 'فترة محددة');

  const StatsPeriod(this.wire, this.label);
  final String wire;
  final String label;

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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الفترة القصوى 93 يومًا.')));
      return;
    }
    setState(() { period = StatsPeriod.custom; days = (picked.start, picked.end); activity = _load(); });
  }

  @override
  Widget build(BuildContext context) => AssistantScope(
    screen: AssistantScreen.statistics,
    child: Scaffold(
      appBar: AppBar(title: const Text('الإحصاءات')),
      body: ReadingColumn(children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final value in StatsPeriod.values) ChoiceChip(
            label: Text(value.label), selected: period == value, onSelected: (_) => choose(value)),
        ]),
        const SizedBox(height: 8),
        Text(days.$1 == days.$2 ? fullDate(days.$1) : '${longDate(days.$1)} – ${longDate(days.$2)}',
            style: TextStyle(color: context.glass.ink2)),
        const SizedBox(height: 16),
        FutureBuilder<ClinicActivity>(future: activity, builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.hasError) {
            return Column(children: [
              Text(snapshot.error is ApiFailure ? snapshot.error.toString() : 'تعذّر تحميل الإحصاءات.'),
              TextButton(onPressed: () => setState(() => activity = _load()), child: const Text('إعادة المحاولة')),
            ]);
          }
          final data = snapshot.data!;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Section('المواعيد', [
              _Stat('الكل', data.appointments), _Stat('وصلوا', data.arrived),
              _Stat('بالانتظار', data.booked), _Stat('لم يحضروا', data.noShow), _Stat('ملغاة', data.cancelled),
            ]),
            const SizedBox(height: 16),
            _Section('النشاط', [_Stat('الزيارات', data.visits), _Stat('مرضى جدد', data.newPatients)]),
            const SizedBox(height: 16),
            Surface(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('المقبوض', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final currency in Currency.values) Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(child: Text(currency.label)),
                  Text(formatMoney(data.collected[currency] ?? '0.00', currency), textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ]),
              ),
              Text('كل عملة على حدة، دون تحويل بينهما.', style: TextStyle(color: context.glass.ink2, fontSize: 13.5)),
            ])),
          ]);
        }),
      ]),
    ),
  );
}

class _Stat {
  const _Stat(this.label, this.value);
  final String label;
  final int value;
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.stats);
  final String title;
  final List<_Stat> stats;

  @override
  Widget build(BuildContext context) => Surface(padding: const EdgeInsets.all(16), child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      Wrap(spacing: 12, runSpacing: 12, children: [
        for (final stat in stats) SizedBox(width: 96, child: Semantics(
          label: '${stat.label}: ${stat.value}', excludeSemantics: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${stat.value}',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: context.glass.brandStrong)),
            Text(stat.label, style: TextStyle(color: context.glass.ink2, fontSize: 13)),
          ]),
        )),
      ]),
    ],
  ));
}
