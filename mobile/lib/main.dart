import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'clinic.dart';

const ink = Color(0xff142c33);
const petrol = Color(0xff124a54);
const paper = Color(0xfff2f7f8);
const rule = Color(0xffd4e2e4);

void main() => runApp(ClinicsApp(now: DateTime.now));

class ClinicsApp extends StatelessWidget {
  ClinicsApp({super.key, required this.now, ClinicStore? store})
    : store = store ?? DemoClinicStore(now());

  final DateTime Function() now;
  final ClinicStore store;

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
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
      )),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
      ),
    ),
    home: TodayPage(store: store, now: now),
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
  const TodayPage({super.key, required this.store, required this.now});

  final ClinicStore store;
  final DateTime Function() now;

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  @override
  Widget build(BuildContext context) {
    final day = widget.now();
    final arrivals = widget.store.today(day);
    return Scaffold(
      appBar: AppBar(
        title: const Text('عيادة الأسنان التجريبية'),
        actions: [
          IconButton(
            tooltip: 'بحث عن مريض',
            icon: const Icon(Icons.search),
            onPressed: () => open<void>(context, PatientSearch(store: widget.store)),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ReadingColumn(children: [
        const Text('اليوم', style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800)),
        Text(MaterialLocalizations.of(context).formatFullDate(day)),
        const SizedBox(height: 8),
        const Text('بيانات تجريبية • لا تدخل بيانات مرضى حقيقية'),
        const SizedBox(height: 20),
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('موعد جديد'),
          onPressed: () async {
            final saved = await open<Arrival>(
              context, BookingPage(store: widget.store, day: day),
            );
            if (!mounted || saved == null) return;
            setState(() {});
            ScaffoldMessenger.of(this.context).showSnackBar(
              const SnackBar(content: Text('تم حجز الموعد')),
            );
          },
        ),
        const SizedBox(height: 32),
        const Text('مواعيد الوصول', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
        const Divider(color: petrol, thickness: 2),
        if (arrivals.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('لا توجد مواعيد اليوم. أضف موعدًا للبدء.'),
          ),
        for (final arrival in arrivals) ...[
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: SizedBox(
              width: 56,
              child: Text(displayTime(context, arrival.at),
                style: const TextStyle(color: petrol, fontWeight: FontWeight.bold, fontSize: 17)),
            ),
            title: Text(arrival.patient.name),
            subtitle: const Text('فتح ملف المريض'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => open<void>(context, PatientPage(patient: arrival.patient)),
          ),
          const Divider(color: rule, height: 1),
        ],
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

  @override
  Widget build(BuildContext context) {
    final results = widget.store.search(query);
    return Scaffold(
      appBar: AppBar(title: Text(widget.pick ? 'اختيار مريض' : 'بحث عن مريض')),
      body: ReadingColumn(children: [
        TextField(
          decoration: const InputDecoration(labelText: 'اسم المريض أو رقم الهاتف'),
          onChanged: (value) => setState(() => query = value),
        ),
        const SizedBox(height: 12),
        if (results.isEmpty) const Text('لم نجد مريضًا بهذا الاسم أو الرقم.'),
        for (final patient in results)
          ListTile(
            title: Text(patient.name),
            subtitle: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(patient.phone, textDirection: TextDirection.ltr),
            ),
            onTap: () {
              if (widget.pick) {
                Navigator.pop(context, patient);
              } else {
                open<void>(context, PatientPage(patient: patient));
              }
            },
          ),
      ]),
    );
  }
}

class PatientPage extends StatelessWidget {
  const PatientPage({super.key, required this.patient});
  final Patient patient;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ملف المريض')),
    body: ReadingColumn(children: [
      Text(patient.name, style: Theme.of(context).textTheme.headlineMedium),
      const Divider(color: rule),
      const Text('رقم الهاتف'),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(patient.phone, textDirection: TextDirection.ltr),
      ),
    ]),
  );
}

class BookingPage extends StatefulWidget {
  const BookingPage({super.key, required this.store, required this.day});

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
    if (reviewing || !form.currentState!.validate()) return;
    final chosen = selected;
    final arrival = time;
    if ((!isNew && chosen == null) || arrival == null) {
      setState(() => error = !isNew && chosen == null
        ? 'اختر مريضًا للموعد.' : 'حدد وقت الوصول.');
      return;
    }
    final at = DateTime(widget.day.year, widget.day.month, widget.day.day,
      arrival.hour, arrival.minute);
    final newPatient = isNew;
    final patientName = newPatient ? name.text.trim() : chosen!.name;
    final patientPhone = newPatient ? phone.text.trim() : chosen!.phone;
    reviewing = true;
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
            Text('وقت الوصول: ${displayTime(dialog, at)}'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('تعديل')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('حفظ الموعد')),
        ],
      ),
    );
    if (!mounted) return;
    reviewing = false;
    if (confirm != true) return;
    try {
      final saved = widget.store.book(at, patient: newPatient ? null : chosen,
        name: patientName, phone: patientPhone);
      Navigator.pop(context, saved);
    } on Exception {
      setState(() => error = 'تعذر حفظ الموعد. حاول مرة أخرى.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('موعد جديد')),
    body: Form(
      key: form,
      child: ReadingColumn(children: [
        const Text('المريض', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          ChoiceChip(label: const Text('مريض جديد'), selected: isNew,
            onSelected: (_) => setState(() { isNew = true; error = null; })),
          ChoiceChip(label: const Text('مريض موجود'), selected: !isNew,
            onSelected: (_) => setState(() { isNew = false; error = null; })),
        ]),
        const SizedBox(height: 12),
        if (isNew) ...[
          TextFormField(controller: name,
            decoration: const InputDecoration(labelText: 'اسم المريض'),
            textInputAction: TextInputAction.next,
            validator: (value) => value!.trim().isEmpty ? 'أدخل اسم المريض.' : null),
          const SizedBox(height: 12),
          TextFormField(controller: phone,
            decoration: const InputDecoration(labelText: 'رقم الهاتف'),
            textDirection: TextDirection.ltr, keyboardType: TextInputType.phone,
            validator: (value) => value!.trim().isEmpty ? 'أدخل رقم الهاتف.' : null),
        ] else
          OutlinedButton.icon(
            icon: const Icon(Icons.search),
            label: Text(selected?.name ?? 'ابحث واختر مريضًا'),
            onPressed: () async {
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
          onPressed: () async {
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
        if (error != null) Semantics(liveRegion: true, child: Text(error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error))),
        FilledButton(onPressed: review, child: const Text('مراجعة الموعد')),
      ]),
    ),
  );
}
