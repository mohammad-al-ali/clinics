import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'appointments.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'booking.dart';
import 'clinic.dart';
import 'codes.dart';
import 'floating.dart';
import 'main.dart' show clinicDataRevision;
import 'patients/medical.dart';
import 'patients/profile.dart';
import 'patients/search.dart';
import 'shell.dart';
import 'theme.dart';
import 'ui.dart';

class TodayPage extends StatefulWidget {
  const TodayPage({super.key, required this.store, required this.now});

  final ClinicStore store;
  final DateTime Function() now;

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  late Future<List<Arrival>> arrivals;
  late DateTime day;

  /// The counter the doctor tapped; null shows every arrival.
  ArrivalStatus? filter;

  /// Arrivals with a change being saved, so a second tap cannot send it twice.
  final busy = <String>{};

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
    filter = null;
    load();
  });

  Future<void> act(Arrival arrival, ArrivalAction action) async {
    if (busy.contains(arrival.id)) return;
    // Cancelling and rescheduling open a window first; the card shows progress only while saving.
    final saving = action != ArrivalAction.cancel && action != ArrivalAction.reschedule;
    if (saving) setState(() => busy.add(arrival.id));
    try {
      await runArrivalAction(context, widget.store, arrival, action);
    } finally {
      if (mounted && saving) setState(() => busy.remove(arrival.id));
    }
  }

  Future<void> pickDay() async {
    final selected = await showDatePicker(context: context, initialDate: day,
      firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (selected != null && mounted) show(selected);
  }

  /// Switches to the المرضى tab, or opens search when shown outside the shell.
  Future<void> openSearch() async {
    final shell = ShellScope.maybeOf(context);
    if (shell != null) {
      shell.go(ShellTab.patients);
      return;
    }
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
    final g = context.glass;
    if (rows.isEmpty) return Container(
      decoration: floating(g),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(children: [
        Icon(Icons.event_available_rounded, color: IconTint.sky.color, size: 40),
        const SizedBox(height: 10),
        Text('لا توجد مواعيد في هذا اليوم.', textAlign: TextAlign.center,
            style: TextStyle(color: g.ink2, fontSize: 16)),
      ]),
    );
    final shown = filter == null ? rows : [for (final arrival in rows) if (arrival.status == filter) arrival];
    final dayHasCome = arrivalDayHasCome(day, widget.now());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DayCounters(arrivals: rows, selected: filter, onSelected: (status) => setState(() => filter = status)),
      if (shown.isEmpty) Padding(
        padding: const EdgeInsets.only(top: 28),
        child: Text('لا توجد مواعيد بهذه الحالة.', textAlign: TextAlign.center,
            style: TextStyle(color: g.ink3, fontSize: 16)),
      ),
      if (shown.isNotEmpty) const SizedBox(height: 8),
      for (final arrival in shown) Padding(
        padding: const EdgeInsets.only(top: 14),
        child: ArrivalCard(arrival: arrival, dayHasCome: dayHasCome, busy: busy.contains(arrival.id),
          onAction: (action) => act(arrival, action),
          onOpen: () async {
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
      final g = context.glass;
      final window = windowClass(box.maxWidth);
      final compact = window == WindowClass.compact;
      final gutter = switch (window) {
        WindowClass.compact => 16.0, WindowClass.medium => 24.0, WindowClass.expanded => 32.0,
      };
      final list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 8),
            child: Text('قائمة المواعيد', style: TextStyle(color: g.ink2, fontSize: 16, fontWeight: FontWeight.w700)),
          )),
          if (!compact) SizedBox(width: 190, child: PillButton('موعد جديد', icon: Icons.add_rounded, filled: true,
              height: 50, onTap: newBooking)),
        ]),
        const SizedBox(height: 10),
        arrivalList(),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 8),
          child: Text('نسخة اختبار. استخدم بيانات وهمية فقط.', style: TextStyle(color: g.ink3, fontSize: 13.5)),
        ),
      ]);
      return AssistantScope(
        screen: AssistantScreen.today,
        viewedDate: day,
        onDraft: (draft) async {
          final date = draft.date;
          if (date != null) show(date);
        },
        child: Scaffold(
        // The main action floats at the bottom as a pill; at the end edge, clear of the microphone.
        floatingActionButton: compact ? FloatingActionButton.extended(
          onPressed: newBooking, backgroundColor: pillFill(g), elevation: 6,
          icon: const Icon(Icons.add_rounded, size: 24),
          label: const Text('موعد جديد', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ) : null,
        body: ListView(padding: EdgeInsets.zero, children: [
            // The title in the brand colour and the week on a floating card, as on the staff screen.
            SafeArea(bottom: false, child: PageWidth(
              padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(clinicName, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: g.ink2, fontSize: 15)),
                    Semantics(header: true, child: Text('مواعيد العيادة', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: g.brandStrong, fontSize: 32, fontWeight: FontWeight.w700, height: 1.2))),
                  ])),
                  const SizedBox(width: 12),
                  // Named by its tooltip, as the icon button it replaces was.
                  Pressable(radius: 22, onTap: openSearch, child: Tooltip(message: 'بحث عن مريض',
                    child: Container(width: 44, height: 44, decoration: floating(g, radius: 22),
                        child: Icon(Icons.search_rounded, size: 24, color: g.ink)),
                  )),
                ]),
                const SizedBox(height: 16),
                Container(
                  decoration: floating(g),
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
                  child: WeekStrip(day: day, today: widget.now(), onDay: show, onPickDay: pickDay),
                ),
              ]),
            )),
            SafeArea(top: false, child: PageWidth(
              padding: EdgeInsets.fromLTRB(gutter, 22, gutter, compact ? 96 : 32),
              child: switch (window) {
                WindowClass.compact => list,
                WindowClass.medium => Align(alignment: Alignment.topCenter,
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: list)),
                WindowClass.expanded => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: list),
                  const SizedBox(width: 24),
                  Container(width: 340, decoration: floating(g), padding: const EdgeInsets.symmetric(vertical: 4),
                    child: CalendarDatePicker(
                      key: ValueKey(DateUtils.dateOnly(day)),
                      initialDate: day, firstDate: DateTime(2020), lastDate: DateTime(2100),
                      onDateChanged: show,
                    )),
                ]),
              },
            )),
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
    final g = context.glass;
    final labels = MaterialLocalizations.of(context);
    final offset = (day.weekday % 7 - labels.firstDayOfWeekIndex + 7) % 7;
    DateTime shifted(int days) => DateTime(day.year, day.month, day.day + days);
    return Column(children: [
      Row(children: [
        // Chevrons mirror with the text direction, so «previous» uses chevron_left in RTL too.
        IconButton(tooltip: 'الأسبوع السابق', color: g.ink2,
          icon: const Icon(Icons.chevron_left_rounded), onPressed: () => onDay(shifted(-7))),
        Expanded(child: TextButton.icon(
          onPressed: onPickDay,
          style: TextButton.styleFrom(foregroundColor: g.ink, iconColor: g.brandStrong, minimumSize: const Size(0, 44)),
          icon: const Icon(Icons.calendar_month_rounded, size: 20),
          label: Text(fullDate(day), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        )),
        IconButton(tooltip: 'الأسبوع التالي', color: g.ink2,
          icon: const Icon(Icons.chevron_right_rounded), onPressed: () => onDay(shifted(7))),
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
    final g = context.glass;
    final labels = MaterialLocalizations.of(context);
    final fill = pillFill(g);
    return Pressable(
      label: fullDate(date), selected: selected, radius: 22, onTap: () => onDay(date),
      child: ExcludeSemantics(child: Center(child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 44,
        padding: const EdgeInsets.symmetric(vertical: 8),
        // withValues keeps the animated fill from passing through grey.
        decoration: BoxDecoration(color: selected ? fill : fill.withValues(alpha: 0),
          borderRadius: BorderRadius.circular(22)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(labels.narrowWeekdays[date.weekday % 7],
            style: TextStyle(fontSize: 13.5, color: selected ? g.onBrand.withValues(alpha: 0.85) : g.ink2)),
          Text('${date.day}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700,
            color: selected ? g.onBrand : g.ink)),
          const SizedBox(height: 2),
          Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle,
            color: !isToday ? Colors.transparent : selected ? g.onBrand : g.brandStrong)),
        ]),
      ))),
    );
  }
}

/// The day's counters (D27): equal tiles in one row, even on a 360 px phone. Tapping one shows
/// only that status; «ملغاة» appears when there are any.
class DayCounters extends StatelessWidget {
  const DayCounters({super.key, required this.arrivals, required this.selected, required this.onSelected});

  final List<Arrival> arrivals;
  final ArrivalStatus? selected;
  final ValueChanged<ArrivalStatus?> onSelected;

  @override
  Widget build(BuildContext context) {
    int count(ArrivalStatus status) => arrivals.where((arrival) => arrival.status == status).length;
    final cancelled = count(ArrivalStatus.cancelled);
    final counters = <(ArrivalStatus?, String, int, IconData, IconTint)>[
      (null, 'الكل', arrivals.length, Icons.event_note_rounded, IconTint.sky),
      (ArrivalStatus.booked, 'بالانتظار', count(ArrivalStatus.booked), Icons.schedule_rounded, IconTint.amber),
      (ArrivalStatus.arrived, 'وصلوا', count(ArrivalStatus.arrived), Icons.how_to_reg_rounded, IconTint.teal),
      (ArrivalStatus.noShow, 'لم يحضروا', count(ArrivalStatus.noShow), Icons.person_off_rounded, IconTint.coral),
      if (cancelled > 0 || selected == ArrivalStatus.cancelled)
        (ArrivalStatus.cancelled, 'ملغاة', cancelled, Icons.event_busy_rounded, IconTint.slate),
    ];
    // Equal widths give equal heights, so the tiles line up without measuring.
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (index, (status, label, value, icon, tint)) in counters.indexed) ...[
        if (index > 0) const SizedBox(width: 8),
        Expanded(child: CounterTile(label: label, count: value, selected: selected == status,
            icon: icon, tint: tint, onTap: () => onSelected(status))),
      ],
    ]);
  }
}

/// A count that is also a filter, in the floating look of the staff screen. A wide tile reads like
/// the staff screen's (icon, then the label and the count); a narrow one stacks them in the middle.
class CounterTile extends StatelessWidget {
  const CounterTile({super.key, required this.label, required this.count, required this.selected,
    required this.onTap, this.icon = Icons.event_note_rounded, this.tint = IconTint.sky});

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final IconData icon;
  final IconTint tint;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final number = Text('$count', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.1,
        color: g.ink, fontFeatures: const [FontFeature.tabularFigures()]));
    final name = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 13.5, color: g.ink2));
    return Pressable(
      label: '$label: $count', selected: selected, radius: 22, onTap: onTap,
      child: ExcludeSemantics(child: LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 104;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: const BoxConstraints(minHeight: 56),
          padding: wide ? const EdgeInsets.fromLTRB(12, 14, 12, 12) : const EdgeInsets.fromLTRB(2, 10, 2, 8),
          decoration: floating(g, radius: 22, selected: selected),
          child: wide
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 28, color: tint.color),
                  const SizedBox(height: 12),
                  Row(children: [Expanded(child: name), const SizedBox(width: 4), number]),
                ])
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 22, color: tint.color),
                  const SizedBox(height: 6),
                  number,
                  name,
                ]),
        );
      })),
    );
  }
}

/// One arrival in the day list. «وصل» is the visible next step; the rest is in the menu (D27).
/// The time sits at the start; the name and actions on the first line, then tags and notes below
/// at the full width of the card.
class ArrivalCard extends StatelessWidget {
  const ArrivalCard({super.key, required this.arrival, required this.onOpen, this.dayHasCome = true,
    this.busy = false, this.onAction});

  final Arrival arrival;
  final VoidCallback onOpen;

  /// The arrival's day is today or earlier, so it can be marked arrived or missed.
  final bool dayHasCome;
  final bool busy;

  /// Null shows the card without actions.
  final ValueChanged<ArrivalAction>? onAction;

  @override
  Widget build(BuildContext context) {
    final status = arrival.status;
    final settled = status == ArrivalStatus.cancelled || status == ArrivalStatus.noShow;
    final act = onAction;
    final actions = act == null ? const <ArrivalAction>[] : arrivalActions(arrival, dayHasCome: dayHasCome);
    final tags = [
      if (status != ArrivalStatus.booked) ArrivalStatusTag(status, visitRecorded: arrival.visitRecorded),
      if (arrival.reason != null) ReasonTag(arrival.reason!),
      if (arrival.alerts.isNotEmpty) AlertChips(arrival.alerts, compact: true),
      if (arrival.profileIncomplete) const IncompleteTag(),
    ];
    final g = context.glass;
    final muted = TextStyle(color: g.ink2, fontSize: 14);
    return Pressable(onTap: onOpen, child: Container(
        decoration: floating(g),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 6, 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 7), child: TimePill(arrival.at, muted: settled)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(children: [
                Expanded(child: Text(arrival.patient.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.3,
                        color: settled ? g.ink2 : g.ink))),
                if (busy)
                  const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2)))
                else ...[
                  if (act != null && status == ArrivalStatus.booked && dayHasCome) Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    // A pill in the theme's primary colour, as the floating look's main action.
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 44), backgroundColor: pillFill(g),
                          elevation: 0, padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 16, 0)),
                      onPressed: () => act(ArrivalAction.arrived),
                      icon: const Icon(Icons.how_to_reg_rounded, size: 20),
                      label: const Text('وصل'),
                    ),
                  ),
                  if (actions.isNotEmpty) ArrivalMenu(actions: actions, onSelected: act!)
                  else const SizedBox(width: 10),
                ],
              ]),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (tags.isNotEmpty) Wrap(spacing: 6, runSpacing: 4, children: tags),
                if (arrival.note != null) Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(arrival.note!, maxLines: 2, overflow: TextOverflow.ellipsis, style: muted),
                ),
                if (arrival.statusNote != null) Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('سبب الإلغاء: ${arrival.statusNote}', maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: muted),
                ),
              ]),
            ),
          ])),
        ]),
    ));
  }
}
