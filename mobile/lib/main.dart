import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'clinic.dart';
import 'api.dart';
import 'session_gate.dart';
import 'patient_voice.dart';
import 'theme.dart';

void main() => runApp(ClinicsApp(now: DateTime.now,
    connected: !const bool.fromEnvironment('CLINICS_DEMO', defaultValue: true)));

class ClinicsApp extends StatelessWidget {
  ClinicsApp({super.key, required this.now, ClinicStore? store, this.connected = false})
    : store = store ?? DemoClinicStore(now());

  final DateTime Function() now;
  final ClinicStore store;
  final bool connected;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'دفتر العيادة',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: clinicsTheme(),
    home: connected ? SessionGate(
      builder: (store, signOut) => TodayPage(
        store: store, now: store.now, signOut: signOut,
      ),
    ) : TodayPage(store: store, now: now),
  );
}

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
  }

  void load() { arrivals = Future.sync(() => widget.store.today(day)); }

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

  Future<void> newBooking() async {
    final store = widget.store;
    // Phones get a full page; wider windows keep the list visible behind a dialog.
    final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
    final saved = wide
        ? await showDialog<Arrival>(context: context, barrierDismissible: false,
            builder: (_) => Dialog(
              clipBehavior: Clip.antiAlias,
              insetPadding: const EdgeInsets.all(24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
                child: BookingPage(store: store, day: day, inDialog: true),
              ),
            ))
        : await open<Arrival>(context, BookingPage(store: store, day: day));
    if (!mounted || saved == null) return;
    if (store is ApiClinicStore) store.bookingAccepted();
    setState(load);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حجز الموعد')));
  }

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
      return Scaffold(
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
      );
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
  const PatientSearch({super.key, required this.store, this.pick = false});

  final ClinicStore store;
  final bool pick;

  @override
  State<PatientSearch> createState() => _PatientSearchState();
}

class _PatientSearchState extends State<PatientSearch> {
  String query = '';
  int page = 0;
  Timer? debounce;
  bool typing = false;
  late Future<List<Patient>> results;

  @override
  void initState() { super.initState(); load(); }

  void load() { results = Future.sync(() => widget.store.search(query, page: page)); }

  @override
  void dispose() { debounce?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.pick ? 'اختيار مريض' : 'بحث عن مريض')),
      body: ReadingColumn(children: [
        TextField(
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
    );
  }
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
  void initState() { super.initState(); load(); }
  void load() { patient = Future.sync(() => widget.store.getPatient(widget.patient.id)); }

  @override
  Widget build(BuildContext context) => Scaffold(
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
  );
}

class PatientEdit extends StatefulWidget {
  const PatientEdit({super.key, required this.store, required this.patient});
  final ClinicStore store;
  final Patient patient;
  @override
  State<PatientEdit> createState() => _PatientEditState();
}

class _PatientEditState extends State<PatientEdit> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.patient.name);
  late final phone = TextEditingController(text: widget.patient.phone);
  bool busy = false;
  String? error;
  @override
  void dispose() { name.dispose(); phone.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تعديل بيانات المريض')),
    body: Form(key: form, child: ReadingColumn(children: [
      TextFormField(controller: name, enabled: !busy, maxLength: 160,
        decoration: const InputDecoration(labelText: 'اسم المريض', counterText: '',
          prefixIcon: Icon(Icons.person_outline)),
        validator: (value) => value!.trim().isEmpty ? 'أدخل اسم المريض.' : null),
      const SizedBox(height: 12),
      TextFormField(controller: phone, enabled: !busy, maxLength: 40,
        textDirection: TextDirection.ltr, keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: 'رقم الهاتف', counterText: '',
          prefixIcon: Icon(Icons.phone_outlined)),
        validator: (value) => value!.trim().isEmpty ? 'أدخل رقم الهاتف.' : null),
      const SizedBox(height: 20),
      if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12),
        child: Notice(error!, error: true)),
      FilledButton(onPressed: busy ? null : () async {
        if (!form.currentState!.validate()) return;
        setState(() { busy = true; error = null; });
        try {
          await widget.store.updatePatient(widget.patient, name.text, phone.text);
          if (context.mounted) Navigator.pop(context);
        } on Exception catch (failure) {
          if (mounted) setState(() { busy = false; error = failure.toString(); });
        }
      }, child: const Text('حفظ التعديل')),
    ])),
  );
}

class BookingPage extends StatefulWidget {
  const BookingPage({super.key, required this.store, required this.day, this.enableVoice,
    this.inDialog = false});

  final bool? enableVoice;
  final bool inDialog;

  final ClinicStore store;
  final DateTime day;

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  bool isNew = true;
  bool reviewing = false;
  bool saving = false;
  bool uncertain = false;
  Patient? selected;
  TimeOfDay? time;
  String? error;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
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
          ? (widget.store as ApiClinicStore).arrival(widget.day, arrival.hour, arrival.minute)
          : DateTime(widget.day.year, widget.day.month, widget.day.day, arrival.hour, arrival.minute);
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
  Widget build(BuildContext context) => Scaffold(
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
            onSelected: saving || uncertain ? null : (_) => setState(() { isNew = true; error = null; })),
          ChoiceChip(label: const Text('مريض موجود'), selected: !isNew,
            onSelected: saving || uncertain ? null : (_) => setState(() { isNew = false; error = null; })),
        ]),
        const SizedBox(height: 12),
        if (isNew) ...[
          if ((widget.enableVoice ?? androidVoiceAvailable) && !saving && !uncertain && !reviewing)
            Padding(padding: const EdgeInsets.only(bottom: 14),
              child: PatientVoiceButton(name: name, phone: phone)),
          TextFormField(controller: name, enabled: !saving && !uncertain, maxLength: 160,
            decoration: const InputDecoration(labelText: 'اسم المريض', counterText: '',
              prefixIcon: Icon(Icons.person_outline)),
            textInputAction: TextInputAction.next,
            validator: (value) => value!.trim().isEmpty ? 'أدخل اسم المريض.' : null),
          const SizedBox(height: 12),
          TextFormField(controller: phone, enabled: !saving && !uncertain, maxLength: 40,
            decoration: const InputDecoration(labelText: 'رقم الهاتف', counterText: '',
              prefixIcon: Icon(Icons.phone_outlined)),
            textDirection: TextDirection.ltr, keyboardType: TextInputType.phone,
            validator: (value) => value!.trim().isEmpty ? 'أدخل رقم الهاتف.' : null),
        ] else
          OutlinedButton.icon(
            icon: const Icon(Icons.search),
            label: Text(selected?.name ?? 'ابحث واختر مريضًا'),
            onPressed: saving || uncertain ? null : () async {
              final patient = await open<Patient>(context, PatientSearch(store: widget.store, pick: true));
              if (mounted && patient != null) setState(() { selected = patient; error = null; });
            },
          ),
        if (!isNew && selected != null)
          Align(alignment: AlignmentDirectional.centerStart,
            child: Text(selected!.phone, textDirection: TextDirection.ltr)),
        const SizedBox(height: 24),
        const Text('وقت الوصول', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(MaterialLocalizations.of(context).formatFullDate(widget.day),
          style: const TextStyle(color: inkMuted)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.schedule),
          label: Text(time == null ? 'حدد وقت الوصول' : MaterialLocalizations.of(context)
            .formatTimeOfDay(time!, alwaysUse24HourFormat: true)),
          onPressed: saving || uncertain ? null : () async {
            final value = await showTimePicker(
              context: context,
              initialTime: time ?? TimeOfDay.fromDateTime(widget.day),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
                child: child!,
              ),
            );
            if (mounted && value != null) setState(() { time = value; error = null; });
          },
        ),
        const SizedBox(height: 18),
      ]),
    ),
  );
}
