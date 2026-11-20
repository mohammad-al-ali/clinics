import 'dart:async';

import 'package:flutter/material.dart';

import '../assistant/assistant_controller.dart';
import '../assistant/assistant_models.dart';
import '../clinic.dart';
import '../theme.dart';
import '../ui.dart';
import 'medical.dart';
import 'patient_form.dart';
import 'profile.dart';

class PatientSearch extends StatefulWidget {
  const PatientSearch({super.key, required this.store, this.pick = false, this.initialQuery = '',
    this.asTab = false});

  final ClinicStore store;
  final bool pick;
  final String initialQuery;

  /// Shown as the المرضى tab rather than a pushed page.
  final bool asTab;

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
      appBar: AppBar(automaticallyImplyLeading: !widget.asTab,
          title: Text(widget.pick ? 'اختيار مريض' : widget.asTab ? 'المرضى' : 'بحث عن مريض')),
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
          final typed = query.trim();
          final looksLikePhone = RegExp(r'^[\d٠-٩۰-۹\s()+-]+$').hasMatch(typed);
          return Column(children: [
            if (rows.isEmpty) Surface(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                const Icon(Icons.person_search_outlined, color: primary, size: 36),
                const SizedBox(height: 8),
                Text(typed.isEmpty ? 'لا يوجد مرضى بعد.' : 'لم نجد مريضًا بهذا الاسم أو الرقم.'),
                // Offer to add whoever the doctor was looking for, with what they typed.
                if (!widget.pick && typed.isNotEmpty) Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                    label: Text('إضافة «$typed» كمريض جديد'),
                    onPressed: () async {
                      await open<void>(context, PatientCreatePage(store: widget.store,
                          initialName: looksLikePhone ? '' : typed, initialPhone: looksLikePhone ? typed : ''));
                      if (mounted) setState(load);
                    },
                  ),
                ),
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
  Widget build(BuildContext context) {
    final summary = patient.summary(DateTime.now());
    return Surface(child: InkWell(
    onTap: onOpen,
    borderRadius: BorderRadius.circular(16),
    child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
      InitialAvatar(name: patient.name),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(child: Text(patient.name, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          if (patient.profileIncomplete) const Padding(
            padding: EdgeInsetsDirectional.only(start: 8),
            child: _Tag('ناقص'),
          ),
        ]),
        if (summary.isNotEmpty) Text(summary, style: const TextStyle(color: inkMuted, fontSize: 13)),
        if (patient.alerts.isNotEmpty) Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: AlertChips(patient.alerts, compact: true),
        ),
        Text(patient.phone, textDirection: TextDirection.ltr,
          style: const TextStyle(color: inkMuted, fontSize: 14)),
      ])),
      // Mirrors with the text direction: it points left, forward, in Arabic.
      const Icon(Icons.chevron_right, color: inkMuted),
    ])),
  ));
  }
}

/// A small amber label, such as «ناقص» on an incomplete record.
class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: const Color(0xfffff4e5), borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xfff5c27a))),
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(text, style: const TextStyle(color: Color(0xffb45309), fontSize: 12, fontWeight: FontWeight.w700))),
  );
}
