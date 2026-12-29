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
import 'l10n/strings.dart';
import 'main.dart' show clinicDataRevision, clinicNow;
import 'theme.dart';
import 'money.dart';
import 'pickers.dart';
import 'tooth_picker.dart';
import 'ui.dart';
import 'notices.dart';

/// Opens the visit form: a dialog on wide windows, a page on phones. Refreshes lists after a save.
///
/// With a [tooth] (FDI code), as from the tooth chart, the procedures added in the form start on that tooth.
/// With a [session], the visit is a session of that treatment of the plan (D97).
Future<DentalVisit?> openVisitForm(BuildContext context, ClinicStore store, Patient patient,
    {AssistantDraft? draft, String? tooth, PlanItem? session}) async {
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  final page = VisitPage(store: store, patient: patient, draft: draft, tooth: tooth ?? session?.tooth,
      session: session, inDialog: wide);
  final saved = wide
      ? await showDialog<DentalVisit>(context: context, barrierDismissible: false, builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720), child: page)))
      : await open<DentalVisit>(context, page);
  if (saved == null || !context.mounted) return saved;
  clinicDataRevision.value++;
  Notices.of(context).showSnackBar(SnackBar(content: Text(context.strings.visitSaved)));
  return saved;
}

class _Row {
  _Row(this.description, [this.tooth]);
  String description;
  String? tooth;
}

class VisitPage extends StatefulWidget {
  const VisitPage({super.key, required this.store, required this.patient, this.draft, this.tooth, this.session,
    this.inDialog = false});

  /// The treatment of the plan this visit is a session of: its work and its share of the cost are filled in.
  final PlanItem? session;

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
  final customFocus = FocusNode();

  /// The procedures the clinic added before (D99).
  List<String> added = const [];
  final fee = TextEditingController();

  /// What the patient paid in this visit, in the fee's currency: saved as a payment right after the visit.
  final paid = TextEditingController();
  Currency feeCurrency = lastCurrency;
  final suggestions = SuggestedFields();
  late DateTime day = DateUtils.dateOnly(clinicNow(widget.store));
  late TimeOfDay time = TimeOfDay.fromDateTime(clinicNow(widget.store));
  bool saving = false;
  bool uncertain = false;
  String? error;

  /// True once the doctor typed the paid amount or cleared it: the form then stops following the fee.
  bool paidTouched = false;

  /// The patient's balances before this visit, when this account may read money: a credit lowers what is asked.
  Map<Currency, String>? balances;

  bool get _takesMoney => widget.store.can('FINANCE_WRITE');

  @override
  void initState() {
    super.initState();
    final session = widget.session;
    if (session != null) {
      rows.add(_Row(session.description, session.tooth));
      final share = session.nextShare;
      if (share != null && _takesMoney) {
        fee.text = share.amount.endsWith('.00') ? share.amount.substring(0, share.amount.length - 3) : share.amount;
        feeCurrency = share.currency;
      }
    }
    final draft = widget.draft;
    if (draft != null) _fill(draft);
    _loadProcedures();
    _followFee();
    if (_takesMoney && widget.store.can('FINANCE_READ')) _loadBalances();
  }

  Future<void> _loadBalances() async {
    try {
      final loaded = await widget.store.balances(widget.patient.id);
      if (mounted) setState(() { balances = loaded; _followFee(); });
    } on Exception {
      // The form works without them: the paid amount then follows the fee alone.
    }
  }

  Future<void> _loadProcedures() async {
    try {
      final list = await widget.store.clinicList(ListKind.procedure);
      if (mounted) setState(() => added = list);
    } on Exception {
      // The built-in procedures work without them.
    }
  }

  /// What the patient owes before this visit in the fee's currency, in cents; negative when in credit.
  int get _before => toCents(balances?[feeCurrency] ?? '0.00');

  /// What most patients pay (D97): this visit's fee, less any credit they already have.
  int? get _usual {
    final amount = parseAmount(fee.text);
    if (amount == null) return null;
    final due = toCents(amount) + (_before < 0 ? _before : 0);
    return due > 0 ? due : 0;
  }

  /// Everything the patient would owe after this visit, with the rest of the treatment when it is a session.
  int? get _everything {
    final amount = parseAmount(fee.text);
    if (amount == null) return null;
    final session = widget.session;
    final later = session?.estimate?.currency == feeCurrency ? session!.restCents - toCents(amount) : 0;
    final all = _before + toCents(amount) + (later > 0 ? later : 0);
    return all > 0 ? all : 0;
  }

  /// Until the doctor touches it, «المدفوع الآن» is what most patients pay.
  void _followFee() {
    if (paidTouched || !_takesMoney) return;
    final usual = _usual;
    paid.text = usual == null || usual == 0 ? '' : _plain(fromCents(usual));
  }

  static String _plain(String amount) =>
      amount.endsWith('.00') ? amount.substring(0, amount.length - 3) : amount;

  @override
  void dispose() {
    notes.dispose();
    custom.dispose();
    customFocus.dispose();
    fee.dispose();
    paid.dispose();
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
    final teeth = await pickTeeth(context, current: [?row.tooth]);
    if (teeth == null || !mounted) return;
    setState(() {
      // One line per tooth, so a bridge or several fillings are chosen at once.
      row.tooth = teeth.firstOrNull;
      rows.insertAll(rows.indexOf(row) + 1, [for (final tooth in teeth.skip(1)) _Row(row.description, tooth)]);
      error = null;
    });
  }

  void addRow(String description) =>
      setState(() { rows.add(_Row(description, widget.tooth)); custom.clear(); error = null; });

  /// Adds what was typed, and keeps a new name in the clinic's list for next time.
  Future<void> addCustom() async {
    final text = custom.text.trim();
    if (text.isEmpty) {
      customFocus.requestFocus();
      return;
    }
    final key = foldName(text);
    final names = [for (final procedure in VisitProcedure.values) procedure.label, ...added];
    final known = names.where((name) => foldName(name) == key);
    if (known.isNotEmpty) return addRow(known.first);
    addRow(text);
    try {
      final list = await widget.store.addToClinicList(ListKind.procedure, text);
      if (mounted) setState(() => added = list);
    } on Exception {
      // It is on this visit either way.
    }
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
    final paidAmount = paid.text.trim().isEmpty ? null : parseAmount(paid.text);
    if (paid.text.trim().isNotEmpty && paidAmount == null) {
      setState(() => error = context.strings.visitPaidInvalid);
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
          + (feeAmount == null ? '' : '\n${dialog.strings.confirmVisitFee(formatMoney(feeAmount, feeCurrency))}')
          + (paidAmount == null ? '' : '\n${dialog.strings.confirmVisitPaid(formatMoney(paidAmount, feeCurrency))}')),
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
          fee: feeAmount == null ? null : Money(feeAmount, feeCurrency), planItemId: widget.session?.id);
      if (feeAmount != null || paidAmount != null) lastCurrency = feeCurrency;
      if (paidAmount != null) {
        // The visit is saved whatever happens next: a payment that fails is said, and recorded from the record.
        final messenger = mounted ? Notices.of(context) : null;
        final failed = mounted ? context.strings.visitPaymentFailed : null;
        try {
          await store.recordPayment(widget.patient.id, amount: paidAmount, currency: feeCurrency, date: day);
        } on Exception {
          if (failed != null) messenger?.showSnackBar(SnackBar(content: Text(failed)));
        }
      }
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

  String _sessionLine(Strings strings, PlanItem session) {
    final number = session.visitsDone + 1;
    final total = session.plannedVisits > session.visitsDone ? session.plannedVisits : number;
    final tooth = session.tooth;
    return tooth == null ? strings.visitSessionLine(number, total, session.description)
        : strings.visitSessionLineTooth(number, total, session.description, tooth);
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
            if (widget.session case final session?) Padding(padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                decoration: floating(g, radius: 18, color: g.brandSoft),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(children: [
                  Icon(Icons.fact_check_rounded, size: 20, color: g.brandStrong),
                  const SizedBox(width: 10),
                  Expanded(child: Text(
                      _sessionLine(strings, session),
                      style: TextStyle(color: g.ink, fontSize: 15, fontWeight: FontWeight.w600, height: 1.4))),
                ]),
              )),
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
              Row(children: [
                Expanded(child: TextField(controller: custom, focusNode: customFocus, enabled: !saving,
                    decoration: InputDecoration(labelText: strings.searchProcedures,
                        prefixIcon: const Icon(Icons.search_rounded)),
                    onChanged: (_) => setState(() {}), onSubmitted: (_) => addCustom())),
                const SizedBox(width: 8),
                OutlinedButton.icon(icon: const Icon(Icons.add_rounded, size: 18), label: Text(strings.addShort),
                    onPressed: saving ? null : addCustom),
              ]),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final name in [for (final procedure in VisitProcedure.values) procedure.label, ...added])
                  if (foldName(name).contains(foldName(custom.text)))
                    _AddPill(label: name, onTap: saving ? null : () => addRow(name)),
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
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(backgroundColor: g.surface,
                          side: BorderSide(color: g.brand, width: 1.5),
                          padding: const EdgeInsets.symmetric(horizontal: 12)),
                      icon: Icon(row.tooth == null ? Icons.add_rounded : Icons.edit_rounded, size: 18),
                      label: Text(row.tooth == null ? strings.chooseTooth : strings.toothNumber(row.tooth!),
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
                  onChanged: (_) => setState(_followFee),
                  decoration: InputDecoration(labelText: strings.visitFee, suffixText: feeCurrency.symbol)),
              if (suggestions.hint(AssistantField.amount) case final hint?) SuggestionHint(hint),
              const SizedBox(height: 10),
              CurrencyChoice(value: feeCurrency, enabled: !saving, onChanged: (value) => setState(() { feeCurrency = value; _followFee(); })),
              if (widget.store.can('FINANCE_WRITE')) ...[
                const SizedBox(height: 16),
                TextField(controller: paid, enabled: !saving, textDirection: TextDirection.ltr,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() => paidTouched = true),
                    decoration: InputDecoration(labelText: strings.visitPaidNow, suffixText: feeCurrency.symbol)),
                // The usual payment is already filled in; these cover the patient who pays it all or nothing now.
                Wrap(spacing: 4, children: [
                  if (_usual case final usual? when usual > 0 && toCents(parseAmount(paid.text) ?? '0.00') != usual)
                    TextButton.icon(icon: const Icon(Icons.done_rounded, size: 18),
                        label: Text(strings.visitPaySessionShare(formatMoney(fromCents(usual), feeCurrency))),
                        onPressed: saving ? null : () => setState(() {
                          paidTouched = true; paid.text = _plain(fromCents(usual));
                        })),
                  if (_everything case final all? when all > (_usual ?? 0)
                      && toCents(parseAmount(paid.text) ?? '0.00') != all)
                    TextButton.icon(icon: const Icon(Icons.done_all_rounded, size: 18),
                        label: Text(strings.payFullRemaining(formatMoney(fromCents(all), feeCurrency))),
                        onPressed: saving ? null : () => setState(() {
                          paidTouched = true; paid.text = _plain(fromCents(all));
                        })),
                  if (paid.text.trim().isNotEmpty) TextButton.icon(icon: const Icon(Icons.close_rounded, size: 18),
                      label: Text(strings.visitPaidNothing),
                      onPressed: saving ? null : () => setState(() { paidTouched = true; paid.clear(); })),
                ]),
                if (_usual == 0 && parseAmount(fee.text) != null && paid.text.trim().isEmpty && !paidTouched)
                  Padding(padding: const EdgeInsetsDirectional.only(start: 12, bottom: 4),
                      child: Text(strings.visitPaidFromCredit, style: TextStyle(color: g.ink2, fontSize: 14))),
              ],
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
