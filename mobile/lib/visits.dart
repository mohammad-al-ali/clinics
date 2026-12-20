import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'assistant/draft_fields.dart';
import 'clinic.dart';
import 'codes.dart';
import 'finance.dart';
import 'floating.dart';
import 'kit.dart';
import 'main.dart' show clinicDataRevision, clinicNow;
import 'theme.dart';
import 'money.dart';
import 'pickers.dart';
import 'tooth_picker.dart';
import 'ui.dart';

/// Opens the visit form: a dialog on wide windows, a page on phones. Refreshes lists after a save.
///
/// With a [tooth] (FDI code), as from the tooth chart, the procedures added in the form start on that tooth.
Future<DentalVisit?> openVisitForm(BuildContext context, ClinicStore store, Patient patient,
    {AssistantDraft? draft, String? tooth}) async {
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  final page = VisitPage(store: store, patient: patient, draft: draft, tooth: tooth, inDialog: wide);
  final saved = wide
      ? await showDialog<DentalVisit>(context: context, barrierDismissible: false, builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720), child: page)))
      : await open<DentalVisit>(context, page);
  if (saved == null || !context.mounted) return saved;
  clinicDataRevision.value++;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.strings.visitSaved)));
  return saved;
}

class _Row {
  _Row(this.description, [this.tooth]);
  String description;
  String? tooth;
}

class VisitPage extends StatefulWidget {
  const VisitPage({super.key, required this.store, required this.patient, this.draft, this.tooth,
    this.inDialog = false});

  final ClinicStore store;
  final Patient patient;

  /// Prefilled by the assistant; the doctor still reviews and saves.
  final AssistantDraft? draft;

  /// The tooth a procedure is recorded on until the doctor picks another one.
  final String? tooth;
  final bool inDialog;

  @override
  State<VisitPage> createState() => _VisitPageState();
}

class _VisitPageState extends State<VisitPage> {
  final rows = <_Row>[];
  final notes = TextEditingController();
  final custom = TextEditingController();
  final fee = TextEditingController();
  Currency feeCurrency = lastCurrency;
  final suggestions = SuggestedFields();
  late DateTime day = DateUtils.dateOnly(clinicNow(widget.store));
  late TimeOfDay time = TimeOfDay.fromDateTime(clinicNow(widget.store));
  bool saving = false;
  bool uncertain = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    if (draft != null) _fill(draft);
  }

  @override
  void dispose() {
    notes.dispose();
    custom.dispose();
    fee.dispose();
    super.dispose();
  }

  Set<AssistantField> filledFields() => {
    if (rows.isNotEmpty) AssistantField.procedures,
    if (notes.text.trim().isNotEmpty) AssistantField.notes,
    if (fee.text.trim().isNotEmpty) AssistantField.amount,
  };

  /// "FILLING:46,CLEANING": adds what is not already listed, so nothing the doctor entered is lost.
  void _fill(AssistantDraft draft) {
    for (final part in (draft.fields[AssistantField.procedures] ?? '').split(',')) {
      final pieces = part.split(':');
      final procedure = VisitProcedure.parse(pieces.first.trim());
      if (procedure == null) continue;
      final tooth = pieces.length == 2 ? Fdi.parse(pieces[1]) : null;
      if (rows.any((row) => row.description == procedure.label && row.tooth == tooth)) continue;
      rows.add(_Row(procedure.label, tooth));
    }
    if (draft.fields[AssistantField.procedures] != null) suggestions.filled(AssistantField.procedures, 'x');
    final spokenFee = draft.fields[AssistantField.amount];
    if (spokenFee != null && fee.text.trim().isEmpty) {
      fee.text = spokenFee;
      suggestions.filled(AssistantField.amount, spokenFee);
    }
    final spokenCurrency = Currency.parse(draft.fields[AssistantField.currency]);
    if (spokenCurrency != null) feeCurrency = spokenCurrency;
    final spoken = draft.fields[AssistantField.notes];
    if (spoken != null && notes.text.trim().isEmpty) {
      notes.text = spoken;
      suggestions.filled(AssistantField.notes, spoken);
    }
  }

  Future<void> applyDraft(AssistantDraft draft) async {
    if (saving || uncertain) return;
    setState(() => _fill(draft));
  }

  Future<void> chooseTooth(_Row row) async {
    final choice = await pickTooth(context, current: row.tooth);
    if (choice != null && mounted) setState(() { row.tooth = choice.code; error = null; });
  }

  void addCustom() {
    final text = custom.text.trim();
    if (text.isEmpty) return;
    setState(() { rows.add(_Row(text, widget.tooth)); custom.clear(); error = null; });
  }

  Future<void> pickDay() async {
    final today = DateUtils.dateOnly(clinicNow(widget.store));
    final picked = await askForDay(context, initial: day, today: today, last: today);
    if (picked != null && mounted) setState(() => day = picked);
  }

  Future<void> pickTime() async {
    final picked = await askForTime(context, initial: time);
    if (picked != null && mounted) setState(() => time = picked);
  }

  Future<void> save() async {
    if (saving || uncertain) return;
    if (custom.text.trim().isNotEmpty) addCustom();
    if (rows.isEmpty && notes.text.trim().isEmpty) {
      setState(() => error = context.strings.visitNeedsItem);
      return;
    }
    final store = widget.store;
    final feeAmount = fee.text.trim().isEmpty ? null : parseAmount(fee.text);
    if (fee.text.trim().isNotEmpty && feeAmount == null) {
      setState(() => error = context.strings.visitFeeInvalid);
      return;
    }
    final DateTime at;
    try {
      at = store is ApiClinicStore ? store.arrival(day, time.hour, time.minute)
          : DateTime(day.year, day.month, day.day, time.hour, time.minute);
    } on ApiFailure catch (failure) {
      setState(() => error = failure.message);
      return;
    }
    final confirm = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(dialog.strings.confirmVisitTitle),
      content: Text(dialog.strings.confirmVisitBody
          + (feeAmount == null ? '' : '\n${dialog.strings.confirmVisitFee(formatMoney(feeAmount, feeCurrency))}')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.strings.reviewAction)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.saveVisit)),
      ],
    ));
    if (confirm != true || !mounted) return;
    setState(() { saving = true; error = null; });
    try {
      final saved = await store.recordVisit(widget.patient.id, occurredAt: at, notes: notes.text,
          procedures: [for (final row in rows) VisitItem(row.description, row.tooth)],
          fee: feeAmount == null ? null : Money(feeAmount, feeCurrency));
      if (feeAmount != null) lastCurrency = feeCurrency;
      if (mounted) Navigator.pop(context, saved);
    } on Exception catch (failure) {
      if (!mounted) return;
      setState(() {
        saving = false;
        uncertain = failure is ApiFailure && failure.uncertain;
        error = uncertain ? context.strings.visitMaybeSaved
            : failure is ApiFailure ? failure.message : context.strings.visitSaveFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    Widget card(List<Widget> children) => Container(
      decoration: floating(g), padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    return AssistantScope(
      screen: AssistantScreen.visitCreate,
      patientId: widget.patient.id,
      filledFields: filledFields,
      onDraft: applyDraft,
      micClearance: widget.inDialog ? 0 : 84,
      child: Scaffold(
        backgroundColor: g.background,
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : SaveBar(
            label: strings.saveVisit, busy: saving, error: error, onSave: uncertain ? null : save),
        body: HeaderPage(
          maxWidth: 640,
          header: HeaderBar(title: strings.recordVisitAction, subtitle: widget.patient.name,
              leading: HeaderButton(icon: widget.inDialog ? Icons.close_rounded : Icons.arrow_back_rounded,
                  tooltip: widget.inDialog ? strings.close : strings.back, onTap: () => Navigator.maybePop(context))),
          children: [
            Row(children: [
              Expanded(flex: 3, child: _WhenPill(icon: Icons.calendar_today_rounded, text: fullDate(day),
                  onTap: saving ? null : pickDay)),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: _WhenPill(icon: Icons.schedule_rounded, text: clockText(context, time),
                  onTap: saving ? null : pickTime)),
            ]),
            const SizedBox(height: 12),
            card([
              Semantics(header: true, child: Text(strings.procedures,
                  style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700))),
              if (widget.tooth case final tooth?) Padding(padding: const EdgeInsets.only(top: 4),
                  child: Text(strings.visitToothHint(tooth), style: TextStyle(color: g.ink2, fontSize: 14))),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final procedure in VisitProcedure.values) _AddPill(
                  label: procedure.label,
                  onTap: saving ? null : () => setState(() {
                    rows.add(_Row(procedure.label, widget.tooth));
                    error = null;
                  }),
                ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: TextField(controller: custom, enabled: !saving,
                    decoration: InputDecoration(labelText: strings.otherProcedure), onSubmitted: (_) => addCustom())),
                const SizedBox(width: 8),
                IconButton.filledTonal(tooltip: strings.addProcedure, icon: const Icon(Icons.add_rounded),
                    onPressed: saving ? null : addCustom),
              ]),
              if (suggestions.hint(AssistantField.procedures) case final hint?) SuggestionHint(hint),
              for (final (index, row) in rows.indexed) Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Container(
                  decoration: floating(g, radius: 18, color: g.brandSoft),
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 4, 4),
                  child: Row(children: [
                    Expanded(child: Text(row.description,
                        style: TextStyle(color: g.ink, fontSize: 15.5, fontWeight: FontWeight.w600))),
                    TextButton.icon(
                      icon: const Icon(Icons.pin_outlined, size: 18),
                      label: Text(row.tooth == null ? strings.toothWord : strings.toothNumber(row.tooth!),
                          textDirection: TextDirection.rtl),
                      onPressed: saving ? null : () => chooseTooth(row),
                    ),
                    IconButton(tooltip: strings.removeProcedure, icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: saving ? null : () => setState(() => rows.removeAt(index))),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            card([
              TextField(controller: notes, enabled: !saving, minLines: 2, maxLines: 6, maxLength: 4000,
                  decoration: InputDecoration(labelText: strings.visitNotes),
                  onChanged: (_) => setState(() => suggestions.edited(AssistantField.notes))),
              if (suggestions.hint(AssistantField.notes) case final hint?) SuggestionHint(hint),
              const SizedBox(height: 16),
              TextField(controller: fee, enabled: !saving, textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: strings.visitFee, suffixText: feeCurrency.symbol)),
              if (suggestions.hint(AssistantField.amount) case final hint?) SuggestionHint(hint),
              const SizedBox(height: 10),
              CurrencyChoice(value: feeCurrency, enabled: !saving, onChanged: (value) => setState(() => feeCurrency = value)),
            ]),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

/// The day or the time of the visit, as a pill that opens its picker.
class _WhenPill extends StatelessWidget {
  const _WhenPill({required this.icon, required this.text, required this.onTap});

  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Opacity(opacity: onTap == null ? 0.5 : 1, child: Pressable(radius: 26, onTap: onTap, child: Container(
      height: 52, padding: const EdgeInsets.symmetric(horizontal: 14), decoration: floating(g, radius: 26),
      child: Row(children: [
        Icon(icon, size: 20, color: g.brandStrong),
        const SizedBox(width: 8),
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1,
            style: TextStyle(color: g.ink, fontSize: 15.5, fontWeight: FontWeight.w700)))),
      ]),
    )));
  }
}

/// A procedure to add with one press.
class _AddPill extends StatelessWidget {
  const _AddPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Opacity(opacity: onTap == null ? 0.5 : 1, child: Pressable(radius: 22, onTap: onTap, child: Container(
      constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: floating(g, radius: 22),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.add_rounded, size: 18, color: g.brandStrong),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: TextStyle(color: g.ink, fontSize: 15, fontWeight: FontWeight.w600))),
      ]),
    )));
  }
}

/// The record's visits, latest first. Append-only, so there is no edit or delete. Without [onRecord] the
/// account may read visits but not add them.
class VisitsCard extends StatefulWidget {
  const VisitsCard({super.key, required this.visits, required this.onRecord, required this.onRetry});

  final Future<List<DentalVisit>> visits;
  final VoidCallback? onRecord;
  final VoidCallback onRetry;

  @override
  State<VisitsCard> createState() => _VisitsCardState();
}

class _VisitsCardState extends State<VisitsCard> {
  static const _shown = 5;
  bool all = false;

  Widget visit(DentalVisit item) {
    final g = context.glass;
    return Container(
      decoration: floating(g, radius: 22), padding: const EdgeInsets.all(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const IconBubble(Icons.medical_services_rounded, size: 40),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${fullDate(item.occurredAt)} · ${displayTime(context, item.occurredAt)}',
              style: TextStyle(color: g.ink, fontSize: 15, fontWeight: FontWeight.w700)),
          for (final procedure in item.procedures) Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 7), child: Icon(Icons.circle, size: 6, color: g.brandStrong)),
              const SizedBox(width: 8),
              Expanded(child: Text(procedure.text, style: TextStyle(color: g.ink, fontSize: 15))),
            ]),
          ),
          if (item.notes != null) Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(item.notes!, style: TextStyle(color: g.ink2, fontSize: 14)),
          ),
        ])),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return FutureBuilder<List<DentalVisit>>(future: widget.visits, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return StateCard(icon: Icons.error_outline_rounded, title: strings.visitsLoadFailed, tone: GlassTone.danger,
            action: strings.retry, onAction: widget.onRetry);
      }
      final items = snapshot.data!;
      final shown = all ? items : items.take(_shown).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.onRecord != null) ...[
          PillButton(strings.recordVisitAction, icon: Icons.add_rounded, filled: true, height: 50, onTap: widget.onRecord),
          const SizedBox(height: 12),
        ],
        if (items.isEmpty) StateCard(icon: Icons.medical_services_rounded, title: strings.noVisitsYet,
            hint: widget.onRecord == null ? null : strings.noVisitsHint),
        for (final item in shown) Padding(padding: const EdgeInsets.only(bottom: 10), child: visit(item)),
        if (!all && items.length > _shown) Align(alignment: AlignmentDirectional.centerStart,
            child: TextButton(onPressed: () => setState(() => all = true), child: Text(strings.showAllVisits))),
      ]);
    });
  }
}
