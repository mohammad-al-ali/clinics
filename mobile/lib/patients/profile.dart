import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../appointments.dart';
import '../assistant/assistant_controller.dart';
import '../assistant/assistant_models.dart';
import '../booking.dart';
import '../clinic.dart';
import '../main.dart' show clinicDataRevision, clinicNow;
import '../theme.dart';
import '../ui.dart';
import 'medical.dart';
import 'patient_form.dart';

/// A WhatsApp link for a phone as written in the record. A local number starting with 0 takes
/// the clinic's country code; numbers with + or 00 keep theirs.
String? whatsAppLink(String phone, String? countryCode) {
  final digits = phone.replaceAllMapped(RegExp('[٠-٩]'), (match) => '${match[0]!.codeUnitAt(0) - 0x660}')
      .replaceAll(RegExp(r'[^0-9+]'), '');
  final String number;
  if (digits.startsWith('+')) {
    number = digits.substring(1);
  } else if (digits.startsWith('00')) {
    number = digits.substring(2);
  } else if (digits.startsWith('0')) {
    // A local number needs the clinic's country code; without it the link would reach someone else.
    if (countryCode == null) return null;
    number = countryCode + digits.substring(1);
  } else {
    number = digits;
  }
  return number.length < 8 || number.contains('+') ? null : 'https://wa.me/$number';
}

class PatientPage extends StatefulWidget {
  const PatientPage({super.key, required this.patient, required this.store});
  final Patient patient;
  final ClinicStore store;

  @override
  State<PatientPage> createState() => _PatientPageState();
}

class _PatientPageState extends State<PatientPage> {
  late Future<(Patient, MedicalHistory)> record;

  /// Upcoming, then past. Loaded apart, so a failure here leaves the rest of the record usable.
  late Future<(List<Arrival>, List<Arrival>)> appointments;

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
    final id = widget.patient.id;
    record = Future(() async => (await widget.store.getPatient(id), await widget.store.medicalHistory(id)));
    appointments = Future(() async => (await widget.store.patientAppointments(id, upcoming: true),
        await widget.store.patientAppointments(id, upcoming: false)));
  }

  void refresh() { if (mounted) setState(load); }

  Future<void> edit(Patient current) async {
    await open<void>(context, PatientEdit(store: widget.store, patient: current));
    if (mounted) setState(load);
  }

  Future<void> launch(String url) async {
    final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر فتح التطبيق على هذا الجهاز.')));
    }
  }

  @override
  Widget build(BuildContext context) => AssistantScope(
    screen: AssistantScreen.patientRecord,
    patientId: widget.patient.id,
    child: Scaffold(
      appBar: AppBar(title: const Text('ملف المريض')),
      body: FutureBuilder<(Patient, MedicalHistory)>(future: record, builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return ReadingColumn(children: [
          const Text('تعذّر تحميل ملف المريض.'),
          TextButton(onPressed: () => setState(load), child: const Text('إعادة المحاولة')),
        ]);
        final (current, history) = snapshot.data!;
        final store = widget.store;
        final today = clinicNow(store);
        final whatsApp = whatsAppLink(current.phone, store is ApiClinicStore ? store.countryCode : '963');
        final summary = current.summary(today);
        return ReadingColumn(children: [
          Surface(padding: const EdgeInsets.all(20), child: Column(children: [
            InitialAvatar(name: current.name, radius: 36),
            const SizedBox(height: 12),
            Text(current.name, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            if (summary.isNotEmpty) Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(summary, style: const TextStyle(color: inkMuted, fontSize: 15)),
            ),
            if (history.alerts.isNotEmpty) Padding(
              padding: const EdgeInsets.only(top: 10),
              child: AlertChips(history.alerts),
            ),
            if (current.profileIncomplete) Padding(
              padding: const EdgeInsets.only(top: 10),
              child: ActionChip(
                avatar: const Icon(Icons.error_outline_rounded, color: Color(0xffb45309), size: 18),
                backgroundColor: const Color(0xfffff4e5),
                side: const BorderSide(color: Color(0xfff5c27a)),
                label: const Text('ملف ناقص: أكمِل الجنس وتاريخ الميلاد'),
                onPressed: () => edit(current),
              ),
            ),
            const SizedBox(height: 16),
            const Divider(color: hairline, height: 1),
            const SizedBox(height: 12),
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
              IconButton.filledTonal(tooltip: 'اتصال', icon: const Icon(Icons.call_outlined),
                  onPressed: () => launch('tel:${current.phone.replaceAll(' ', '')}')),
              const SizedBox(width: 8),
              if (whatsApp != null) IconButton.filledTonal(tooltip: 'واتساب', icon: const Icon(Icons.chat_outlined),
                  onPressed: () => launch(whatsApp)),
            ]),
          ])),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('تعديل بيانات المريض'),
              onPressed: () => edit(current),
            )),
            const SizedBox(width: 12),
            Expanded(child: FilledButton.icon(
              icon: const Icon(Icons.event_available_outlined, size: 18),
              label: const Text('حجز موعد'),
              onPressed: () => openBooking(context, store, today, patient: current),
            )),
          ]),
          const SizedBox(height: 16),
          MedicalCard(store: store, patient: current, history: history),
          const SizedBox(height: 12),
          PatientAppointments(appointments: appointments, store: store, today: today,
              onRetry: () => setState(load)),
          const SizedBox(height: 12),
          _Details(patient: current),
        ]);
      }),
    ),
  );
}

class _Details extends StatelessWidget {
  const _Details({required this.patient});
  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final birth = patient.birthDate;
    final rows = <(IconData, String, String)>[
      if (birth != null) (Icons.cake_outlined, patient.birthDateEstimated ? 'تاريخ الميلاد (تقريبي)' : 'تاريخ الميلاد',
          longDate(birth)),
      if (patient.address != null) (Icons.place_outlined, 'المدينة أو المنطقة', patient.address!),
      if (patient.occupation != null) (Icons.work_outline, 'المهنة', patient.occupation!),
      if (patient.referralSource != null) (Icons.campaign_outlined, 'كيف عرف العيادة', patient.referralSource!.label),
      if (patient.notes != null) (Icons.notes_outlined, 'ملاحظات', patient.notes!),
    ];
    return Surface(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('البيانات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        if (rows.isEmpty) const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('لا توجد بيانات إضافية بعد.', style: TextStyle(color: inkMuted)),
        ),
        for (final (icon, label, value) in rows) Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: primary, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: inkMuted, fontSize: 13)),
              Text(value, style: const TextStyle(fontSize: 15, color: ink)),
            ])),
          ]),
        ),
      ],
    ));
  }
}
