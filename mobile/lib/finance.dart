import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'assistant/draft_fields.dart';
import 'clinic.dart';
import 'codes.dart';
import 'floating.dart';
import 'kit.dart';
import 'l10n/strings.dart';
import 'main.dart' show clinicDataRevision, clinicNow;
import 'money.dart';
import 'pickers.dart';
import 'send/document.dart';
import 'send/send_sheet.dart';
import 'theme.dart';
import 'ui.dart';
import 'notices.dart';

/// The currency used last, offered first next time (D28). Kept for the session only.
Currency lastCurrency = Currency.syp;

/// Opens the payment form (or the «إضافة مستحق» form): a dialog on wide windows, a page on phones.
Future<LedgerEntry?> openPaymentForm(BuildContext context, ClinicStore store, Patient patient,
    {bool charge = false, bool refund = false, AssistantDraft? draft}) async {
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  final page = PaymentPage(store: store, patient: patient, charge: charge, refund: refund, draft: draft,
      inDialog: wide);
  final saved = wide
      ? await showDialog<LedgerEntry>(context: context, barrierDismissible: false, builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680), child: page)))
      : await open<LedgerEntry>(context, page);
  if (saved == null || !context.mounted) return saved;
  clinicDataRevision.value++;
  Notices.of(context).showSnackBar(SnackBar(
      content: Text(refund ? context.strings.refundAdded
          : charge ? context.strings.chargeAdded : context.strings.paymentAdded),
      action: !hasReceipt(saved) ? null : SnackBarAction(label: context.strings.sendReceipt, onPressed: () {
        if (context.mounted) unawaited(openSendSheet(context, store, patient, loadReceipt(store, patient, saved)));
      })));
  return saved;
}

/// The currency choice: one pill per currency, [first] or else the last used first.
class CurrencyChoice extends StatelessWidget {
  const CurrencyChoice({super.key, required this.value, required this.onChanged, this.enabled = true, this.first});

  final Currency value;
  final ValueChanged<Currency> onChanged;
  final bool enabled;
  final Currency? first;

  @override
  Widget build(BuildContext context) {
    final lead = first ?? lastCurrency;
    final order = [lead, ...Currency.values.where((currency) => currency != lead)];
    return Row(children: [
      for (final (index, currency) in order.indexed) ...[
        if (index > 0) const SizedBox(width: 10),
        Expanded(child: ChoicePill(label: currency.label, selected: value == currency, height: 46,
            onTap: enabled ? () => onChanged(currency) : null)),
      ],
    ]);
  }
}

class PaymentPage extends StatefulWidget {
  const PaymentPage({super.key, required this.store, required this.patient, this.charge = false, this.refund = false,
    this.draft, this.inDialog = false});

  final ClinicStore store;
  final Patient patient;

  /// «إضافة مستحق»: an amount the patient owes, with no payment method.
  final bool charge;

  /// «إرجاع مبلغ» (D95): money handed back in cash, with no method to choose and a required reason.
  final bool refund;
  final AssistantDraft? draft;
  final bool inDialog;

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  final amount = TextEditingController();
  final note = TextEditingController();
  final suggestions = SuggestedFields();
  late DateTime today = DateUtils.dateOnly(clinicNow(widget.store));
  late DateTime day = today;
  Currency currency = lastCurrency;

  /// The one currency the patient owes in, once it is preselected for a payment.
  Currency? owedCurrency;

  /// The doctor picked or said a currency, or typed an amount: a balance loading late leaves it as it is.
  bool currencyKept = false;
  PaymentMethod method = PaymentMethod.cash;
  Map<Currency, String> balances = const {};
  bool saving = false;
  bool uncertain = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    if (draft != null) _fill(draft);
    amount.addListener(() => setState(() {}));
    () async {
      try {
        final loaded = await widget.store.balances(widget.patient.id);
        if (mounted) setState(() { balances = loaded; _preferOwed(); });
      } on Exception {
        // The preview is a convenience; saving does not depend on it.
      }
    }();
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  /// A payment opens on the currency owed when exactly one is, so a debt in dollars is not paid in pounds.
  void _preferOwed() {
    if (widget.charge || widget.refund || currencyKept) return;
    final owed = [
      for (final entry in balances.entries)
        if (toCents(entry.value) > 0) entry.key,
    ];
    if (owed.length == 1) currency = owedCurrency = owed.single;
  }

  Set<AssistantField> filledFields() => {
    if (amount.text.trim().isNotEmpty) AssistantField.amount,
    if (note.text.trim().isNotEmpty) AssistantField.notes,
  };

  /// Fills what the doctor has not typed; a spoken amount never replaces a typed one.
  void _fill(AssistantDraft draft) {
    final spoken = draft.fields[AssistantField.amount];
    if (spoken != null && amount.text.trim().isEmpty) {
      amount.text = spoken;
      suggestions.filled(AssistantField.amount, spoken);
    }
    final spokenCurrency = Currency.parse(draft.fields[AssistantField.currency]);
    if (spokenCurrency != null) {
      currency = spokenCurrency;
      currencyKept = true;
      suggestions.filled(AssistantField.currency, spokenCurrency.wire);
    }
    final spokenMethod = PaymentMethod.parse(draft.fields[AssistantField.method]);
    if (spokenMethod != null) {
      method = spokenMethod;
      suggestions.filled(AssistantField.method, spokenMethod.wire);
    }
  }

  Future<void> applyDraft(AssistantDraft draft) async {
    if (saving || uncertain) return;
    setState(() => _fill(draft));
  }

  String? get parsed => parseAmount(amount.text);

  /// What the patient still owes in the chosen currency, for a payment only; null when nothing is owed.
  String? get _remaining {
    if (widget.charge || widget.refund) return null;
    final owed = balances[currency];
    return owed != null && toCents(owed) > 0 ? owed : null;
  }

  /// The entry raises what the patient owes: a charge, or money handed back.
  bool get _raises => widget.charge || widget.refund;

  String _title(Strings strings) => widget.refund ? strings.refundAction
      : widget.charge ? strings.addChargeAction : strings.recordPayment;

  /// «الرصيد بعد الدفعة» in the chosen currency, from the balance loaded with the form.
  String? get afterText {
    final value = parsed;
    final before = balances[currency];
    if (value == null || before == null) return null;
    final after = toCents(before) + (_raises ? 1 : -1) * toCents(value);
    return balanceText(fromCents(after), currency);
  }

  Future<void> pickDay() async {
    final picked = await askForDay(context, initial: day, today: today, last: today);
    if (picked != null && mounted) setState(() => day = picked);
  }

  Future<void> save() async {
    if (saving) return;
    final value = parsed;
    if (value == null) {
      setState(() => error = context.strings.amountInvalid);
      return;
    }
    if (widget.refund && note.text.trim().isEmpty) {
      setState(() => error = context.strings.refundReasonRequired);
      return;
    }
    final label = formatMoney(value, currency);
    final confirm = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(widget.refund ? dialog.strings.confirmRefundTitle
          : widget.charge ? dialog.strings.confirmChargeTitle : dialog.strings.confirmPaymentTitle),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.patient.name),
        Text(label, textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        if (afterText != null) Text(dialog.strings.balanceAfterThat(afterText!), style: TextStyle(color: dialog.glass.ink2)),
        const SizedBox(height: 8),
        Text(dialog.strings.ledgerImmutable, style: TextStyle(color: dialog.glass.ink2, fontSize: 13)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.strings.reviewAction)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.save)),
      ],
    ));
    if (confirm != true || !mounted) return;
    setState(() { saving = true; error = null; });
    try {
      final saved = widget.refund
          ? await widget.store.refundPatient(widget.patient.id, amount: value, currency: currency, date: day,
              reason: note.text)
          : widget.charge
          ? await widget.store.addCharge(widget.patient.id, amount: value, currency: currency, date: day, note: note.text)
          : await widget.store.recordPayment(widget.patient.id, amount: value, currency: currency, method: method,
              date: day, note: note.text);
      lastCurrency = currency;
      if (mounted) Navigator.pop(context, saved);
    } on Exception catch (failure) {
      if (!mounted) return;
      setState(() {
        saving = false;
        uncertain = failure is ApiFailure && failure.uncertain;
        // The same entry is sent again with the same key, so pressing save again cannot count it twice.
        error = failure is ApiFailure ? failure.message : context.strings.moneySaveFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final after = afterText;
    Widget card(List<Widget> children) => Container(
      decoration: floating(g), padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    Widget heading(String text) => Padding(padding: const EdgeInsets.only(bottom: 10),
        child: Semantics(header: true, child: Text(text,
            style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700))));
    return AssistantScope(
      screen: AssistantScreen.paymentCreate,
      patientId: widget.patient.id,
      filledFields: filledFields,
      onDraft: applyDraft,
      micClearance: widget.inDialog ? 0 : 84,
      child: Scaffold(
        backgroundColor: g.background,
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : SaveBar(
            label: uncertain ? strings.retry : strings.reviewAndSave, busy: saving, error: error, onSave: save),
        body: HeaderPage(
          maxWidth: 560,
          header: HeaderBar(
            title: _title(strings), subtitle: widget.patient.name,
            leading: HeaderButton(icon: widget.inDialog ? Icons.close_rounded : Icons.arrow_back_rounded,
                tooltip: widget.inDialog ? strings.close : strings.back, onTap: () => Navigator.maybePop(context)),
          ),
          children: [
            card([
              heading(strings.amountLabel),
              TextField(
                controller: amount, enabled: !saving, autofocus: widget.draft == null,
                keyboardType: const TextInputType.numberWithOptions(decimal: true), textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
                decoration: InputDecoration(hintText: '0', suffixText: currency.symbol),
                onChanged: (_) { suggestions.edited(AssistantField.amount); currencyKept = true; error = null; },
              ),
              if (suggestions.hint(AssistantField.amount) case final hint?) SuggestionHint(hint),
              const SizedBox(height: 12),
              CurrencyChoice(value: currency, first: owedCurrency, enabled: !saving, onChanged: (value) => setState(() {
                currency = value;
                currencyKept = true;
                suggestions.edited(AssistantField.currency);
              })),
              if (suggestions.hint(AssistantField.currency) case final hint?) SuggestionHint(hint),
              // A payment is usually the whole of what is left: one tap fills it.
              if (_remaining case final remaining? when amount.text.trim().isEmpty) Padding(
                padding: const EdgeInsets.only(top: 12),
                child: PillButton(strings.payFullRemaining(formatMoney(remaining, currency)),
                    icon: Icons.done_all_rounded, height: 48,
                    onTap: saving ? null : () => setState(() => amount.text = remaining.endsWith('.00')
                        ? remaining.substring(0, remaining.length - 3) : remaining)),
              ),
              if (after != null) Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Notice(widget.refund ? strings.balanceAfterThat(after)
                    : widget.charge ? strings.balanceAfterCharge(after) : strings.balanceAfterPayment(after)),
              ),
            ]),
            if (!widget.charge && !widget.refund) ...[
              const SizedBox(height: 12),
              card([
                heading(strings.paymentMethodLabel),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final value in PaymentMethod.values) _MethodPill(
                    label: value.label, selected: method == value,
                    onTap: saving ? null : () => setState(() { method = value; suggestions.edited(AssistantField.method); }),
                  ),
                ]),
                if (suggestions.hint(AssistantField.method) case final hint?) SuggestionHint(hint),
              ]),
            ],
            const SizedBox(height: 12),
            card([
              Pressable(radius: 26, onTap: saving ? null : pickDay, child: Container(
                height: 52, padding: const EdgeInsets.symmetric(horizontal: 14), decoration: floating(g, radius: 26),
                child: Row(children: [
                  Icon(Icons.calendar_today_rounded, size: 20, color: g.brandStrong),
                  const SizedBox(width: 8),
                  Expanded(child: Text(fullDate(day), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: g.ink, fontSize: 15.5, fontWeight: FontWeight.w700))),
                ]),
              )),
              const SizedBox(height: 12),
              TextField(controller: note, enabled: !saving, maxLength: 200,
                  onChanged: (_) { if (error != null) setState(() => error = null); },
                  decoration: InputDecoration(labelText: widget.refund
                      ? strings.refundReason : strings.paymentNoteOptional)),
            ]),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

/// One payment method: a pill that takes the brand tint when chosen.
class _MethodPill extends StatelessWidget {
  const _MethodPill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Opacity(opacity: onTap == null ? 0.5 : 1, child: Pressable(radius: 22, selected: selected, onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: floating(g, radius: 22, selected: selected, color: selected ? g.brandSoft : null),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (selected) ...[Icon(Icons.check_rounded, size: 18, color: g.brandStrong), const SizedBox(width: 6)],
          Flexible(child: Text(label, style: TextStyle(color: selected ? g.brandStrong : g.ink, fontSize: 15.5,
              fontWeight: FontWeight.w700))),
        ]),
      ),
    ));
  }
}

/// A patient's balances, one tile per currency, with the latest account entries.
class AccountCard extends StatefulWidget {
  const AccountCard({super.key, required this.store, required this.patient, required this.balances,
    required this.ledger, required this.onRetry});

  final ClinicStore store;
  final Patient patient;
  final Future<Map<Currency, String>> balances;
  final Future<List<LedgerEntry>> ledger;
  final VoidCallback onRetry;

  @override
  State<AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<AccountCard> {
  static const _shown = 5;
  bool all = false;
  late Future<(Map<Currency, String>, List<LedgerEntry>)> data = _combine();

  Future<(Map<Currency, String>, List<LedgerEntry>)> _combine() async => (await widget.balances, await widget.ledger);

  @override
  void didUpdateWidget(AccountCard old) {
    super.didUpdateWidget(old);
    if (old.balances != widget.balances || old.ledger != widget.ledger) data = _combine();
  }

  Future<void> reverse(LedgerEntry entry) async {
    final reason = TextEditingController();
    final confirm = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(entry.kind == LedgerKind.refund ? dialog.strings.reverseEntry
          : entry.isPayment ? dialog.strings.reversePaymentTitle : dialog.strings.reverseChargeTitle),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(formatMoney(entry.amount, entry.currency), textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text(dialog.strings.reverseExplain, style: TextStyle(color: dialog.glass.ink2, fontSize: 13)),
        const SizedBox(height: 12),
        TextField(controller: reason, maxLength: 200, decoration: InputDecoration(labelText: dialog.strings.reasonOptional)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.strings.back)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.reverseEntry)),
      ],
    ));
    final text = reason.text;
    reason.dispose();
    if (confirm != true || !mounted) return;
    final messenger = Notices.of(context);
    final strings = context.strings;
    try {
      await widget.store.reverseEntry(widget.patient.id, entry.id, reason: text);
      messenger.showSnackBar(SnackBar(content: Text(strings.reversalAdded)));
    } on Exception catch (failure) {
      messenger.showSnackBar(SnackBar(content: Text(failure is ApiFailure ? failure.message : strings.reverseFailed)));
    }
    clinicDataRevision.value++;
  }

  /// The rarer changes to an account, each with a line saying what it does.
  Future<void> adjust() async {
    final store = widget.store;
    final pick = await showModalBottomSheet<bool>(context: context, showDragHandle: true,
        builder: (sheet) => SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(sheet.strings.accountAdjust,
                style: TextStyle(color: sheet.glass.ink, fontSize: 18, fontWeight: FontWeight.w700))),
            if (store.can('FINANCE_WRITE')) SettingRow(icon: Icons.add_rounded, tone: GlassTone.warn,
                title: sheet.strings.addChargeAction, subtitle: sheet.strings.adjustChargeHint,
                onTap: () => Navigator.pop(sheet, false)),
            if (store.can('FINANCE_REFUND')) SettingRow(icon: Icons.reply_rounded,
                title: sheet.strings.refundAction, subtitle: sheet.strings.adjustRefundHint,
                onTap: () => Navigator.pop(sheet, true)),
          ]),
        )));
    if (pick == null || !mounted) return;
    await openPaymentForm(context, store, widget.patient, charge: !pick, refund: pick);
  }

  Widget row(LedgerEntry entry) {
    final g = context.glass;
    final strings = context.strings;
    final settled = entry.reversed || entry.isReversal;
    final lowers = entry.kind.lowers;
    final color = lowers ? g.ok : g.ink;
    final mayReverse = widget.store.can('FINANCE_WRITE') &&
        (entry.kind != LedgerKind.refund || widget.store.can('FINANCE_REFUND'));
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        decoration: floating(g, radius: 22), padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 4, 10),
        child: Row(children: [
          IconBubble(entry.kind == LedgerKind.refund ? Icons.reply_rounded
              : lowers ? Icons.south_west_rounded : Icons.north_east_rounded, size: 40, tone: settled ? GlassTone.neutral : lowers ? GlassTone.ok : GlassTone.warn),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(entry.title, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700,
                  color: settled ? g.ink2 : g.ink)),
              if (entry.reversed) Tag(strings.tagReversed),
              if (entry.visitId != null) Tag(strings.tagVisitFee, icon: Icons.medical_services_outlined),
            ]),
            Text([longDate(entry.date), if (entry.method != null) entry.method!.label, if (entry.note != null) entry.note!].join(' · '),
                style: TextStyle(color: g.ink2, fontSize: 13.5)),
          ])),
          const SizedBox(width: 8),
          Text(formatMoney(entry.amount, entry.currency), textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: settled ? g.ink2 : color,
                  decoration: entry.reversed ? TextDecoration.lineThrough : null)),
          if (hasReceipt(entry)) PopupMenuButton<VoidCallback>(
            tooltip: strings.entryActions, icon: Icon(Icons.more_vert_rounded, size: 22, color: g.ink2),
            onSelected: (run) => run(),
            itemBuilder: (_) => [
              PopupMenuItem(value: () => openSendSheet(context, widget.store, widget.patient,
                  loadReceipt(widget.store, widget.patient, entry)), child: Text(strings.sendReceipt)),
              if (mayReverse) PopupMenuItem(value: () => reverse(entry), child: Text(strings.reverseEntry)),
            ])
          else if (mayReverse && !entry.isReversal && !entry.reversed) IconButton(
            tooltip: strings.reverseEntry, icon: Icon(Icons.undo_rounded, size: 20, color: g.ink2),
            onPressed: () => reverse(entry))
          else const SizedBox(width: 48),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return FutureBuilder<(Map<Currency, String>, List<LedgerEntry>)>(
      future: data,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return StateCard(icon: Icons.error_outline_rounded, title: strings.accountLoadFailed, tone: GlassTone.danger,
              action: strings.retry, onAction: widget.onRetry);
        }
        final (balances, entries) = snapshot.data!;
        final shown = all ? entries : entries.take(_shown).toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            for (final (index, currency) in Currency.values.indexed) ...[
              if (index > 0) const SizedBox(width: 10),
              Expanded(child: _BalanceTile(currency: currency, amount: balances[currency] ?? '0.00')),
            ],
          ]),
          // The record's header already has the one clear action, «تسجيل دفعة»; everything rarer sits behind
          // «تعديل الحساب».
          Wrap(spacing: 8, children: [
            if (entries.isNotEmpty) TextButton.icon(onPressed: () => openSendSheet(context, widget.store, widget.patient,
                    loadStatement(widget.store, widget.patient, clinicNow(widget.store))),
                icon: const Icon(Icons.send_rounded, size: 18), label: Text(strings.sendStatement)),
            if (widget.store.can('FINANCE_WRITE') || widget.store.can('FINANCE_REFUND')) TextButton.icon(
                onPressed: adjust, icon: const Icon(Icons.tune_rounded, size: 18), label: Text(strings.accountAdjust)),
          ]),
          if (entries.isEmpty) Padding(padding: const EdgeInsets.only(top: 12),
              child: StateCard(icon: Icons.receipt_long_rounded, title: strings.noEntriesYet)),
          for (final entry in shown) row(entry),
          if (!all && entries.length > _shown) Align(alignment: AlignmentDirectional.centerStart,
              child: TextButton(onPressed: () => setState(() => all = true), child: Text(strings.showAllEntries))),
        ]);
      },
    );
  }
}

class _BalanceTile extends StatelessWidget {
  const _BalanceTile({required this.currency, required this.amount});
  final Currency currency;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final cents = toCents(amount);
    final tone = cents > 0 ? GlassTone.warn : cents < 0 ? GlassTone.ok : GlassTone.neutral;
    final colors = g.tone(tone);
    return Semantics(
      label: '${currency.label}: ${balanceText(amount, currency)}', excludeSemantics: true,
      child: Container(
        decoration: floating(g, radius: 22, color: Color.alphaBlend(colors.background, g.surface)),
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(currency.label, style: TextStyle(color: g.ink2, fontSize: 14)),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: Text(balanceText(amount, currency), textDirection: TextDirection.rtl,
              maxLines: 1, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700,
                  color: cents == 0 ? g.ink2 : colors.foreground))),
        ]),
      ),
    );
  }
}
