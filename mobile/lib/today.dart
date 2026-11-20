import 'package:flutter/material.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'booking.dart';
import 'clinic.dart';
import 'main.dart' show clinicDataRevision;
import 'patients/profile.dart';
import 'patients/search.dart';
import 'theme.dart';
import 'ui.dart';

class TodayPage extends StatefulWidget {
  const TodayPage({super.key, required this.store, required this.now, this.signOut});

  final ClinicStore store;
  final DateTime Function() now;
  final VoidCallback? signOut;

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  late Future<List<Arrival>> arrivals;
  late DateTime day;

  @override
  void initState() {
    super.initState();
    day = widget.now();
    load();
    clinicDataRevision.addListener(refresh);
  }

  @override
  void dispose() {
    clinicDataRevision.removeListener(refresh);
    super.dispose();
  }

  void load() { arrivals = Future.sync(() => widget.store.today(day)); }

  void refresh() { if (mounted) setState(load); }

  void show(DateTime date) => setState(() {
    day = DateTime(date.year, date.month, date.day, day.hour, day.minute);
    load();
  });

  Future<void> pickDay() async {
    final selected = await showDatePicker(context: context, initialDate: day,
      firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (selected != null && mounted) show(selected);
  }

  Future<void> openSearch() async {
    await open<void>(context, PatientSearch(store: widget.store));
    if (mounted) setState(load);
  }

  // The list refreshes through clinicDataRevision after a save.
  Future<void> newBooking() => openBooking(context, widget.store, day);

  Widget arrivalList() => FutureBuilder<List<Arrival>>(future: arrivals, builder: (context, snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    }
    if (snapshot.hasError) return Column(children: [
      Text(snapshot.error is ApiFailure ? snapshot.error.toString() : 'تعذّر تحميل المواعيد.'),
      TextButton(onPressed: () => setState(load), child: const Text('إعادة المحاولة')),
    ]);
    final rows = snapshot.data!;
    if (rows.isEmpty) return const Surface(
      padding: EdgeInsets.all(24),
      child: Column(children: [
        Icon(Icons.event_available_outlined, color: primary, size: 36),
        SizedBox(height: 8),
        Text('لا توجد مواعيد في هذا اليوم.'),
      ]),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('عدد المواعيد: ${rows.length}', style: const TextStyle(color: inkMuted, fontSize: 13)),
      for (final arrival in rows) Padding(
        padding: const EdgeInsets.only(top: 12),
        child: ArrivalCard(arrival: arrival, onOpen: () async {
          await open<void>(context, PatientPage(patient: arrival.patient, store: widget.store));
          if (mounted) setState(load);
        }),
      ),
    ]);
  });

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final clinicName = store is ApiClinicStore ? store.clinicName : 'عيادة الأسنان التجريبية';
    return LayoutBuilder(builder: (context, box) {
      final window = windowClass(box.maxWidth);
      final compact = window == WindowClass.compact;
      final gutter = switch (window) {
        WindowClass.compact => 16.0, WindowClass.medium => 24.0, WindowClass.expanded => 32.0,
      };
      final list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('قائمة المواعيد',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
          if (!compact) FilledButton.icon(
            onPressed: newBooking, icon: const Icon(Icons.add), label: const Text('موعد جديد'),
          ),
        ]),
        const SizedBox(height: 8),
        arrivalList(),
        const SizedBox(height: 20),
        const Text('نسخة اختبار. استخدم بيانات وهمية فقط.',
          style: TextStyle(color: inkMuted, fontSize: 12)),
      ]);
      return AssistantScope(
        screen: AssistantScreen.today,
        viewedDate: day,
        onDraft: (draft) async {
          final date = draft.date;
          if (date != null) show(date);
        },
        child: Scaffold(
        floatingActionButton: compact ? FloatingActionButton.extended(
          onPressed: newBooking, icon: const Icon(Icons.add), label: const Text('موعد جديد'),
        ) : null,
        body: Row(children: [
          if (!compact) SideRail(onSearch: openSearch, signOut: widget.signOut),
          Expanded(child: ListView(padding: EdgeInsets.zero, children: [
            CurvedHeader(
              curve: compact ? 24 : 16,
              child: SafeArea(bottom: false, child: PageWidth(
                padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(clinicName, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: onPrimaryMuted, fontSize: 13)),
                      const Text('مواعيد العيادة', style: TextStyle(
                        color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                    ])),
                    if (compact) ...[
                      HeaderAction(tooltip: 'بحث عن مريض', icon: Icons.search, onPressed: openSearch),
                      if (widget.signOut != null) Padding(
                        padding: const EdgeInsetsDirectional.only(start: 8),
                        child: HeaderAction(tooltip: 'تسجيل الخروج', icon: Icons.logout,
                          onPressed: widget.signOut!),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 4),
                  WeekStrip(day: day, today: widget.now(), onDay: show, onPickDay: pickDay),
                ]),
              )),
            ),
            SafeArea(top: false, child: PageWidth(
              padding: EdgeInsets.fromLTRB(gutter, 20, gutter, compact ? 96 : 32),
              child: switch (window) {
                WindowClass.compact => list,
                WindowClass.medium => Align(alignment: Alignment.topCenter,
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: list)),
                WindowClass.expanded => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: list),
                  const SizedBox(width: 24),
                  SizedBox(width: 340, child: Surface(child: CalendarDatePicker(
                    key: ValueKey(DateUtils.dateOnly(day)),
                    initialDate: day, firstDate: DateTime(2020), lastDate: DateTime(2100),
                    onDateChanged: show,
                  ))),
                ]),
              },
            )),
          ])),
        ]),
      ));
    });
  }
}

class WeekStrip extends StatelessWidget {
  const WeekStrip({super.key, required this.day, required this.today, required this.onDay,
    required this.onPickDay});

  final DateTime day;
  final DateTime today;
  final ValueChanged<DateTime> onDay;
  final VoidCallback onPickDay;

  @override
  Widget build(BuildContext context) {
    final labels = MaterialLocalizations.of(context);
    final offset = (day.weekday % 7 - labels.firstDayOfWeekIndex + 7) % 7;
    DateTime shifted(int days) => DateTime(day.year, day.month, day.day + days);
    return Column(children: [
      Row(children: [
        IconButton(tooltip: 'الأسبوع السابق', color: Colors.white,
          icon: const Icon(Icons.chevron_right), onPressed: () => onDay(shifted(-7))),
        Expanded(child: TextButton.icon(
          onPressed: onPickDay,
          style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(labels.formatFullDate(day), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        )),
        IconButton(tooltip: 'الأسبوع التالي', color: Colors.white,
          icon: const Icon(Icons.chevron_left), onPressed: () => onDay(shifted(7))),
      ]),
      Row(children: [
        for (var index = 0; index < 7; index++) Expanded(child: _DayCell(
          date: shifted(index - offset), selected: index == offset,
          isToday: DateUtils.isSameDay(shifted(index - offset), today), onDay: onDay,
        )),
      ]),
    ]);
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.date, required this.selected, required this.isToday,
    required this.onDay});

  final DateTime date;
  final bool selected;
  final bool isToday;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final labels = MaterialLocalizations.of(context);
    return Semantics(
      button: true, selected: selected, label: labels.formatFullDate(date), excludeSemantics: true,
      child: InkWell(
        onTap: () => onDay(date),
        borderRadius: BorderRadius.circular(22),
        child: Center(child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 44,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(22)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(labels.narrowWeekdays[date.weekday % 7],
              style: TextStyle(fontSize: 12, color: selected ? primary : onPrimaryMuted)),
            Text('${date.day}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800,
              color: selected ? primary : Colors.white)),
            const SizedBox(height: 2),
            Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle,
              color: !isToday ? Colors.transparent : selected ? accent : Colors.white)),
          ]),
        )),
      ),
    );
  }
}

class ArrivalCard extends StatelessWidget {
  const ArrivalCard({super.key, required this.arrival, required this.onOpen});

  final Arrival arrival;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Surface(child: InkWell(
    onTap: onOpen,
    borderRadius: BorderRadius.circular(16),
    child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
      DecoratedBox(
        decoration: BoxDecoration(color: primarySoft, borderRadius: BorderRadius.circular(999)),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(displayTime(context, arrival.at), textDirection: TextDirection.ltr,
            style: const TextStyle(color: primary, fontWeight: FontWeight.w800, fontSize: 16,
              fontFeatures: [FontFeature.tabularFigures()]))),
      ),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(arrival.patient.name, maxLines: 2, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const Text('فتح ملف المريض', style: TextStyle(color: inkMuted, fontSize: 13)),
      ])),
      const SizedBox(width: 8),
      Container(width: 40, height: 40,
        decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(12)),
        child: const Icon(Icons.arrow_forward, color: Colors.white, size: 20)),
    ])),
  ));
}

class SideRail extends StatelessWidget {
  const SideRail({super.key, required this.onSearch, this.signOut});

  final VoidCallback onSearch;
  final VoidCallback? signOut;

  @override
  Widget build(BuildContext context) => Container(
    width: 88,
    decoration: const BoxDecoration(color: Colors.white,
      border: BorderDirectional(end: BorderSide(color: hairline))),
    child: SafeArea(child: Column(children: [
      const SizedBox(height: 16),
      Container(width: 48, height: 48,
        decoration: BoxDecoration(color: primary, borderRadius: BorderRadius.circular(14)),
        child: const Icon(Icons.medical_services_outlined, color: Colors.white)),
      const SizedBox(height: 20),
      const _RailItem(icon: Icons.calendar_today_outlined, label: 'المواعيد'),
      _RailItem(icon: Icons.search, label: 'المرضى', tooltip: 'بحث عن مريض', onPressed: onSearch),
      const Spacer(),
      if (signOut != null)
        _RailItem(icon: Icons.logout, label: 'خروج', tooltip: 'تسجيل الخروج', onPressed: signOut),
      const SizedBox(height: 8),
    ])),
  );
}

/// A rail entry. Without [onPressed] it marks the current destination.
class _RailItem extends StatelessWidget {
  const _RailItem({required this.icon, required this.label, this.tooltip, this.onPressed});

  final IconData icon;
  final String label;
  final String? tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(children: [
      if (onPressed == null) Container(width: 56, height: 36,
        decoration: BoxDecoration(color: primarySoft, borderRadius: BorderRadius.circular(18)),
        child: Icon(icon, color: primary, size: 22))
      else IconButton(tooltip: tooltip, icon: Icon(icon), color: inkMuted, onPressed: onPressed,
        style: IconButton.styleFrom(minimumSize: const Size(56, 44))),
      Text(label, style: TextStyle(fontSize: 12,
        color: onPressed == null ? primary : inkMuted,
        fontWeight: onPressed == null ? FontWeight.w700 : FontWeight.w400)),
    ]),
  );
}
