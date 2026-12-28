import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../assistant/assistant_controller.dart';
import '../assistant/assistant_models.dart';
import '../clinic.dart';
import '../floating.dart';
import '../kit.dart';
import '../shell.dart';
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

/// Raised by a search button on another tab, after it switches to المرضى: the search field takes the focus.
final patientSearchFocus = ValueNotifier<int>(0);
int _focusSeen = 0;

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
    patientSearchFocus.addListener(_takeFocus);
    // The tab may be built only now, after the button that asked for the focus was pressed.
    if (patientSearchFocus.value != _focusSeen) _takeFocus();
  }

  /// The search buttons of the other tabs put the cursor in the field, so the doctor types at once.
  void _takeFocus() {
    if (!widget.asTab || !mounted) return;
    _focusSeen = patientSearchFocus.value;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) focus.requestFocus(); });
  }

  void load() { results = Future.sync(() => widget.store.search(query, page: page)); }

  void setQuery(String value) {
    debounce?.cancel();
    queryField.text = value;
    setState(() { query = value; typing = false; page = 0; load(); });
  }

  @override
  void dispose() {
    patientSearchFocus.removeListener(_takeFocus);
    debounce?.cancel();
    queryField.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final title = widget.pick ? strings.searchPickPatient
        : widget.asTab ? strings.tabPatients : strings.searchPatient;
    return AssistantScope(
    screen: AssistantScreen.patientSearch,
    filledFields: () => {if (queryField.text.trim().isNotEmpty) AssistantField.query},
    onDraft: (draft) async {
      final value = draft.fields[AssistantField.query];
      if (value != null) setQuery(value);
    },
    child: Scaffold(
      body: HeaderPage(
        maxWidth: 660,
        header: HeaderBar(
          leading: widget.asTab ? const AccountButton() : Navigator.canPop(context)
              ? HeaderButton(icon: Icons.arrow_back_rounded, tooltip: context.strings.back,
                  onTap: () => Navigator.maybePop(context)) : null,
          title: title,
          subtitle: widget.asTab ? widget.store.me.clinicName : null,
        ),
        overlap: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: floating(g, selected: focus.hasFocus),
          child: TextField(
            controller: queryField,
            focusNode: focus,
            maxLength: 100,
            style: const TextStyle(fontSize: 17),
            decoration: InputDecoration(labelText: strings.searchFieldLabel, counterText: '',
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
        children: [
        if (!widget.pick) ...[
          const SizedBox(height: 14),
          PillButton(strings.searchAddPatient, icon: Icons.person_add_alt_1_rounded, height: 50, onTap: () async {
            await open<void>(context, PatientCreatePage(store: widget.store));
            if (mounted) setState(load);
          }),
        ],
        const SizedBox(height: 22),
        FutureBuilder<List<Patient>>(future: results, builder: (context, snapshot) {
          if (typing || snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Column(children: [
            Text(strings.searchFailed),
            TextButton(onPressed: () => setState(load), child: Text(strings.retry)),
          ]);
          final rows = snapshot.data!;
          final typed = query.trim();
          final looksLikePhone = RegExp(r'^[\d٠-٩۰-۹\s()+-]+$').hasMatch(typed); // i18n-ignore: phone pattern
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (rows.isEmpty) Container(
              decoration: floating(g),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              child: Column(children: [
                Icon(Icons.person_search_rounded, color: IconTint.sky.color, size: 40),
                const SizedBox(height: 10),
                Text(typed.isEmpty ? strings.searchNoPatients : strings.searchNoMatch,
                    textAlign: TextAlign.center, style: TextStyle(color: g.ink2, fontSize: 16)),
                // Offer to add whoever the doctor was looking for, with what they typed.
                if (!widget.pick && typed.isNotEmpty) Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: pillFill(g), elevation: 0),
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: Text(strings.searchAddAsNew(typed)),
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
                child: Text(strings.searchPrevious)),
              TextButton(onPressed: rows.length < 20 ? null : () => setState(() { page++; load(); }),
                child: Text(strings.diagNext)),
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
          if (patient.phone.isNotEmpty) Text(patient.phone, textDirection: TextDirection.ltr,
            style: TextStyle(color: g.ink2, fontSize: 15)),
        ])),
        const SizedBox(width: 4),
        // Mirrors with the text direction: it points left, forward, in Arabic.
        Icon(Icons.chevron_right_rounded, color: g.ink3),
      ]),
    ));
  }
}
