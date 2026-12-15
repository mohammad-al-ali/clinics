import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../assistant/assistant_controller.dart';
import '../assistant/assistant_models.dart';
import '../clinic.dart';
import '../floating.dart';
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

  /// The search field shows its focus the way a selected card does.
  final focus = FocusNode();

  @override
  void initState() {
    super.initState();
    load();
    focus.addListener(() { if (mounted) setState(() {}); });
  }

  void load() { results = Future.sync(() => widget.store.search(query, page: page)); }

  void setQuery(String value) {
    debounce?.cancel();
    queryField.text = value;
    setState(() { query = value; typing = false; page = 0; load(); });
  }

  @override
  void dispose() { debounce?.cancel(); queryField.dispose(); focus.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final title = widget.pick ? 'اختيار مريض' : widget.asTab ? 'المرضى' : 'بحث عن مريض';
    return AssistantScope(
    screen: AssistantScreen.patientSearch,
    filledFields: () => {if (queryField.text.trim().isNotEmpty) AssistantField.query},
    onDraft: (draft) async {
      final value = draft.fields[AssistantField.query];
      if (value != null) setQuery(value);
    },
    child: Scaffold(
      body: ReadingColumn(children: [
        // The large title in the brand colour, as on the staff screen.
        Row(children: [
          if (!widget.asTab && Navigator.canPop(context)) ...[
            Pressable(label: 'رجوع', radius: 22, onTap: () => Navigator.maybePop(context), child: Container(
              width: 44, height: 44, decoration: floating(g, radius: 22),
              child: Icon(Icons.arrow_back_rounded, size: 22, color: g.ink),
            )),
            const SizedBox(width: 14),
          ],
          Expanded(child: Semantics(header: true, child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: g.brandStrong, fontSize: 32, fontWeight: FontWeight.w700, height: 1.2)))),
        ]),
        const SizedBox(height: 18),
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: floating(g, selected: focus.hasFocus),
          child: TextField(
            controller: queryField,
            focusNode: focus,
            maxLength: 100,
            style: const TextStyle(fontSize: 17),
            decoration: InputDecoration(labelText: 'اسم المريض أو رقم الهاتف', counterText: '',
              prefixIcon: Icon(Icons.search_rounded, color: g.brandStrong),
              // The card around the field is its outline, so the label stays inside it.
              filled: false, border: InputBorder.none, enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsetsDirectional.fromSTEB(4, 16, 18, 16)),
            onChanged: (value) {
              query = value;
              debounce?.cancel();
              setState(() => typing = true);
              debounce = Timer(const Duration(milliseconds: 250), () {
                if (mounted) setState(() { typing = false; page = 0; load(); });
              });
            },
          ),
        ),
        if (!widget.pick) ...[
          const SizedBox(height: 14),
          PillButton('إضافة مريض جديد', icon: Icons.person_add_alt_1_rounded, height: 50, onTap: () async {
            await open<void>(context, PatientCreatePage(store: widget.store));
            if (mounted) setState(load);
          }),
        ],
        const SizedBox(height: 22),
        FutureBuilder<List<Patient>>(future: results, builder: (context, snapshot) {
          if (typing || snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Column(children: [
            const Text('تعذّر البحث عن المرضى.'),
            TextButton(onPressed: () => setState(load), child: const Text('إعادة المحاولة')),
          ]);
          final rows = snapshot.data!;
          final typed = query.trim();
          final looksLikePhone = RegExp(r'^[\d٠-٩۰-۹\s()+-]+$').hasMatch(typed);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (rows.isEmpty) Container(
              decoration: floating(g),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              child: Column(children: [
                Icon(Icons.person_search_rounded, color: IconTint.sky.color, size: 40),
                const SizedBox(height: 10),
                Text(typed.isEmpty ? 'لا يوجد مرضى بعد.' : 'لم نجد مريضًا بهذا الاسم أو الرقم.',
                    textAlign: TextAlign.center, style: TextStyle(color: g.ink2, fontSize: 16)),
                // Offer to add whoever the doctor was looking for, with what they typed.
                if (!widget.pick && typed.isNotEmpty) Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: pillFill(g), elevation: 0),
                    icon: const Icon(Icons.person_add_alt_1_rounded),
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
              padding: const EdgeInsets.only(bottom: 14),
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
}

class PatientCard extends StatelessWidget {
  const PatientCard({super.key, required this.patient, required this.onOpen});

  final Patient patient;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final summary = patient.summary(DateTime.now());
    return Pressable(onTap: onOpen, child: Container(
      decoration: floating(g),
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 10, 16),
      child: Row(children: [
        InitialAvatar(name: patient.name, radius: 25),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(child: Text(patient.name, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: g.ink, fontSize: 18, fontWeight: FontWeight.w700, height: 1.3))),
            if (patient.profileIncomplete) const Padding(
              padding: EdgeInsetsDirectional.only(start: 8),
              child: IncompleteTag(),
            ),
          ]),
          if (summary.isNotEmpty) Text(summary, style: TextStyle(color: g.ink2, fontSize: 14)),
          if (patient.alerts.isNotEmpty) Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: AlertChips(patient.alerts, compact: true),
          ),
          Text(patient.phone, textDirection: TextDirection.ltr,
            style: TextStyle(color: g.ink2, fontSize: 15)),
        ])),
        const SizedBox(width: 4),
        // Mirrors with the text direction: it points left, forward, in Arabic.
        Icon(Icons.chevron_right_rounded, color: g.ink3),
      ]),
    ));
  }
}
