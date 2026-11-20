import 'package:flutter/material.dart';

import '../assistant/assistant_controller.dart';
import '../assistant/assistant_models.dart';
import '../clinic.dart';
import '../main.dart' show clinicDataRevision;
import '../theme.dart';
import '../ui.dart';
import 'patient_form.dart';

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
