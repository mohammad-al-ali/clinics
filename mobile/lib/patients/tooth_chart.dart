import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../clinic.dart';
import '../codes.dart';
import '../floating.dart';
import '../kit.dart';
import '../main.dart' show clinicNow;
import '../theme.dart';
import '../visits.dart';
import 'tooth_look.dart';
import 'tooth_sheet.dart';

/// The width from which the chart shows the two full arches instead of four rows.
const archesFromWidth = 720.0;

/// The smallest tooth the phone chart draws: a finger needs 44 logical pixels each way.
const minToothWidth = 44.0;
const _toothHeight = 56.0;

/// The tab «الأسنان» of the patient record (C1): the state of every examined tooth, a summary that filters it,
/// and a sheet for each tooth. A tooth that was never examined is drawn plainly, never as sound.
///
/// [inset] is the side margin for everything but the chart itself, which takes the full width a phone has so
/// that eight teeth of 44 pixels fit (see [HeaderPage.bodyGutter]).
class ToothChartCard extends StatefulWidget {
  const ToothChartCard({super.key, required this.store, required this.patient, this.inset = 0});

  final ClinicStore store;
  final Patient patient;
  final double inset;

  @override
  State<ToothChartCard> createState() => _ToothChartCardState();
}

class _ToothChartCardState extends State<ToothChartCard> {
  ToothChart? chart;
  bool loading = true;
  bool failed = false;

  /// Null until the doctor uses the switch: then the dentition follows what the chart holds and the age.
  bool? primaryChoice;

  /// One filter at a time: the teeth that need treatment, or the teeth in one state.
  bool needsOnly = false;
  ToothState? stateOnly;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(ToothChartCard old) {
    super.didUpdateWidget(old);
    if (old.patient.id != widget.patient.id || old.store != widget.store) {
      chart = null;
      primaryChoice = null;
      needsOnly = false;
      stateOnly = null;
      load();
    }
  }

  /// A [quiet] reload keeps what is shown, and keeps it when the reload fails.
  Future<void> load({bool quiet = false}) async {
    if (!quiet) setState(() { loading = true; failed = false; });
    try {
      final loaded = await widget.store.toothChart(widget.patient.id);
      if (mounted) setState(() { chart = loaded; loading = false; failed = false; });
    } on Exception {
      if (mounted) setState(() { loading = false; failed = chart == null; });
    }
  }

  /// Permanent teeth unless the chart holds only primary ones, or, with nothing recorded, the patient is under six
  /// and has no permanent teeth yet. From six to twelve both sets are present, so the doctor chooses.
  bool primaryTeeth(ToothChart chart) {
    if (primaryChoice != null) return primaryChoice!;
    final primary = chart.teeth.where((tooth) => Fdi.isPrimary(tooth.code)).length;
    final permanent = chart.teeth.length - primary;
    if (primary > 0 && permanent == 0) return true;
    if (permanent > 0) return false;
    final age = widget.patient.ageOn(clinicNow(widget.store));
    return age != null && age < 6;
  }

  void filterNeeds() => setState(() { needsOnly = !needsOnly; stateOnly = null; });

  void filterState(ToothState state) => setState(() {
    stateOnly = stateOnly == state ? null : state;
    needsOnly = false;
  });

  Future<void> open(String code) async {
    final outcome = await openToothSheet(context, store: widget.store, patient: widget.patient, code: code,
        tooth: chart?[code], onChanged: () => load(quiet: true));
    if (outcome == ToothSheetOutcome.recordVisit && mounted) {
      await openVisitForm(context, widget.store, widget.patient, tooth: code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final g = context.glass;
    final loaded = chart;
    if (loaded == null) {
      return loading
          ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          : Padding(padding: EdgeInsets.symmetric(horizontal: widget.inset), child: StateCard(
              icon: Icons.error_outline_rounded, title: strings.teethLoadFailed, tone: GlassTone.danger,
              action: strings.retry, onAction: load));
    }
    final primary = primaryTeeth(loaded);
    final shown = [for (final row in Fdi.chart(primary: primary)) for (final q in row) ...Fdi.teeth(q)];
    final examined = [for (final code in shown) ?loaded[code]];
    final counts = {for (final state in ToothState.values) state: examined.where((tooth) => tooth.state == state).length};
    final needs = examined.where((tooth) => tooth.needsTreatment).length;
    final filtering = needsOnly || stateOnly != null;
    final lit = filtering ? {
      for (final tooth in examined)
        if (needsOnly ? tooth.needsTreatment : tooth.state == stateOnly) tooth.code,
    } : null;
    Widget pad(Widget child) => Padding(padding: EdgeInsets.symmetric(horizontal: widget.inset), child: child);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      pad(Row(children: [
        Expanded(child: ChoicePill(label: strings.permanentTeeth, selected: !primary, height: 46,
            onTap: () => setState(() => primaryChoice = false))),
        const SizedBox(width: 10),
        Expanded(child: ChoicePill(label: strings.primaryTeeth, selected: primary, height: 46,
            onTap: () => setState(() => primaryChoice = true))),
      ])),
      const SizedBox(height: 14),
      pad(examined.isEmpty
          ? Text(strings.chartEmpty, style: TextStyle(color: g.ink2, fontSize: 14.5))
          : Wrap(spacing: 6, runSpacing: 6, children: [
              _CountChip(icon: Icons.healing_rounded, tone: GlassTone.danger,
                  text: '${strings.needsTreatmentChip} (${arabicDigits(needs)})',
                  selected: needsOnly, onTap: needs == 0 ? null : filterNeeds),
              for (final state in ToothState.values)
                if (counts[state]! > 0) _CountChip(icon: state.icon, tone: state.tone,
                    text: '${arabicDigits(counts[state]!)} ${counts[state] == 1 ? state.label : state.plural}',
                    selected: stateOnly == state, onTap: () => filterState(state)),
            ])),
      if (filtering || (examined.isNotEmpty && needs == 0)) pad(Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(filtering ? strings.chartFilterOff : strings.needsTreatmentNone,
              style: TextStyle(color: g.ink2, fontSize: 13.5)))),
      const SizedBox(height: 14),
      ToothGrid(chart: loaded, primary: primary, lit: lit, onTap: open, inset: widget.inset,
          arches: MediaQuery.sizeOf(context).width >= archesFromWidth),
      const SizedBox(height: 12),
      pad(Text(strings.chartOrientation, style: TextStyle(color: g.ink2, fontSize: 13.5))),
      pad(Text(strings.chartNotExaminedLegend, style: TextStyle(color: g.ink2, fontSize: 13.5))),
    ]);
  }
}

/// A count in the summary that filters the chart: «٣ نخور», or «ما يحتاج علاجًا · ٣». At least 44 high.
class _CountChip extends StatelessWidget {
  const _CountChip({required this.icon, required this.tone, required this.text, required this.selected,
    required this.onTap});

  final IconData icon;
  final GlassTone tone;
  final String text;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final colors = g.tone(tone);
    return Opacity(opacity: onTap == null ? 0.55 : 1, child: Pressable(radius: 22, selected: selected, onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: floating(g, radius: 22, selected: selected,
            color: selected ? Color.alphaBlend(colors.background, g.surface) : null),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 17, color: colors.foreground),
          const SizedBox(width: 5),
          Text(text, style: TextStyle(color: g.ink, fontSize: 14.5, fontWeight: FontWeight.w700)),
        ]),
      )));
  }
}

/// The teeth as the dentist faces the patient, left to right whatever the text direction: the patient's right is
/// on the viewer's left. A phone shows one row for each quadrant; a wide window the two arches.
///
/// [lit] holds the teeth a filter picks out; the others fade. Null means no filter.
class ToothGrid extends StatelessWidget {
  const ToothGrid({super.key, required this.chart, required this.primary, required this.lit, required this.onTap,
    required this.arches, this.inset = 0});

  final ToothChart chart;
  final bool primary;
  final Set<String>? lit;
  final ValueChanged<String> onTap;
  final bool arches;

  /// The margin of the captions; the teeth use the whole width.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final perQuadrant = primary ? 5 : 8;
    final across = arches ? perQuadrant * 2 : perQuadrant;
    final midline = arches ? 14.0 : 0.0;
    final minWidth = arches ? 40.0 : minToothWidth;
    final maxWidth = arches ? 56.0 : 64.0;
    final small = TextStyle(color: g.ink2, fontSize: 13, fontWeight: FontWeight.w600);

    Widget tooth(String code, double width) => _ToothCell(code: code, tooth: chart[code], width: width,
        lit: lit?.contains(code), onTap: () => onTap(code));

    Widget row(List<int> quadrants, double width) => Row(mainAxisSize: MainAxisSize.min, children: [
      for (final (index, quadrant) in quadrants.indexed) ...[
        if (index > 0) SizedBox(width: midline),
        for (final code in Fdi.teeth(quadrant)) tooth(code, width),
      ],
    ]);

    return LayoutBuilder(builder: (context, box) {
      final fit = (box.maxWidth - midline) / across;
      final width = fit < minWidth ? minWidth : math.min(fit, maxWidth);
      final needed = width * across + midline;
      final groups = Fdi.chart(primary: primary);
      final body = Directionality(textDirection: TextDirection.ltr, child: SizedBox(width: needed, child: Column(children: [
        if (arches) Padding(padding: EdgeInsets.fromLTRB(inset, 0, inset, 6), child: Row(children: [
          Text(strings.patientRight, style: small),
          const Spacer(),
          Text(strings.patientLeft, style: small),
        ])),
        if (arches)
          for (final (index, quadrants) in groups.indexed) ...[
            if (index > 0) const SizedBox(height: 14),
            row(quadrants, width),
          ]
        else
          for (final quadrant in [for (final quadrants in groups) ...quadrants]) ...[
            Padding(padding: EdgeInsets.fromLTRB(inset + 2, 8, inset + 2, 2), child: Align(
                alignment: Fdi.isPatientRight(quadrant) ? Alignment.centerLeft : Alignment.centerRight,
                child: Text(Fdi.quadrantLabel(quadrant), textDirection: TextDirection.rtl, style: small))),
            row([quadrant], width),
          ],
      ])));
      // Never narrower than 44 pixels a tooth: a window too narrow for that scrolls sideways.
      return needed > box.maxWidth
          ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: body)
          : Center(child: body);
    });
  }
}

/// One tooth: its FDI number, and for an examined one its state's icon on the state's tone. A tooth with no entry
/// is a plain empty cell with no icon; a missing one has a dashed outline. At least 44 wide and 56 high.
class _ToothCell extends StatelessWidget {
  const _ToothCell({required this.code, required this.tooth, required this.width, required this.lit,
    required this.onTap});

  final String code;
  final Tooth? tooth;
  final double width;

  /// Whether a filter picks this tooth out; null when none is active.
  final bool? lit;
  final VoidCallback onTap;

  static const _radius = 12.0;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final state = tooth?.state;
    final picked = lit == true;
    final Color fill, ink, edge;
    if (state == null) {
      fill = g.surface;
      ink = g.ink3;
      edge = picked ? g.ink2 : g.stroke;
    } else {
      final colors = g.tone(state.tone);
      fill = Color.alphaBlend(colors.background, g.surface);
      ink = colors.foreground;
      edge = state.dashed ? g.ink3 : colors.foreground.withValues(alpha: picked ? 1 : 0.55);
    }
    final edgeWidth = picked ? 3.0 : 1.5;
    final label = strings.toothCellSemantics(code, state == null ? strings.notExamined : state.label)
        + (tooth?.needsTreatment == true ? '${strings.listSeparator}${strings.needsTreatmentSuffix}' : '');
    final face = Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(_radius),
          border: state?.dashed == true ? null : Border.all(width: edgeWidth, color: edge)),
      child: FittedBox(fit: BoxFit.scaleDown, child: Padding(padding: const EdgeInsets.all(2), child: Column(
        mainAxisSize: MainAxisSize.min, children: [
        Text(code, textDirection: TextDirection.ltr, maxLines: 1,
            style: TextStyle(color: ink, fontSize: 15, fontWeight: FontWeight.w700, height: 1.2)),
        if (state != null) Icon(state.icon, size: 16, color: ink),
      ]))),
    );
    return Opacity(opacity: lit == false ? 0.3 : 1, child: Pressable(radius: _radius, label: label, onTap: onTap,
      child: ExcludeSemantics(child: SizedBox(width: width, height: _toothHeight, child: Padding(
        padding: const EdgeInsets.all(2),
        child: state?.dashed == true
            ? CustomPaint(foregroundPainter: _DashedOutline(color: edge, radius: _radius, width: edgeWidth), child: face)
            : face,
      )))));
  }
}

/// The dashed outline of a missing tooth.
class _DashedOutline extends CustomPainter {
  const _DashedOutline({required this.color, required this.radius, required this.width});

  final Color color;
  final double radius;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = width;
    final outline = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)).deflate(width / 2);
    for (final metric in (Path()..addRRect(outline)).computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 9) {
        canvas.drawPath(metric.extractPath(at, math.min(at + 5, metric.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOutline old) => old.color != color || old.radius != radius || old.width != width;
}
