import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../api.dart';
import '../clinic.dart';
import '../diagnosis.dart';
import '../floating.dart';
import '../kit.dart';
import '../main.dart' show clinicNow;
import '../pickers.dart';
import '../theme.dart';
import '../tooth_picker.dart';
import '../ui.dart';
import 'diagnosis_suggest.dart';
import 'tooth_look.dart';
import '../notices.dart';

/// From this width the sections lie side by side instead of one step at a time.
const diagnosisWideFrom = 900.0;

/// Opens a diagnosis form: [existing] to read or continue it, or a [template] to start a new one. The form page
/// always takes the whole screen, since the wide layout needs the room.
Future<void> openDiagnosisForm(BuildContext context, ClinicStore store, Patient patient,
    {DiagnosisFormSummary? existing, DiagnosisTemplate? template}) =>
    open<void>(context, DiagnosisFormPage(store: store, patient: patient, existing: existing, template: template));

/// «1٫5» and «٣»: a number as a doctor reads it, without a trailing «.0».
String diagnosisNumberText(num value) => value == value.roundToDouble() ? '${value.round()}' : '$value';

/// A number typed with Western or Arabic-Indic digits and either decimal separator; null when it is not a plain number.
num? parseDiagnosisNumber(String raw) {
  final text = raw.trim()
      .replaceAllMapped(RegExp('[٠-٩]'), (match) => '${match[0]!.codeUnitAt(0) - 0x660}') // i18n-ignore: digit parsing
      .replaceAll('٫', '.').replaceAll('،', '.').replaceAll(',', '.'); // i18n-ignore: decimal separators
  if (!RegExp(r'^-?\d+(\.\d+)?$').hasMatch(text)) return null;
  return num.tryParse(text);
}

String _isoDay(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

/// One tooth_findings row while the doctor edits it. The note keeps its own controller.
class _Row {
  _Row({required this.tooth, required this.finding, String note = ''}) : note = TextEditingController(text: note);

  final String tooth;
  String finding;
  final TextEditingController note;
}

class DiagnosisFormPage extends StatefulWidget {
  const DiagnosisFormPage({super.key, required this.store, required this.patient, this.existing, this.template})
      : assert(existing != null || template != null, 'Open a form, or start one from a template');

  final ClinicStore store;
  final Patient patient;
  final DiagnosisFormSummary? existing;
  final DiagnosisTemplate? template;

  @override
  State<DiagnosisFormPage> createState() => _DiagnosisFormPageState();
}

class _DiagnosisFormPageState extends State<DiagnosisFormPage> {
  DiagnosisTemplate? template;

  /// Chosen here, once, and kept across retries: a repeat of the same save is safe (D78).
  late final String formId = widget.existing?.id ?? const Uuid().v4();
  int version = 0;
  DateTime? completedAt;
  String? visitId;

  late bool loading = widget.existing != null;
  bool loadFailed = false;
  String? loadError;

  /// Fields take input: a caller who can write, on a form that is not completed, or a completed one being corrected.
  bool editing = false;
  bool correcting = false;

  /// Single values (choice, multi_choice, date, tooth); text and number fields keep their text in [texts], and the
  /// findings in [rows].
  final answers = <String, Object?>{};
  final texts = <String, TextEditingController>{};
  final rows = <String, List<_Row>>{};
  final keys = <String, GlobalKey>{};
  final stepKey = GlobalKey();
  int step = 0;

  bool saving = false;

  /// The doctor tried to complete: required fields now show what is missing.
  bool checking = false;
  String? error;

  /// STALE_VERSION or FORM_COMPLETED: the form changed elsewhere, so the only way on is to reload it.
  String? conflict;
  bool leaving = false;
  ToothChart? chart;
  String baseline = '';

  bool get canWrite => widget.store.can('VISITS_WRITE');

  @override
  void initState() {
    super.initState();
    if (widget.existing == null) {
      template = widget.template;
      editing = canWrite;
      baseline = snapshot();
    } else {
      unawaited(load());
    }
    unawaited(loadChart());
  }

  @override
  void dispose() {
    for (final controller in texts.values) {
      controller.dispose();
    }
    for (final list in rows.values) {
      for (final row in list) {
        row.note.dispose();
      }
    }
    super.dispose();
  }

  Future<void> loadChart() async {
    try {
      final loaded = await widget.store.toothChart(widget.patient.id);
      if (mounted) setState(() => chart = loaded);
    } on Exception {
      // The tooth's state is only context; the form works without it.
    }
  }

  /// Reads the form and its template. Called from initState, so the texts are read only after the first await.
  Future<void> load() async {
    setState(() { loading = true; loadFailed = false; loadError = null; });
    try {
      final form = await widget.store.diagnosisForm(widget.patient.id, formId);
      final templates = await widget.store.diagnosisTemplates();
      final found = templates.where((item) => item.id == form.templateId).firstOrNull;
      if (!mounted) return;
      if (found == null) {
        setState(() { loading = false; loadFailed = true; loadError = context.strings.diagTemplateMissing; });
        return;
      }
      setState(() {
        template = found;
        adopt(form);
        editing = canWrite && !form.completed;
        correcting = false;
        checking = false;
        error = null;
        conflict = null;
        loading = false;
      });
    } on Exception catch (failure) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadFailed = true;
        loadError = failure is ApiFailure ? failure.message : context.strings.diagFormLoadFailed;
      });
    }
  }

  TextEditingController controllerFor(DiagnosisField field) => texts.putIfAbsent(field.id, TextEditingController.new);

  void replaceRows(String fieldId, List<_Row> next) {
    final old = rows[fieldId] ?? const <_Row>[];
    rows[fieldId] = next;
    // The old fields are still on screen until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in old) {
        row.note.dispose();
      }
    });
  }

  /// Shows what the server holds: the version to send next, and every answer.
  void adopt(DiagnosisForm form) {
    version = form.version;
    completedAt = form.completedAt;
    visitId = form.visitId;
    answers.clear();
    for (final field in template!.fields) {
      final value = form.answers[field.id];
      switch (field.type) {
        case FieldType.text:
          controllerFor(field).text = value is String ? value : '';
        case FieldType.number:
          controllerFor(field).text = value is num ? diagnosisNumberText(value) : '';
        case FieldType.toothFindings:
          replaceRows(field.id, [
            for (final finding in findingsOf(value)) _Row(tooth: finding.tooth, finding: finding.finding,
                note: finding.note ?? ''),
          ]);
        case FieldType.multiChoice:
          if (value is List) answers[field.id] = [for (final item in value) if (item is String) item];
        case FieldType.choice || FieldType.date || FieldType.tooth:
          if (value is String) answers[field.id] = value;
      }
    }
    baseline = snapshot();
  }

  /// The answers as they would be saved: only what was answered, in the template's order.
  Map<String, Object?> buildAnswers() {
    final built = <String, Object?>{};
    final current = template;
    if (current == null) return built;
    for (final field in current.fields) {
      switch (field.type) {
        case FieldType.choice || FieldType.date || FieldType.tooth:
          final single = answers[field.id];
          if (single is String) built[field.id] = single;
        case FieldType.multiChoice:
          final many = answers[field.id];
          if (many is List && many.isNotEmpty) {
            built[field.id] = [for (final option in field.options) if (many.contains(option.value)) option.value];
          }
        case FieldType.text:
          final text = texts[field.id]?.text.trim() ?? '';
          if (text.isNotEmpty) built[field.id] = text;
        case FieldType.number:
          final number = parseDiagnosisNumber(texts[field.id]?.text ?? '');
          if (number != null) built[field.id] = number;
        case FieldType.toothFindings:
          final list = rows[field.id] ?? const <_Row>[];
          if (list.isNotEmpty) {
            built[field.id] = [
              for (final row in list) DiagnosisFinding(tooth: row.tooth, finding: row.finding, note: row.note.text).toJson(),
            ];
          }
      }
    }
    return built;
  }

  String snapshot() => jsonEncode(buildAnswers());

  bool get dirty => editing && template != null && snapshot() != baseline;

  bool answered(DiagnosisField field) => switch (field.type) {
    FieldType.text => (texts[field.id]?.text.trim() ?? '').isNotEmpty,
    FieldType.number => parseDiagnosisNumber(texts[field.id]?.text ?? '') != null,
    FieldType.toothFindings => (rows[field.id] ?? const <_Row>[]).isNotEmpty,
    _ => isAnswered(answers[field.id]),
  };

  /// The text of a number field when it is not a number in range; null while it is empty or fine.
  String? numberProblem(DiagnosisField field) {
    if (field.type != FieldType.number) return null;
    final raw = texts[field.id]?.text.trim() ?? '';
    if (raw.isEmpty) return null;
    final strings = context.strings;
    final number = parseDiagnosisNumber(raw);
    if (number == null) return strings.diagNumberFormat;
    if (number < field.min || number > field.max) {
      return strings.diagNumberRange(diagnosisNumberText(field.min), diagnosisNumberText(field.max));
    }
    return null;
  }

  String? problemOf(DiagnosisField field) {
    final number = numberProblem(field);
    if (number != null) return number;
    return checking && field.required && !answered(field) ? context.strings.diagFieldRequired : null;
  }

  int sectionOf(DiagnosisField field) => template!.sections.indexWhere((section) => section.fields.contains(field));

  /// Moves to the field's step, scrolls to it and says what is wrong.
  void point(DiagnosisField field, String message) {
    setState(() {
      checking = true;
      error = message;
      conflict = null;
      final index = sectionOf(field);
      if (index >= 0) step = index;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = keys[field.id]?.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 300), alignment: 0.1);
      }
    });
  }

  void goTo(int index) {
    setState(() => step = index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = stepKey.currentContext;
      if (target != null) Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 250));
    });
  }

  Future<void> save({required bool complete}) async {
    final current = template;
    if (saving || !editing || current == null) return;
    final strings = context.strings;
    final messenger = Notices.of(context);
    final navigator = Navigator.of(context);
    for (final field in current.fields) {
      final problem = numberProblem(field);
      if (problem != null) {
        point(field, strings.diagFixNumber(field.label));
        return;
      }
    }
    if (complete) {
      final missing = [for (final field in current.fields) if (field.required && !answered(field)) field];
      if (missing.isNotEmpty) {
        point(missing.first, strings.diagRequiredMissing(missing.first.label));
        return;
      }
    }
    setState(() { saving = true; error = null; conflict = null; });
    try {
      final saved = await widget.store.saveDiagnosisForm(widget.patient.id, formId, templateId: current.id,
          answers: buildAnswers(), visitId: visitId, version: version, complete: complete);
      if (!mounted) return;
      setState(() {
        adopt(saved);
        if (complete) {
          editing = false;
          correcting = false;
        }
        checking = false;
      });
      if (!complete) {
        setState(() => saving = false);
        messenger.showSnackBar(SnackBar(content: Text(strings.diagDraftSaved)));
        return;
      }
      await offerSuggestions(saved);
      messenger.showSnackBar(SnackBar(content: Text(strings.diagCompletedSaved)));
      if (mounted) navigator.pop();
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        saving = false;
        switch (failure.code) {
          case 'STALE_VERSION':
            conflict = failure.code;
            error = strings.diagStale;
          case 'FORM_COMPLETED':
            conflict = failure.code;
            error = strings.diagCompletedElsewhere;
          case 'IDEMPOTENCY_CONFLICT':
            error = strings.diagIdConflict;
          default:
            error = '${failure.message} ${strings.diagInputKept}';
        }
      });
    } on Exception {
      if (!mounted) return;
      setState(() { saving = false; error = strings.diagSaveFailed; });
    }
  }

  /// After a completion: the chart changes the findings suggest, which the doctor confirms one by one. Nothing is
  /// applied without that (D87).
  Future<void> offerSuggestions(DiagnosisForm saved) async {
    final current = template;
    if (current == null || !current.fields.any((field) => field.type == FieldType.toothFindings)) return;
    final strings = context.strings;
    final messenger = Notices.of(context);
    final ToothChart fresh;
    try {
      fresh = await widget.store.toothChart(widget.patient.id);
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(strings.diagSuggestChartFailed)));
      return;
    }
    if (!mounted) return;
    final proposals = toothSuggestions(current, saved.answers, fresh);
    if (proposals.isEmpty) return;
    await openToothSuggestions(context, store: widget.store, patient: widget.patient, suggestions: proposals);
  }

  Future<void> reloadForm() async {
    final messenger = Notices.of(context);
    final strings = context.strings;
    await load();
    if (mounted && !loadFailed) messenger.showSnackBar(SnackBar(content: Text(strings.diagReloaded)));
  }

  Future<void> confirmLeave() async {
    final discard = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(dialog.strings.discardChanges),
      content: Text(dialog.strings.diagNotSaved),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.strings.keepEditing)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.discard)),
      ],
    ));
    if (discard != true || !mounted) return;
    setState(() => leaving = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop();
  }

  // --- the findings of teeth ---

  bool duplicate(DiagnosisField field, String tooth, String finding, _Row? except) =>
      (rows[field.id] ?? const <_Row>[]).any((row) => !identical(row, except) && row.tooth == tooth && row.finding == finding);

  Future<void> addTooth(DiagnosisField field) async {
    final choice = await pickTooth(context);
    final code = choice?.code;
    if (code == null || !mounted) return;
    final option = await chooseFinding(context, field: field, tooth: code);
    if (option == null || !mounted) return;
    if (duplicate(field, code, option.value, null)) {
      Notices.of(context).showSnackBar(SnackBar(content: Text(context.strings.diagDuplicate)));
      return;
    }
    setState(() {
      rows[field.id] = [...rows[field.id] ?? const <_Row>[], _Row(tooth: code, finding: option.value)];
      error = null;
    });
  }

  Future<void> changeFinding(DiagnosisField field, _Row row) async {
    final option = await chooseFinding(context, field: field, tooth: row.tooth, current: row.finding);
    if (option == null || !mounted || option.value == row.finding) return;
    if (duplicate(field, row.tooth, option.value, row)) {
      Notices.of(context).showSnackBar(SnackBar(content: Text(context.strings.diagDuplicate)));
      return;
    }
    setState(() { row.finding = option.value; error = null; });
  }

  void removeRow(DiagnosisField field, _Row row) {
    setState(() {
      rows[field.id] = [for (final item in rows[field.id] ?? const <_Row>[]) if (!identical(item, row)) item];
      error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => row.note.dispose());
  }

  // --- the fields ---

  Widget fieldBlock(DiagnosisField field) {
    final g = context.glass;
    final strings = context.strings;
    final problem = problemOf(field);
    return KeyedSubtree(key: keys.putIfAbsent(field.id, () => GlobalKey()), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8), child: Text.rich(
        TextSpan(text: field.label, children: [if (field.required) TextSpan(text: ' *', style: TextStyle(color: g.danger))]),
        semanticsLabel: field.required ? '${field.label}${strings.listSeparator}${strings.diagRequiredWord}' : field.label,
        style: TextStyle(color: g.ink2, fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.4),
      )),
      switch (field.type) {
        FieldType.choice => choiceInput(field, multi: false),
        FieldType.multiChoice => choiceInput(field, multi: true),
        FieldType.number => numberInput(field),
        FieldType.text => textInput(field),
        FieldType.date => dateInput(field),
        FieldType.tooth => toothInput(field),
        FieldType.toothFindings => findingsInput(field),
      },
      if (problem != null) FieldHint(problem, icon: Icons.error_outline_rounded, tone: GlassTone.danger),
    ]));
  }

  Widget notRecorded() => Padding(padding: const EdgeInsetsDirectional.only(start: 4, top: 2, bottom: 2),
      child: Text(context.strings.diagNotRecorded, style: TextStyle(color: context.glass.ink3, fontSize: 15)));

  Widget choiceInput(DiagnosisField field, {required bool multi}) {
    final raw = answers[field.id];
    final Set<String> chosen = multi ? {...(raw is List ? raw.whereType<String>() : const <String>[])}
        : {if (raw is String) raw};
    if (!editing) {
      final shown = [for (final option in field.options) if (chosen.contains(option.value)) option];
      if (shown.isEmpty) return notRecorded();
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final option in shown) _OptionChip(label: option.label, selected: true, multi: multi, onTap: null),
      ]);
    }
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final option in field.options) _OptionChip(
        label: option.label, selected: chosen.contains(option.value), multi: multi,
        onTap: saving ? null : () => setState(() {
          if (multi) {
            final next = {...chosen};
            if (!next.remove(option.value)) next.add(option.value);
            answers[field.id] = next.toList();
          } else if (chosen.contains(option.value)) {
            answers.remove(field.id);
          } else {
            answers[field.id] = option.value;
          }
          error = null;
        }),
      ),
    ]);
  }

  Widget textInput(DiagnosisField field) {
    final strings = context.strings;
    return TextField(
      controller: controllerFor(field), readOnly: !editing || saving, minLines: 2, maxLines: 6,
      maxLength: field.maxLength, textInputAction: TextInputAction.newline,
      decoration: InputDecoration(hintText: editing ? strings.diagTypeHere : strings.diagNotRecorded,
          counterText: editing ? null : ''),
      onChanged: (_) => setState(() => error = null),
    );
  }

  Widget numberInput(DiagnosisField field) {
    final strings = context.strings;
    return TextField(
      controller: controllerFor(field), readOnly: !editing || saving, textDirection: TextDirection.ltr,
      keyboardType: TextInputType.numberWithOptions(decimal: true, signed: field.min < 0),
      decoration: InputDecoration(hintText: editing ? strings.diagTypeHere : strings.diagNotRecorded),
      onChanged: (_) => setState(() => error = null),
    );
  }

  Widget dateInput(DiagnosisField field) {
    final strings = context.strings;
    final value = answers[field.id];
    final day = value is String ? DateTime.tryParse(value) : null;
    return Row(children: [
      Expanded(child: _PickPill(icon: Icons.calendar_today_rounded, filled: day != null,
          text: day != null ? fullDate(day) : editing ? strings.diagPickDate : strings.diagNotRecorded,
          onTap: editing && !saving ? () => pickDate(field, day) : null)),
      if (editing && day != null) IconButton(tooltip: strings.diagClear, icon: const Icon(Icons.close_rounded),
          onPressed: saving ? null : () => setState(() => answers.remove(field.id))),
    ]);
  }

  Future<void> pickDate(DiagnosisField field, DateTime? current) async {
    final today = DateUtils.dateOnly(clinicNow(widget.store));
    final picked = await askForDay(context, initial: current ?? today, today: today, first: DateTime(1990),
        last: DateTime(2100));
    if (picked != null && mounted) setState(() { answers[field.id] = _isoDay(picked); error = null; });
  }

  Widget toothInput(DiagnosisField field) {
    final strings = context.strings;
    final value = answers[field.id];
    final code = value is String ? value : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: _PickPill(icon: Icons.pin_outlined, filled: code != null, code: code != null,
            text: code ?? (editing ? strings.pickTooth : strings.diagNotRecorded),
            onTap: editing && !saving ? () => pickToothFor(field, code) : null)),
        if (editing && code != null) IconButton(tooltip: strings.diagClear, icon: const Icon(Icons.close_rounded),
            onPressed: saving ? null : () => setState(() => answers.remove(field.id))),
      ]),
      if (code != null && chart != null) Padding(padding: const EdgeInsets.only(top: 8),
          child: Align(alignment: AlignmentDirectional.centerStart, child: _ToothNow(chart![code]))),
    ]);
  }

  Future<void> pickToothFor(DiagnosisField field, String? current) async {
    final choice = await pickTooth(context, current: current);
    if (choice == null || !mounted) return;
    setState(() {
      if (choice.code == null) {
        answers.remove(field.id);
      } else {
        answers[field.id] = choice.code;
      }
      error = null;
    });
  }

  Widget findingsInput(DiagnosisField field) {
    final g = context.glass;
    final strings = context.strings;
    final list = rows[field.id] ?? const <_Row>[];
    final full = list.length >= field.maxRows;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (list.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: editing
          ? Text(strings.diagNoFindings, style: TextStyle(color: g.ink2, fontSize: 14.5)) : notRecorded()),
      for (final row in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: findingCard(field, row)),
      if (editing) PillButton(strings.diagAddTooth, icon: Icons.add_rounded, filled: list.isEmpty, height: 48,
          onTap: saving || full || field.options.isEmpty ? null : () => addTooth(field)),
      if (editing && full) Padding(padding: const EdgeInsets.only(top: 6), child: Text(strings.diagMaxRows,
          style: TextStyle(color: g.ink2, fontSize: 13.5))),
    ]);
  }

  Widget findingCard(DiagnosisField field, _Row row) {
    final g = context.glass;
    final strings = context.strings;
    final option = field.option(row.finding);
    return Container(
      key: ObjectKey(row),
      decoration: floating(g, radius: 18), padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 52, height: 44, alignment: Alignment.center,
              decoration: BoxDecoration(color: g.brandSoft, borderRadius: BorderRadius.circular(14)),
              child: Text(row.tooth, textDirection: TextDirection.ltr,
                  style: TextStyle(color: g.brandStrong, fontSize: 18, fontWeight: FontWeight.w700))),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Pressable(radius: 14, onTap: editing && !saving ? () => changeFinding(field, row) : null, child: Container(
              constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: g.glassSunken, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Expanded(child: Text(option?.label ?? row.finding,
                    style: TextStyle(color: g.ink, fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.35))),
                if (editing) Icon(Icons.expand_more_rounded, color: g.ink2),
              ]),
            )),
            if (chart != null) Padding(padding: const EdgeInsets.only(top: 6),
                child: Align(alignment: AlignmentDirectional.centerStart, child: _ToothNow(chart![row.tooth]))),
          ])),
          if (editing) IconButton(tooltip: strings.diagRemoveRow, icon: const Icon(Icons.delete_outline_rounded),
              onPressed: saving ? null : () => removeRow(field, row)),
        ]),
        if (editing || row.note.text.trim().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: TextField(
          controller: row.note, readOnly: !editing || saving, minLines: 1, maxLines: 3, maxLength: field.noteMaxLength,
          decoration: InputDecoration(hintText: strings.diagFindingNote, counterText: editing ? null : ''),
          onChanged: (_) => setState(() => error = null),
        )),
      ]),
    );
  }

  // --- the layout ---

  Widget sectionCard(DiagnosisSection section, {required bool titled}) {
    final g = context.glass;
    return Container(
      decoration: floating(g), padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (titled) ...[
          Semantics(header: true, child: Text(section.title,
              style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700))),
          const SizedBox(height: 14),
        ],
        for (final (index, field) in section.fields.indexed) ...[
          if (index > 0) const SizedBox(height: 20),
          fieldBlock(field),
        ],
      ]),
    );
  }

  Widget stepHeader(DiagnosisTemplate current, int at) {
    final g = context.glass;
    final strings = context.strings;
    final sections = current.sections;
    return Column(key: stepKey, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (final (index, section) in sections.indexed) Expanded(child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Pressable(radius: 8, onTap: () => goTo(index),
              label: strings.diagStepSemantics(arabicDigits(index + 1), section.title),
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Container(height: 6,
                  decoration: BoxDecoration(color: index <= at ? g.brand : g.stroke,
                      borderRadius: BorderRadius.circular(3))))),
        )),
      ]),
      Padding(padding: const EdgeInsetsDirectional.only(start: 4, bottom: 10), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(strings.diagStepOf(arabicDigits(at + 1), arabicDigits(sections.length)),
            style: TextStyle(color: g.ink2, fontSize: 14)),
        Semantics(header: true, child: Text(sections[at].title,
            style: TextStyle(color: g.ink, fontSize: 21, fontWeight: FontWeight.w700, height: 1.4))),
      ])),
    ]);
  }

  /// Wide windows: two sections side by side, and a section with the teeth across the whole width.
  List<Widget> wideSections(DiagnosisTemplate current) {
    final out = <Widget>[];
    DiagnosisSection? waiting;
    void flush() {
      final lone = waiting;
      if (lone != null) out..add(sectionCard(lone, titled: true))..add(const SizedBox(height: 16));
      waiting = null;
    }
    for (final section in current.sections) {
      if (section.fields.any((field) => field.type == FieldType.toothFindings)) {
        flush();
        out..add(sectionCard(section, titled: true))..add(const SizedBox(height: 16));
        continue;
      }
      final first = waiting;
      if (first == null) {
        waiting = section;
      } else {
        out..add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: sectionCard(first, titled: true)),
          const SizedBox(width: 16),
          Expanded(child: sectionCard(section, titled: true)),
        ]))..add(const SizedBox(height: 16));
        waiting = null;
      }
    }
    flush();
    return out;
  }

  Widget? bottomBar(DiagnosisTemplate current, {required bool wide}) {
    final g = context.glass;
    final strings = context.strings;
    final last = step >= current.sections.length - 1;
    final steps = !wide && current.sections.length > 1;
    final draftMode = editing && !correcting;
    final completeLabel = saving ? strings.saving : correcting ? strings.diagSaveCorrection : strings.diagComplete;
    VoidCallback? complete() => saving ? null : () => save(complete: true);
    VoidCallback? draft() => saving ? null : () => save(complete: false);
    final children = <Widget>[
      if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!, error: true)),
      if (conflict != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: PillButton(strings.diagReload,
          icon: Icons.refresh_rounded, height: 46, onTap: saving ? null : reloadForm)),
    ];
    if (wide) {
      if (editing) {
        children.add(Row(children: [
          if (draftMode) ...[
            Expanded(child: PillButton(strings.diagSaveDraft, icon: Icons.save_rounded, height: 50, onTap: draft())),
            const SizedBox(width: 12),
          ],
          Expanded(child: PillButton(completeLabel, filled: true, height: 50,
              icon: saving ? null : Icons.check_circle_rounded, onTap: complete())),
        ]));
      }
    } else {
      if (steps) {
        children.add(Row(children: [
          Expanded(flex: 2, child: PillButton(strings.back, height: 50, onTap: step > 0 ? () => goTo(step - 1) : null)),
          const SizedBox(width: 10),
          Expanded(flex: 3, child: last
              ? PillButton(editing ? completeLabel : strings.diagNext, filled: true, height: 50,
                  icon: editing && !saving ? Icons.check_circle_rounded : null, onTap: editing ? complete() : null)
              : PillButton(strings.diagNext, filled: true, height: 50, onTap: () => goTo(step + 1))),
        ]));
      } else if (editing) {
        children.add(PillButton(completeLabel, filled: true, height: 50,
            icon: saving ? null : Icons.check_circle_rounded, onTap: complete()));
      }
      // Nothing required is missing, so the doctor need not walk the remaining steps to finish.
      final ready = editing && steps && !last && draftMode
          && current.fields.every((field) => !field.required || answered(field));
      if (ready) {
        children..add(const SizedBox(height: 8))..add(PillButton(completeLabel, height: 46,
            icon: saving ? null : Icons.check_circle_rounded, onTap: complete()));
      }
      if (draftMode) {
        children..add(const SizedBox(height: 8))..add(PillButton(strings.diagSaveDraft, icon: Icons.save_rounded,
            height: 46, onTap: draft()));
      } else if (editing && correcting && steps && !last) {
        children..add(const SizedBox(height: 8))..add(PillButton(strings.diagSaveCorrection,
            icon: Icons.save_rounded, height: 46, onTap: complete()));
      }
    }
    if (children.isEmpty) return null;
    return SafeArea(child: DecoratedBox(
      decoration: BoxDecoration(color: g.surface, border: Border(top: BorderSide(color: g.stroke))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Center(heightFactor: 1, child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 1040 : 660),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children),
        )),
      ),
    ));
  }

  List<Widget> body(DiagnosisTemplate current, {required bool wide}) {
    final g = context.glass;
    final strings = context.strings;
    final at = current.sections.isEmpty ? 0 : step.clamp(0, current.sections.length - 1).toInt();
    return [
      if (!current.reviewed) Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.info_outline_rounded, size: 16, color: g.ink3)),
        const SizedBox(width: 6),
        Expanded(child: Text(strings.diagDraftWording, style: TextStyle(color: g.ink3, fontSize: 13, height: 1.45))),
      ])),
      if (!canWrite) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(strings.diagReadOnly))
      else if (completedAt != null && !editing) Padding(padding: const EdgeInsets.only(bottom: 12), child: Container(
        decoration: floating(g, radius: 20), padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(strings.diagCompletedNotice, style: TextStyle(color: g.ink, fontSize: 14.5, height: 1.5)),
          const SizedBox(height: 10),
          Align(alignment: AlignmentDirectional.centerStart, child: SizedBox(width: 170, child: PillButton(
              strings.diagCorrect, icon: Icons.edit_rounded, height: 46,
              onTap: () => setState(() { editing = true; correcting = true; })))),
        ]),
      ))
      else if (correcting) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(strings.diagCorrecting)),
      if (current.sections.isEmpty) StateCard(icon: Icons.error_outline_rounded, title: strings.diagTemplateMissing,
          tone: GlassTone.danger)
      else if (wide) ...wideSections(current)
      else ...[
        stepHeader(current, at),
        sectionCard(current.sections[at], titled: false),
      ],
      const SizedBox(height: 24),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final current = template;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final wide = MediaQuery.sizeOf(context).width >= diagnosisWideFrom;
    final List<Widget> children;
    if (loading) {
      children = const [SizedBox(height: 24), Center(child: CircularProgressIndicator())];
    } else if (loadFailed || current == null) {
      children = [
        const SizedBox(height: 8),
        StateCard(icon: Icons.error_outline_rounded, title: loadError ?? strings.diagFormLoadFailed,
            tone: GlassTone.danger, action: strings.retry, onAction: load),
      ];
    } else {
      children = body(current, wide: wide);
    }
    return PopScope(
      canPop: !dirty || saving || leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(confirmLeave());
      },
      child: Scaffold(
        backgroundColor: g.background,
        bottomNavigationBar: current == null || loading || loadFailed || keyboard ? null : bottomBar(current, wide: wide),
        body: HeaderPage(
          maxWidth: wide ? 1040 : 660,
          header: HeaderBar(title: current?.name ?? strings.tabDiagnosis, subtitle: widget.patient.name,
              leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
                  onTap: () => Navigator.maybePop(context))),
          children: children,
        ),
      ),
    );
  }
}

/// One answer to choose: filled with the brand tint, and a tick when chosen. At least 44 high. Without [onTap] it is
/// only shown.
class _OptionChip extends StatelessWidget {
  const _OptionChip({required this.label, required this.selected, required this.multi, required this.onTap});

  final String label;
  final bool selected;
  final bool multi;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Pressable(radius: 22, selected: selected, onTap: onTap, child: Container(
      constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: floating(g, radius: 22, selected: selected, color: selected ? g.brandSoft : null),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (selected) ...[Icon(Icons.check_rounded, size: 18, color: g.brandStrong), const SizedBox(width: 6)],
        Flexible(child: Text(label, style: TextStyle(color: selected ? g.brandStrong : g.ink, fontSize: 15,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600))),
      ]),
    ));
  }
}

/// A date or a tooth as a pill that opens its picker. A tooth code stays left to right.
class _PickPill extends StatelessWidget {
  const _PickPill({required this.icon, required this.text, required this.filled, required this.onTap, this.code = false});

  final IconData icon;
  final String text;

  /// An answer is set, so the pill reads as a value and not as an invitation.
  final bool filled;
  final bool code;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Pressable(radius: 26, onTap: onTap, child: Container(
      height: 52, padding: const EdgeInsets.symmetric(horizontal: 14), decoration: floating(g, radius: 26, selected: filled),
      child: Row(children: [
        Icon(icon, size: 20, color: g.brandStrong),
        const SizedBox(width: 8),
        Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
            textDirection: code ? TextDirection.ltr : null,
            style: TextStyle(color: filled ? g.ink : g.ink2, fontSize: 15.5, fontWeight: FontWeight.w700))),
      ]),
    ));
  }
}

/// «في المخطط: نخر»: what the chart holds for the tooth now, so the finding is read against it.
class _ToothNow extends StatelessWidget {
  const _ToothNow(this.tooth);

  final Tooth? tooth;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final state = tooth?.state;
    return Tag(strings.diagToothNow(state?.label ?? strings.notExamined), icon: state?.icon,
        tone: state?.tone ?? GlassTone.neutral);
  }
}

/// Asks which finding a tooth has: a sheet on phones, a dialog on wide windows. Each option that suggests a tooth state
/// says so. Null when closed without a choice.
Future<DiagnosisOption?> chooseFinding(BuildContext context,
    {required DiagnosisField field, required String tooth, String? current}) {
  final chooser = _FindingChooser(field: field, tooth: tooth, current: current);
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  if (wide) {
    return showDialog<DiagnosisOption>(context: context, builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: chooser)));
  }
  return showModalBottomSheet<DiagnosisOption>(context: context, isScrollControlled: true, showDragHandle: true,
      useSafeArea: true, builder: (_) => chooser);
}

class _FindingChooser extends StatelessWidget {
  const _FindingChooser({required this.field, required this.tooth, required this.current});

  final DiagnosisField field;
  final String tooth;
  final String? current;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 10), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(header: true, child: Text(strings.diagFindingTitle(tooth),
            style: TextStyle(color: g.ink, fontSize: 20, fontWeight: FontWeight.w700))),
        const SizedBox(height: 2),
        Text(strings.diagFindingHint, style: TextStyle(color: g.ink2, fontSize: 14)),
      ])),
      Flexible(child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
        for (final option in field.options) Padding(padding: const EdgeInsets.only(bottom: 8), child: Pressable(
          radius: 16, selected: option.value == current, onTap: () => Navigator.pop(context, option),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: floating(g, radius: 16, selected: option.value == current,
                color: option.value == current ? g.brandSoft : null),
            child: Row(children: [
              Expanded(child: Text(option.label, style: TextStyle(color: g.ink, fontSize: 15.5,
                  fontWeight: FontWeight.w600, height: 1.35))),
              if (option.suggestsState case final state?) ...[
                const SizedBox(width: 8),
                Tag(strings.diagSuggestsChip(state.label), icon: state.icon, tone: state.tone),
              ],
            ]),
          ),
        )),
      ])),
    ]));
  }
}
