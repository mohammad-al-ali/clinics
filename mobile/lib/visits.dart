import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'assistant/draft_fields.dart';
import 'clinic.dart';
import 'codes.dart';
import 'finance.dart';
import 'main.dart' show clinicDataRevision, clinicNow;
import 'theme.dart';
import 'money.dart';
import 'tooth_picker.dart';
import 'ui.dart';

/// Opens the visit form: a dialog on wide windows, a page on phones. Refreshes lists after a save.
Future<DentalVisit?> openVisitForm(BuildContext context, ClinicStore store, Patient patient,
    {AssistantDraft? draft}) async {
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  final page = VisitPage(store: store, patient: patient, draft: draft, inDialog: wide);
  final saved = wide
      ? await showDialog<DentalVisit>(context: context, barrierDismissible: false, builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720), child: page)))
      : await open<DentalVisit>(context, page);
  if (saved == null || !context.mounted) return saved;
  clinicDataRevision.value++;
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ الزيارة')));
  return saved;
}

class _Row {
  _Row(this.description, [this.tooth]);
  String description;
  String? tooth;
}

class VisitPage extends StatefulWidget {
  const VisitPage({super.key, required this.store, required this.patient, this.draft, this.inDialog = false});

  final ClinicStore store;
  final Patient patient;

  /// Prefilled by the assistant; the doctor still reviews and saves.
  final AssistantDraft? draft;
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
    setState(() { rows.add(_Row(text)); custom.clear(); error = null; });
  }

  Future<void> pickDay() async {
    final today = DateUtils.dateOnly(clinicNow(widget.store));
    final picked = await showDatePicker(context: context, initialDate: day, firstDate: DateTime(2020), lastDate: today);
    if (picked != null && mounted) setState(() => day = picked);
  }

  Future<void> pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: time,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!));
    if (picked != null && mounted) setState(() => time = picked);
  }

  Future<void> save() async {
    if (saving || uncertain) return;
    if (custom.text.trim().isNotEmpty) addCustom();
    if (rows.isEmpty && notes.text.trim().isEmpty) {
      setState(() => error = 'أضف إجراءً واحدًا على الأقل أو اكتب ملاحظات.');
      return;
    }
    final store = widget.store;
    final feeAmount = fee.text.trim().isEmpty ? null : parseAmount(fee.text);
    if (fee.text.trim().isNotEmpty && feeAmount == null) {
      setState(() => error = 'الأجر: اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.');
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
      title: const Text('حفظ الزيارة؟'),
      content: Text('الزيارة المحفوظة لا تُعدَّل ولا تُحذف. تأكد من الإجراءات وأرقام الأسنان.'
          '${feeAmount == null ? '' : '\nسيُضاف أجر ${formatMoney(feeAmount, feeCurrency)} إلى حساب المريض.'}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('مراجعة')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('حفظ الزيارة')),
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
        error = uncertain ? 'قد تكون الزيارة حُفظت. افتح قائمة زيارات المريض وتحقق قبل أن تسجّلها مرة أخرى.'
            : failure is ApiFailure ? failure.message : 'تعذّر حفظ الزيارة. حاول مجددًا.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = MaterialLocalizations.of(context);
    return AssistantScope(
      screen: AssistantScreen.visitCreate,
      patientId: widget.patient.id,
      filledFields: filledFields,
      onDraft: applyDraft,
      micClearance: widget.inDialog ? 0 : 84,
      child: Scaffold(
        appBar: AppBar(title: const Text('تسجيل زيارة'), leading: widget.inDialog ? const CloseButton() : null),
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!, error: true)),
            FilledButton(onPressed: saving || uncertain ? null : save, child: Text(saving ? 'جارٍ الحفظ' : 'حفظ الزيارة')),
          ]),
        ),
        body: ReadingColumn(children: [
          Text(widget.patient.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(fullDate(day), overflow: TextOverflow.ellipsis), onPressed: saving ? null : pickDay)),
            const SizedBox(width: 8),
            OutlinedButton.icon(icon: const Icon(Icons.schedule),
                label: Text(labels.formatTimeOfDay(time, alwaysUse24HourFormat: true)),
                onPressed: saving ? null : pickTime),
          ]),
          const SizedBox(height: 24),
          const Text('الإجراءات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final procedure in VisitProcedure.values) ActionChip(
              label: Text(procedure.label),
              onPressed: saving ? null : () => setState(() {
                rows.add(_Row(procedure.label));
                error = null;
              }),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(controller: custom, enabled: !saving,
                decoration: const InputDecoration(labelText: 'إجراء آخر'), onSubmitted: (_) => addCustom())),
            const SizedBox(width: 8),
            IconButton.filledTonal(tooltip: 'إضافة الإجراء', icon: const Icon(Icons.add), onPressed: saving ? null : addCustom),
          ]),
          if (suggestions.hint(AssistantField.procedures) case final hint?) SuggestionHint(hint),
          for (final (index, row) in rows.indexed) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Surface(padding: const EdgeInsets.fromLTRB(16, 4, 4, 4), child: Row(children: [
              Expanded(child: Text(row.description, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
              TextButton.icon(
                icon: const Icon(Icons.pin_outlined, size: 18),
                label: Text(row.tooth == null ? 'السن' : 'السن ${row.tooth}', textDirection: TextDirection.rtl),
                onPressed: saving ? null : () => chooseTooth(row),
              ),
              IconButton(tooltip: 'حذف الإجراء', icon: const Icon(Icons.close, size: 20),
                  onPressed: saving ? null : () => setState(() => rows.removeAt(index))),
            ])),
          ),
          const SizedBox(height: 24),
          TextField(controller: notes, enabled: !saving, minLines: 2, maxLines: 6, maxLength: 4000,
              decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)'),
              onChanged: (_) => setState(() => suggestions.edited(AssistantField.notes))),
          if (suggestions.hint(AssistantField.notes) case final hint?) SuggestionHint(hint),
          const SizedBox(height: 16),
          TextField(controller: fee, enabled: !saving, textDirection: TextDirection.ltr,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'أجر الزيارة (اختياري)', suffixText: feeCurrency.symbol)),
          if (suggestions.hint(AssistantField.amount) case final hint?) SuggestionHint(hint),
          const SizedBox(height: 8),
          CurrencyChoice(value: feeCurrency, enabled: !saving, onChanged: (value) => setState(() => feeCurrency = value)),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }
}

/// The record's visits, latest first. Append-only, so there is no edit or delete.
class VisitsCard extends StatefulWidget {
  const VisitsCard({super.key, required this.visits, required this.onRecord, required this.onRetry});

  final Future<List<DentalVisit>> visits;
  final VoidCallback onRecord;
  final VoidCallback onRetry;

  @override
  State<VisitsCard> createState() => _VisitsCardState();
}

class _VisitsCardState extends State<VisitsCard> {
  static const _shown = 3;
  bool all = false;

  Widget visit(DentalVisit item) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${fullDate(item.occurredAt)} · ${displayTime(context, item.occurredAt)}',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      for (final procedure in item.procedures) Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text('• ${procedure.text}', style: const TextStyle(fontSize: 14)),
      ),
      if (item.notes != null) Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(item.notes!, style: TextStyle(color: context.glass.ink2, fontSize: 13)),
      ),
    ]),
  );

  @override
  Widget build(BuildContext context) => Surface(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: FutureBuilder<List<DentalVisit>>(future: widget.visits, builder: (context, snapshot) {
      final header = Row(children: [
        const Expanded(child: Text('الزيارات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
        TextButton.icon(onPressed: widget.onRecord, icon: const Icon(Icons.add, size: 18), label: const Text('تسجيل زيارة')),
      ]);
      if (snapshot.connectionState != ConnectionState.done) {
        return Column(children: [header, const Padding(padding: EdgeInsets.all(8),
            child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)))]);
      }
      if (snapshot.hasError) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          header, const Text('تعذّر تحميل الزيارات.'),
          TextButton(onPressed: widget.onRetry, child: const Text('إعادة المحاولة')),
        ]);
      }
      final items = snapshot.data!;
      final shown = all ? items : items.take(_shown).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        header,
        if (items.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('لا توجد زيارات مسجّلة بعد.', style: TextStyle(color: context.glass.ink2))),
        for (final (index, item) in shown.indexed) ...[
          if (index > 0) Divider(color: context.glass.stroke2, height: 1),
          visit(item),
        ],
        if (!all && items.length > _shown) Align(alignment: AlignmentDirectional.centerStart,
            child: TextButton(onPressed: () => setState(() => all = true), child: const Text('عرض كل الزيارات'))),
      ]);
    }),
  );
}
