import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'assistant/draft_fields.dart';
import 'clinic.dart';
import 'codes.dart';
import 'main.dart' show clinicDataRevision, clinicNow;
import 'money.dart';
import 'theme.dart';
import 'ui.dart';

/// The currency used last, offered first next time (D28). Kept for the session only.
Currency lastCurrency = Currency.syp;

/// Opens the payment form (or the «إضافة مستحق» form): a dialog on wide windows, a page on phones.
Future<LedgerEntry?> openPaymentForm(BuildContext context, ClinicStore store, Patient patient,
    {bool charge = false, AssistantDraft? draft}) async {
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  final page = PaymentPage(store: store, patient: patient, charge: charge, draft: draft, inDialog: wide);
  final saved = wide
      ? await showDialog<LedgerEntry>(context: context, barrierDismissible: false, builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680), child: page)))
      : await open<LedgerEntry>(context, page);
  if (saved == null || !context.mounted) return saved;
  clinicDataRevision.value++;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(charge ? 'أُضيف المستحق' : 'سُجّلت الدفعة')));
  return saved;
}

/// The currency choice: two segments, the last used first.
class CurrencyChoice extends StatelessWidget {
  const CurrencyChoice({super.key, required this.value, required this.onChanged, this.enabled = true});

  final Currency value;
  final ValueChanged<Currency> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final order = [lastCurrency, ...Currency.values.where((currency) => currency != lastCurrency)];
    return SegmentedButton<Currency>(
      showSelectedIcon: false,
      segments: [for (final currency in order) ButtonSegment(value: currency, label: Text(currency.label))],
      selected: {value},
      onSelectionChanged: enabled ? (selection) => onChanged(selection.first) : null,
    );
  }
}

class PaymentPage extends StatefulWidget {
  const PaymentPage({super.key, required this.store, required this.patient, this.charge = false, this.draft,
    this.inDialog = false});

  final ClinicStore store;
  final Patient patient;

  /// «إضافة مستحق»: an amount the patient owes, with no payment method.
  final bool charge;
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
        if (mounted) setState(() => balances = loaded);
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

  /// «الرصيد بعد الدفعة» in the chosen currency, from the balance loaded with the form.
  String? get afterText {
    final value = parsed;
    final before = balances[currency];
    if (value == null || before == null) return null;
    final after = toCents(before) + (widget.charge ? 1 : -1) * toCents(value);
    return balanceText(fromCents(after), currency);
  }

  Future<void> pickDay() async {
    final picked = await showDatePicker(context: context, initialDate: day, firstDate: DateTime(2020), lastDate: today);
    if (picked != null && mounted) setState(() => day = picked);
  }

  Future<void> save() async {
    if (saving) return;
    final value = parsed;
    if (value == null) {
      setState(() => error = 'اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.');
      return;
    }
    final label = formatMoney(value, currency);
    final confirm = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(widget.charge ? 'إضافة مستحق؟' : 'تسجيل الدفعة؟'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.patient.name),
        Text(label, textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        if (afterText != null) Text('الرصيد بعد ذلك: $afterText', style: TextStyle(color: dialog.glass.ink2)),
        const SizedBox(height: 8),
        Text('لا يُعدَّل القيد ولا يُحذف بعد الحفظ، وتصحيحه يكون بقيد عكسي.',
            style: TextStyle(color: dialog.glass.ink2, fontSize: 13)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('مراجعة')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('حفظ')),
      ],
    ));
    if (confirm != true || !mounted) return;
    setState(() { saving = true; error = null; });
    try {
      final saved = widget.charge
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
        error = failure is ApiFailure ? failure.message : 'تعذّر الحفظ. حاول مجددًا.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final after = afterText;
    return AssistantScope(
      screen: AssistantScreen.paymentCreate,
      patientId: widget.patient.id,
      filledFields: filledFields,
      onDraft: applyDraft,
      micClearance: widget.inDialog ? 0 : 84,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.charge ? 'إضافة مستحق' : 'تسجيل دفعة'),
            leading: widget.inDialog ? const CloseButton() : null),
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!, error: true)),
            FilledButton(onPressed: saving ? null : save,
                child: Text(saving ? 'جارٍ الحفظ' : uncertain ? 'إعادة المحاولة' : 'مراجعة وحفظ')),
          ]),
        ),
        body: ReadingColumn(children: [
          Text(widget.patient.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          TextField(
            controller: amount, enabled: !saving, autofocus: widget.draft == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true), textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            decoration: InputDecoration(labelText: 'المبلغ', suffixText: currency.symbol),
            onChanged: (_) { suggestions.edited(AssistantField.amount); error = null; },
          ),
          if (suggestions.hint(AssistantField.amount) case final hint?) SuggestionHint(hint),
          const SizedBox(height: 12),
          CurrencyChoice(value: currency, enabled: !saving, onChanged: (value) => setState(() {
            currency = value;
            suggestions.edited(AssistantField.currency);
          })),
          if (suggestions.hint(AssistantField.currency) case final hint?) SuggestionHint(hint),
          if (!widget.charge) ...[
            const SizedBox(height: 20),
            const Text('طريقة الدفع', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final value in PaymentMethod.values) ChoiceChip(
                label: Text(value.label), selected: method == value,
                onSelected: saving ? null : (_) => setState(() { method = value; suggestions.edited(AssistantField.method); }),
              ),
            ]),
            if (suggestions.hint(AssistantField.method) case final hint?) SuggestionHint(hint),
          ],
          const SizedBox(height: 20),
          OutlinedButton.icon(icon: const Icon(Icons.calendar_today_outlined, size: 18),
              label: Text(fullDate(day)), onPressed: saving ? null : pickDay),
          const SizedBox(height: 12),
          TextField(controller: note, enabled: !saving, maxLength: 200,
              decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
          if (after != null) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Notice('الرصيد بعد ${widget.charge ? 'الإضافة' : 'الدفعة'}: $after'),
          ),
        ]),
      ),
    );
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
      title: Text('عكس ${entry.isPayment ? 'الدفعة' : 'المستحق'}؟'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(formatMoney(entry.amount, entry.currency), textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text('لن يُحذف شيء: يُضاف قيد عكسي يعيد الرصيد إلى ما كان عليه، ويبقى القيد الأصلي ظاهرًا.',
            style: TextStyle(color: dialog.glass.ink2, fontSize: 13)),
        const SizedBox(height: 12),
        TextField(controller: reason, maxLength: 200, decoration: const InputDecoration(labelText: 'السبب (اختياري)')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('رجوع')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('عكس القيد')),
      ],
    ));
    final text = reason.text;
    reason.dispose();
    if (confirm != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.store.reverseEntry(widget.patient.id, entry.id, reason: text);
      messenger.showSnackBar(const SnackBar(content: Text('أُضيف القيد العكسي')));
    } on Exception catch (failure) {
      messenger.showSnackBar(SnackBar(content: Text(failure is ApiFailure ? failure.message : 'تعذّر عكس القيد.')));
    }
    clinicDataRevision.value++;
  }

  Widget row(LedgerEntry entry) {
    final g = context.glass;
    final settled = entry.reversed || entry.isReversal;
    final color = entry.isPayment ? g.ok : g.ink;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 8),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(entry.title, style: TextStyle(fontWeight: FontWeight.w700, color: settled ? g.ink2 : g.ink)),
            if (entry.reversed) const Padding(padding: EdgeInsetsDirectional.only(start: 6),
                child: Tag('معكوس')),
            if (entry.visitId != null) const Padding(padding: EdgeInsetsDirectional.only(start: 6),
                child: Tag('أجر زيارة', icon: Icons.medical_services_outlined)),
          ]),
          Text([longDate(entry.date), if (entry.method != null) entry.method!.label, if (entry.note != null) entry.note!].join(' · '),
              style: TextStyle(color: g.ink2, fontSize: 13)),
        ])),
        Text(formatMoney(entry.amount, entry.currency), textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: settled ? g.ink2 : color,
                decoration: entry.reversed ? TextDecoration.lineThrough : null)),
        if (!entry.isReversal && !entry.reversed) IconButton(
          tooltip: 'عكس القيد', icon: Icon(Icons.undo, size: 20, color: g.ink2), onPressed: () => reverse(entry))
        else const SizedBox(width: 48),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Surface(
    padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
    child: FutureBuilder<(Map<Currency, String>, List<LedgerEntry>)>(
      future: data,
      builder: (context, snapshot) {
        const title = Padding(padding: EdgeInsetsDirectional.only(end: 8),
            child: Text('الحساب', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)));
        if (snapshot.connectionState != ConnectionState.done) {
          return const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            title,
            Padding(padding: EdgeInsets.all(12), child: Center(child: SizedBox(width: 24, height: 24,
                child: CircularProgressIndicator(strokeWidth: 2)))),
          ]);
        }
        if (snapshot.hasError) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            title, const SizedBox(height: 8), const Text('تعذّر تحميل الحساب.'),
            TextButton(onPressed: widget.onRetry, child: const Text('إعادة المحاولة')),
          ]);
        }
        final (balances, entries) = snapshot.data!;
        final shown = all ? entries : entries.take(_shown).toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          title,
          const SizedBox(height: 8),
          Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: Row(children: [
            for (final (index, currency) in Currency.values.indexed) ...[
              if (index > 0) const SizedBox(width: 8),
              Expanded(child: _BalanceTile(currency: currency, amount: balances[currency] ?? '0.00')),
            ],
          ])),
          Padding(padding: const EdgeInsetsDirectional.only(top: 12, end: 8), child: Row(children: [
            Expanded(child: FilledButton.icon(
              icon: const Icon(Icons.payments_outlined, size: 18), label: const Text('تسجيل دفعة'),
              onPressed: () => openPaymentForm(context, widget.store, widget.patient),
            )),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(
              icon: const Icon(Icons.add, size: 18), label: const Text('إضافة مستحق'),
              onPressed: () => openPaymentForm(context, widget.store, widget.patient, charge: true),
            )),
          ])),
          if (entries.isEmpty) Padding(padding: const EdgeInsets.only(top: 12),
              child: Text('لا توجد قيود بعد.', style: TextStyle(color: context.glass.ink2))),
          for (final entry in shown) row(entry),
          if (!all && entries.length > _shown) Align(alignment: AlignmentDirectional.centerStart,
              child: TextButton(onPressed: () => setState(() => all = true), child: const Text('عرض كل القيود'))),
        ]);
      },
    ),
  );
}

class _BalanceTile extends StatelessWidget {
  const _BalanceTile({required this.currency, required this.amount});
  final Currency currency;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final cents = toCents(amount);
    return Semantics(
      label: '${currency.label}: ${balanceText(amount, currency)}', excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: cents > 0 ? g.warnSoft : cents < 0 ? g.okSoft : g.glassSunken,
            borderRadius: BorderRadius.circular(14)),
        child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(currency.label, style: TextStyle(color: g.ink2, fontSize: 13.5)),
          const SizedBox(height: 2),
          Text(balanceText(amount, currency), textDirection: TextDirection.rtl,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800,
                  color: cents > 0 ? g.warn : cents < 0 ? g.ok : g.ink2)),
        ])),
      ),
    );
  }
}
