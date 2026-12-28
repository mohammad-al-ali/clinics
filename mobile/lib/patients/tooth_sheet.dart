import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../clinic.dart';
import '../codes.dart';
import '../floating.dart';
import '../kit.dart';
import '../theme.dart';
import '../ui.dart';
import 'tooth_look.dart';
import '../notices.dart';

/// What the sheet asks of the screen under it when it closes.
enum ToothSheetOutcome { recordVisit }

/// Opens one tooth: a sheet on phones, a dialog on wide windows, as the tooth picker does. [tooth] is null for a
/// tooth that was never examined. [onChanged] runs after a save, or when the sheet had to reload the tooth because
/// someone else changed it, so the chart under it refreshes.
Future<ToothSheetOutcome?> openToothSheet(BuildContext context, {required ClinicStore store, required Patient patient,
    required String code, required Tooth? tooth, VoidCallback? onChanged}) {
  final sheet = ToothSheet(store: store, patient: patient, code: code, tooth: tooth, onChanged: onChanged);
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  if (wide) {
    return showDialog<ToothSheetOutcome>(context: context, builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: sheet)));
  }
  return showModalBottomSheet<ToothSheetOutcome>(context: context, isScrollControlled: true, showDragHandle: true,
      useSafeArea: true, builder: (_) => sheet);
}

class ToothSheet extends StatefulWidget {
  const ToothSheet({super.key, required this.store, required this.patient, required this.code, required this.tooth,
    this.onChanged});

  final ClinicStore store;
  final Patient patient;
  final String code;
  final Tooth? tooth;
  final VoidCallback? onChanged;

  @override
  State<ToothSheet> createState() => _ToothSheetState();
}

class _ToothSheetState extends State<ToothSheet> {
  static const _maxNote = 300;

  late Tooth? current = widget.tooth;
  late ToothState? state = current?.state;
  late Set<ToothSurface> surfaces = {...?current?.surfaces};
  late final note = TextEditingController(text: current?.note ?? '');
  late Future<List<ToothChange>> history = Future(() async => await widget.store.toothHistory(widget.patient.id, widget.code));
  bool saving = false;

  /// The answer was lost, so the same save may or may not have happened; sending it again is safe.
  bool uncertain = false;
  String? error;
  String? notice;

  bool get canWrite => widget.store.can('VISITS_WRITE');

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  bool get dirty {
    final chosen = state, base = current;
    if (chosen == null) return false;
    if (base == null) return true;
    return chosen != base.state || surfaces.length != base.surfaces.length || !surfaces.containsAll(base.surfaces) ||
        note.text.trim() != (base.note ?? '');
  }

  void choose(ToothState value) => setState(() {
    state = value;
    if (!value.allowsSurfaces) surfaces.clear();
    error = null;
  });

  void toggle(ToothSurface surface) => setState(() {
    if (!surfaces.remove(surface)) surfaces.add(surface);
    error = null;
  });

  void show(TextEditingController controller, String text) => controller.value = TextEditingValue(text: text,
      selection: TextSelection.collapsed(offset: text.length));

  Future<void> save() async {
    final chosen = state;
    if (chosen == null || saving) return;
    final strings = context.strings;
    final messenger = Notices.of(context);
    final navigator = Navigator.of(context);
    setState(() { saving = true; error = null; notice = null; });
    try {
      await widget.store.saveTooth(widget.patient.id, widget.code, state: chosen,
          surfaces: [for (final surface in ToothSurface.values) if (surfaces.contains(surface)) surface],
          note: note.text, version: current?.version ?? 0);
      widget.onChanged?.call();
      messenger.showSnackBar(SnackBar(content: Text(strings.toothSaved(widget.code))));
      if (mounted) navigator.pop();
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      if (failure.code == 'STALE_VERSION') return reloadAfterStale();
      setState(() { saving = false; uncertain = failure.uncertain; error = failure.message; });
    } on Exception {
      if (!mounted) return;
      setState(() { saving = false; uncertain = false; error = strings.toothSaveFailed; });
    }
  }

  /// Someone else changed this tooth since the sheet opened: show what is stored now, and say so.
  Future<void> reloadAfterStale() async {
    final strings = context.strings;
    try {
      final fresh = (await widget.store.toothChart(widget.patient.id))[widget.code];
      widget.onChanged?.call();
      if (!mounted) return;
      setState(() {
        current = fresh;
        state = fresh?.state;
        surfaces = {...?fresh?.surfaces};
        show(note, fresh?.note ?? '');
        history = Future(() async => await widget.store.toothHistory(widget.patient.id, widget.code));
        saving = false;
        uncertain = false;
        notice = strings.toothStale;
      });
    } on Exception catch (failure) {
      if (!mounted) return;
      setState(() {
        saving = false;
        uncertain = failure is ApiFailure && failure.uncertain;
        error = failure is ApiFailure ? failure.message : strings.toothSaveFailed;
      });
    }
  }

  void close([ToothSheetOutcome? outcome]) => Navigator.maybePop(context, outcome);

  Widget heading(String text) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Semantics(header: true, child: Text(text,
          style: TextStyle(color: context.glass.ink, fontSize: 16, fontWeight: FontWeight.w700))));

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final writable = canWrite;
    final surfacesAllowed = state?.allowsSurfaces ?? true;
    final canSave = writable && state != null && dirty && !saving;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
      child: Focus(autofocus: true, child: SafeArea(top: false, child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: EdgeInsetsDirectional.fromSTEB(20, windowClass(MediaQuery.sizeOf(context).width) == WindowClass.compact
              ? 4 : 18, 8, 0), child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text(strings.toothNumber(widget.code),
                  style: TextStyle(color: g.ink, fontSize: 21, fontWeight: FontWeight.w700))),
              Text(Fdi.quadrantLabel(Fdi.quadrantOf(widget.code)), style: TextStyle(color: g.ink2, fontSize: 14)),
            ])),
            IconButton(tooltip: strings.close, icon: const Icon(Icons.close_rounded), onPressed: () => close()),
          ])),
          Flexible(child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (writable) Padding(padding: const EdgeInsets.only(top: 12), child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _RecordButton(onTap: saving ? null : () => close(ToothSheetOutcome.recordVisit)))),
              if (!writable) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(strings.toothReadOnly)),
              if (notice != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(notice!)),
              heading(strings.toothStateTitle),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final value in ToothState.values) _StateChip(value, selected: state == value,
                    onTap: writable && !saving ? () => choose(value) : null),
              ]),
              heading(strings.toothSurfacesTitle),
              _Surfaces(code: widget.code, marked: surfaces, enabled: writable && !saving && surfacesAllowed,
                  onToggle: toggle),
              if (!surfacesAllowed) Padding(padding: const EdgeInsets.only(top: 8),
                  child: Text(strings.toothSurfacesNone, style: TextStyle(color: g.ink2, fontSize: 14))),
              if (writable || note.text.isNotEmpty) ...[
                const SizedBox(height: 18),
                TextField(controller: note, readOnly: !writable || saving, minLines: 1, maxLines: 4,
                    maxLength: _maxNote, textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(labelText: strings.toothNote),
                    onChanged: (_) => setState(() => error = null)),
              ],
              heading(strings.toothHistory),
              _History(history: history, onRetry: () => setState(() {
                history = Future(() async => await widget.store.toothHistory(widget.patient.id, widget.code));
              })),
            ]),
          )),
          if (writable) DecoratedBox(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: g.stroke))),
            child: Padding(padding: const EdgeInsets.fromLTRB(20, 10, 20, 12), child: Column(
              mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!, error: true)),
              if (state == null && error == null) Padding(padding: const EdgeInsets.only(bottom: 8),
                  child: Text(strings.toothChooseState, textAlign: TextAlign.center,
                      style: TextStyle(color: g.ink2, fontSize: 14))),
              PillButton(saving ? strings.saving : uncertain && error != null ? strings.retry : strings.saveToothState,
                  filled: true, height: 52, icon: saving ? null : Icons.check_circle_rounded,
                  onTap: canSave ? save : null),
            ])),
          ),
        ]),
      ))),
    );
  }
}

/// «تسجيل معالجة»: opens the visit form for this tooth. At the top of the sheet, where the doctor starts.
class _RecordButton extends StatelessWidget {
  const _RecordButton({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Opacity(opacity: onTap == null ? 0.5 : 1, child: Pressable(radius: 22, onTap: onTap, child: Container(
      height: 44, padding: const EdgeInsets.symmetric(horizontal: 12), decoration: floating(g, radius: 22),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.medical_services_rounded, size: 18, color: g.brandStrong),
        const SizedBox(width: 6),
        Text(context.strings.recordTreatment, style: TextStyle(color: g.ink, fontSize: 15, fontWeight: FontWeight.w700)),
      ]),
    )));
  }
}

/// One state to choose: its icon and name, filled with the state's tone while chosen. At least 44 high.
class _StateChip extends StatelessWidget {
  const _StateChip(this.value, {required this.selected, required this.onTap});

  final ToothState value;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final colors = g.tone(value.tone);
    return Pressable(radius: 22, selected: selected, onTap: onTap, child: Container(
      constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: selected ? Color.alphaBlend(colors.background, g.surface) : g.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(width: 1.5, color: selected ? colors.foreground : g.stroke),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(value.icon, size: 18, color: selected ? colors.foreground : g.ink2),
        const SizedBox(width: 6),
        Text(value.label, style: TextStyle(color: selected ? colors.foreground : g.ink, fontSize: 15,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600)),
      ]),
    ));
  }
}

/// The five faces as a cross: the occlusal or incisal face in the middle, buccal above it, lingual below it,
/// mesial and distal at the sides. Mesial is the side towards the midline, so the cross matches the chart: on
/// the patient's right side the midline is at the right. Drawn left to right whatever the text direction.
class _Surfaces extends StatelessWidget {
  const _Surfaces({required this.code, required this.marked, required this.enabled, required this.onToggle});

  final String code;
  final Set<ToothSurface> marked;
  final bool enabled;
  final ValueChanged<ToothSurface> onToggle;

  static const _cell = 56.0;
  static const _gap = 6.0;

  Widget cell(BuildContext context, ToothSurface surface) {
    final g = context.glass;
    final on = marked.contains(surface);
    return Pressable(radius: 16, selected: on, label: '${surface.letter} ${surface.label}',
        onTap: enabled ? () => onToggle(surface) : null,
        child: Opacity(opacity: enabled || on ? 1 : 0.45, child: Container(
          width: _cell, height: _cell, alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? null : g.surface, gradient: on ? g.fill : null, borderRadius: BorderRadius.circular(16),
            border: Border.all(width: 1.5, color: on ? g.brand : g.stroke)),
          child: ExcludeSemantics(child: Text(surface.letter, style: TextStyle(
              fontSize: 20, fontWeight: FontWeight.w700, color: on ? g.onBrand : g.ink))),
        )));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final mesialAtRight = Fdi.isPatientRight(Fdi.quadrantOf(code));
    final left = mesialAtRight ? ToothSurface.distal : ToothSurface.mesial;
    final right = mesialAtRight ? ToothSurface.mesial : ToothSurface.distal;
    const empty = SizedBox(width: _cell, height: _cell);
    Widget row(Widget a, Widget b, Widget c) => Row(mainAxisSize: MainAxisSize.min, children: [
      a, const SizedBox(width: _gap), b, const SizedBox(width: _gap), c,
    ]);
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Directionality(textDirection: TextDirection.ltr, child: Column(mainAxisSize: MainAxisSize.min, children: [
        row(empty, cell(context, ToothSurface.buccal), empty),
        const SizedBox(height: _gap),
        row(cell(context, left), cell(context, ToothSurface.occlusal), cell(context, right)),
        const SizedBox(height: _gap),
        row(empty, cell(context, ToothSurface.lingual), empty),
      ])),
      const SizedBox(width: 16),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(context.strings.toothSurfacesHint, style: TextStyle(color: g.ink2, fontSize: 13.5, height: 1.5)),
        const SizedBox(height: 8),
        for (final surface in ToothSurface.values) Padding(padding: const EdgeInsets.only(top: 2), child: Row(children: [
          SizedBox(width: 26, child: Text(surface.letter, textDirection: TextDirection.ltr, textAlign: TextAlign.right,
              style: TextStyle(color: g.ink, fontSize: 14, fontWeight: FontWeight.w700))),
          Expanded(child: Text(surface.label, style: TextStyle(color: g.ink, fontSize: 14))),
        ])),
      ])),
    ]);
  }
}

/// Every change of the tooth, newest first, with who made it. A failure here leaves the rest of the sheet usable.
class _History extends StatelessWidget {
  const _History({required this.history, required this.onRetry});

  final Future<List<ToothChange>> history;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return FutureBuilder<List<ToothChange>>(future: history, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return Row(children: [
          Expanded(child: Text(strings.toothHistoryFailed, style: TextStyle(color: g.danger, fontSize: 14))),
          TextButton(onPressed: onRetry, child: Text(strings.retry)),
        ]);
      }
      final changes = snapshot.data!;
      if (changes.isEmpty) return Text(strings.toothHistoryEmpty, style: TextStyle(color: g.ink2, fontSize: 14));
      return Column(children: [
        for (final change in changes) Padding(padding: const EdgeInsets.only(bottom: 8), child: Container(
          decoration: floating(g, radius: 16), padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBubble(change.state.icon, tone: change.state.tone, size: 34),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(strings.toothChangeBy(change.state.label, change.savedBy,
                  '${longDate(change.savedAt)} ${displayTime(context, change.savedAt)}'),
                  style: TextStyle(color: g.ink, fontSize: 14.5, fontWeight: FontWeight.w600)),
              if (change.surfaces.isNotEmpty) Text(change.surfaces.map((surface) => surface.letter).join(' '),
                  textDirection: TextDirection.ltr, style: TextStyle(color: g.ink2, fontSize: 13.5)),
              if (change.note != null && change.note!.isNotEmpty) Text(change.note!,
                  style: TextStyle(color: g.ink2, fontSize: 13.5)),
            ])),
          ]),
        )),
      ]);
    });
  }
}
