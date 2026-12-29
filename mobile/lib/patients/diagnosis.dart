import 'package:material_ui/material_ui.dart';

import '../clinic.dart';
import '../diagnosis.dart';
import '../floating.dart';
import '../kit.dart';
import '../theme.dart';
import '../ui.dart';
import 'diagnosis_form.dart';
import 'tooth_look.dart';
import '../notices.dart';

/// The tab «التشخيص» of the patient record (C2): the patient's diagnosis forms, newest first, and the way to start a
/// new one for accounts that may write visits. A prototype for the owner's review (D59) on demo data.
class DiagnosisCard extends StatefulWidget {
  const DiagnosisCard({super.key, required this.store, required this.patient});

  final ClinicStore store;
  final Patient patient;

  @override
  State<DiagnosisCard> createState() => _DiagnosisCardState();
}

class _DiagnosisCardState extends State<DiagnosisCard> {
  List<DiagnosisFormSummary>? forms;

  /// The names of the templates; a form whose template is unknown shows its code instead.
  List<DiagnosisTemplate> templates = const [];
  bool loading = true;
  bool failed = false;

  bool get canWrite => widget.store.can('VISITS_WRITE');

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(DiagnosisCard old) {
    super.didUpdateWidget(old);
    if (old.patient.id != widget.patient.id || old.store != widget.store) {
      forms = null;
      load();
    }
  }

  /// A [quiet] reload keeps what is shown, and keeps it when the reload fails.
  Future<void> load({bool quiet = false}) async {
    if (!quiet) setState(() { loading = true; failed = false; });
    try {
      final loaded = await widget.store.diagnosisForms(widget.patient.id);
      var names = templates;
      try {
        names = await widget.store.diagnosisTemplates();
      } on Exception {
        // The cards still say which template they came from, by its code.
      }
      if (mounted) setState(() { forms = loaded; templates = names; loading = false; failed = false; });
    } on Exception {
      if (mounted) setState(() { loading = false; failed = forms == null; });
    }
  }

  String nameOf(DiagnosisFormSummary form) {
    for (final template in templates) {
      if (template.id == form.templateId) return template.name;
    }
    return form.templateCode;
  }

  Future<void> openForm(DiagnosisFormSummary form) async {
    await openDiagnosisForm(context, widget.store, widget.patient, existing: form);
    if (mounted) await load(quiet: true);
  }

  Future<void> startNew() async {
    final strings = context.strings;
    final messenger = Notices.of(context);
    var found = templates;
    if (!found.any((template) => template.latest)) {
      try {
        found = await widget.store.diagnosisTemplates();
      } on Exception {
        messenger.showSnackBar(SnackBar(content: Text(strings.diagTemplatesFailed)));
        return;
      }
    }
    if (!mounted) return;
    final latest = [for (final template in found) if (template.latest) template];
    if (latest.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(strings.diagNoTemplates)));
      return;
    }
    final chosen = latest.length == 1 ? latest.single : await chooseTemplate(context, latest);
    if (chosen == null || !mounted) return;
    await openDiagnosisForm(context, widget.store, widget.patient, template: chosen);
    if (mounted) await load(quiet: true);
  }

  String findingsText(int count) {
    final strings = context.strings;
    return switch (count) {
      0 => strings.diagNoFindingsCount,
      1 => strings.diagFindingsOne,
      2 => strings.diagFindingsTwo,
      <= 10 => strings.diagFindingsFew(arabicDigits(count)),
      _ => strings.diagFindingsMany(arabicDigits(count)),
    };
  }

  Widget formCard(DiagnosisFormSummary form) {
    final g = context.glass;
    final strings = context.strings;
    final date = form.completedAt ?? form.updatedAt;
    final when = '${fullDate(date)} · ${displayTime(context, date)}';
    final count = form.findingsCount;
    return Pressable(radius: 22, onTap: () => openForm(form), child: Container(
      decoration: floating(g, radius: 22), padding: const EdgeInsets.all(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconBubble(Icons.assignment_rounded, tone: form.completed ? GlassTone.ok : GlassTone.warn, size: 40),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(nameOf(form),
                style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700, height: 1.4))),
            const SizedBox(width: 8),
            form.completed
                ? Tag(strings.diagCompleted, icon: Icons.check_circle_rounded, tone: GlassTone.ok)
                : Tag(strings.diagDraft, icon: Icons.edit_note_rounded, tone: GlassTone.warn),
          ]),
          const SizedBox(height: 2),
          Text(form.completed ? strings.diagCompletedOn(when) : strings.diagSavedOn(when),
              style: TextStyle(color: g.ink2, fontSize: 14, height: 1.4)),
          if (count != null) Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [
            Icon(Icons.pin_outlined, size: 17, color: g.brandStrong),
            const SizedBox(width: 6),
            Expanded(child: Text(findingsText(count),
                style: TextStyle(color: g.ink, fontSize: 14.5, fontWeight: FontWeight.w600))),
          ])),
        ])),
        const SizedBox(width: 4),
        Padding(padding: const EdgeInsets.only(top: 8), child: Icon(Icons.chevron_right_rounded, color: g.ink3)),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final loaded = forms;
    if (loaded == null) {
      return loading
          ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          : StateCard(icon: Icons.error_outline_rounded, title: strings.diagLoadFailed, tone: GlassTone.danger,
              action: strings.retry, onAction: load);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (canWrite) ...[
        PillButton(strings.diagNew, icon: Icons.add_rounded, filled: true, height: 50, onTap: startNew),
        const SizedBox(height: 12),
      ],
      if (loaded.isEmpty) StateCard(icon: Icons.assignment_rounded, title: strings.diagEmptyTitle,
          hint: canWrite ? strings.diagEmptyHint : strings.diagEmptyReadOnly),
      for (final form in loaded) Padding(padding: const EdgeInsets.only(bottom: 10), child: formCard(form)),
    ]);
  }
}

/// Asks which template a new form starts from, when the clinic has more than one. Null when closed without one.
Future<DiagnosisTemplate?> chooseTemplate(BuildContext context, List<DiagnosisTemplate> templates) {
  final chooser = _TemplateChooser(templates: templates);
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  if (wide) {
    return showDialog<DiagnosisTemplate>(context: context, builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: chooser)));
  }
  return showModalBottomSheet<DiagnosisTemplate>(context: context, isScrollControlled: true, showDragHandle: true,
      useSafeArea: true, builder: (_) => chooser);
}

class _TemplateChooser extends StatelessWidget {
  const _TemplateChooser({required this.templates});

  final List<DiagnosisTemplate> templates;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 10), child: Semantics(header: true, child: Text(
          context.strings.diagChooseTemplate, style: TextStyle(color: g.ink, fontSize: 20, fontWeight: FontWeight.w700)))),
      Flexible(child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
        for (final template in templates) Padding(padding: const EdgeInsets.only(bottom: 8), child: Pressable(
          radius: 18, onTap: () => Navigator.pop(context, template),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: floating(g, radius: 18),
            child: Row(children: [
              const IconBubble(Icons.assignment_rounded, size: 36),
              const SizedBox(width: 12),
              Expanded(child: Text(template.name,
                  style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700))),
            ]),
          ),
        )),
      ])),
    ]));
  }
}
