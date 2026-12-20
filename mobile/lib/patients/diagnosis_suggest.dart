import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../clinic.dart';
import '../codes.dart';
import '../diagnosis.dart';
import '../floating.dart';
import '../kit.dart';
import '../theme.dart';
import 'tooth_look.dart';

/// A change of the tooth chart that a completed diagnosis proposes (D87): [proposed] is the state the chosen finding
/// suggests, and [current] what the chart holds now (null for a tooth that was never examined). Nothing is applied
/// before the doctor confirms it.
class ToothSuggestion {
  const ToothSuggestion({required this.tooth, required this.proposed, required this.current, required this.finding});

  final String tooth;
  final ToothState proposed;
  final Tooth? current;

  /// The label of the finding that proposes it.
  final String finding;
}

/// When two findings of one tooth propose different states, the one that needs more attention wins.
const _attention = [ToothState.extractionNeeded, ToothState.fractured, ToothState.caries, ToothState.impacted];

/// The chart changes that the findings of [answers] propose and that differ from [chart], one for each tooth, in
/// tooth order.
List<ToothSuggestion> toothSuggestions(DiagnosisTemplate template, Map<String, Object?> answers, ToothChart chart) {
  int rank(ToothState state) {
    final index = _attention.indexOf(state);
    return index < 0 ? _attention.length : index;
  }

  final best = <String, ToothSuggestion>{};
  for (final field in template.fields) {
    if (field.type != FieldType.toothFindings) continue;
    for (final row in findingsOf(answers[field.id])) {
      final option = field.option(row.finding);
      final state = option?.suggestsState;
      if (option == null || state == null) continue;
      final taken = best[row.tooth];
      if (taken != null && rank(taken.proposed) <= rank(state)) continue;
      best[row.tooth] = ToothSuggestion(tooth: row.tooth, proposed: state, current: chart[row.tooth],
          finding: option.label);
    }
  }
  return [for (final suggestion in best.values) if (suggestion.current?.state != suggestion.proposed) suggestion]
    ..sort((a, b) => a.tooth.compareTo(b.tooth));
}

/// Opens «تحديث مخطط الأسنان؟»: a sheet on phones, a dialog on wide windows. Returns how many teeth were updated, or
/// null when nothing was.
Future<int?> openToothSuggestions(BuildContext context, {required ClinicStore store, required Patient patient,
    required List<ToothSuggestion> suggestions}) {
  final sheet = ToothSuggestionSheet(store: store, patient: patient, suggestions: suggestions);
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  if (wide) {
    return showDialog<int>(context: context, builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: sheet)));
  }
  return showModalBottomSheet<int>(context: context, isScrollControlled: true, showDragHandle: true, useSafeArea: true,
      builder: (_) => sheet);
}

class ToothSuggestionSheet extends StatefulWidget {
  const ToothSuggestionSheet({super.key, required this.store, required this.patient, required this.suggestions});

  final ClinicStore store;
  final Patient patient;
  final List<ToothSuggestion> suggestions;

  @override
  State<ToothSuggestionSheet> createState() => _ToothSuggestionSheetState();
}

class _ToothSuggestionSheetState extends State<ToothSuggestionSheet> {
  /// All ticked at first; the doctor unticks what should stay as it is.
  late final Set<String> ticked = {for (final suggestion in widget.suggestions) suggestion.tooth};
  final done = <String>{};
  final failures = <String, String>{};
  bool applying = false;

  List<ToothSuggestion> get pending =>
      [for (final item in widget.suggestions) if (ticked.contains(item.tooth) && !done.contains(item.tooth)) item];

  void toggle(String tooth) => setState(() {
    if (!ticked.remove(tooth)) ticked.add(tooth);
  });

  /// One save for the tooth with its own version, keeping the surfaces and the note it already has. Null when it worked.
  Future<String?> saveOne(ToothSuggestion suggestion) async {
    final strings = context.strings;
    final current = suggestion.current;
    try {
      await widget.store.saveTooth(widget.patient.id, suggestion.tooth, state: suggestion.proposed,
          surfaces: suggestion.proposed.allowsSurfaces ? current?.surfaces ?? const [] : const [], note: current?.note,
          version: current?.version ?? 0);
      return null;
    } on ApiFailure catch (failure) {
      return failure.code == 'STALE_VERSION' ? strings.diagSuggestStale : failure.message;
    } on Exception {
      return strings.toothSaveFailed;
    }
  }

  Future<void> apply() async {
    if (applying) return;
    final todo = pending;
    if (todo.isEmpty) return;
    setState(() => applying = true);
    for (final suggestion in todo) {
      final failure = await saveOne(suggestion);
      if (!mounted) return;
      setState(() {
        if (failure == null) {
          done.add(suggestion.tooth);
          failures.remove(suggestion.tooth);
        } else {
          failures[suggestion.tooth] = failure;
        }
      });
    }
    if (mounted) setState(() => applying = false);
  }

  void close() => Navigator.pop(context, done.isEmpty ? null : done.length);

  Widget row(ToothSuggestion suggestion) {
    final g = context.glass;
    final strings = context.strings;
    final on = ticked.contains(suggestion.tooth);
    final ok = done.contains(suggestion.tooth);
    final failure = failures[suggestion.tooth];
    final icon = ok ? Icons.check_circle_rounded
        : on ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded;
    return Padding(padding: const EdgeInsets.only(bottom: 10), child: Pressable(
      radius: 18, selected: on || ok, onTap: applying || ok ? null : () => toggle(suggestion.tooth),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: floating(g, radius: 18, selected: on && !ok, color: ok ? g.okSoft : null),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 26,
              color: ok ? g.ok : on ? g.brand : g.ink3)),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(strings.diagSuggestRow(suggestion.tooth, suggestion.proposed.label,
                suggestion.current?.state.label ?? strings.notExamined),
                style: TextStyle(color: g.ink, fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.4)),
            Text(strings.diagSuggestFrom(suggestion.finding), style: TextStyle(color: g.ink2, fontSize: 13.5)),
            if (ok) Padding(padding: const EdgeInsets.only(top: 4), child: Text(strings.diagSuggestRowOk,
                style: TextStyle(color: g.ok, fontSize: 14, fontWeight: FontWeight.w700))),
            if (failure != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(
                strings.diagSuggestRowFailed(failure), style: TextStyle(color: g.danger, fontSize: 14))),
          ])),
          const SizedBox(width: 8),
          IconBubble(suggestion.proposed.icon, tone: suggestion.proposed.tone, size: 36),
        ]),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final todo = pending;
    final attempted = done.isNotEmpty || failures.isNotEmpty;
    final finished = todo.isEmpty && done.isNotEmpty;
    final String primary;
    final VoidCallback? onPrimary;
    if (applying) {
      primary = strings.diagSuggestApplying;
      onPrimary = null;
    } else if (finished) {
      primary = strings.diagSuggestDone;
      onPrimary = close;
    } else {
      final count = arabicDigits(todo.length);
      primary = failures.isNotEmpty ? strings.diagSuggestRetry(count) : strings.diagSuggestApply(count);
      onPrimary = todo.isEmpty ? null : apply;
    }
    return PopScope(
      canPop: !applying,
      child: SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: EdgeInsetsDirectional.fromSTEB(20, windowClass(MediaQuery.sizeOf(context).width) ==
            WindowClass.compact ? 4 : 20, 20, 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Text(strings.diagSuggestTitle,
              style: TextStyle(color: g.ink, fontSize: 21, fontWeight: FontWeight.w700))),
          const SizedBox(height: 4),
          Text(strings.diagSuggestHint, style: TextStyle(color: g.ink2, fontSize: 14.5, height: 1.5)),
        ])),
        Flexible(child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final suggestion in widget.suggestions) row(suggestion),
          ]),
        )),
        DecoratedBox(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: g.stroke))),
          child: Padding(padding: const EdgeInsets.fromLTRB(20, 10, 20, 12), child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (attempted && !applying) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(
                strings.diagSuggestSummary(arabicDigits(done.length), arabicDigits(done.length + failures.length)),
                textAlign: TextAlign.center, style: TextStyle(color: g.ink2, fontSize: 14))),
            PillButton(primary, filled: true, height: 52, icon: applying || finished ? null : Icons.check_circle_rounded,
                onTap: onPrimary),
            if (!finished) ...[
              const SizedBox(height: 8),
              PillButton(attempted ? strings.close : strings.diagSuggestNotNow, height: 48, onTap: applying ? null : close),
            ],
          ])),
        ),
      ])),
    );
  }
}
