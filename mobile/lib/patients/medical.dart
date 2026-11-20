import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../assistant/assistant_controller.dart';
import '../assistant/assistant_models.dart';
import '../assistant/draft_fields.dart';
import '../clinic.dart';
import '../codes.dart';
import '../main.dart' show clinicDataRevision;
import '../theme.dart';
import '../ui.dart';

const _highBack = Color(0xfffdecec);
const _highText = Color(0xffb42318);
const _cautionBack = Color(0xfffff4e5);
const _cautionText = Color(0xffb45309);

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
    return Semantics(
      label: '${high ? 'تنبيه طبي عالٍ' : 'تنبيه طبي'}: $text',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: high ? _highBack : _cautionBack, borderRadius: BorderRadius.circular(999),
            border: Border.all(color: high ? const Color(0xfff4b4ae) : const Color(0xfff5c27a))),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: small ? 8 : 10, vertical: small ? 2 : 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(high ? Icons.warning_rounded : Icons.info_outline_rounded, size: small ? 14 : 16,
                color: high ? _highText : _cautionText),
            const SizedBox(width: 4),
            Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: high ? _highText : _cautionText, fontSize: small ? 12 : 13,
                    fontWeight: FontWeight.w700))),
          ]),
        ),
      ),
    );
  }
}

/// The grouped checklist. Pregnancy and breastfeeding are hidden for male patients. High-alert
/// conditions carry a red mark so they stand out while ticking.
class MedicalChecklist extends StatelessWidget {
  const MedicalChecklist({super.key, required this.selected, required this.onChanged, this.sex,
    this.enabled = true});

  final Set<MedicalCondition> selected;
  final ValueChanged<Set<MedicalCondition>> onChanged;
  final Sex? sex;
  final bool enabled;

  Widget _tile(MedicalCondition condition) => CheckboxListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: selected.contains(condition),
    onChanged: !enabled ? null : (checked) => onChanged(checked == true
        ? {...selected, condition} : selected.difference({condition})),
    title: Text(condition.label, style: const TextStyle(fontSize: 14)),
    secondary: condition.level == AlertLevel.high
        ? const Icon(Icons.warning_rounded, color: _highText, size: 18, semanticLabel: 'خطر عالٍ') : null,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    // Two columns from 560 px. Rows grow with their text, so long names wrap instead of clipping.
    final columns = box.maxWidth >= 560 ? 2 : 1;
    final groups = [
      for (final group in MedicalGroup.values)
        if (!(group == MedicalGroup.pregnancy && sex == Sex.male)) group,
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final group in groups) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 2),
          child: Text(group.label, style: const TextStyle(fontWeight: FontWeight.w800, color: primary)),
        ),
        for (final row in _rows(MedicalCondition.values.where((condition) => condition.group == group).toList(), columns))
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final condition in row) Expanded(child: _tile(condition)),
            for (var gap = row.length; gap < columns; gap++) const Spacer(),
          ]),
      ],
    ]);
  });

  static List<List<MedicalCondition>> _rows(List<MedicalCondition> items, int columns) => [
    for (var start = 0; start < items.length; start += columns)
      items.sublist(start, start + columns > items.length ? items.length : start + columns),
  ];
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
        noneKnown = current.recorded && current.conditions.isEmpty;
        medications.text = current.medications ?? '';
        details.text = current.details ?? '';
        suggestions.start(AssistantField.medications, medications.text);
        suggestions.start(AssistantField.details, details.text);
      });
      final draft = widget.draft;
      if (draft != null) await applyDraft(draft);
    } on Exception catch (failure) {
      if (mounted) setState(() => error = failure is ApiFailure ? failure.message : 'تعذّر تحميل التاريخ الطبي.');
    }
  }

  /// Adds the said conditions to what is ticked; text fields follow the usual confirm rule.
  Future<void> applyDraft(AssistantDraft draft) async {
    final said = MedicalCondition.parseAll(draft.fields[AssistantField.conditions]);
    final changes = [
      offerText(suggestions, draft, AssistantField.medications, 'الأدوية', medications),
      offerText(suggestions, draft, AssistantField.details, 'التفاصيل', details),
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
    if (selected.isEmpty && !noneKnown && medications.text.trim().isEmpty && details.text.trim().isEmpty) {
      setState(() => error = 'اختر الحالات الموجودة، أو «لا توجد حالات معروفة».');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      await widget.store.saveMedicalHistory(widget.patient.id, conditions: noneKnown ? const [] : selected.toList(),
          medications: medications.text, details: details.text, version: current.version);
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
      title: const Text('تجاهل التغييرات؟'),
      content: const Text('لم يُحفظ التاريخ الطبي.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('متابعة التعديل')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('تجاهل')),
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
          appBar: AppBar(title: const Text('التاريخ الطبي')),
          body: history == null && error == null ? const Center(child: CircularProgressIndicator())
              : ReadingColumn(children: [
            Text(widget.patient.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text(reviewed == null ? 'لم يُسجَّل من قبل.' : 'آخر مراجعة: ${longDate(reviewed.toLocal())}',
                style: const TextStyle(color: inkMuted)),
            // At the top, so a missing answer is seen without scrolling.
            if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(error!, error: true)),
            const SizedBox(height: 12),
            Surface(child: CheckboxListTile(
              controlAffinity: ListTileControlAffinity.leading,
              value: noneKnown,
              onChanged: busy ? null : (checked) => setState(() {
                noneKnown = checked == true;
                if (noneKnown) selected = {};
                dirty = true;
                error = null;
              }),
              title: const Text('لا توجد حالات معروفة', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('سأل الطبيب المريض، ولا يوجد مرض أو حساسية أو دواء مهم.'),
            )),
            if (!noneKnown) ...[
              if (suggestions.hint(AssistantField.conditions) case final hint?) Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(hint, style: const TextStyle(color: primary)),
              ),
              MedicalChecklist(selected: selected, sex: widget.patient.sex, enabled: !busy,
                  onChanged: (value) => setState(() { selected = value; dirty = true; error = null; })),
            ],
            const SizedBox(height: 16),
            TextField(controller: medications, enabled: !busy, maxLength: 500,
              decoration: InputDecoration(labelText: 'الأدوية الحالية', prefixIcon: const Icon(Icons.medication_outlined),
                  helperText: suggestions.hint(AssistantField.medications)),
              onChanged: (_) => setState(() { dirty = true; suggestions.edited(AssistantField.medications); })),
            const SizedBox(height: 12),
            TextField(controller: details, enabled: !busy, maxLength: 2000, minLines: 2, maxLines: 5,
              decoration: InputDecoration(labelText: 'تفاصيل أخرى', prefixIcon: const Icon(Icons.notes_outlined),
                  helperText: suggestions.hint(AssistantField.details)),
              onChanged: (_) => setState(() { dirty = true; suggestions.edited(AssistantField.details); })),
            const SizedBox(height: 24),
          ]),
          bottomNavigationBar: keyboard || history == null ? null : SafeArea(child: DecoratedBox(
            decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: hairline))),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: FilledButton(onPressed: busy ? null : save,
                  child: Text(busy ? 'جارٍ الحفظ' : 'حفظ التاريخ الطبي')),
            ),
          )),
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
          medications: history.medications, details: history.details, version: history.version);
      clinicDataRevision.value++;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('سُجّلت مراجعة التاريخ الطبي اليوم')));
      }
    } on Exception catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(failure is ApiFailure ? failure.message : 'تعذّر الحفظ. حاول مرة أخرى.')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    return Surface(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          const Expanded(child: Text('التاريخ الطبي', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
          if (history.recorded) TextButton(onPressed: busy ? null : edit, child: const Text('تعديل')),
        ]),
        if (!history.recorded) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text('لم يُسجَّل التاريخ الطبي بعد. اسأل المريض عن الأمراض والحساسية والأدوية.',
                style: TextStyle(color: _cautionText)),
          ),
          FilledButton.tonalIcon(onPressed: edit, icon: const Icon(Icons.playlist_add_check_rounded),
              label: const Text('تسجيل التاريخ الطبي')),
        ] else ...[
          const SizedBox(height: 4),
          if (history.alerts.isNotEmpty) AlertChips(history.alerts)
          else Text(history.conditions.isEmpty ? 'لا توجد حالات معروفة.' : 'لا توجد تنبيهات.',
              style: const TextStyle(color: inkMuted)),
          if (history.conditions.any((condition) => condition.level == AlertLevel.record)) Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('مسجّل أيضًا: ${history.conditions.where((condition) => condition.level == AlertLevel.record)
                .map((condition) => condition.label).join('، ')}', style: const TextStyle(color: inkMuted)),
          ),
          if (history.medications != null) Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('الأدوية: ${history.medications}', style: const TextStyle(color: ink)),
          ),
          if (history.details != null) Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(history.details!, style: const TextStyle(color: ink)),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text(history.reviewedAt == null ? ''
                : 'آخر مراجعة: ${longDate(history.reviewedAt!.toLocal())}', style: const TextStyle(color: inkMuted))),
            OutlinedButton.icon(onPressed: busy ? null : unchanged, icon: const Icon(Icons.task_alt_rounded, size: 18),
                label: const Text('لا تغيير')),
          ]),
        ],
      ],
    ));
  }
}
