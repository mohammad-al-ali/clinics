import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../api.dart';
import '../clinic.dart';
import '../floating.dart';
import '../kit.dart';
import '../local/synced_store.dart' show readingCopy;
import '../manage_lists.dart';
import '../pickers.dart';
import '../prescriptions.dart';
import '../send/document.dart';
import '../send/send_sheet.dart';
import '../theme.dart';
import '../ui.dart';
import '../visits.dart' show procedureLines;
import 'tooth_look.dart';
import '../notices.dart';

/// Opens the new-prescription form: a dialog over the record on wide windows, a page on phones, as booking does. Returns
/// the issued prescription, or null when the form was closed without issuing one.
Future<Prescription?> openPrescriptionForm(BuildContext context, ClinicStore store, Patient patient) async {
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  final page = PrescriptionFormPage(store: store, patient: patient, inDialog: wide);
  final saved = wide
      ? await showDialog<Prescription>(context: context, barrierDismissible: false, builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640, maxHeight: 860), child: page)))
      : await open<Prescription>(context, page);
  if (saved == null || !context.mounted) return saved;
  Notices.of(context).showSnackBar(SnackBar(content: Text(context.strings.rxIssued(saved.label)),
      action: SnackBarAction(label: context.strings.sendAction, onPressed: () {
        if (!context.mounted) return;
        unawaited(openSendSheet(context, store, patient, prescriptionDocument(store, patient, saved, issuer: store.me.name)));
      })));
  return saved;
}

/// One medicine while the doctor writes it. Each field keeps its own controller.
class _Line {
  _Line(this.id);

  /// Stable while the form is open, so a field can be found by key even after another line was removed.
  final int id;
  final medicine = TextEditingController();
  final dose = TextEditingController();
  final frequency = TextEditingController();
  final duration = TextEditingController();
  final note = TextEditingController();

  List<TextEditingController> get controllers => [medicine, dose, frequency, duration, note];

  /// Nothing written at all: such a line is left out when the prescription is issued.
  bool get blank => controllers.every((controller) => controller.text.trim().isEmpty);

  PrescriptionLine toLine() => PrescriptionLine(medicine: medicine.text, dose: dose.text, frequency: frequency.text,
      duration: duration.text, note: note.text);

  void dispose() {
    for (final controller in controllers) {
      controller.dispose();
    }
  }
}

/// A prescription in two steps (C4): write the medicines, then review them with the allergy warnings and issue. The
/// medicine is one field that both searches the clinic's own names and accepts a new one (D69). Nothing here gives
/// dosing advice or a default: the doctor writes every word of a line.
class PrescriptionFormPage extends StatefulWidget {
  const PrescriptionFormPage({super.key, required this.store, required this.patient, this.inDialog = false});

  final ClinicStore store;
  final Patient patient;
  final bool inDialog;

  @override
  State<PrescriptionFormPage> createState() => _PrescriptionFormPageState();
}

class _PrescriptionFormPageState extends State<PrescriptionFormPage> {
  /// Chosen once, when the form opens, and sent with every attempt. It is the Idempotency-Key and becomes the
  /// prescription's id, so the same request sent again after a lost answer returns the prescription that was stored
  /// instead of making a second one.
  final String idempotencyKey = const Uuid().v4();

  final lines = <_Line>[];

  /// The clinic's own changes to the medicines and the ready wordings (D110); the built-in ones until they are read.
  final lists = <ListKind, ClinicList>{};
  late Future<void> listsRead = readLists();
  int lineCount = 0;
  final note = TextEditingController();
  DentalVisit? visit;

  bool reviewing = false;
  bool checking = false;
  bool saving = false;

  /// The last attempt may or may not have reached the server.
  bool uncertain = false;

  /// The doctor read the warnings and wants to issue anyway.
  bool confirmed = false;
  bool leaving = false;
  String? error;

  /// What the last check answered for a line: the warnings (possibly none) of the medicine name it was asked about.
  final warnings = <_Line, List<PrescriptionWarning>>{};
  final checked = <_Line, String>{};

  /// Lines whose check failed, so the doctor is told it did not run.
  final failedChecks = <_Line>{};

  /// A check that is on its way, by the folded name it was asked about.
  final inFlight = <_Line, String>{};

  @override
  void initState() {
    super.initState();
    lines.add(_Line(++lineCount));
    // Read at once: the ready wordings under the fields are the clinic's own.
    unawaited(listsRead);
  }

  @override
  void dispose() {
    for (final line in lines) {
      line.dispose();
    }
    note.dispose();
    super.dispose();
  }

  List<_Line> get filled => [for (final line in lines) if (!line.blank) line];

  bool get hasWarnings => filled.any((line) => (warnings[line] ?? const <PrescriptionWarning>[]).isNotEmpty);

  /// Something would be lost by leaving.
  bool get dirty => filled.isNotEmpty || note.text.trim().isNotEmpty || visit != null;

  void changed() => setState(() { error = null; confirmed = false; });

  void addLine() => setState(() { lines.add(_Line(++lineCount)); error = null; });

  /// The clinic's favourites first, then the names it prescribed before, then common dental medicines, so a new
  /// clinic has a list to tap.
  Future<List<String>> medicineNames(String typed) async {
    await listsRead;
    final list = lists[ListKind.medicine] ?? const ClinicList();
    final used = await widget.store.medicineSuggestions(query: typed);
    final key = foldMedicine(typed);
    bool matches(String name) => foldMedicine(name).contains(key);
    return list.keep([...list.added.reversed.where(matches), ...used, ...ListKind.medicine.builtIn.where(matches)]);
  }

  Future<void> readLists() async {
    for (final kind in const [ListKind.medicine, ListKind.dose, ListKind.frequency, ListKind.duration]) {
      try {
        final list = await widget.store.clinicList(kind);
        if (!mounted) return;
        setState(() => lists[kind] = list);
      } on Exception {
        // The built-in names of this list work without it.
      }
    }
  }

  Future<void> manageMedicines() async {
    await openManagedList(context, widget.store, ListKind.medicine);
    if (mounted) setState(() => listsRead = readLists());
  }

  /// Usual wordings, tapped instead of typed. Nothing is filled in until the doctor taps.
  Widget quickValues(TextEditingController controller, ListKind kind) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Wrap(spacing: 8, runSpacing: 4, children: [
      for (final value in (lists[kind] ?? const ClinicList()).after(kind.builtIn)) ActionChip(label: Text(value), onPressed: saving ? null : () {
        controller.text = value;
        changed();
      }),
    ]),
  );

  void removeLine(_Line line) {
    setState(() {
      lines.remove(line);
      warnings.remove(line);
      checked.remove(line);
      failedChecks.remove(line);
      error = null;
      confirmed = false;
    });
    // The fields are still on screen until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => line.dispose());
  }

  /// The name changed, so what was said about the old one no longer holds.
  void medicineEdited(_Line line) => setState(() {
    warnings.remove(line);
    checked.remove(line);
    failedChecks.remove(line);
    error = null;
    confirmed = false;
  });

  /// A suggestion was chosen: the line has its name, so it is checked now.
  void medicineChosen(_Line line) {
    medicineEdited(line);
    lineDone(line);
  }

  /// The doctor left the line, or chose its medicine: check the name once, unless that was already done.
  void lineDone(_Line line) {
    if (!mounted || saving || !lines.contains(line)) return;
    final name = foldMedicine(line.medicine.text);
    if (name.isEmpty || checked[line] == name || inFlight[line] == name) return;
    unawaited(check([line]));
  }

  Future<List<PrescriptionWarning>?> ask(List<_Line> todo) async {
    try {
      return await widget.store.checkPrescription(widget.patient.id,
          [for (final line in todo) PrescriptionLine(medicine: line.medicine.text)]);
    } on Exception {
      return null;
    }
  }

  /// Asks the server what these lines would warn about (it saves nothing) and shows each answer under its line. A
  /// failure is shown too: the doctor must know that no check ran. A warning never blocks anything.
  Future<void> check(List<_Line> targets) async {
    final todo = [for (final line in targets) if (line.medicine.text.trim().isNotEmpty) line];
    if (todo.isEmpty) return;
    final sent = {for (final line in todo) line: foldMedicine(line.medicine.text)};
    inFlight.addAll(sent);
    final found = await ask(todo);
    for (final entry in sent.entries) {
      if (inFlight[entry.key] == entry.value) inFlight.remove(entry.key);
    }
    if (!mounted) return;
    setState(() {
      for (final (index, line) in todo.indexed) {
        // The line went, or its medicine changed, while the check ran: the answer is about something else.
        if (!lines.contains(line) || foldMedicine(line.medicine.text) != sent[line]) continue;
        if (found == null) {
          failedChecks.add(line);
        } else {
          warnings[line] = [for (final warning in found) if (warning.line == index) warning];
          checked[line] = sent[line]!;
          failedChecks.remove(line);
        }
      }
    });
  }

  /// What is wrong with the lines, in words, or null.
  String? problem() {
    final strings = context.strings;
    if (filled.isEmpty) return strings.rxNeedMedicine;
    for (final (index, line) in lines.indexed) {
      if (!line.blank && line.medicine.text.trim().isEmpty) return strings.rxMedicineMissing(arabicDigits(index + 1));
    }
    return null;
  }

  /// Checks every medicine again, since the history may have changed, then shows the review.
  Future<void> toReview() async {
    if (checking || saving) return;
    final found = problem();
    if (found != null) {
      setState(() => error = found);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() { checking = true; error = null; });
    await check(filled);
    if (!mounted) return;
    setState(() { checking = false; reviewing = true; confirmed = false; });
  }

  Future<void> issue() async {
    if (saving || (hasWarnings && !confirmed)) return;
    final strings = context.strings;
    final sent = filled;
    setState(() { saving = true; error = null; });
    try {
      final saved = await widget.store.issuePrescription(widget.patient.id, idempotencyKey,
          lines: [for (final line in sent) line.toLine()], note: note.text, visitId: visit?.id);
      if (!mounted) return;
      await tellLateWarnings(saved, sent);
      if (mounted) Navigator.pop(context, saved);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        saving = false;
        uncertain = failure.uncertain;
        error = failure.code == 'IDEMPOTENCY_CONFLICT' ? strings.rxIdConflict
            : failure.uncertain ? strings.rxIssueMaybe : '${failure.message} ${strings.rxInputKept}';
      });
    } on Exception {
      if (!mounted) return;
      setState(() { saving = false; uncertain = false; error = strings.rxIssueFailed; });
    }
  }

  /// The answer to the issue is matched against the allergies of that moment. A warning the doctor did not see in the
  /// review is told to him now, since the prescription is already issued.
  Future<void> tellLateWarnings(Prescription saved, List<_Line> sent) async {
    final unseen = <String>{};
    for (final warning in saved.warnings) {
      if (warning.line < 0 || warning.line >= sent.length) continue;
      final line = sent[warning.line];
      if ((warnings[line] ?? const <PrescriptionWarning>[]).isEmpty) unseen.add(line.medicine.text.trim());
    }
    if (unseen.isEmpty) return;
    await showDialog<void>(context: context, builder: (dialog) => AlertDialog(
      title: Text(dialog.strings.rxLateTitle),
      content: Text('${dialog.strings.rxLateBody(unseen.join(dialog.strings.listSeparator))}\n${dialog.strings.rxWarnCaveat}'),
      actions: [FilledButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.strings.close))],
    ));
  }

  Future<void> pickVisit() async {
    final choice = await showVisitChooser(context, widget.store, widget.patient, visit?.id);
    if (choice != null && mounted) setState(() { visit = choice.visit; error = null; });
  }

  Future<void> confirmLeave() async {
    final discard = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(dialog.strings.discardChanges),
      content: Text(dialog.strings.rxNotSaved),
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

  // --- writing ---

  Widget lineCard(_Line line, int index) {
    final g = context.glass;
    final strings = context.strings;
    final found = warnings[line] ?? const <PrescriptionWarning>[];
    Widget field(TextEditingController controller, String label, int max, String name, {int maxLines = 1}) => TextField(
      key: ValueKey('rx-$name-${line.id}'), controller: controller, enabled: !saving, maxLength: max, minLines: 1,
      maxLines: maxLines, decoration: InputDecoration(labelText: label, counterText: ''),
      onChanged: (_) => changed(),
    );
    return Focus(
      key: ObjectKey(line),
      skipTraversal: true,
      onFocusChange: (has) {
        if (!has) lineDone(line);
      },
      child: Container(
        decoration: floating(g, radius: 22), padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Semantics(header: true, child: Text(strings.rxMedicineN(arabicDigits(index + 1)),
                style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700)))),
            if (lines.length > 1) IconButton(tooltip: strings.rxRemoveMedicine, icon: const Icon(Icons.delete_outline_rounded),
                onPressed: saving ? null : () => removeLine(line)),
          ]),
          const SizedBox(height: 4),
          SuggestField<String>(
            key: ValueKey('rx-medicine-${line.id}'),
            controller: line.medicine,
            label: strings.rxMedicineLabel,
            listTitle: strings.rxMedicineListTitle,
            placeholder: strings.rxMedicinePlaceholder,
            icon: Icons.medication_outlined,
            enabled: !saving,
            maxLength: maxMedicineLength,
            delay: const Duration(milliseconds: 250),
            options: medicineNames,
            textOf: (name) => name,
            failedText: strings.rxSuggestionsFailed,
            onTyped: (_) => medicineEdited(line),
            onChosen: (_) => medicineChosen(line),
          ),
          const SizedBox(height: 14),
          field(line.dose, strings.rxDose, maxLineFieldLength, 'dose'),
          quickValues(line.dose, ListKind.dose),
          const SizedBox(height: 12),
          field(line.frequency, strings.rxFrequency, maxLineFieldLength, 'frequency'),
          quickValues(line.frequency, ListKind.frequency),
          const SizedBox(height: 12),
          field(line.duration, strings.rxDuration, maxLineFieldLength, 'duration'),
          quickValues(line.duration, ListKind.duration),
          const SizedBox(height: 12),
          field(line.note, strings.rxLineNote, maxLineNoteLength, 'note', maxLines: 2),
          if (failedChecks.contains(line)) FieldHint(strings.rxCheckUnavailableLine, icon: Icons.info_rounded,
              tone: GlassTone.warn),
          if (found.isNotEmpty) _WarningPanel(found),
        ]),
      ),
    );
  }

  Widget visitPill() {
    final g = context.glass;
    final strings = context.strings;
    final chosen = visit;
    return Row(children: [
      Expanded(child: Pressable(radius: 26, onTap: saving ? null : pickVisit, child: Container(
        height: 52, padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: floating(g, radius: 26, selected: chosen != null),
        child: Row(children: [
          Icon(Icons.link_rounded, size: 20, color: g.brandStrong),
          const SizedBox(width: 8),
          Flexible(child: Text(chosen == null ? strings.rxLinkVisit : strings.rxLinkedTo(fullDate(chosen.occurredAt)),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: chosen == null ? g.ink2 : g.ink, fontSize: 15.5, fontWeight: FontWeight.w700))),
        ]),
      ))),
      if (chosen != null) IconButton(tooltip: strings.rxLinkClear, icon: const Icon(Icons.close_rounded),
          onPressed: saving ? null : () => setState(() => visit = null)),
    ]);
  }

  List<Widget> writeBody() {
    final g = context.glass;
    final strings = context.strings;
    final full = lines.length >= maxPrescriptionLines;
    return [
      for (final (index, line) in lines.indexed) Padding(padding: const EdgeInsets.only(bottom: 12),
          child: lineCard(line, index)),
      PillButton(strings.rxAddMedicine, icon: Icons.add_rounded, height: 48, onTap: saving || full ? null : addLine),
      Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(onPressed: saving ? null : manageMedicines,
          icon: const Icon(Icons.tune_rounded, size: 18), label: Text(strings.manageMedicines))),
      if (full) Padding(padding: const EdgeInsets.only(top: 6), child: Text(
          strings.rxMaxMedicines(arabicDigits(maxPrescriptionLines)), style: TextStyle(color: g.ink2, fontSize: 13.5))),
      const SizedBox(height: 16),
      Container(
        decoration: floating(g), padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(key: const ValueKey('rx-note'), controller: note, enabled: !saving, minLines: 2, maxLines: 5,
              maxLength: maxPrescriptionNoteLength, decoration: InputDecoration(labelText: strings.rxNoteOptional),
              onChanged: (_) => changed()),
          if (widget.store.can('VISITS_READ')) ...[
            const SizedBox(height: 14),
            visitPill(),
          ],
        ]),
      ),
      const SizedBox(height: 24),
    ];
  }

  // --- review ---

  Widget reviewLine(_Line line, int index) {
    final g = context.glass;
    final strings = context.strings;
    final found = warnings[line] ?? const <PrescriptionWarning>[];
    final written = [
      for (final part in [line.dose.text, line.frequency.text, line.duration.text])
        if (part.trim().isNotEmpty) part.trim(),
    ].join(' · ');
    return Padding(padding: const EdgeInsets.only(bottom: 10), child: Container(
      decoration: floating(g, radius: 20), padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(strings.rxMedicineN(arabicDigits(index + 1)), style: TextStyle(color: g.ink2, fontSize: 13.5)),
        Text(line.medicine.text.trim(),
            style: TextStyle(color: g.ink, fontSize: 16.5, fontWeight: FontWeight.w700, height: 1.4)),
        if (written.isNotEmpty) Text(written, style: TextStyle(color: g.ink, fontSize: 14.5, height: 1.45)),
        if (line.note.text.trim().isNotEmpty) Text(line.note.text.trim(),
            style: TextStyle(color: g.ink2, fontSize: 14, height: 1.45)),
        if (failedChecks.contains(line) || !warnings.containsKey(line)) FieldHint(strings.rxCheckUnavailableLine,
            icon: Icons.info_rounded, tone: GlassTone.warn),
        if (found.isNotEmpty) _WarningPanel(found),
      ]),
    ));
  }

  List<Widget> reviewBody() {
    final g = context.glass;
    final strings = context.strings;
    final shown = filled;
    final anyWarning = hasWarnings;
    final unchecked = shown.any((line) => !warnings.containsKey(line));
    final linked = visit;
    return [
      Padding(padding: const EdgeInsetsDirectional.only(start: 4, bottom: 12), child: Row(children: [
        Icon(Icons.person_rounded, size: 20, color: g.brandStrong),
        const SizedBox(width: 8),
        Expanded(child: Text(strings.rxReviewPatient(widget.patient.name),
            style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700))),
      ])),
      for (final (index, line) in shown.indexed) reviewLine(line, index),
      if (note.text.trim().isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Container(
        decoration: floating(g, radius: 20), padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(strings.rxNote, style: TextStyle(color: g.ink2, fontSize: 13.5)),
          Text(note.text.trim(), style: TextStyle(color: g.ink, fontSize: 15, height: 1.5)),
        ]),
      )),
      if (linked != null) Padding(padding: const EdgeInsetsDirectional.only(start: 4, bottom: 10), child: Row(children: [
        Icon(Icons.link_rounded, size: 18, color: g.brandStrong),
        const SizedBox(width: 6),
        Expanded(child: Text(strings.rxLinkedTo(fullDate(linked.occurredAt)), style: TextStyle(color: g.ink2, fontSize: 14.5))),
      ])),
      if (readingCopy.value?.toLocal() case final at?) Padding(padding: const EdgeInsets.only(bottom: 8),
          child: FieldHint(strings.rxCheckedHere('${longDate(at)} ${displayTime(context, at)}'),
              icon: Icons.cloud_off_rounded, tone: GlassTone.warn)),
      if (unchecked) FieldHint(strings.rxCheckUnavailable, icon: Icons.warning_amber_rounded, tone: GlassTone.warn)
      else if (!anyWarning) FieldHint(strings.rxNoWarnings, icon: Icons.info_rounded),
      if (anyWarning) Padding(padding: const EdgeInsets.only(top: 8), child: Pressable(
        radius: 18, selected: confirmed, onTap: saving ? null : () => setState(() => confirmed = !confirmed),
        child: Container(
          padding: const EdgeInsets.all(12), decoration: floating(g, radius: 18, selected: confirmed),
          child: Row(children: [
            Icon(confirmed ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 26,
                color: confirmed ? g.brand : g.ink3),
            const SizedBox(width: 10),
            Expanded(child: Text(strings.rxConfirmWarnings,
                style: TextStyle(color: g.ink, fontSize: 15, fontWeight: FontWeight.w700, height: 1.4))),
          ]),
        ),
      )),
      const SizedBox(height: 12),
      Notice(strings.rxFinalNotice),
      const SizedBox(height: 24),
    ];
  }

  Widget bottomBar() {
    final g = context.glass;
    final strings = context.strings;
    final canIssue = !saving && (!hasWarnings || confirmed);
    return SafeArea(child: DecoratedBox(
      decoration: BoxDecoration(color: g.surface, border: Border(top: BorderSide(color: g.stroke))),
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 10), child: Center(heightFactor: 1,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!, error: true)),
          if (reviewing) Row(children: [
            Expanded(flex: 2, child: PillButton(strings.rxBackToEdit, height: 50,
                onTap: saving ? null : () => setState(() { reviewing = false; error = null; }))),
            const SizedBox(width: 10),
            Expanded(flex: 3, child: PillButton(
                saving ? strings.rxIssuing : uncertain && error != null ? strings.retry : strings.rxIssue,
                filled: true, height: 50, icon: saving ? null : Icons.check_circle_rounded,
                onTap: canIssue ? issue : null)),
          ]) else PillButton(checking ? strings.rxChecking : strings.rxReview, filled: true, height: 50,
              icon: checking ? null : Icons.playlist_add_check_rounded, onTap: checking ? null : toReview),
        ])),
      )),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return PopScope(
      canPop: !dirty || saving || leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(confirmLeave());
      },
      child: Scaffold(
        backgroundColor: g.background,
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : bottomBar(),
        body: HeaderPage(
          maxWidth: 640,
          header: HeaderBar(
            title: reviewing ? strings.rxReviewTitle : strings.rxNew, subtitle: widget.patient.name,
            leading: HeaderButton(icon: widget.inDialog ? Icons.close_rounded : Icons.arrow_back_rounded,
                tooltip: widget.inDialog ? strings.close : strings.back, onTap: () => Navigator.maybePop(context)),
          ),
          children: reviewing ? reviewBody() : writeBody(),
        ),
      ),
    );
  }
}

/// The allergy warnings of one medicine, in amber: what matched when it is known, the generic wording when the answer
/// does not name the allergy, and always that this is a text match only and that no warning means nothing.
class _WarningPanel extends StatelessWidget {
  const _WarningPanel(this.found);

  final List<PrescriptionWarning> found;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final tone = g.tone(GlassTone.warn);
    final named = [for (final warning in found) if (warning.allergy case final allergy?) allergy.text];
    final generic = found.any((warning) => warning.allergy == null);
    return Padding(padding: const EdgeInsets.only(top: 12), child: Semantics(liveRegion: true, child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Color.alphaBlend(tone.background, g.surface), borderRadius: BorderRadius.circular(16),
          border: Border.all(width: 1.5, color: tone.foreground.withValues(alpha: 0.5))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.warning_amber_rounded, size: 22, color: tone.foreground)),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(strings.rxWarnTitle, style: TextStyle(color: tone.foreground, fontSize: 15, fontWeight: FontWeight.w700)),
          for (final name in named) Padding(padding: const EdgeInsets.only(top: 4), child: Text(strings.rxWarnNamed(name),
              style: TextStyle(color: g.ink, fontSize: 14.5, height: 1.5))),
          if (generic) Padding(padding: const EdgeInsets.only(top: 4), child: Text(strings.rxWarnGeneric,
              style: TextStyle(color: g.ink, fontSize: 14.5, height: 1.5))),
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(strings.rxWarnCaveat,
              style: TextStyle(color: g.ink2, fontSize: 13.5, height: 1.5))),
        ])),
      ]),
    )));
  }
}

/// The visit the doctor chose, or none: [visit] is null for «بدون ربط».
class VisitChoice {
  const VisitChoice(this.visit);

  final DentalVisit? visit;
}

/// Asks which of the patient's latest visits the prescription belongs to: a sheet on phones, a dialog on wide windows.
/// Null when closed without a choice.
Future<VisitChoice?> showVisitChooser(BuildContext context, ClinicStore store, Patient patient, String? currentId) {
  final chooser = _VisitChooser(store: store, patient: patient, currentId: currentId);
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  if (wide) {
    return showDialog<VisitChoice>(context: context, builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640), child: chooser)));
  }
  return showModalBottomSheet<VisitChoice>(context: context, isScrollControlled: true, showDragHandle: true,
      useSafeArea: true, builder: (_) => chooser);
}

class _VisitChooser extends StatefulWidget {
  const _VisitChooser({required this.store, required this.patient, required this.currentId});

  final ClinicStore store;
  final Patient patient;
  final String? currentId;

  @override
  State<_VisitChooser> createState() => _VisitChooserState();
}

class _VisitChooserState extends State<_VisitChooser> {
  late Future<List<DentalVisit>> visits = Future(() async => await widget.store.visits(widget.patient.id));

  Widget row(BuildContext context, {required String title, String? detail, required bool selected,
      required VoidCallback onTap}) {
    final g = context.glass;
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: Pressable(
      radius: 16, selected: selected, onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: floating(g, radius: 16, selected: selected, color: selected ? g.brandSoft : null),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(title, style: TextStyle(color: g.ink, fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.35)),
          if (detail != null && detail.isNotEmpty) Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: g.ink2, fontSize: 14, height: 1.4)),
        ]),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 10), child: Semantics(header: true, child: Text(
          strings.rxChooseVisit, style: TextStyle(color: g.ink, fontSize: 20, fontWeight: FontWeight.w700)))),
      Flexible(child: FutureBuilder<List<DentalVisit>>(future: visits, builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(strings.rxVisitsFailed, style: TextStyle(color: g.danger, fontSize: 14.5)),
            const SizedBox(height: 8),
            PillButton(strings.retry, height: 46, onTap: () => setState(() {
              visits = Future(() async => await widget.store.visits(widget.patient.id));
            })),
          ]));
        }
        final found = snapshot.data!;
        return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
          row(context, title: strings.rxNoLink, selected: widget.currentId == null,
              onTap: () => Navigator.pop(context, const VisitChoice(null))),
          if (found.isEmpty) Padding(padding: const EdgeInsets.only(top: 4),
              child: Text(strings.rxNoVisits, style: TextStyle(color: g.ink2, fontSize: 14.5))),
          for (final item in found) row(context,
              title: '${fullDate(item.occurredAt)} · ${displayTime(context, item.occurredAt)}',
              detail: item.procedures.isEmpty ? item.notes
                  : procedureLines(item.procedures).take(3).join(strings.listSeparator),
              selected: item.id == widget.currentId, onTap: () => Navigator.pop(context, VisitChoice(item))),
        ]);
      })),
    ]));
  }
}
