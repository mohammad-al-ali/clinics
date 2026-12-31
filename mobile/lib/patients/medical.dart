import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../assistant/assistant_controller.dart';
import '../assistant/assistant_models.dart';
import '../assistant/draft_fields.dart';
import '../clinic.dart';
import '../clinic_lists.dart';
import '../codes.dart';
import '../floating.dart';
import '../kit.dart';
import '../l10n/app_strings.dart';
import '../main.dart' show clinicDataRevision;
import '../pickers.dart' show FieldHint;
import '../theme.dart';
import '../ui.dart';
import '../notices.dart';

/// Medical alerts as chips: red for a high alert, amber for caution, always with an icon and a
/// word, never color alone. [compact] shows the first alert and how many more, for list rows.
class AlertChips extends StatelessWidget {
  const AlertChips(this.alerts, {super.key, this.compact = false});

  final List<MedicalCondition> alerts;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (alerts.isEmpty) return const SizedBox.shrink();
    if (compact) {
      final first = alerts.first;
      return _Chip(first.level, alerts.length == 1 ? first.label : '${first.label} +${alerts.length - 1}', small: true);
    }
    return Wrap(spacing: 6, runSpacing: 6, children: [
      for (final alert in alerts) _Chip(alert.level, alert.label),
    ]);
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.level, this.text, {this.small = false});
  final AlertLevel level;
  final String text;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final high = level == AlertLevel.high;
    final tone = context.glass.tone(high ? GlassTone.danger : GlassTone.warn);
    return Semantics(
      label: high ? context.strings.medicalAlertHighLabel(text) : context.strings.medicalAlertLabel(text),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: tone.background, borderRadius: BorderRadius.circular(999),
            border: Border.all(color: tone.foreground.withValues(alpha: 0.35))),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: small ? 8 : 10, vertical: small ? 2 : 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(high ? Icons.warning_rounded : Icons.info_outline_rounded, size: small ? 14 : 16,
                color: tone.foreground),
            const SizedBox(width: 4),
            Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: tone.foreground, fontSize: 13.5, fontWeight: FontWeight.w700))),
          ]),
        ),
      ),
    );
  }
}

/// The grouped checklist, as pills to tick. Pregnancy and breastfeeding are hidden for male patients.
/// High-alert conditions are marked in red, before and after ticking, so they stand out.
class MedicalChecklist extends StatefulWidget {
  const MedicalChecklist({super.key, required this.store, required this.selected, required this.onChanged,
    required this.diseases, required this.allergies, required this.onNamesChanged, this.sex, this.enabled = true});

  final ClinicStore store;
  final Set<MedicalCondition> selected;
  final ValueChanged<Set<MedicalCondition>> onChanged;

  /// Diseases and allergies ticked by name (D99), beside the built-in conditions.
  final Set<String> diseases, allergies;
  final void Function(Set<String> diseases, Set<String> allergies) onNamesChanged;
  final Sex? sex;
  final bool enabled;

  @override
  State<MedicalChecklist> createState() => _MedicalChecklistState();
}

class _MedicalChecklistState extends State<MedicalChecklist> {
  final search = TextEditingController();
  final searchFocus = FocusNode();

  /// The clinic's own changes to the lists; a failure to load leaves the built-in choices.
  ClinicList diseaseList = const ClinicList(), allergyList = const ClinicList();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final diseases = await widget.store.clinicList(ListKind.disease);
      final allergies = await widget.store.clinicList(ListKind.allergy);
      if (mounted) setState(() { diseaseList = diseases; allergyList = allergies; });
    } on Exception {
      // The built-in conditions work without them.
    }
  }

  @override
  void dispose() {
    search.dispose();
    searchFocus.dispose();
    super.dispose();
  }

  Iterable<MedicalGroup> get _groups => MedicalGroup.values.where(
      (group) => group != MedicalGroup.derived && !(group == MedicalGroup.pregnancy && widget.sex == Sex.male));

  /// Ticks what was typed: a built-in condition with that name, or a new entry of the clinic's list.
  Future<void> _add(ListKind kind) async {
    final name = search.text.trim();
    if (name.isEmpty) {
      searchFocus.requestFocus();
      return;
    }
    final key = foldName(name);
    for (final condition in MedicalCondition.values) {
      if (_groups.contains(condition.group) && foldName(condition.label) == key) {
        widget.onChanged({...widget.selected, condition});
        setState(search.clear);
        return;
      }
    }
    final disease = kind == ListKind.disease;
    final ticked = disease ? widget.diseases : widget.allergies;
    final known = [...(disease ? diseaseList : allergyList).added, ...ticked];
    final entry = known.firstWhere((item) => foldName(item) == key, orElse: () => name);
    widget.onNamesChanged(disease ? {...widget.diseases, entry} : widget.diseases,
        disease ? widget.allergies : {...widget.allergies, entry});
    setState(search.clear);
    final messenger = Notices.of(context);
    final failed = context.strings.listAddFailed;
    try {
      final list = await widget.store.addToClinicList(kind, entry);
      if (mounted) setState(() => disease ? diseaseList = list : allergyList = list);
    } on Exception {
      // It is still ticked for this patient and saved with them.
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  /// The clinic took it off its checklist. One this patient has stays, and so does one that raises an alert.
  bool _removed(MedicalCondition condition) {
    final kind = condition.group == MedicalGroup.allergies ? ListKind.allergy : ListKind.disease;
    return !widget.selected.contains(condition) && !kind.isFixed(condition.label)
        && (kind == ListKind.allergy ? allergyList : diseaseList).hides(condition.label);
  }

  bool _matches(String label) => foldName(label).contains(foldName(search.text));

  Widget _named(String name, Set<String> ticked, ValueChanged<Set<String>> changed) {
    final selected = ticked.contains(name);
    return FilterChip(
      label: Text(name), selected: selected,
      onSelected: !widget.enabled ? null
          : (_) => changed(selected ? ticked.difference({name}) : {...ticked, name}),
    );
  }

  /// The sections the person folded away, by title.
  final _folded = <String>{};

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final g = context.glass;
    final searching = search.text.trim().isNotEmpty;
    // A section's title folds and opens it; a search opens them all, and a folded one still says how many are ticked.
    Widget title(String text, {required bool first, required bool open, required int ticked}) => Padding(
      padding: EdgeInsets.only(top: first ? 0 : 8, bottom: 4),
      child: Semantics(header: true, button: true, expanded: open, child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: searching ? null : () => setState(() => open ? _folded.add(text) : _folded.remove(text)),
        child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Row(children: [
          Expanded(child: Text(text,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: g.brandStrong))),
          if (ticked > 0) Container(
            margin: const EdgeInsetsDirectional.only(end: 6),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(color: g.brandSoft, borderRadius: BorderRadius.circular(12)),
            child: Text('$ticked', style: TextStyle(color: g.brandStrong, fontSize: 13,
                fontWeight: FontWeight.w700)),
          ),
          if (!searching) Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: g.ink2),
        ])),
      )),
    );
    final diseases = <String>{...diseaseList.added, ...widget.diseases}.where(_matches).toList();
    final allergies = <String>{...allergyList.added, ...widget.allergies}.where(_matches).toList();
    final sections = <(String, int, List<Widget>)>[
      for (final group in _groups)
        (group.label, widget.selected.where((condition) => condition.group == group).length
            + (group == MedicalGroup.allergies ? widget.allergies.length : 0), [
          for (final condition in MedicalCondition.values)
            if (condition.group == group && _matches(condition.label) && !_removed(condition))
              _ConditionPill(condition: condition, selected: widget.selected.contains(condition),
                onTap: !widget.enabled ? null : () => widget.onChanged(widget.selected.contains(condition)
                    ? widget.selected.difference({condition}) : {...widget.selected, condition}),
              ),
          if (group == MedicalGroup.allergies)
            for (final name in allergies)
              _named(name, widget.allergies, (value) => widget.onNamesChanged(widget.diseases, value)),
        ]),
      (strings.otherDiseases, widget.diseases.length, [
        for (final name in diseases)
          _named(name, widget.diseases, (value) => widget.onNamesChanged(value, widget.allergies)),
      ]),
    ].where((section) => section.$3.isNotEmpty).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: search, focusNode: searchFocus, enabled: widget.enabled, maxLength: 80,
          decoration: InputDecoration(labelText: strings.searchMedical, counterText: '',
              prefixIcon: const Icon(Icons.search_rounded)),
          onChanged: (_) => setState(() {})),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(icon: const Icon(Icons.add_rounded, size: 18), label: Text(strings.addDisease),
            onPressed: widget.enabled ? () => _add(ListKind.disease) : null),
        OutlinedButton.icon(icon: const Icon(Icons.add_rounded, size: 18), label: Text(strings.addAllergy),
            onPressed: widget.enabled ? () => _add(ListKind.allergy) : null),
      ]),
      const SizedBox(height: 14),
      for (final (index, section) in sections.indexed) ...[
        title(section.$1, first: index == 0, open: searching || !_folded.contains(section.$1), ticked: section.$2),
        if (searching || !_folded.contains(section.$1)) Padding(padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: section.$3)),
      ],
    ]);
  }
}

/// One condition: it fills when ticked, red for a high alert and the brand tint for the rest.
class _ConditionPill extends StatelessWidget {
  const _ConditionPill({required this.condition, required this.selected, required this.onTap});

  final MedicalCondition condition;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final high = condition.level == AlertLevel.high;
    final danger = g.tone(GlassTone.danger);
    final ink = selected ? (high ? danger.foreground : g.brandStrong) : g.ink;
    return Opacity(opacity: onTap == null ? 0.5 : 1, child: Pressable(
      radius: 22, selected: selected, onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? (high ? danger.background : g.brandSoft) : g.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(width: 1.5, color: selected ? (high ? danger.foreground : g.brand) : g.stroke),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (selected) Icon(Icons.check_rounded, size: 18, color: ink)
          else if (high) Icon(Icons.warning_rounded, size: 18, color: danger.foreground,
              semanticLabel: context.strings.highRiskLabel),
          if (selected || high) const SizedBox(width: 6),
          Flexible(child: Text(condition.label, style: TextStyle(color: ink, fontSize: 15, fontWeight: FontWeight.w600))),
        ]),
      ),
    ));
  }
}

/// The medical-history form (D25): the checklist, «لا توجد حالات معروفة», medicines, and details.
/// The assistant can fill it; saving is always the doctor's.
class MedicalHistoryPage extends StatefulWidget {
  const MedicalHistoryPage({super.key, required this.store, required this.patient, this.draft});

  final ClinicStore store;
  final Patient patient;
  final AssistantDraft? draft;

  @override
  State<MedicalHistoryPage> createState() => _MedicalHistoryPageState();
}

class _MedicalHistoryPageState extends State<MedicalHistoryPage> {
  final medications = TextEditingController();
  final details = TextEditingController();
  final suggestions = SuggestedFields();
  Set<MedicalCondition> selected = {};
  Set<String> diseases = {}, allergies = {};
  bool noneKnown = false;
  MedicalHistory? history;
  String? error;
  bool busy = false;
  bool dirty = false;

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load() async {
    try {
      final current = await widget.store.medicalHistory(widget.patient.id);
      if (!mounted) return;
      setState(() {
        history = current;
        selected = current.conditions.toSet();
        diseases = current.otherConditions.toSet();
        allergies = current.allergyNames.toSet();
        noneKnown = current.recorded && current.conditions.isEmpty && diseases.isEmpty && allergies.isEmpty;
        medications.text = current.medications ?? '';
        details.text = current.details ?? '';
        suggestions.start(AssistantField.medications, medications.text);
        suggestions.start(AssistantField.details, details.text);
      });
      final draft = widget.draft;
      if (draft != null) await applyDraft(draft);
    } on Exception catch (failure) {
      if (mounted) setState(() => error = failure is ApiFailure ? failure.message : context.strings.medicalLoadFailed);
    }
  }

  /// Adds the said conditions to what is ticked; text fields follow the usual confirm rule.
  Future<void> applyDraft(AssistantDraft draft) async {
    final said = MedicalCondition.parseAll(draft.fields[AssistantField.conditions]);
    final changes = [
      offerText(suggestions, draft, AssistantField.medications, appStrings.rxMedicinesTitle, medications),
      offerText(suggestions, draft, AssistantField.details, appStrings.medicalDetailsField, details),
    ].whereType<FieldChange>().toList();
    setState(() {
      if (said.isNotEmpty) {
        selected = {...selected, ...said};
        noneKnown = false;
        suggestions.filled(AssistantField.conditions, said.map((condition) => condition.wire).join(','));
      }
      dirty = true;
    });
    if (changes.isNotEmpty && await confirmChanges(context, changes) && mounted) setState(() {});
  }

  Future<void> save() async {
    final current = history;
    if (current == null) return;
    if (selected.isEmpty && diseases.isEmpty && allergies.isEmpty && !noneKnown && medications.text.trim().isEmpty && details.text.trim().isEmpty) {
      setState(() => error = context.strings.medicalPick);
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      await widget.store.saveMedicalHistory(widget.patient.id, conditions: noneKnown ? const [] : selected.toList(),
          medications: medications.text, details: details.text, version: current.version,
          otherConditions: noneKnown ? const [] : diseases.toList(),
          allergies: current.allergiesNamed(noneKnown ? const [] : allergies));
      clinicDataRevision.value++;
      if (!mounted) return;
      setState(() => dirty = false);
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop();
    } on ApiFailure catch (failure) {
      if (mounted) setState(() { busy = false; error = failure.message; });
    } on Exception catch (failure) {
      if (mounted) setState(() { busy = false; error = failure.toString(); });
    }
  }

  Future<void> confirmLeave() async {
    final discard = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(dialog.strings.discardChanges),
      content: Text(dialog.strings.medicalNotSaved),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.strings.keepEditing)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.discard)),
      ],
    ));
    if (discard != true || !mounted) return;
    setState(() => dirty = false);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    medications.dispose();
    details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final reviewed = history?.reviewedAt;
    return AssistantScope(
      screen: AssistantScreen.medicalHistoryEdit,
      patientId: widget.patient.id,
      filledFields: () => {
        if (selected.isNotEmpty) AssistantField.conditions,
        if (medications.text.trim().isNotEmpty) AssistantField.medications,
        if (details.text.trim().isNotEmpty) AssistantField.details,
      },
      onDraft: applyDraft,
      micClearance: keyboard ? 0 : 76,
      child: PopScope(
        canPop: !dirty || busy,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !busy) unawaited(confirmLeave());
        },
        child: Scaffold(
          body: HeaderPage(
            maxWidth: 660,
            header: HeaderBar(title: strings.medicalHistory, subtitle: widget.patient.name,
                leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
                    onTap: () => Navigator.maybePop(context))),
            children: history == null && error == null
                ? const [SizedBox(height: 24), Center(child: CircularProgressIndicator())]
                : [
              // At the top, so a missing answer is seen without scrolling.
              if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!, error: true)),
              Padding(padding: const EdgeInsetsDirectional.only(start: 8, bottom: 12), child: Text(
                  reviewed == null ? strings.neverRecorded : strings.lastReview(longDate(reviewed.toLocal())),
                  style: TextStyle(color: g.ink2))),
              Container(
                decoration: floating(g, selected: noneKnown),
                child: Material(type: MaterialType.transparency, child: CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  value: noneKnown,
                  onChanged: busy ? null : (checked) => setState(() {
                    noneKnown = checked == true;
                    if (noneKnown) { selected = {}; diseases = {}; allergies = {}; }
                    dirty = true;
                    error = null;
                  }),
                  title: Text(strings.noKnownConditions, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(strings.noneKnownSub),
                )),
              ),
              if (!noneKnown) ...[
                const SizedBox(height: 12),
                Container(
                  decoration: floating(g), padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (suggestions.hint(AssistantField.conditions) case final hint?) Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: FieldHint(hint),
                    ),
                    MedicalChecklist(store: widget.store, selected: selected, sex: widget.patient.sex, enabled: !busy,
                        diseases: diseases, allergies: allergies,
                        onNamesChanged: (d, a) => setState(() { diseases = d; allergies = a; dirty = true; error = null; }),
                        onChanged: (value) => setState(() { selected = value; dirty = true; error = null; })),
                  ]),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                decoration: floating(g), padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(controller: medications, enabled: !busy, maxLength: 500,
                    decoration: InputDecoration(labelText: strings.currentMedications,
                        prefixIcon: const Icon(Icons.medication_outlined),
                        helperText: suggestions.hint(AssistantField.medications)),
                    onChanged: (_) => setState(() { dirty = true; suggestions.edited(AssistantField.medications); })),
                  const SizedBox(height: 12),
                  TextField(controller: details, enabled: !busy, maxLength: 2000, minLines: 2, maxLines: 5,
                    decoration: InputDecoration(labelText: strings.otherDetails,
                        prefixIcon: const Icon(Icons.notes_outlined),
                        helperText: suggestions.hint(AssistantField.details)),
                    onChanged: (_) => setState(() { dirty = true; suggestions.edited(AssistantField.details); })),
                ]),
              ),
              const SizedBox(height: 24),
            ],
          ),
          bottomNavigationBar: keyboard || history == null ? null
              : SaveBar(label: strings.saveMedical, busy: busy, onSave: save),
        ),
      ),
    );
  }
}

/// The medical summary on the patient record: alerts, medicines, the last review, and a one-tap
/// «لا تغيير» that saves the same answers as reviewed today. Before the first save, a reminder.
class MedicalCard extends StatefulWidget {
  const MedicalCard({super.key, required this.store, required this.patient, required this.history});

  final ClinicStore store;
  final Patient patient;
  final MedicalHistory history;

  @override
  State<MedicalCard> createState() => _MedicalCardState();
}

class _MedicalCardState extends State<MedicalCard> {
  bool busy = false;

  Future<void> edit() => open<void>(context, MedicalHistoryPage(store: widget.store, patient: widget.patient));

  Future<void> unchanged() async {
    final history = widget.history;
    setState(() => busy = true);
    try {
      await widget.store.saveMedicalHistory(widget.patient.id, conditions: history.conditions,
          medications: history.medications, details: history.details, version: history.version,
          otherConditions: history.otherConditions, allergies: history.allergies);
      clinicDataRevision.value++;
      if (mounted) {
        Notices.of(context).showSnackBar(SnackBar(content: Text(context.strings.medicalReviewSaved)));
      }
    } on Exception catch (failure) {
      if (mounted) {
        Notices.of(context).showSnackBar(SnackBar(
            content: Text(failure is ApiFailure ? failure.message : context.strings.saveFailedRetry)));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final history = widget.history;
    return Container(
      decoration: floating(g), padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconBubble(Icons.monitor_heart_rounded, tone: history.alerts.isEmpty ? GlassTone.brand : GlassTone.danger, size: 36),
          const SizedBox(width: 10),
          Expanded(child: Semantics(header: true, child: Text(strings.medicalHistory,
              style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700)))),
          if (history.recorded) TextButton(onPressed: busy ? null : edit, child: Text(strings.editLabel)),
        ]),
        const SizedBox(height: 10),
        if (!history.recorded) ...[
          Text(strings.medicalNotRecordedYet, style: TextStyle(color: g.warn, height: 1.5)),
          const SizedBox(height: 12),
          PillButton(strings.recordMedical, icon: Icons.playlist_add_check_rounded, height: 48, onTap: edit),
        ] else ...[
          if (history.alerts.isNotEmpty) AlertChips(history.alerts)
          else if (history.allergyNames.isEmpty) Text(history.conditions.isEmpty && history.otherConditions.isEmpty
                  ? strings.noKnownConditionsDot : strings.noAlerts,
              style: TextStyle(color: g.ink2)),
          if (history.allergyNames.isNotEmpty) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(strings.allergiesLine(history.allergyNames.join(strings.listSeparator)),
                style: TextStyle(color: g.tone(GlassTone.danger).foreground, fontWeight: FontWeight.w700)),
          ),
          if (history.otherConditions.isNotEmpty) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(strings.diseasesLine(history.otherConditions.join(strings.listSeparator)), style: TextStyle(color: g.ink)),
          ),
          if (history.conditions.any((condition) => condition.level == AlertLevel.record)) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(strings.alsoRecorded(history.conditions.where((condition) => condition.level == AlertLevel.record)
                .map((condition) => condition.label).join(strings.listSeparator)), style: TextStyle(color: g.ink2)),
          ),
          if (history.medications != null) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(strings.medicationsLine(history.medications!), style: TextStyle(color: g.ink)),
          ),
          if (history.details != null) Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(history.details!, style: TextStyle(color: g.ink)),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text(history.reviewedAt == null ? ''
                : strings.lastReview(longDate(history.reviewedAt!.toLocal())), style: TextStyle(color: g.ink2))),
            const SizedBox(width: 8),
            SizedBox(width: 140, child: PillButton(strings.noChange, icon: Icons.task_alt_rounded, height: 44,
                onTap: busy ? null : unchanged)),
          ]),
        ],
      ]),
    );
  }
}
