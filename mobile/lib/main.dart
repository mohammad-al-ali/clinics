import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'clinic.dart';
import 'api.dart';
import 'session_gate.dart';
import 'patient_voice.dart';

const ink = Color(0xff142c33);
const petrol = Color(0xff124a54);
const paper = Color(0xfff5f8f7);
const rule = Color(0xffd4e2e4);
const softTeal = Color(0xffe4f2ee);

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
    theme: ThemeData(
      useMaterial3: true,
      fontFamily: 'Noto Sans Arabic',
      colorScheme: ColorScheme.fromSeed(seedColor: petrol).copyWith(
        primary: petrol, surface: Colors.white, onSurface: ink, outlineVariant: rule,
      ),
      scaffoldBackgroundColor: paper,
      appBarTheme: const AppBarTheme(backgroundColor: paper, foregroundColor: ink,
        surfaceTintColor: Colors.transparent, titleTextStyle: TextStyle(
          fontFamily: 'Noto Sans Arabic', color: ink, fontSize: 18, fontWeight: FontWeight.w700,
        )),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      )),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: rule)),
        filled: true,
        fillColor: Colors.white,
      ),
    ),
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

  @override
  Widget build(BuildContext context) {
    final live = widget.store is ApiClinicStore ? widget.store as ApiClinicStore : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(live?.clinicName ?? 'عيادة الأسنان التجريبية'),
        actions: [
          IconButton(
            tooltip: 'بحث عن مريض',
            icon: const Icon(Icons.search),
            onPressed: () async {
              await open<void>(context, PatientSearch(store: widget.store));
              if (mounted) setState(load);
            },
          ),
          if (widget.signOut != null) IconButton(
            tooltip: 'تسجيل الخروج', icon: const Icon(Icons.logout), onPressed: widget.signOut,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ReadingColumn(children: [
        const Text('مواعيد العيادة', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: () async {
          final selected = await showDatePicker(context: context, initialDate: day,
            firstDate: DateTime(2020), lastDate: DateTime(2100));
          if (selected != null && mounted) setState(() { day = selected; load(); });
        }, icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(MaterialLocalizations.of(context).formatFullDate(day))),
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('موعد جديد'),
          onPressed: () async {
            final saved = await open<Arrival>(
              context, BookingPage(store: widget.store, day: day),
            );
            if (!mounted || saved == null) return;
            if (live != null) live.bookingAccepted();
            setState(load);
            ScaffoldMessenger.of(this.context).showSnackBar(
              const SnackBar(content: Text('تم حجز الموعد')),
            );
          },
        ),
        const SizedBox(height: 24),
        FutureBuilder<List<Arrival>>(future: arrivals, builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return Column(children: [
            Text(snapshot.error is ApiFailure ? snapshot.error.toString() : 'تعذّر تحميل المواعيد.'),
            TextButton(onPressed: () => setState(load), child: const Text('إعادة المحاولة')),
          ]);
          final rows = snapshot.data!;
          if (rows.isEmpty) return
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('لا توجد مواعيد في هذا اليوم.'),
          );
          return Material(color: Colors.white, clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(side: const BorderSide(color: rule),
              borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
        for (final arrival in rows) ...[
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            leading: DecoratedBox(
              decoration: BoxDecoration(color: softTeal, borderRadius: BorderRadius.circular(9)),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(displayTime(context, arrival.at), textDirection: TextDirection.ltr,
                  style: const TextStyle(color: petrol, fontWeight: FontWeight.w800, fontSize: 16))),
            ),
            title: Text(arrival.patient.name),
            subtitle: const Text('فتح ملف المريض'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () async {
              await open<void>(context, PatientPage(patient: arrival.patient, store: widget.store));
              if (mounted) setState(load);
            },
          ),
          if (arrival != rows.last) const Divider(color: rule, height: 1, indent: 14, endIndent: 14),
        ],
          ]));
        }),
        const SizedBox(height: 20),
        const Text('نسخة اختبار. استخدم بيانات وهمية فقط.', style: TextStyle(color: petrol, fontSize: 12)),
      ]),
    );
  }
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
          decoration: const InputDecoration(labelText: 'اسم المريض أو رقم الهاتف'),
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
        if (rows.isEmpty) const Text('لم نجد مريضًا بهذا الاسم أو الرقم.'),
        for (final patient in rows)
          ListTile(
            title: Text(patient.name),
            subtitle: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(patient.phone, textDirection: TextDirection.ltr),
            ),
            onTap: () async {
              if (widget.pick) {
                Navigator.pop(context, patient);
              } else {
                await open<void>(context, PatientPage(patient: patient, store: widget.store));
                if (mounted) setState(load);
              }
            },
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
      Text(current.name, style: Theme.of(context).textTheme.headlineMedium),
      const Divider(color: rule),
      const Text('رقم الهاتف'),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(current.phone, textDirection: TextDirection.ltr),
      ),
      TextButton(onPressed: () async {
        await open<void>(context, PatientEdit(store: widget.store, patient: current));
        if (mounted) setState(load);
      }, child: const Text('تعديل بيانات المريض')),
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
        decoration: const InputDecoration(labelText: 'اسم المريض'),
        validator: (value) => value!.trim().isEmpty ? 'أدخل اسم المريض.' : null),
      const SizedBox(height: 12),
      TextFormField(controller: phone, enabled: !busy, maxLength: 40,
        textDirection: TextDirection.ltr, keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: 'رقم الهاتف'),
        validator: (value) => value!.trim().isEmpty ? 'أدخل رقم الهاتف.' : null),
      if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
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
  const BookingPage({super.key, required this.store, required this.day, this.enableVoice});

  final bool? enableVoice;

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
    appBar: AppBar(title: const Text('موعد جديد')),
    bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : SafeArea(
      minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Center(heightFactor: 1, child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(liveRegion: true, child: Text(error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)))),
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
        const Text('بيانات المريض', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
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
        const Text('وقت الوصول', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(MaterialLocalizations.of(context).formatFullDate(widget.day)),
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
