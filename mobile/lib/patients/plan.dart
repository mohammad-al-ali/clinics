// The treatment plan in the patient record (D97): each treatment with its agreed cost and its sessions
// («مراجعات»). A session is recorded as a visit from here, with its share of the cost filled in.
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../api.dart';
import '../clinic.dart';
import '../codes.dart';
import '../finance.dart';
import '../floating.dart';
import '../kit.dart';
import '../main.dart' show clinicDataRevision;
import '../money.dart';
import '../theme.dart';
import '../tooth_picker.dart';
import '../ui.dart';
import '../visits.dart';
import '../notices.dart';

/// The most sessions one treatment may have, as the server allows.
const maxPlanVisits = 50;

/// «حشوة · السن 36»: what the treatment is, with its tooth when it has one.
String planTitle(PlanItem item) => item.tooth == null ? item.description : '${item.description} · السن ${item.tooth}';

/// The open treatments of the patient, with «تسجيل مراجعة» on each and «علاج جديد» below.
class PlanCard extends StatefulWidget {
  const PlanCard({super.key, required this.store, required this.patient});

  final ClinicStore store;
  final Patient patient;

  @override
  State<PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends State<PlanCard> {
  late Future<List<PlanItem>> plan;
  bool busy = false;

  ClinicStore get store => widget.store;
  bool get canWrite => store.can('VISITS_WRITE');

  @override
  void initState() {
    super.initState();
    load();
    clinicDataRevision.addListener(refresh);
  }

  @override
  void dispose() {
    clinicDataRevision.removeListener(refresh);
    super.dispose();
  }

  void load() { plan = Future(() async => await store.treatmentPlan(widget.patient.id)); }

  void refresh() { if (mounted) setState(load); }

  /// Saves a change to one treatment and reloads; a failure is said and nothing changes.
  Future<void> change(PlanItem item, String done) async {
    if (busy) return;
    setState(() => busy = true);
    final messenger = Notices.of(context);
    try {
      await store.savePlanItem(widget.patient.id, item);
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on Exception catch (failure) {
      messenger.showSnackBar(SnackBar(content: Text(
          failure is ApiFailure ? failure.message : 'تعذّر حفظ التغيير. حاول مجددًا.')));
    }
    if (mounted) setState(() { busy = false; load(); });
  }

  Future<void> edit(PlanItem? item, int count) async {
    final saved = await openPlanForm(context, store, widget.patient, item: item, sortOrder: count);
    if (saved != null && mounted) setState(load);
  }

  Future<void> session(PlanItem item) async {
    await openVisitForm(context, store, widget.patient, session: item);
    if (mounted) setState(load);
  }

  Future<void> more(PlanItem item, int count) async {
    final least = item.visitsDone < 1 ? 1 : item.visitsDone;
    final pick = await showModalBottomSheet<String>(context: context, showDragHandle: true, builder: (sheet) =>
        SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(planTitle(item),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
            if (item.plannedVisits < maxPlanVisits) SettingRow(icon: Icons.add_rounded,
                title: 'مراجعة إضافية', subtitle: 'يحتاج العلاج جلسة أخرى؛ الكلفة لا تتغير',
                onTap: () => Navigator.pop(sheet, 'more')),
            if (item.plannedVisits > least) SettingRow(icon: Icons.remove_rounded,
                title: 'إنقاص مراجعة', subtitle: 'العلاج يحتاج جلسات أقل',
                onTap: () => Navigator.pop(sheet, 'fewer')),
            SettingRow(icon: Icons.edit_rounded, title: 'تعديل العلاج', subtitle: 'الوصف، السن، الكلفة، عدد المراجعات',
                onTap: () => Navigator.pop(sheet, 'edit')),
            SettingRow(icon: Icons.task_alt_rounded, tone: GlassTone.ok, title: 'انتهى العلاج',
                subtitle: 'يخرج من القائمة ويبقى في السجل', onTap: () => Navigator.pop(sheet, 'done')),
            SettingRow(icon: Icons.block_rounded, tone: GlassTone.danger, title: 'إلغاء العلاج',
                subtitle: 'المريض لن يكمله؛ ما سُجّل من مراجعات يبقى', onTap: () => Navigator.pop(sheet, 'declined')),
          ]))));
    if (pick == null || !mounted) return;
    switch (pick) {
      case 'more':
        await change(item.copyWith(plannedVisits: item.plannedVisits + 1), 'أُضيفت مراجعة.');
      case 'fewer':
        await change(item.copyWith(plannedVisits: item.plannedVisits - 1), 'أُنقصت مراجعة.');
      case 'edit':
        await edit(item, count);
      case 'done':
        await change(item.copyWith(status: PlanStatus.done), 'انتهى العلاج.');
      case 'declined':
        await change(item.copyWith(status: PlanStatus.declined), 'أُلغي العلاج.');
    }
  }

  Widget row(PlanItem item, int count) {
    final g = context.glass;
    final estimate = item.estimate;
    final over = item.visitsDone >= item.plannedVisits;
    final sessions = over ? 'تمّت ${item.visitsDone} من ${item.plannedVisits} مراجعات'
        : 'المراجعة ${item.visitsDone + 1} من ${item.plannedVisits}';
    final money = estimate == null ? null : item.restCents == 0
        ? 'الكلفة ${formatMoney(estimate.amount, estimate.currency)} · سُجّلت كاملة'
        : 'الكلفة ${formatMoney(estimate.amount, estimate.currency)} · '
            'الباقي ${formatMoney(fromCents(item.restCents), estimate.currency)}';
    return Padding(padding: const EdgeInsets.only(top: 10), child: Container(
      decoration: floating(g, radius: 20, color: g.brandSoft),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 4, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(planTitle(item), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: g.ink, fontSize: 16.5, fontWeight: FontWeight.w700, height: 1.35))),
          if (canWrite) IconButton(tooltip: 'خيارات العلاج', icon: const Icon(Icons.more_horiz_rounded),
              onPressed: busy ? null : () => more(item, count)),
        ]),
        Padding(padding: const EdgeInsetsDirectional.only(end: 10), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // One dot per planned session; the done ones are filled.
            Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (var index = 0; index < item.plannedVisits && index < 12; index++) Container(
                width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle,
                    color: index < item.visitsDone ? g.brand : null,
                    border: Border.all(color: g.brand, width: 1.5))),
              Padding(padding: const EdgeInsetsDirectional.only(start: 4),
                  child: Text(sessions, style: TextStyle(color: g.ink2, fontSize: 14))),
            ]),
            if (money != null) Padding(padding: const EdgeInsets.only(top: 4),
                child: Text(money, style: TextStyle(color: g.ink2, fontSize: 14))),
            // Every planned session is done and nothing is left to charge: the next step is to close it.
            if (canWrite && over && item.restCents == 0) ...[
              Padding(padding: const EdgeInsets.only(top: 10), child: PillButton('انتهى العلاج',
                  icon: Icons.task_alt_rounded, filled: true, height: 46,
                  onTap: busy ? null : () => change(item.copyWith(status: PlanStatus.done), 'انتهى العلاج.'))),
              Align(alignment: AlignmentDirectional.centerStart, child: TextButton(
                  onPressed: busy ? null : () => session(item), child: const Text('مراجعة أخرى'))),
            ] else if (canWrite) Padding(padding: const EdgeInsets.only(top: 10), child: PillButton(
                item.nextShare == null ? 'تسجيل مراجعة'
                    : 'تسجيل مراجعة · ${formatMoney(item.nextShare!.amount, item.nextShare!.currency)}',
                icon: Icons.medical_services_rounded, filled: true, height: 46,
                onTap: busy ? null : () => session(item))),
          ])),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Container(
      decoration: floating(g), padding: const EdgeInsets.all(14),
      child: FutureBuilder<List<PlanItem>>(future: plan, builder: (context, snapshot) {
        final title = Row(children: [
          const IconBubble(Icons.fact_check_rounded, size: 32),
          const SizedBox(width: 10),
          Expanded(child: Text('خطة العلاج',
              style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700))),
        ]);
        if (snapshot.connectionState != ConnectionState.done) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [title,
            const Padding(padding: EdgeInsets.all(12), child: Center(child: SizedBox(width: 24, height: 24,
                child: CircularProgressIndicator(strokeWidth: 2))))]);
        }
        if (snapshot.hasError) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title,
            const SizedBox(height: 8),
            const Text('تعذّر تحميل خطة العلاج.'),
            TextButton(onPressed: refresh, child: const Text('إعادة المحاولة'))]);
        }
        final all = snapshot.data!;
        final open = [for (final item in all) if (item.status.open) item];
        final closed = all.length - open.length;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          title,
          if (open.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(
              canWrite ? 'لا علاج جارٍ. لعلاج يحتاج أكثر من مراجعة، أضِفه هنا بكلفته وعدد مراجعاته.'
                  : 'لا علاج جارٍ.', style: TextStyle(color: g.ink2, fontSize: 14.5, height: 1.5))),
          for (final item in open) row(item, all.length),
          if (closed > 0) Padding(padding: const EdgeInsets.only(top: 8),
              child: Text('علاجات منتهية أو ملغاة: $closed', style: TextStyle(color: g.ink2, fontSize: 13.5))),
          if (canWrite) Padding(padding: const EdgeInsets.only(top: 12), child: PillButton('علاج جديد',
              icon: Icons.add_rounded, height: 46, onTap: busy ? null : () => edit(null, all.length))),
        ]);
      }),
    );
  }
}

/// Opens the form of a new treatment, or of [item] to change it. Returns what was saved.
Future<PlanItem?> openPlanForm(BuildContext context, ClinicStore store, Patient patient,
    {PlanItem? item, int sortOrder = 0}) =>
    open<PlanItem>(context, PlanForm(store: store, patient: patient, item: item, sortOrder: sortOrder));

class PlanForm extends StatefulWidget {
  const PlanForm({super.key, required this.store, required this.patient, this.item, this.sortOrder = 0});

  final ClinicStore store;
  final Patient patient;
  final PlanItem? item;

  /// Where a new treatment goes in the plan: after the ones already there.
  final int sortOrder;

  @override
  State<PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<PlanForm> {
  late final description = TextEditingController(text: widget.item?.description ?? '');
  late final cost = TextEditingController(text: _plain(widget.item?.estimate?.amount));
  late Currency currency = widget.item?.estimate?.currency ?? lastCurrency;
  late String? tooth = widget.item?.tooth;
  late String? procedure = widget.item?.procedure;
  late int visits = widget.item?.plannedVisits ?? 2;
  late final String id = widget.item?.id ?? const Uuid().v4();
  bool saving = false;
  String? error;

  bool get canPrice => widget.store.can('FINANCE_WRITE');

  /// The procedures the clinic added before (D99).
  List<String> added = const [];

  @override
  void initState() {
    super.initState();
    loadAdded();
  }

  Future<void> loadAdded() async {
    try {
      final list = await widget.store.clinicList(ListKind.procedure);
      if (mounted) setState(() => added = list);
    } on Exception {
      // The built-in procedures work without them.
    }
  }

  List<String> get names => [for (final choice in VisitProcedure.values) choice.label, ...added];

  /// What is typed narrows the chips; a whole name, or nothing that matches, shows them all again.
  List<String> get matching {
    final key = foldName(description.text);
    if (key.isEmpty || names.any((name) => foldName(name) == key)) return names;
    final found = [for (final name in names) if (foldName(name).contains(key)) name];
    return found.isEmpty ? names : found;
  }

  bool get isNew {
    final key = foldName(description.text);
    return key.isNotEmpty && !names.any((name) => foldName(name) == key);
  }

  Future<void> addProcedure() async {
    try {
      final list = await widget.store.addToClinicList(ListKind.procedure, description.text.trim());
      if (mounted) setState(() => added = list);
    } on Exception {
      if (mounted) setState(() => error = context.strings.listAddFailed);
    }
  }

  /// The fewest sessions the treatment may have: the ones already done, and at least one.
  int get least => (widget.item?.visitsDone ?? 0) < 1 ? 1 : widget.item!.visitsDone;

  /// «100.00» as «100», so the field shows what the doctor typed.
  static String _plain(String? amount) =>
      amount == null ? '' : amount.endsWith('.00') ? amount.substring(0, amount.length - 3) : amount;

  @override
  void dispose() { description.dispose(); cost.dispose(); super.dispose(); }

  Future<void> chooseTooth() async {
    final choice = await pickTooth(context, current: tooth);
    if (choice != null && mounted) setState(() => tooth = choice.code);
  }

  /// What each session would cost, for the line under the number of sessions.
  String? get share {
    final amount = parseAmount(cost.text);
    if (amount == null) return null;
    final done = widget.item?.visitsDone ?? 0;
    final rest = toCents(amount) - toCents(widget.item?.charged?.amount ?? '0.00');
    final left = visits - done;
    if (rest <= 0 || left < 1) return null;
    final unit = currency == Currency.syp ? 100 : 1;
    final each = (rest / left / unit).round() * unit;
    return formatMoney(fromCents(each <= 0 || each > rest ? rest : each), currency);
  }

  Future<void> save() async {
    if (saving) return;
    final text = description.text.trim();
    if (text.isEmpty) {
      setState(() => error = 'اكتب ما هو العلاج، أو اختر إجراءً.');
      return;
    }
    final amount = cost.text.trim().isEmpty ? null : parseAmount(cost.text);
    if (cost.text.trim().isNotEmpty && amount == null) {
      setState(() => error = 'الكلفة: اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.');
      return;
    }
    final old = widget.item;
    // Without the right to price, the cost goes back exactly as it was read.
    final estimate = !canPrice ? old?.estimate : amount == null ? null : Money(amount, currency);
    final item = PlanItem(id: id, description: text, tooth: tooth, procedure: procedure,
        status: old?.status ?? PlanStatus.accepted, estimate: estimate, note: old?.note,
        sortOrder: old?.sortOrder ?? widget.sortOrder, visitId: old?.visitId, version: old?.version ?? 0,
        plannedVisits: visits);
    setState(() { saving = true; error = null; });
    try {
      final saved = await widget.store.savePlanItem(widget.patient.id, item);
      if (amount != null) lastCurrency = currency;
      if (mounted) Navigator.pop(context, saved);
    } on Exception catch (failure) {
      if (!mounted) return;
      setState(() {
        saving = false;
        error = failure is ApiFailure ? failure.message : 'تعذّر حفظ العلاج. حاول مجددًا.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    Widget card(List<Widget> children) => Container(
      decoration: floating(g), padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    Widget heading(String text) => Semantics(header: true, child: Text(text,
        style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700)));
    final each = share;
    return Scaffold(
      backgroundColor: g.background,
      bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : SaveBar(
          label: 'حفظ العلاج', busy: saving, error: error, onSave: save),
      body: HeaderPage(
        maxWidth: 640,
        header: HeaderBar(title: widget.item == null ? 'علاج جديد' : 'تعديل العلاج', subtitle: widget.patient.name,
            leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: 'رجوع',
                onTap: () => Navigator.maybePop(context))),
        children: [
          card([
            heading('العلاج'),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(controller: description, enabled: !saving, maxLength: 120,
                  decoration: const InputDecoration(labelText: 'وصف العلاج', counterText: '',
                      prefixIcon: Icon(Icons.search_rounded)),
                  onChanged: (_) => setState(() => error = null))),
              if (isNew) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(icon: const Icon(Icons.add_rounded, size: 18), label: Text(context.strings.addShort),
                    onPressed: saving ? null : addProcedure),
              ],
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final name in matching) ChoiceChip(
                  label: Text(name, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
                  showCheckmark: false,
                  selected: description.text.trim() == name,
                  onSelected: saving ? null : (_) => setState(() {
                    procedure = VisitProcedure.values.where((choice) => choice.label == name).firstOrNull?.wire;
                    description.text = name; error = null;
                  })),
            ]),
            const SizedBox(height: 12),
            Align(alignment: AlignmentDirectional.centerStart, child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(side: BorderSide(color: g.brand, width: 1.5),
                    padding: const EdgeInsets.symmetric(horizontal: 14)),
                icon: Icon(tooth == null ? Icons.add_rounded : Icons.edit_rounded, size: 18),
                label: Text(tooth == null ? 'اختيار السن (اختياري)' : 'السن $tooth'),
                onPressed: saving ? null : chooseTooth)),
          ]),
          const SizedBox(height: 12),
          card([
            heading('الكلفة والمراجعات'),
            if (canPrice) ...[
              const SizedBox(height: 12),
              TextField(controller: cost, enabled: !saving, textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() => error = null),
                  decoration: InputDecoration(labelText: 'كلفة العلاج كاملًا', suffixText: currency.symbol)),
              const SizedBox(height: 10),
              CurrencyChoice(value: currency, enabled: !saving, onChanged: (value) => setState(() => currency = value)),
            ],
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: Text('عدد المراجعات', style: TextStyle(color: g.ink, fontSize: 16))),
              IconButton.filledTonal(tooltip: 'مراجعة أقل', icon: const Icon(Icons.remove_rounded),
                  onPressed: saving || visits <= least ? null : () => setState(() => visits--)),
              SizedBox(width: 48, child: Text('$visits', textAlign: TextAlign.center,
                  style: TextStyle(color: g.ink, fontSize: 22, fontWeight: FontWeight.w700))),
              IconButton.filledTonal(tooltip: 'مراجعة أكثر', icon: const Icon(Icons.add_rounded),
                  onPressed: saving || visits >= maxPlanVisits ? null : () => setState(() => visits++)),
            ]),
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(
                each == null ? 'العدد تقديري: تزيده أو تنقصه في أي وقت أثناء العلاج.'
                    : 'حصة كل مراجعة قادمة: $each. العدد تقديري وتغيّره في أي وقت.',
                style: TextStyle(color: g.ink2, fontSize: 14, height: 1.5))),
          ]),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
