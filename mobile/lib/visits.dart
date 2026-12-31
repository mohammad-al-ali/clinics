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
import 'l10n/app_strings.dart';
import 'main.dart' show clinicDataRevision, clinicNow;
import 'theme.dart';
import 'money.dart';
import 'manage_lists.dart';
import 'next_visit.dart';
import 'pickers.dart';
import 'price_list.dart';
import 'price_list_page.dart';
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
  LedgerEntry? payment;
  final page = VisitPage(store: store, patient: patient, draft: draft, tooth: tooth ?? session?.tooth,
      session: session, inDialog: wide, onPaid: (entry) => payment = entry);
  final saved = wide
      ? await showDialog<DentalVisit>(context: context, barrierDismissible: false, builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720), child: page)))
      : await open<DentalVisit>(context, page);
  if (saved == null || !context.mounted) return saved;
  clinicDataRevision.value++;
  await openAfterVisit(context, store, patient, session: session, payment: payment);
  return saved;
}

/// The most procedures one visit holds, as the server allows.
const _maxProcedures = 50;

/// The procedures done on the whole mouth: no tooth is asked for.
const _wholeMouth = {VisitProcedure.checkup, VisitProcedure.cleaning, VisitProcedure.consultation};

/// One procedure of the form, done [count] times (D109). Each time is stored as its own procedure, on its own tooth when
/// one is chosen, so there are never more [teeth] than times.
class _Row {
  _Row(this.description, [String? tooth]) : teeth = [?tooth];
  final String description;
  List<String> teeth;
  int count = 1;

  List<VisitItem> get items => [
    for (final tooth in teeth) VisitItem(description, tooth),
    for (var left = count - teeth.length; left > 0; left--) VisitItem(description),
  ];
}

class VisitPage extends StatefulWidget {
  const VisitPage({super.key, required this.store, required this.patient, this.draft, this.tooth, this.session,
    this.inDialog = false, this.onPaid});

  /// Told of the payment recorded with the visit.
  final ValueChanged<LedgerEntry>? onPaid;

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

  /// The clinic's own changes to the procedures (D99, D110).
  ClinicList list = const ClinicList();

  List<String> get procedureNames => list.after(ListKind.procedure.builtIn);
  final fee = TextEditingController();

  /// The clinic's price list (D109); null until read, or when this account records no fees.
  PriceList? prices;

  /// True once the doctor typed the fee, cleared it, or chose another currency: it then stops following the prices.
  bool feeTouched = false;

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
        fee.text = plainAmount(share.amount);
        feeCurrency = share.currency;
      }
    }
    final draft = widget.draft;
    if (draft != null) _fill(draft);
    _loadProcedures();
    _followFee();
    if (_takesMoney && widget.store.can('FINANCE_READ')) _loadBalances();
    if (_takesMoney && session == null) _loadPrices();
  }

  Future<void> _loadPrices() async {
    try {
      final loaded = await widget.store.priceList();
      if (mounted) setState(() { prices = loaded; _followPrices(); });
    } on Exception {
      // The fee is then typed, as it is without a price list.
    }
  }

  /// The prices of the rows together, in cents; 0 when none of them has a price.
  int get _priced => [for (final row in rows) toCents(prices?.priceOf(row.description) ?? '0.00') * row.count]
      .fold(0, (sum, each) => sum + each);

  List<String> get _unpriced => [
    for (final row in rows) if (prices?.priceOf(row.description) == null) row.description,
  ];

  /// Until the doctor changes it, the fee is the sum of the prices. A session of a treatment has its own share instead.
  void _followPrices() {
    final list = prices;
    if (list != null && !list.isEmpty && !feeTouched && widget.session == null) {
      final sum = _priced;
      fee.text = sum == 0 ? '' : plainAmount(fromCents(sum));
      feeCurrency = list.currency!;
    }
    _followFee();
  }

  /// The number of a fee that came from the prices means nothing in another currency, so it is cleared.
  void _changeCurrency(Currency value) => setState(() {
    if (value == feeCurrency) return;
    if (prices case final list? when !list.isEmpty) {
      if (!feeTouched) fee.clear();
      // An empty fee back in the list's currency follows the prices again.
      feeTouched = value != list.currency || fee.text.trim().isNotEmpty;
    }
    feeCurrency = value;
    _followPrices();
  });

  Future<void> _openPrices() async {
    final saved = await openPriceList(context, widget.store);
    if (!mounted) return;
    if (saved != null) setState(() { prices = saved; _followPrices(); });
    // A procedure added there is offered here.
    _loadProcedures();
  }

  Future<void> _manage() async {
    await openManagedList(context, widget.store, ListKind.procedure);
    if (mounted) _loadProcedures();
  }

  Future<void> _addPrice(_Row row) async {
    final saved = await askForPrice(context, widget.store, prices!, row.description);
    if (saved != null && mounted) setState(() { prices = saved; _followPrices(); });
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
      final loaded = await widget.store.clinicList(ListKind.procedure);
      if (mounted) setState(() => list = loaded);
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
    paid.text = usual == null || usual == 0 ? '' : plainAmount(fromCents(usual));
  }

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
      final row = _rowOf(procedure.label);
      if (row != null && (tooth == null || row.teeth.contains(tooth))) continue;
      _put(procedure.label, tooth);
    }
    if (draft.fields[AssistantField.procedures] != null) suggestions.filled(AssistantField.procedures, 'x');
    final spokenFee = draft.fields[AssistantField.amount];
    if (spokenFee != null && fee.text.trim().isEmpty) {
      fee.text = spokenFee;
      feeTouched = true;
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
    setState(() { _fill(draft); _followPrices(); });
  }

  Future<void> chooseTooth(_Row row) async {
    final teeth = await pickTeeth(context, current: row.teeth);
    if (teeth == null || !mounted) return;
    // The teeth say how many times, unless more times than teeth were asked for before.
    final followed = row.count == row.teeth.length;
    final count = teeth.isEmpty ? (followed ? 1 : row.count)
        : followed || teeth.length > row.count ? teeth.length : row.count;
    if (_total - row.count + count > _maxProcedures) {
      setState(() => error = context.strings.visitTooMany);
      return;
    }
    setState(() { row.teeth = teeth; row.count = count; error = null; _followPrices(); });
  }

  int get _total => rows.fold(0, (sum, row) => sum + row.count);

  _Row? _rowOf(String description) =>
      rows.where((row) => foldName(row.description) == foldName(description)).firstOrNull;

  /// A procedure already in the form is done once more; a new one gets a row.
  void _put(String description, String? tooth) {
    final row = _rowOf(description);
    if (row == null) {
      rows.add(_Row(description, tooth));
    } else if (tooth != null && row.teeth.isEmpty && row.count == 1) {
      row.teeth = [tooth];
    } else {
      row.count++;
      if (tooth != null) row.teeth = [...row.teeth, tooth];
    }
  }

  void addRow(String description) => setState(() {
    if (_total >= _maxProcedures) {
      error = context.strings.visitTooMany;
      return;
    }
    // The tooth the form was opened on is the first one's only: a second filling is on another tooth or surface.
    _put(description, _rowOf(description) == null ? widget.tooth : null);
    custom.clear();
    error = null;
    _followPrices();
  });

  void lessOf(_Row row) => setState(() {
    if (row.count == 1) {
      rows.remove(row);
    } else {
      row.count--;
      if (row.teeth.length > row.count) row.teeth = row.teeth.sublist(0, row.count);
    }
    _followPrices();
  });

  /// Adds what was typed, and keeps a new name in the clinic's list for next time.
  Future<void> addCustom() async {
    final text = custom.text.trim();
    if (text.isEmpty) {
      customFocus.requestFocus();
      return;
    }
    final key = foldName(text);
    final known = procedureNames.where((name) => foldName(name) == key);
    if (known.isNotEmpty) return addRow(known.first);
    addRow(text);
    try {
      final changed = await widget.store.addToClinicList(ListKind.procedure, text);
      if (mounted) setState(() => list = changed);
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
      content: Text([
        for (final line in procedureLines([for (final row in rows) ...row.items])) '• $line',
        if (feeAmount != null) dialog.strings.confirmVisitFee(formatMoney(feeAmount, feeCurrency)),
        if (paidAmount != null) dialog.strings.confirmVisitPaid(formatMoney(paidAmount, feeCurrency)),
        dialog.strings.confirmVisitBody,
      ].join('\n')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.strings.reviewAction)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.saveVisit)),
      ],
    ));
    if (confirm != true || !mounted) return;
    setState(() { saving = true; error = null; });
    try {
      final saved = await store.recordVisit(widget.patient.id, occurredAt: at, notes: notes.text,
          procedures: [for (final row in rows) ...row.items],
          fee: feeAmount == null ? null : Money(feeAmount, feeCurrency), planItemId: widget.session?.id);
      if (feeAmount != null || paidAmount != null) lastCurrency = feeCurrency;
      if (paidAmount != null) {
        // The visit is saved whatever happens next: a payment that fails is said, and recorded from the record.
        final messenger = mounted ? Notices.of(context) : null;
        final failed = mounted ? context.strings.visitPaymentFailed : null;
        try {
          final payment = await store.recordPayment(widget.patient.id, amount: paidAmount, currency: feeCurrency,
              date: day);
          widget.onPaid?.call(payment);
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

  /// The line under a procedure's name: its price, times how often it is done.
  String? _priceLine(_Row row) {
    final price = widget.session == null ? prices?.priceOf(row.description) : null;
    if (price == null) return null;
    final currency = prices!.currency!;
    return row.count == 1 ? formatMoney(price, currency) : context.strings.visitPriceTimes(row.count,
        formatMoney(price, currency), formatMoney(fromCents(toCents(price) * row.count), currency));
  }

  String _teethLabel(_Row row) {
    final strings = context.strings;
    if (row.teeth.isEmpty) return row.count == 1 ? strings.chooseTooth : strings.visitChooseTeeth;
    final teeth = row.teeth.length == 1 ? strings.toothNumber(row.teeth.single) : strings.visitTeeth(row.teeth.join(strings.listSeparator));
    return row.teeth.length == row.count ? teeth : strings.visitTeethLeft(teeth, row.count - row.teeth.length);
  }

  Widget _rowCard(_Row row) {
    final g = context.glass;
    final strings = context.strings;
    final price = _priceLine(row);
    final asksTooth = row.teeth.isNotEmpty
        || !_wholeMouth.any((procedure) => foldName(procedure.label) == foldName(row.description));
    final asksPrice = price == null && _takesMoney && widget.session == null && prices != null && !prices!.isEmpty;
    return Container(
      decoration: floating(g, radius: 18, color: g.brandSoft),
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(row.description, style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700)),
            if (price != null) Text(price, style: TextStyle(color: g.ink2, fontSize: 14)),
          ])),
          IconButton(tooltip: row.count == 1 ? strings.removeProcedure : strings.visitLess(row.description),
              icon: Icon(row.count == 1 ? Icons.delete_outline_rounded : Icons.remove_rounded, size: 22),
              onPressed: saving ? null : () => lessOf(row)),
          SizedBox(width: 28, child: Text('${row.count}', textAlign: TextAlign.center,
              style: TextStyle(color: g.ink, fontSize: 18, fontWeight: FontWeight.w700))),
          IconButton(tooltip: strings.visitMore(row.description), icon: const Icon(Icons.add_rounded, size: 22),
              onPressed: saving || _total >= _maxProcedures ? null
                  : () => setState(() { row.count++; error = null; _followPrices(); })),
        ]),
        if (asksTooth || asksPrice) Padding(padding: const EdgeInsets.only(top: 4), child: Wrap(spacing: 8, runSpacing: 4, children: [
          if (asksTooth) OutlinedButton.icon(
            style: OutlinedButton.styleFrom(backgroundColor: g.surface, side: BorderSide(color: g.brand, width: 1.5),
                padding: const EdgeInsets.symmetric(horizontal: 12)),
            icon: Icon(row.teeth.isEmpty ? Icons.add_rounded : Icons.edit_rounded, size: 18),
            label: Text(_teethLabel(row), textDirection: TextDirection.rtl),
            onPressed: saving ? null : () => chooseTooth(row),
          ),
          if (asksPrice) TextButton.icon(icon: const Icon(Icons.sell_rounded, size: 18), label: Text(strings.visitAddPrice),
              onPressed: saving ? null : () => _addPrice(row)),
        ])),
      ]),
    );
  }

  /// What the fee is made of, said under it.
  List<Widget> _feeHint(Strings strings) {
    final g = context.glass;
    Widget line(String text) => Padding(padding: const EdgeInsetsDirectional.only(start: 12, top: 6),
        child: Text(text, style: TextStyle(color: g.ink2, fontSize: 14, height: 1.4)));
    final session = widget.session;
    if (session != null) {
      return [
        if (session.nextShare != null) line(strings.visitFeeSession),
        if (session.nextShare != null && rows.any((row) => foldName(row.description) != foldName(session.description)))
          line(strings.visitFeeSessionExtra),
      ];
    }
    final list = prices;
    if (list == null) return const [];
    if (list.isEmpty) {
      return [Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(
          icon: const Icon(Icons.sell_rounded, size: 18), label: Text(strings.visitFeeSetUpPrices),
          onPressed: saving ? null : _openPrices))];
    }
    final sum = _priced;
    if (sum == 0) return const [];
    final same = feeCurrency == list.currency && toCents(parseAmount(fee.text) ?? '0.00') == sum;
    final unpriced = _unpriced;
    return [
      if (same) line(strings.visitFeeFromPrices)
      else Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(
          icon: const Icon(Icons.undo_rounded, size: 18),
          label: Text(strings.visitFeeUsePrices(formatMoney(fromCents(sum), list.currency!))),
          onPressed: saving ? null : () => setState(() { feeTouched = false; _followPrices(); }))),
      if (same && unpriced.isNotEmpty) line(strings.visitFeeUnpriced(unpriced.join(strings.listSeparator))),
    ];
  }

  List<Widget> _money(Strings strings) {
    final g = context.glass;
    return [
      Semantics(header: true, child: Text(strings.visitMoney,
          style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700))),
      const SizedBox(height: 12),
      TextField(controller: fee, enabled: !saving, textDirection: TextDirection.ltr,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() { feeTouched = true; _followFee(); }),
          decoration: InputDecoration(labelText: strings.visitFee, suffixText: feeCurrency.symbol)),
      if (suggestions.hint(AssistantField.amount) case final hint?) SuggestionHint(hint),
      ..._feeHint(strings),
      const SizedBox(height: 10),
      CurrencyChoice(value: feeCurrency, enabled: !saving, onChanged: _changeCurrency),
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
                paidTouched = true; paid.text = plainAmount(fromCents(usual));
              })),
        if (_everything case final all? when all > (_usual ?? 0)
            && toCents(parseAmount(paid.text) ?? '0.00') != all)
          TextButton.icon(icon: const Icon(Icons.done_all_rounded, size: 18),
              label: Text(strings.payFullRemaining(formatMoney(fromCents(all), feeCurrency))),
              onPressed: saving ? null : () => setState(() {
                paidTouched = true; paid.text = plainAmount(fromCents(all));
              })),
        if (paid.text.trim().isNotEmpty) TextButton.icon(icon: const Icon(Icons.close_rounded, size: 18),
            label: Text(strings.visitPaidNothing),
            onPressed: saving ? null : () => setState(() { paidTouched = true; paid.clear(); })),
      ]),
      if (_usual == 0 && parseAmount(fee.text) != null && paid.text.trim().isEmpty && !paidTouched)
        Padding(padding: const EdgeInsetsDirectional.only(start: 12, bottom: 4),
            child: Text(strings.visitPaidFromCredit, style: TextStyle(color: g.ink2, fontSize: 14))),
    ];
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
              Row(children: [
                Expanded(child: Semantics(header: true, child: Text(strings.procedures,
                    style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700)))),
                TextButton.icon(onPressed: saving ? null : _manage, icon: const Icon(Icons.tune_rounded, size: 18),
                    label: Text(strings.manageProcedures)),
              ]),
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
                for (final name in procedureNames)
                  if (foldName(name).contains(foldName(custom.text)))
                    _AddPill(label: name, count: _rowOf(name)?.count ?? 0, onTap: saving ? null : () => addRow(name)),
              ]),
              if (suggestions.hint(AssistantField.procedures) case final hint?) SuggestionHint(hint),
              for (final row in rows) Padding(padding: const EdgeInsets.only(top: 10), child: _rowCard(row)),
            ]),
            const SizedBox(height: 12),
            if (_takesMoney) ...[card(_money(strings)), const SizedBox(height: 12)],
            card([
              TextField(controller: notes, enabled: !saving, minLines: 2, maxLines: 6, maxLength: 4000,
                  decoration: InputDecoration(labelText: strings.visitNotes),
                  onChanged: (_) => setState(() => suggestions.edited(AssistantField.notes))),
              if (suggestions.hint(AssistantField.notes) case final hint?) SuggestionHint(hint),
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
  const _AddPill({required this.label, required this.onTap, this.count = 0});

  final String label;

  /// How many times it is in the form already.
  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Opacity(opacity: onTap == null ? 0.5 : 1, child: Pressable(radius: 22, onTap: onTap, child: Container(
      constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: floating(g, radius: 22, color: count == 0 ? null : g.brandSoft),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (count == 0) Icon(Icons.add_rounded, size: 18, color: g.brandStrong)
        else Container(constraints: const BoxConstraints(minWidth: 22), height: 22, alignment: Alignment.center,
            decoration: BoxDecoration(color: g.brandStrong, borderRadius: BorderRadius.circular(11)),
            child: Text('$count', style: TextStyle(color: g.surface, fontSize: 13, fontWeight: FontWeight.w700))),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: TextStyle(color: g.ink, fontSize: 15, fontWeight: FontWeight.w600))),
      ]),
    )));
  }
}

/// A visit's procedures as they are read: one line for each kind, «حشوة · 46، 47» or «تنظيف ×2», in the order recorded.
List<String> procedureLines(List<VisitItem> items) {
  final kinds = <String, List<VisitItem>>{};
  for (final item in items) { (kinds[item.description] ??= []).add(item); }
  return [
    for (final MapEntry(key: name, value: same) in kinds.entries)
      [
        same.length == 1 || same.every((item) => item.toothCode != null) ? name : '$name ×${same.length}',
        if (same.any((item) => item.toothCode != null)) [for (final item in same) ?item.toothCode].join(appStrings.listSeparator),
      ].join(' · '),
  ];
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
          for (final procedure in procedureLines(item.procedures)) Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 7), child: Icon(Icons.circle, size: 6, color: g.brandStrong)),
              const SizedBox(width: 8),
              Expanded(child: Text(procedure, style: TextStyle(color: g.ink, fontSize: 15))),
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
