import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'assistant/draft_fields.dart';
import 'clinic.dart';
import 'session_gate.dart';
import 'theme.dart';

void main() => runApp(ClinicsApp(now: DateTime.now,
    connected: !const bool.fromEnvironment('CLINICS_DEMO', defaultValue: true)));

/// Bumped after every save, so lists underneath refresh when they are shown again.
final clinicDataRevision = ValueNotifier<int>(0);

class ClinicsApp extends StatefulWidget {
  ClinicsApp({super.key, required this.now, ClinicStore? store, this.connected = false, this.assistant})
    : store = store ?? DemoClinicStore(now());

  final DateTime Function() now;
  final ClinicStore store;
  final bool connected;

  /// Tests inject one. Connected builds attach the assistant after sign-in; the in-memory
  /// demo has none, so it shows no microphone.
  final AssistantController? assistant;

  @override
  State<ClinicsApp> createState() => _ClinicsAppState();
}

class _ClinicsAppState extends State<ClinicsApp> {
  // Decided once: the app disposes only a controller it created.
  late final bool ownsAssistant = widget.assistant == null;
  late final AssistantController assistant = (widget.assistant ?? AssistantController())
    ..destinations = assistantDestinations;

  @override
  void dispose() {
    if (ownsAssistant) assistant.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'دفتر العيادة',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: clinicsTheme(),
    navigatorKey: assistant.navigatorKey,
    scaffoldMessengerKey: assistant.messengerKey,
    navigatorObservers: [assistant.observer],
    builder: (context, child) => AssistantHost(assistant: assistant, child: child!),
    home: widget.connected ? SessionGate(
      builder: (store, signOut) => TodayPage(store: store, now: store.now, signOut: signOut),
    ) : TodayPage(store: widget.store, now: widget.now),
  );
}

DateTime clinicNow(ClinicStore store) => store is ApiClinicStore ? store.now() : DateTime.now();

/// Opens the booking form: a dialog over the list on wide windows, a page on phones.
Future<Arrival?> openBooking(BuildContext context, ClinicStore store, DateTime day,
    {AssistantDraft? draft, Patient? patient}) async {
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  final page = BookingPage(store: store, day: day, inDialog: wide, draft: draft, draftPatient: patient);
  final saved = wide
      ? await showDialog<Arrival>(context: context, barrierDismissible: false,
          builder: (_) => Dialog(
            clipBehavior: Clip.antiAlias,
            insetPadding: const EdgeInsets.all(24),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680), child: page),
          ))
      : await open<Arrival>(context, page);
  if (saved == null || !context.mounted) return saved;
  if (store is ApiClinicStore) store.bookingAccepted();
  clinicDataRevision.value++;
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حجز الموعد')));
  return saved;
}

/// Where each assistant draft opens when the current screen cannot take it.
/// assistant_contract_test.dart checks that every screen in openapi.yaml has an entry.
final Map<AssistantScreen, AssistantDestination> assistantDestinations = {
  AssistantScreen.today: (assistant, draft) async {
    final navigator = assistant.navigator;
    final context = assistant.dialogContext;
    if (navigator == null || context == null) return;
    if (navigator.canPop()) {
      final leave = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
        title: const Text('العودة إلى قائمة المواعيد؟'),
        content: const Text('ستُغلق الشاشات المفتوحة، وما لم يُحفظ فيها لن يُحفظ.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('البقاء هنا')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('العودة')),
        ],
      ));
      if (leave != true) return;
      navigator.popUntil((route) => route.isFirst);
    }
    await assistant.scopeFor(AssistantScreen.today)?.widget.onDraft?.call(draft);
  },
  AssistantScreen.patientSearch: (assistant, draft) async {
    final store = assistant.store;
    final context = assistant.dialogContext;
    if (store == null || context == null) return;
    await open<void>(context, PatientSearch(store: store, initialQuery: draft.fields[AssistantField.query] ?? ''));
  },
  AssistantScreen.patientRecord: (assistant, draft) async {
    final store = assistant.store;
    final context = assistant.dialogContext;
    final id = draft.patientId;
    if (store == null || context == null || id == null) return;
    await open<void>(context, PatientPage(patient: Patient(id, '', ''), store: store));
  },
  AssistantScreen.patientCreate: (assistant, draft) async {
    final store = assistant.store;
    final context = assistant.dialogContext;
    if (store == null || context == null) return;
    await open<void>(context, PatientCreatePage(store: store, draft: draft));
  },
  AssistantScreen.patientEdit: (assistant, draft) async {
    final store = assistant.store;
    final id = draft.patientId;
    if (store == null || id == null) return;
    final patient = await store.getPatient(id);
    final context = assistant.dialogContext;
    if (context == null) return;
    await open<void>(context, PatientEdit(store: store, patient: patient, draft: draft));
  },
  AssistantScreen.bookingCreate: (assistant, draft) async {
    final store = assistant.store;
    if (store == null) return;
    final id = draft.patientId;
    final patient = id == null ? null : await store.getPatient(id);
    final context = assistant.dialogContext;
    if (context == null) return;
    await openBooking(context, store, draft.date ?? clinicNow(store), draft: draft, patient: patient);
  },
};

String displayTime(BuildContext context, DateTime at) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(at), alwaysUse24HourFormat: true,
    );

Future<T?> open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

class ReadingColumn extends StatelessWidget {
  const ReadingColumn({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListView(padding: const EdgeInsets.all(20), children: children),
      ),
    ),
  );
}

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

/// Centers page content and caps it at the widest supported reading width.
class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.padding, required this.child});

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 1200),
    child: Padding(padding: padding, child: child),
  ));
}

class Surface extends StatelessWidget {
  const Surface({super.key, required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
      boxShadow: cardShadow),
    child: Material(type: MaterialType.transparency,
      child: Padding(padding: padding, child: child)),
  );
}

class HeaderAction extends StatelessWidget {
  const HeaderAction({super.key, required this.tooltip, required this.icon, required this.onPressed});

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip, icon: Icon(icon), onPressed: onPressed,
    style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: primary,
      minimumSize: const Size(44, 44)),
  );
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

class PatientSearch extends StatefulWidget {
  const PatientSearch({super.key, required this.store, this.pick = false, this.initialQuery = ''});

  final ClinicStore store;
  final bool pick;
  final String initialQuery;

  @override
  State<PatientSearch> createState() => _PatientSearchState();
}

class _PatientSearchState extends State<PatientSearch> {
  late final queryField = TextEditingController(text: widget.initialQuery);
  late String query = widget.initialQuery;
  int page = 0;
  Timer? debounce;
  bool typing = false;
  late Future<List<Patient>> results;

  @override
  void initState() { super.initState(); load(); }

  void load() { results = Future.sync(() => widget.store.search(query, page: page)); }

  void setQuery(String value) {
    debounce?.cancel();
    queryField.text = value;
    setState(() { query = value; typing = false; page = 0; load(); });
  }

  @override
  void dispose() { debounce?.cancel(); queryField.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AssistantScope(
    screen: AssistantScreen.patientSearch,
    filledFields: () => {if (queryField.text.trim().isNotEmpty) AssistantField.query},
    onDraft: (draft) async {
      final value = draft.fields[AssistantField.query];
      if (value != null) setQuery(value);
    },
    child: Scaffold(
      appBar: AppBar(title: Text(widget.pick ? 'اختيار مريض' : 'بحث عن مريض')),
      body: ReadingColumn(children: [
        TextField(
          controller: queryField,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'اسم المريض أو رقم الهاتف', counterText: '',
            prefixIcon: Icon(Icons.search)),
          onChanged: (value) {
            query = value;
            debounce?.cancel();
            setState(() => typing = true);
            debounce = Timer(const Duration(milliseconds: 250), () {
              if (mounted) setState(() { typing = false; page = 0; load(); });
            });
          },
        ),
        if (!widget.pick) Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            icon: const Icon(Icons.person_add_alt_1_outlined),
            label: const Text('إضافة مريض جديد'),
            onPressed: () async {
              await open<void>(context, PatientCreatePage(store: widget.store));
              if (mounted) setState(load);
            },
          ),
        ),
        const SizedBox(height: 12),
        FutureBuilder<List<Patient>>(future: results, builder: (context, snapshot) {
          if (typing || snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Column(children: [
            const Text('تعذّر البحث عن المرضى.'),
            TextButton(onPressed: () => setState(load), child: const Text('إعادة المحاولة')),
          ]);
          final rows = snapshot.data!;
          return Column(children: [
            if (rows.isEmpty) const Surface(
              padding: EdgeInsets.all(24),
              child: Column(children: [
                Icon(Icons.person_search_outlined, color: primary, size: 36),
                SizedBox(height: 8),
                Text('لم نجد مريضًا بهذا الاسم أو الرقم.'),
              ]),
            ),
            for (final patient in rows) Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PatientCard(patient: patient, onOpen: () async {
                if (widget.pick) {
                  Navigator.pop(context, patient);
                } else {
                  await open<void>(context, PatientPage(patient: patient, store: widget.store));
                  if (mounted) setState(load);
                }
              }),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              TextButton(onPressed: page == 0 ? null : () => setState(() { page--; load(); }),
                child: const Text('السابق')),
              TextButton(onPressed: rows.length < 20 ? null : () => setState(() { page++; load(); }),
                child: const Text('التالي')),
            ]),
          ]);
        }),
      ]),
    ),
  );
}

class PatientCard extends StatelessWidget {
  const PatientCard({super.key, required this.patient, required this.onOpen});

  final Patient patient;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Surface(child: InkWell(
    onTap: onOpen,
    borderRadius: BorderRadius.circular(16),
    child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
      InitialAvatar(name: patient.name),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(patient.name, maxLines: 2, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        Text(patient.phone, textDirection: TextDirection.ltr,
          style: const TextStyle(color: inkMuted, fontSize: 14)),
      ])),
      const Icon(Icons.chevron_left, color: inkMuted),
    ])),
  ));
}

class PatientPage extends StatefulWidget {
  const PatientPage({super.key, required this.patient, required this.store});
  final Patient patient;
  final ClinicStore store;

  @override
  State<PatientPage> createState() => _PatientPageState();
}

class _PatientPageState extends State<PatientPage> {
  late Future<Patient> patient;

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

  void load() { patient = Future.sync(() => widget.store.getPatient(widget.patient.id)); }

  void refresh() { if (mounted) setState(load); }

  @override
  Widget build(BuildContext context) => AssistantScope(
    screen: AssistantScreen.patientRecord,
    patientId: widget.patient.id,
    child: Scaffold(
      appBar: AppBar(title: const Text('ملف المريض')),
      body: FutureBuilder<Patient>(future: patient, builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return ReadingColumn(children: [
          const Text('تعذّر تحميل ملف المريض.'),
          TextButton(onPressed: () => setState(load), child: const Text('إعادة المحاولة')),
        ]);
        final current = snapshot.data!;
        return ReadingColumn(children: [
          Surface(padding: const EdgeInsets.all(20), child: Column(children: [
            InitialAvatar(name: current.name, radius: 36),
            const SizedBox(height: 12),
            Text(current.name, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            const Divider(color: hairline, height: 1),
            const SizedBox(height: 16),
            Row(children: [
              Container(width: 40, height: 40,
                decoration: BoxDecoration(color: primarySoft, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.phone_outlined, color: primary, size: 20)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('رقم الهاتف', style: TextStyle(color: inkMuted, fontSize: 13)),
                Text(current.phone, textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ])),
            ]),
          ])),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('تعديل بيانات المريض'),
            onPressed: () async {
              await open<void>(context, PatientEdit(store: widget.store, patient: current));
              if (mounted) setState(load);
            },
          ),
        ]);
      }),
    ),
  );
}

/// Name and phone fields shared by the patient forms, with assistant suggestions marked.
class PatientFields extends StatelessWidget {
  const PatientFields({super.key, required this.name, required this.phone, required this.suggestions,
    required this.enabled, required this.onEdited});

  final TextEditingController name;
  final TextEditingController phone;
  final SuggestedFields suggestions;
  final bool enabled;
  final ValueChanged<AssistantField> onEdited;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    TextFormField(controller: name, enabled: enabled, maxLength: 160,
      decoration: InputDecoration(labelText: 'اسم المريض', counterText: '',
        prefixIcon: const Icon(Icons.person_outline), helperText: suggestions.hint(AssistantField.name)),
      textInputAction: TextInputAction.next,
      onChanged: (_) => onEdited(AssistantField.name),
      validator: (value) => value!.trim().isEmpty ? 'أدخل اسم المريض.' : null),
    const SizedBox(height: 12),
    TextFormField(controller: phone, enabled: enabled, maxLength: 40,
      textDirection: TextDirection.ltr, keyboardType: TextInputType.phone,
      decoration: InputDecoration(labelText: 'رقم الهاتف', counterText: '',
        prefixIcon: const Icon(Icons.phone_outlined), helperText: suggestions.hint(AssistantField.phone)),
      onChanged: (_) => onEdited(AssistantField.phone),
      validator: (value) => value!.trim().isEmpty ? 'أدخل رقم الهاتف.' : null),
  ]);
}

/// Shared by the edit and create forms: fills untouched fields and confirms the rest.
mixin _PatientDraftForm<T extends StatefulWidget> on State<T> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final suggestions = SuggestedFields();

  List<FieldChange> fillFrom(AssistantDraft draft) => [
    offerText(suggestions, draft, AssistantField.name, 'الاسم', name),
    offerText(suggestions, draft, AssistantField.phone, 'الهاتف', phone),
  ].whereType<FieldChange>().toList();

  Future<void> applyDraft(AssistantDraft draft) async {
    final changes = fillFrom(draft);
    setState(() {});
    if (changes.isNotEmpty && await confirmChanges(context, changes) && mounted) setState(() {});
  }

  Set<AssistantField> filledFields() => {
    if (name.text.trim().isNotEmpty) AssistantField.name,
    if (phone.text.trim().isNotEmpty) AssistantField.phone,
  };

  void edited(AssistantField field) => setState(() => suggestions.edited(field));

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }
}

class PatientEdit extends StatefulWidget {
  const PatientEdit({super.key, required this.store, required this.patient, this.draft});
  final ClinicStore store;
  final Patient patient;

  /// New values suggested by the assistant; saving still needs the doctor.
  final AssistantDraft? draft;

  @override
  State<PatientEdit> createState() => _PatientEditState();
}

class _PatientEditState extends State<PatientEdit> with _PatientDraftForm {
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    name.text = widget.patient.name;
    phone.text = widget.patient.phone;
    suggestions.start(AssistantField.name, widget.patient.name);
    suggestions.start(AssistantField.phone, widget.patient.phone);
    final draft = widget.draft;
    if (draft != null) fillFrom(draft);
  }

  @override
  Widget build(BuildContext context) => AssistantScope(
    screen: AssistantScreen.patientEdit,
    patientId: widget.patient.id,
    filledFields: filledFields,
    onDraft: applyDraft,
    child: Scaffold(
      appBar: AppBar(title: const Text('تعديل بيانات المريض')),
      body: Form(key: form, child: ReadingColumn(children: [
        PatientFields(name: name, phone: phone, suggestions: suggestions, enabled: !busy, onEdited: edited),
        const SizedBox(height: 20),
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12),
          child: Notice(error!, error: true)),
        FilledButton(onPressed: busy ? null : () async {
          if (!form.currentState!.validate()) return;
          setState(() { busy = true; error = null; });
          try {
            await widget.store.updatePatient(widget.patient, name.text, phone.text);
            clinicDataRevision.value++;
            if (context.mounted) Navigator.pop(context);
          } on Exception catch (failure) {
            if (mounted) setState(() { busy = false; error = failure.toString(); });
          }
        }, child: const Text('حفظ التعديل')),
      ])),
    ),
  );
}

/// Adds a patient without booking. The manual path for the create_patient action.
class PatientCreatePage extends StatefulWidget {
  const PatientCreatePage({super.key, required this.store, this.draft});
  final ClinicStore store;
  final AssistantDraft? draft;

  @override
  State<PatientCreatePage> createState() => _PatientCreatePageState();
}

class _PatientCreatePageState extends State<PatientCreatePage> with _PatientDraftForm {
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    if (draft != null) fillFrom(draft);
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() { busy = true; error = null; });
    try {
      final patient = await widget.store.createPatient(name.text, phone.text);
      clinicDataRevision.value++;
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      unawaited(Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => PatientPage(patient: patient, store: widget.store))));
      messenger.showSnackBar(const SnackBar(content: Text('تمت إضافة المريض')));
    } on ApiFailure catch (failure) {
      if (mounted) setState(() {
        busy = false;
        // There is no retry key for patients; a blind retry could add a duplicate.
        error = failure.uncertain ? 'تعذّر التأكد من الحفظ. ابحث عن المريض قبل المحاولة مجددًا.' : failure.message;
      });
    } on Exception {
      if (mounted) setState(() { busy = false; error = 'تعذّر حفظ المريض. حاول مرة أخرى.'; });
    }
  }

  @override
  Widget build(BuildContext context) => AssistantScope(
    screen: AssistantScreen.patientCreate,
    filledFields: filledFields,
    onDraft: applyDraft,
    child: Scaffold(
      appBar: AppBar(title: const Text('مريض جديد')),
      body: Form(key: form, child: ReadingColumn(children: [
        PatientFields(name: name, phone: phone, suggestions: suggestions, enabled: !busy, onEdited: edited),
        const SizedBox(height: 20),
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12),
          child: Notice(error!, error: true)),
        FilledButton(onPressed: busy ? null : save, child: Text(busy ? 'جارٍ الحفظ' : 'حفظ المريض')),
      ])),
    ),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(top: 4, start: 4),
    child: Text(text, style: const TextStyle(color: primary, fontSize: 12)),
  );
}

String _clock(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

class BookingPage extends StatefulWidget {
  const BookingPage({super.key, required this.store, required this.day, this.inDialog = false, this.draft,
    this.draftPatient});

  final ClinicStore store;
  final DateTime day;
  final bool inDialog;

  /// Prefilled by the assistant; the doctor still reviews and saves.
  final AssistantDraft? draft;
  final Patient? draftPatient;

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  final suggestions = SuggestedFields();
  late DateTime day = widget.day;
  bool dayEdited = false;
  bool timeEdited = false;
  bool isNew = true;
  bool reviewing = false;
  bool saving = false;
  bool uncertain = false;
  Patient? selected;
  TimeOfDay? time;
  String? error;

  bool get locked => saving || uncertain;

  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    // A fresh form has nothing the doctor typed, so nothing needs confirming.
    if (draft != null) _fill(draft, widget.draftPatient);
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Set<AssistantField> filledFields() => {
    AssistantField.date,
    if (time != null) AssistantField.time,
    if (isNew && name.text.trim().isNotEmpty) AssistantField.name,
    if (isNew && phone.text.trim().isNotEmpty) AssistantField.phone,
    if (!isNew && selected != null) AssistantField.name,
  };

  /// Fills what the doctor has not set and returns changes to what they did set.
  List<FieldChange> _fill(AssistantDraft draft, Patient? patient) {
    final changes = <FieldChange>[];
    final spokenName = draft.fields[AssistantField.name];
    final spokenPhone = draft.fields[AssistantField.phone];
    if (patient != null) {
      void choose() {
        isNew = false;
        selected = patient;
        suggestions.filled(AssistantField.name, patient.name);
      }
      final blank = isNew && name.text.trim().isEmpty && phone.text.trim().isEmpty;
      if (blank || (!isNew && (selected == null || selected!.id == patient.id))) {
        choose();
      } else {
        changes.add(FieldChange('المريض', isNew ? name.text : selected!.name,
            '${patient.name} — ${patient.phone}', choose));
      }
    } else if (spokenName != null || spokenPhone != null) {
      if (!isNew && selected != null) {
        changes.add(FieldChange('المريض', selected!.name, 'مريض جديد ${spokenName ?? ''}'.trim(), () {
          isNew = true;
          selected = null;
          for (final (field, controller) in [(AssistantField.name, name), (AssistantField.phone, phone)]) {
            final value = draft.fields[field];
            if (value != null) {
              controller.text = value;
              suggestions.filled(field, value);
            }
          }
        }));
      } else {
        isNew = true;
        changes.addAll([
          offerText(suggestions, draft, AssistantField.name, 'الاسم', name),
          offerText(suggestions, draft, AssistantField.phone, 'الهاتف', phone),
        ].whereType<FieldChange>());
      }
    }
    final date = draft.date;
    if (date != null && !DateUtils.isSameDay(date, day)) {
      void move() {
        day = DateTime(date.year, date.month, date.day);
        dayEdited = false;
        suggestions.filled(AssistantField.date, isoDate(date));
      }
      if (!dayEdited) {
        move();
      } else {
        changes.add(FieldChange('اليوم', isoDate(day), isoDate(date), move));
      }
    }
    final spoken = draft.time;
    if (spoken != null) {
      final proposed = TimeOfDay(hour: spoken.hour, minute: spoken.minute);
      void set() {
        time = proposed;
        timeEdited = false;
        suggestions.filled(AssistantField.time, _clock(proposed), assumed: draft.assumed.contains(AssistantField.time));
      }
      if (time == null || !timeEdited) {
        set();
      } else if (proposed != time) {
        changes.add(FieldChange('وقت الوصول', _clock(time!), _clock(proposed), set));
      }
    }
    return changes;
  }

  Future<void> applyDraft(AssistantDraft draft) async {
    if (locked || reviewing) return;
    Patient? patient;
    final id = draft.patientId;
    if (id != null) {
      try {
        patient = await widget.store.getPatient(id);
      } on Exception {
        if (mounted) setState(() => error = 'تعذّر تحميل المريض المقترح.');
        return;
      }
    }
    if (!mounted) return;
    final changes = _fill(draft, patient);
    setState(() => error = null);
    if (changes.isNotEmpty && await confirmChanges(context, changes) && mounted) setState(() {});
  }

  Future<void> review() async {
    if (reviewing || saving || !form.currentState!.validate()) return;
    final chosen = selected;
    final arrival = time;
    if ((!isNew && chosen == null) || arrival == null) {
      setState(() => error = !isNew && chosen == null
        ? 'اختر مريضًا للموعد.' : 'حدد وقت الوصول.');
      return;
    }
    DateTime at;
    try {
      at = widget.store is ApiClinicStore
          ? (widget.store as ApiClinicStore).arrival(day, arrival.hour, arrival.minute)
          : DateTime(day.year, day.month, day.day, arrival.hour, arrival.minute);
    } on ApiFailure catch (failure) {
      setState(() => error = failure.message);
      return;
    }
    final newPatient = isNew;
    final patientName = newPatient ? name.text.trim() : chosen!.name;
    final patientPhone = newPatient ? phone.text.trim() : chosen!.phone;
    setState(() => reviewing = true);
    FocusScope.of(context).unfocus();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('مراجعة الموعد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(patientName),
            Text(patientPhone, textDirection: TextDirection.ltr),
            Text(MaterialLocalizations.of(dialog).formatFullDate(day)),
            Text('وقت الوصول: ${MaterialLocalizations.of(dialog).formatTimeOfDay(arrival, alwaysUse24HourFormat: true)}'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('تعديل')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('حفظ الموعد')),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => reviewing = false);
    if (confirm != true) return;
    setState(() { saving = true; error = null; });
    try {
      final saved = await widget.store.book(at, patient: newPatient ? null : chosen,
        name: patientName, phone: patientPhone);
      if (mounted) Navigator.pop(this.context, saved);
    } on Exception catch (failure) {
      if (mounted) setState(() {
        saving = false;
        uncertain = failure is ApiFailure && failure.uncertain;
        error = failure is ApiFailure ? failure.message : 'تعذر حفظ الموعد. حاول مرة أخرى.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = MaterialLocalizations.of(context);
    return AssistantScope(
      screen: AssistantScreen.bookingCreate,
      viewedDate: day,
      filledFields: filledFields,
      onDraft: applyDraft,
      // Keep the microphone above the review bar on phones.
      micClearance: widget.inDialog ? 0 : 84,
      child: Scaffold(
        appBar: AppBar(title: const Text('موعد جديد'),
          leading: widget.inDialog ? const CloseButton() : null),
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Center(heightFactor: 1, child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8),
                  child: Notice(error!, error: true)),
                FilledButton(
                  onPressed: saving || reviewing ? null : review,
                  child: Text(saving ? 'جارٍ الحفظ' : uncertain ? 'إعادة محاولة الحجز نفسه' : 'مراجعة الموعد'),
                ),
              ],
            ),
          )),
        ),
        body: Form(
          key: form,
          child: ReadingColumn(children: [
            const Text('بيانات المريض', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              ChoiceChip(label: const Text('مريض جديد'), selected: isNew,
                onSelected: locked ? null : (_) => setState(() { isNew = true; error = null; })),
              ChoiceChip(label: const Text('مريض موجود'), selected: !isNew,
                onSelected: locked ? null : (_) => setState(() { isNew = false; error = null; })),
            ]),
            const SizedBox(height: 12),
            if (isNew)
              PatientFields(name: name, phone: phone, suggestions: suggestions, enabled: !locked,
                onEdited: (field) => setState(() => suggestions.edited(field)))
            else ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.search),
                label: Text(selected?.name ?? 'ابحث واختر مريضًا'),
                onPressed: locked ? null : () async {
                  final patient = await open<Patient>(context, PatientSearch(store: widget.store, pick: true));
                  if (mounted && patient != null) {
                    setState(() { selected = patient; error = null; suggestions.edited(AssistantField.name); });
                  }
                },
              ),
              if (selected != null)
                Align(alignment: AlignmentDirectional.centerStart,
                  child: Text(selected!.phone, textDirection: TextDirection.ltr)),
              if (suggestions.hint(AssistantField.name) case final hint?) _Hint(hint),
            ],
            const SizedBox(height: 24),
            const Text('وقت الوصول', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today_outlined, size: 18),
              label: Text(labels.formatFullDate(day)),
              onPressed: locked ? null : () async {
                final picked = await showDatePicker(context: context, initialDate: day,
                  firstDate: DateTime(2020), lastDate: DateTime(2100));
                if (mounted && picked != null) {
                  setState(() { day = picked; dayEdited = true; suggestions.edited(AssistantField.date); error = null; });
                }
              },
            ),
            if (suggestions.hint(AssistantField.date) case final hint?) _Hint(hint),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.schedule),
              label: Text(time == null ? 'حدد وقت الوصول' : labels.formatTimeOfDay(time!, alwaysUse24HourFormat: true)),
              onPressed: locked ? null : () async {
                final value = await showTimePicker(
                  context: context,
                  initialTime: time ?? TimeOfDay.fromDateTime(day),
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
                    child: child!,
                  ),
                );
                if (mounted && value != null) {
                  setState(() { time = value; timeEdited = true; suggestions.edited(AssistantField.time); error = null; });
                }
              },
            ),
            if (suggestions.hint(AssistantField.time) case final hint?) _Hint(hint),
            const SizedBox(height: 18),
          ]),
        ),
      ),
    );
  }
}
