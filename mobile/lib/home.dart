import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'appointments.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'beta.dart';
import 'booking.dart';
import 'clinic.dart';
import 'codes.dart';
import 'floating.dart';
import 'kit.dart';
import 'l10n/strings.dart';
import 'main.dart' show clinicDataRevision;
import 'money.dart';
import 'patients/medical.dart';
import 'patients/profile.dart';
import 'patients/search.dart';
import 'quick_actions.dart';
import 'shell.dart';
import 'statistics.dart';
import 'theme.dart';
import 'ui.dart';
import 'visits.dart';
import 'notices.dart';

/// «450 ألف» or «1.2 مليون» for a tile: one decimal at most, cut and never rounded up. The exact amount
/// is in the statistics.
String shortMoney(Strings strings, String amount, Currency currency) {
  final cents = toCents(amount);
  if (currency != Currency.syp || cents.abs() < 1000 * 100) return formatMoney(amount, currency);
  String tenths(int unit) {
    final value = cents.abs() ~/ (unit * 10);
    return '${cents < 0 ? '-' : ''}${value ~/ 10}${value % 10 == 0 ? '' : '.${value % 10}'}';
  }
  return cents.abs() < 1000000 * 100 ? strings.thousand(tenths(1000)) : strings.million(tenths(1000000));
}

/// الرئيسية: the day at a glance, the next patient, and the usual actions.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.store, required this.now});

  final ClinicStore store;
  final DateTime Function() now;

  @override
  State<HomePage> createState() => _HomePageState();
}

typedef _Day = ({List<Arrival> arrivals, Map<Currency, String>? collected});

class _HomePageState extends State<HomePage> {
  late Future<_Day> day;

  /// The last day shown, kept on screen while a newer one loads.
  _Day? last;
  bool busy = false;

  ClinicStore get store => widget.store;

  /// The server sends money only to who may read it, and the statistics only to who holds them (D33).
  bool get _seesMoney => store.can('FINANCE_READ') && store.can('STATISTICS_READ');
  bool get _seesDay => store.can('APPOINTMENTS_READ');

  @override
  void initState() {
    super.initState();
    load();
    clinicDataRevision.addListener(refresh);
  }

  @override
  void dispose() {
    clinicDataRevision.removeListener(refresh);
    super.dispose();
  }

  void load() {
    day = _read();
  }

  Future<_Day> _read() async {
    final today = widget.now();
    final arrivals = _seesDay ? await store.today(today) : const <Arrival>[];
    Map<Currency, String>? collected;
    if (_seesMoney) {
      try {
        collected = (await store.activity(today, today)).collected;
      } on ApiFailure {
        // The day still shows; only the money tile falls back.
      }
    }
    return last = (arrivals: arrivals, collected: collected);
  }

  void refresh() {
    if (mounted) setState(load);
  }

  Future<void> _reload() async {
    refresh();
    try {
      await day;
    } on Object {
      // The page shows the failure.
    }
  }

  Future<void> _arrived(Arrival arrival) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await runArrivalAction(context, store, arrival, ArrivalAction.arrived);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _call(String phone) async {
    final opened = await launchUrl(Uri(scheme: 'tel', path: phone), mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      Notices.of(context).showSnackBar(SnackBar(content: Text(context.strings.cannotOpenApp)));
    }
  }

  Future<void> _openPatient(Patient patient) async {
    await open<void>(context, PatientPage(patient: patient, store: store));
    refresh();
  }

  Widget _tiles(_Day? data) {
    final strings = context.strings;
    final shell = ShellScope.maybeOf(context);
    void showToday() => shell?.showDay(widget.now());
    int count(ArrivalStatus status) => data!.arrivals.where((a) => a.status == status).length;
    final money = data?.collected;
    final amounts = money == null ? const <String>[] : [
      for (final MapEntry(key: currency, value: amount) in money.entries)
        if (toCents(amount) != 0) shortMoney(strings, amount, currency),
    ];
    final tiles = [
      StatTile(icon: Icons.event_rounded, tone: GlassTone.brand, label: strings.todayAppointments,
          value: data == null ? '–' : '${data.arrivals.length}', onTap: showToday),
      StatTile(icon: Icons.schedule_rounded, tone: GlassTone.warn, label: strings.waiting,
          value: data == null ? '–' : '${count(ArrivalStatus.booked)}', onTap: showToday),
      if (_seesMoney && (data == null || money != null))
        StatTile(icon: Icons.payments_rounded, tone: GlassTone.ok, label: strings.collectedToday,
            value: data == null ? '–' : amounts.isEmpty ? '0' : amounts.first,
            extra: amounts.length > 1 ? amounts[1] : null,
            onTap: () => open<void>(context, StatisticsPage(store: store)))
      else
        StatTile(icon: Icons.how_to_reg_rounded, tone: GlassTone.ok, label: strings.arrivedCount,
            value: data == null ? '–' : '${count(ArrivalStatus.arrived)}', onTap: showToday),
    ];
    return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (index, tile) in tiles.indexed) ...[
        if (index > 0) const SizedBox(width: 10),
        Expanded(child: tile),
      ],
    ]));
  }

  Widget _quick() {
    // On a phone «+» in the bar already books, so the tile is left to wider screens (D100). Where the
    // microphone takes the place of «+», the tile stays.
    final assistant = AssistantHost.maybeOf(context);
    final microphone = AssistantHost.microphoneInBar && (assistant?.capabilities.enabled ?? false);
    final phone = !microphone && windowClass(MediaQuery.sizeOf(context).width) == WindowClass.compact;
    final actions = [for (final action in quickActions(this, store, () => openBooking(context, store, widget.now())))
      if (!phone || !action.primary) action];
    // On a phone «+» already offers every one of them from any tab: the tiles would only repeat it.
    if (phone || actions.isEmpty) return const SizedBox.shrink();
    final g = context.glass;
    return Row(children: [
      for (final (index, action) in actions.indexed) ...[
        if (index > 0) const SizedBox(width: 10),
        Expanded(child: Pressable(radius: 22, onTap: action.run, child: Container(
          decoration: floating(g, radius: 22),
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
          child: Column(children: [
            IconBubble(action.icon, tone: action.tone),
            const SizedBox(height: 7),
            FittedBox(fit: BoxFit.scaleDown, child: Text(action.label, maxLines: 1,
                style: TextStyle(color: g.ink, fontSize: 13.5, fontWeight: FontWeight.w500))),
          ]),
        ))),
      ],
    ]);
  }

  Widget _next(Arrival arrival) {
    final g = context.glass;
    final strings = context.strings;
    final patient = arrival.patient;
    final details = [
      if (arrival.reason != null) arrival.reason!,
      if (patient.summary(widget.now()) case final summary when summary.isNotEmpty) summary,
    ].join(' · ');
    return Pressable(radius: 24, onTap: () => _openPatient(patient), child: Container(
      decoration: floating(g),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Align(alignment: AlignmentDirectional.centerStart,
              child: Tag(strings.nextPatient, tone: GlassTone.brand))),
          Text(displayTime(context, arrival.at), style: TextStyle(color: g.isDark ? g.brandStrong : g.brand,
              fontSize: 22, fontWeight: FontWeight.w700, height: 1.2)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          InitialAvatar(name: patient.name, radius: 24),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(patient.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: g.ink, fontSize: 18, fontWeight: FontWeight.w700, height: 1.35)),
            if (details.isNotEmpty) Text(details, style: TextStyle(color: g.ink2, fontSize: 14)),
          ])),
        ]),
        if (arrival.alerts.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10),
            child: AlertChips(arrival.alerts, compact: true)),
        if (store.can('APPOINTMENTS_WRITE') || patient.phone.isNotEmpty) Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(children: [
            if (store.can('APPOINTMENTS_WRITE')) Expanded(child: PillButton(strings.patientArrived, filled: true,
                height: 48, icon: Icons.how_to_reg_rounded, onTap: busy ? null : () => _arrived(arrival)))
            else const Spacer(),
            if (patient.phone.isNotEmpty) ...[
              const SizedBox(width: 10),
              Pressable(radius: 24, onTap: () => _call(patient.phone), child: Tooltip(message: strings.callPatient,
                child: Container(width: 48, height: 48,
                  decoration: BoxDecoration(color: g.brandSoft, shape: BoxShape.circle),
                  child: Icon(Icons.call_rounded, size: 22, color: g.brandStrong)))),
            ],
          ]),
        ),
      ]),
    ));
  }

  Widget _row(Arrival arrival) {
    final g = context.glass;
    final strings = context.strings;
    // Arrived and nothing written yet: the next step is offered here, so it is not forgotten (D100).
    final toRecord = arrival.status == ArrivalStatus.arrived && !arrival.visitRecorded && store.can('VISITS_WRITE');
    return Padding(padding: const EdgeInsets.only(bottom: 10), child: Pressable(radius: 24,
      onTap: () => _openPatient(arrival.patient),
      child: Container(
        decoration: floating(g),
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Row(children: [
          TimePill(arrival.at, muted: arrival.status != ArrivalStatus.booked),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(arrival.patient.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: g.ink, fontSize: 16.5, fontWeight: FontWeight.w700)),
            if (arrival.reason != null) Text(arrival.reason!, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: g.ink2, fontSize: 13.5)),
            if (arrival.alerts.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4),
                child: AlertChips(arrival.alerts, compact: true)),
          ])),
          const SizedBox(width: 8),
          ArrivalStatusTag(arrival.status, visitRecorded: arrival.visitRecorded),
        ]),
          if (toRecord) Padding(padding: const EdgeInsets.only(top: 10), child: PillButton(strings.recordVisitAction,
              filled: true, height: 44, icon: Icons.medical_services_rounded,
              onTap: () async {
                await openVisitForm(context, store, arrival.patient);
                refresh();
              })),
        ]),
      ),
    ));
  }

  /// The next patient, then the rest of the day, then the quick actions: the day comes first, and «+» in the bar
  /// offers the same actions from any tab.
  List<Widget> _body(_Day? data, Object? error) {
    final strings = context.strings;
    final shell = ShellScope.maybeOf(context);
    final waiting = data?.arrivals.where((a) => a.status == ArrivalStatus.booked).firstOrNull;
    final rest = [...?data?.arrivals.where((a) => a.id != waiting?.id)];
    return [
      if (_seesDay) ...[
        if (data == null && error != null) StateCard(icon: Icons.cloud_off_rounded, tone: GlassTone.danger,
            title: error is ApiFailure ? error.message : strings.loadFailed, action: strings.retry, onAction: refresh)
        else if (data == null) Container(height: 168, alignment: Alignment.center, decoration: floating(context.glass),
            child: const CircularProgressIndicator())
        else if (waiting != null) _next(waiting)
        else if (data.arrivals.isEmpty) StateCard(icon: Icons.event_available_rounded,
            title: strings.noAppointmentsToday,
            hint: store.can('APPOINTMENTS_WRITE') ? strings.noAppointmentsTodayHint : null)
        else StateCard(icon: Icons.task_alt_rounded, tone: GlassTone.ok, title: strings.allSeenToday,
            hint: strings.allSeenTodayHint),
        const SizedBox(height: 6),
      ],
      if (rest.isNotEmpty) ...[
        SectionTitle(strings.todayAppointments, action: strings.showAll,
            onAction: () => shell?.showDay(widget.now())),
        for (final arrival in rest.take(5)) _row(arrival),
      ],
      const SizedBox(height: 8),
      _quick(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final g = context.glass;
    final today = widget.now();
    final shell = ShellScope.maybeOf(context);
    // The day list is the screen a spoken day opens; from here it opens the appointments tab.
    return AssistantScope(
      screen: AssistantScreen.today,
      viewedDate: today,
      onDraft: (draft) async => shell?.showDay(draft.date ?? today),
      child: Scaffold(body: FutureBuilder<_Day>(future: day, builder: (context, snapshot) {
        final data = snapshot.data ?? last;
        final error = snapshot.connectionState == ConnectionState.done ? snapshot.error : null;
        return RefreshIndicator(onRefresh: _reload, child: HeaderPage(
          maxWidth: 820,
          watermark: true,
          header: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            HeaderBar(
              leading: const AccountButton(),
              overline: today.hour < 12 ? strings.goodMorning : strings.goodEvening,
              title: store.me.name,
              actions: [if (store.can('PATIENTS_READ')) HeaderButton(icon: Icons.search_rounded,
                  tooltip: strings.searchPatient, onTap: () {
                    shell?.go(ShellTab.patients);
                    patientSearchFocus.value++;
                  })],
            ),
            const SizedBox(height: 10),
            Row(children: [
              Icon(Icons.calendar_month_rounded, size: 18, color: g.onBrand.withValues(alpha: 0.88)),
              const SizedBox(width: 6),
              Text(fullDate(today), style: TextStyle(color: g.onBrand.withValues(alpha: 0.88), fontSize: 14.5)),
            ]),
            // Under the search and account buttons, so the greeting is the first thing read.
            const BetaWarning(padding: EdgeInsets.only(top: 12)),
          ]),
          overlap: _seesDay ? _tiles(data) : null,
          children: [
            if (_seesDay) const SizedBox(height: 14),
            // Only when the end is near; the count is always on the account page.
            TrialDaysLeft(store, onlySoon: true, padding: const EdgeInsets.only(bottom: 14)),
            ..._body(data, error),
          ],
        ));
      })),
    );
  }
}
