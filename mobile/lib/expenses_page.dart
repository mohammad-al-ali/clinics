import 'dart:async' show AsyncError, FutureRecord2, ParallelWaitError;

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'clinic.dart';
import 'codes.dart';
import 'expenses.dart';
import 'finance.dart' show CurrencyChoice, lastCurrency;
import 'floating.dart';
import 'kit.dart';
import 'main.dart' show clinicDataRevision, clinicNow;
import 'money.dart';
import 'notices.dart';
import 'patients/profile.dart';
import 'pickers.dart';
import 'statistics.dart' show StatsPeriod;
import 'theme.dart';
import 'ui.dart';

// Income and expenses (D107), after the approved mockups: the period's totals, the two lists, the form, one
// expense with its correction, and the clinic's categories.

String _problem(Object failure, String fallback) => failure is ApiFailure ? failure.message : fallback;

/// The icon of a built-in category; the clinic's own share one.
IconData _iconOf(String category) => switch (foldArabic(category)) {
  // i18n-ignore-start: folded names of the server's categories
  'ايجار' => Icons.home_work_rounded,
  'رواتب' => Icons.badge_rounded,
  'مواد طبيه' => Icons.inventory_2_rounded,
  'مخبر الاسنان' => Icons.science_rounded,
  'كهرباء وماء وانترنت' => Icons.bolt_rounded,
  'صيانه واجهزه' => Icons.build_rounded,
  'اخري' => Icons.more_horiz_rounded,
  // i18n-ignore-end
  _ => Icons.sell_rounded,
};

/// «اليوم», or the weekday with the day and month, and the year when it is not this one.
String _shortDay(BuildContext context, DateTime day, DateTime today) {
  if (DateUtils.isSameDay(day, today)) return context.strings.today;
  final full = fullDate(day);
  return day.year == today.year ? full.substring(0, full.length - 5) : full;
}

/// An amount with its sign, left to right.
class _Amount extends StatelessWidget {
  const _Amount(this.text, {required this.color, this.size = 16, this.struck = false});

  final String text;
  final Color color;
  final double size;
  final bool struck;

  @override
  Widget build(BuildContext context) {
    final amount = Text(text, textDirection: TextDirection.ltr, maxLines: 1,
        style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w700));
    if (!struck) return amount;
    // Drawn here: the app's font shows no line of its own for a struck text.
    return Stack(alignment: Alignment.center, children: [
      amount,
      Positioned(left: 0, right: 0, child: Container(height: 1.5, color: color)),
    ]);
  }
}

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key, required this.store});

  final ClinicStore store;

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  StatsPeriod period = StatsPeriod.thisMonth;
  late DateTime today = DateUtils.dateOnly(clinicNow(widget.store));
  late (DateTime, DateTime) days = period.range(today)!;

  /// The income list is shown instead of the expenses.
  bool income = false;

  ExpenseSummary? summary;

  /// [Expense]s, or [ReceivedPayment]s on the income side.
  List<Object>? rows;
  Object? failure;
  bool more = false, loadingMore = false;

  /// The last load wins: an answer for a period or a side left since is dropped.
  int _ticket = 0;

  bool get _seesIncome => widget.store.can('FINANCE_READ');
  bool get _seesPayments => _seesIncome && widget.store.can('PATIENTS_READ');
  bool get _writes => widget.store.can('EXPENSES_WRITE');

  @override
  void initState() {
    super.initState();
    clinicDataRevision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    clinicDataRevision.removeListener(_load);
    super.dispose();
  }

  Future<List<Object>> _page(int page) async => income
      ? await widget.store.receivedPayments(days.$1, days.$2, page: page)
      : await widget.store.expenses(days.$1, days.$2, page: page);

  /// Loads the totals and the first page. What is on the screen stays until the answer comes, unless it was cleared.
  Future<void> _load() async {
    final ticket = ++_ticket;
    if (mounted) setState(() { failure = null; loadingMore = false; });
    try {
      final (totals, first) = await (
        Future.sync(() => widget.store.expenseSummary(days.$1, days.$2)), _page(0)).wait;
      if (!mounted || ticket != _ticket) return;
      setState(() { summary = totals; rows = first; more = first.length == ClinicStore.listPage; });
    } on ParallelWaitError catch (error) {
      if (!mounted || ticket != _ticket) return;
      final (first, second) = error.errors as (AsyncError?, AsyncError?);
      setState(() { failure = (first ?? second)!.error; rows = null; summary = null; });
    }
  }

  Future<void> _loadMore() async {
    if (loadingMore) return;
    final ticket = _ticket, shown = rows!;
    final messenger = Notices.of(context), failed = context.strings.expensesLoadFailed;
    setState(() => loadingMore = true);
    try {
      final next = await _page(shown.length ~/ ClinicStore.listPage);
      if (!mounted || ticket != _ticket) return;
      setState(() { rows = [...shown, ...next]; more = next.length == ClinicStore.listPage; loadingMore = false; });
    } on Exception catch (error) {
      if (!mounted || ticket != _ticket) return;
      setState(() => loadingMore = false);
      messenger.showSnackBar(SnackBar(content: Text(_problem(error, failed))));
    }
  }

  void _show(StatsPeriod value, (DateTime, DateTime) range) {
    setState(() { period = value; days = range; rows = null; summary = null; });
    _load();
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: today,
        initialDateRange: DateTimeRange(start: days.$1, end: days.$2));
    if (picked == null || !mounted) return;
    if (DateTime.utc(picked.end.year, picked.end.month, picked.end.day)
        .difference(DateTime.utc(picked.start.year, picked.start.month, picked.start.day)).inDays >= 366) {
      Notices.of(context).showSnackBar(SnackBar(content: Text(context.strings.expensesMaxRange)));
      return;
    }
    _show(StatsPeriod.custom, (picked.start, picked.end));
  }

  void _side(bool value) {
    if (value == income) return;
    setState(() { income = value; rows = null; });
    _load();
  }

  Future<void> _openPatient(ReceivedPayment row) async {
    final messenger = Notices.of(context), failed = context.strings.expensesLoadFailed;
    try {
      final patient = await widget.store.getPatient(row.patientId);
      if (mounted) await open<void>(context, PatientPage(patient: patient, store: widget.store));
    } on Exception catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(_problem(error, failed))));
    }
  }

  Widget _add() => PillButton(context.strings.expensesAdd, filled: true, icon: Icons.add_rounded,
      onTap: () => openExpenseForm(context, widget.store));

  Widget _periods(bool wide) => SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
    for (final (index, value) in StatsPeriod.values
        .where((value) => wide || value != StatsPeriod.custom || period == value).indexed) ...[
      if (index > 0) const SizedBox(width: 6),
      _Pill(label: value.label, selected: period == value, onTap: () {
        final range = value.range(today);
        range == null ? _pickRange() : _show(value, range);
      }),
    ],
  ]));

  Widget _row(Object row) => switch (row) {
    final Expense expense => _ExpenseRow(expense: expense, today: today,
        onTap: () => open<void>(context, ExpensePage(store: widget.store, expense: expense))),
    final ReceivedPayment payment => _PaymentRow(payment: payment, today: today, onTap: () => _openPatient(payment)),
    _ => const SizedBox.shrink(),
  };

  List<Widget> _list() {
    final strings = context.strings;
    final shown = rows;
    return [
      if (_seesPayments) Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(children: [
        Expanded(child: ChoicePill(label: strings.expensesTab, selected: !income, height: 46, onTap: () => _side(false))),
        const SizedBox(width: 10),
        Expanded(child: ChoicePill(label: strings.incomeTab, selected: income, height: 46, onTap: () => _side(true))),
      ])),
      if (income) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(strings.incomeAuto)),
      if (shown == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
      else if (shown.isEmpty) StateCard(icon: Icons.receipt_long_rounded,
          title: income ? strings.incomeNone : strings.expensesNone)
      else ...[
        for (final row in shown) Padding(padding: const EdgeInsets.only(bottom: 8), child: _row(row)),
        if (more) TextButton(onPressed: loadingMore ? null : _loadMore, child: Text(strings.expensesMore)),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final phone = windowClass(MediaQuery.sizeOf(context).width) == WindowClass.compact;
    final totals = summary;
    return Scaffold(
      backgroundColor: g.background,
      bottomNavigationBar: !phone || !_writes ? null : SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: _add())),
      body: HeaderPage(
        maxWidth: 1080,
        header: HeaderBar(
          title: _seesIncome ? strings.expensesTitle : strings.expensesOnlyTitle,
          subtitle: days.$1 == days.$2 ? fullDate(days.$1) : '${longDate(days.$1)} – ${longDate(days.$2)}',
          leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
              onTap: () => Navigator.maybePop(context)),
          actions: [HeaderButton(icon: Icons.date_range_rounded, tooltip: strings.expensesOther, onTap: _pickRange)],
        ),
        children: [
          Row(children: [
            Expanded(child: _periods(!phone)),
            if (!phone && _writes) ...[const SizedBox(width: 16), SizedBox(width: 210, child: _add())],
          ]),
          const SizedBox(height: 12),
          if (failure case final error?) StateCard(icon: Icons.error_outline_rounded, tone: GlassTone.danger,
              title: _problem(error, strings.expensesLoadFailed), action: strings.retry, onAction: _load)
          else ...[
            if (totals != null) LayoutBuilder(builder: (context, box) {
              final cards = [for (final currency in Currency.values) _SummaryCard(summary: totals, currency: currency)];
              return box.maxWidth < 560
                  ? Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [cards[0], const SizedBox(height: 10), cards[1]])
                  : Row(children: [Expanded(child: cards[0]), const SizedBox(width: 16), Expanded(child: cards[1])]);
            }),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, box) {
              final list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _list());
              if (box.maxWidth < 820 || totals == null || totals.categories.isEmpty) return list;
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 5, child: list),
                const SizedBox(width: 16),
                Expanded(flex: 4, child: _ByCategory(summary: totals)),
              ]);
            }),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Pressable(radius: 22, selected: selected, onTap: onTap, child: Container(
      constraints: const BoxConstraints(minHeight: 44), alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: floating(g, radius: 22, selected: selected, color: selected ? g.brandSoft : null),
      child: Text(label, style: TextStyle(color: selected ? g.brandStrong : g.ink2, fontSize: 14,
          fontWeight: FontWeight.w700)),
    ));
  }
}

/// One currency of the period: what is left, what came in, and what was spent; only the last without the income.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary, required this.currency});

  final ExpenseSummary summary;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final spent = formatMoney(summary.expenses[currency]!, currency);
    final income = summary.income?[currency], net = summary.net?[currency];
    final whole = net == null;
    Widget part(String label, String value, GlassTone tone) => Expanded(child: Semantics(
      label: '$label: $value', excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: g.tone(tone).background, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: g.tone(tone).foreground, fontSize: 14, fontWeight: FontWeight.w500)),
          FittedBox(fit: BoxFit.scaleDown, child: _Amount(value, color: g.tone(tone).foreground, size: 17)),
        ]),
      ),
    ));
    final title = '${whole ? strings.expensesTab : strings.expensesNet} · ${currency.label}';
    final main = whole ? spent : formatMoney(net, currency);
    return Container(
      decoration: floating(g, radius: 22), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // The amount goes below its title where the two do not fit side by side, as with large text.
        Semantics(label: '$title: $main', excludeSemantics: true, child: Wrap(spacing: 10,
            alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(title, style: TextStyle(color: g.ink2, fontSize: 15, fontWeight: FontWeight.w700)),
          FittedBox(fit: BoxFit.scaleDown, child: _Amount(main, size: 24,
              color: !whole && toCents(net) < 0 ? g.tone(GlassTone.danger).foreground : g.ink)),
        ])),
        if (!whole) ...[
          const SizedBox(height: 10),
          Row(children: [
            part(strings.incomeTab, formatMoney(income!, currency), GlassTone.ok),
            const SizedBox(width: 10),
            part(strings.expensesTab, spent, GlassTone.warn),
          ]),
        ],
      ]),
    );
  }
}

/// «أين ذهب المال؟»: the period's expenses by category, one column per currency.
class _ByCategory extends StatelessWidget {
  const _ByCategory({required this.summary});

  final ExpenseSummary summary;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final sum = g.tone(GlassTone.warn);
    Widget cell(String text, {bool number = false, Color? color, FontWeight weight = FontWeight.w700}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Align(alignment: number ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, textDirection: number ? TextDirection.ltr : null,
              style: TextStyle(color: color ?? g.ink, fontSize: 15.5, fontWeight: weight)))),
    );
    // The column names the currency, so the amounts do not repeat it.
    String bare(Map<Currency, String> totals, Currency currency) {
      final amount = totals[currency]!;
      return toCents(amount) == 0 ? '—' : formatMoney(amount, currency).replaceAll(currency.symbol, '').trim();
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(strings.expensesWhere),
      Container(
        clipBehavior: Clip.antiAlias, decoration: floating(g, radius: 22),
        child: Table(
          columnWidths: const {0: FlexColumnWidth(5), 1: FlexColumnWidth(4), 2: FlexColumnWidth(3)},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder(horizontalInside: BorderSide(color: g.stroke)),
          children: [
            TableRow(decoration: BoxDecoration(color: g.brandSoft), children: [
              cell(strings.expensesCategory, color: g.ink2),
              for (final currency in Currency.values) cell(currency.symbol, number: true, color: g.ink2),
            ]),
            for (final row in summary.categories) TableRow(children: [
              cell(row.name, weight: FontWeight.w500),
              for (final currency in Currency.values) cell(bare(row.totals, currency), number: true),
            ]),
            TableRow(decoration: BoxDecoration(color: sum.background), children: [
              cell(strings.expensesSum, color: sum.foreground),
              for (final currency in Currency.values)
                cell(bare(summary.expenses, currency), number: true, color: sum.foreground),
            ]),
          ],
        ),
      ),
      Padding(padding: const EdgeInsetsDirectional.only(start: 6, top: 8),
          child: Text(strings.expensesPerCurrency, style: TextStyle(color: g.ink2, fontSize: 14))),
    ]);
  }
}

/// The frame of a row in either list.
class _MoneyRow extends StatelessWidget {
  const _MoneyRow({required this.icon, required this.tone, required this.title, required this.below,
    required this.amount, required this.onTap, this.faded = false});

  final IconData icon;
  final GlassTone tone;
  final String title;
  final Widget below;
  final Widget amount;
  final VoidCallback onTap;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Pressable(radius: 22, onTap: onTap, child: Container(
      decoration: floating(g, radius: 22), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(children: [
        IconBubble(icon, tone: tone, size: 40),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: faded ? g.ink2 : g.ink, fontSize: 16, fontWeight: FontWeight.w700)),
          below,
        ])),
        const SizedBox(width: 10),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 170),
            child: FittedBox(fit: BoxFit.scaleDown, child: amount)),
      ]),
    ));
  }
}

Widget _line(BuildContext context, String text) => Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
    style: TextStyle(color: context.glass.ink2, fontSize: 14));

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.expense, required this.today, required this.onTap});

  final Expense expense;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final amount = formatMoney(expense.amount, expense.currency);
    return _MoneyRow(
      icon: _iconOf(expense.category), tone: expense.cancelled ? GlassTone.neutral : GlassTone.warn,
      title: expense.category, faded: expense.cancelled, onTap: onTap,
      below: expense.cancelled ? Tag(context.strings.expenseVoid, tone: GlassTone.danger)
          : _line(context, [_shortDay(context, expense.date, today), ?expense.note].join(' · ')),
      amount: _Amount(expense.cancelled ? amount : '− $amount', struck: expense.cancelled,
          color: expense.cancelled ? g.ink2 : g.tone(GlassTone.warn).foreground),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.payment, required this.today, required this.onTap});

  final ReceivedPayment payment;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final tone = payment.adds ? GlassTone.ok : GlassTone.warn;
    final kind = payment.refund ? strings.incomeRefund : strings.payment;
    return _MoneyRow(
      icon: payment.adds ? Icons.payments_rounded : Icons.undo_rounded, tone: tone, title: payment.patientName,
      onTap: onTap,
      below: _line(context, [
        _shortDay(context, payment.date, today),
        if (payment.reversal) strings.incomeReversal(kind)
        else if (payment.refund) kind
        else ?payment.method?.label,
        if (payment.reversed) strings.incomeReversed,
      ].join(' · ')),
      amount: _Amount('${payment.adds ? '+' : '−'} ${formatMoney(payment.amount, payment.currency)}',
          color: context.glass.tone(tone).foreground),
    );
  }
}

/// One expense: what it was, who recorded it, and the ways to put a mistake right.
class ExpensePage extends StatefulWidget {
  const ExpensePage({super.key, required this.store, required this.expense});

  final ClinicStore store;
  final Expense expense;

  @override
  State<ExpensePage> createState() => _ExpensePageState();
}

class _ExpensePageState extends State<ExpensePage> {
  bool busy = false;

  Future<void> _correct() async {
    final saved = await openExpenseForm(context, widget.store, correcting: widget.expense);
    if (saved != null && mounted) Navigator.pop(context);
  }

  Future<void> _cancel() async {
    final strings = context.strings;
    final messenger = Notices.of(context);
    final sure = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(strings.expenseCancelTitle),
      content: Text(strings.expenseCancelText),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: Text(strings.back)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(strings.expenseCancelAction)),
      ],
    ));
    if (sure != true || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.store.cancelExpense(widget.expense.id);
      clinicDataRevision.value++;
      messenger.showSnackBar(SnackBar(content: Text(strings.expenseCancelled)));
      if (mounted) Navigator.pop(context);
    } on Exception catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(_problem(error, strings.moneySaveFailed))));
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final expense = widget.expense;
    final amount = formatMoney(expense.amount, expense.currency);
    Widget fact(String label, String value) => Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: g.stroke))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: g.ink2, fontSize: 16)),
        const SizedBox(width: 16),
        Expanded(child: Text(value, textAlign: TextAlign.end,
            style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700))),
      ]),
    );
    return Scaffold(
      backgroundColor: g.background,
      body: HeaderPage(
        maxWidth: 560,
        header: HeaderBar(title: strings.expenseDetails, subtitle: widget.store.me.clinicName,
            leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
                onTap: () => Navigator.maybePop(context))),
        children: [
          Container(
            decoration: floating(g, radius: 22), padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                IconBubble(_iconOf(expense.category), tone: expense.cancelled ? GlassTone.neutral : GlassTone.warn,
                    size: 40),
                const SizedBox(width: 12),
                Expanded(child: Text(expense.category,
                    style: TextStyle(color: g.ink, fontSize: 18, fontWeight: FontWeight.w700))),
                const SizedBox(width: 10),
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: _Amount(amount, size: 22,
                    struck: expense.cancelled, color: expense.cancelled ? g.ink2 : g.ink))),
              ]),
              if (expense.cancelled) Align(alignment: AlignmentDirectional.centerStart, child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Tag(strings.expenseVoid, tone: GlassTone.danger))),
              const SizedBox(height: 6),
              fact(strings.expenseDate, fullDate(expense.date)),
              if (expense.note case final note?) fact(strings.expenseNote, note),
              const SizedBox(height: 8),
              Text(strings.expenseBy(expense.recordedBy,
                  '${longDate(expense.createdAt)} ${displayTime(context, expense.createdAt)}'),
                  style: TextStyle(color: g.ink2, fontSize: 14)),
              if (expense.correctsId != null) Text(strings.expenseReplaces,
                  style: TextStyle(color: g.ink2, fontSize: 14)),
            ]),
          ),
          if (!expense.cancelled && widget.store.can('EXPENSES_WRITE')) ...[
            const SizedBox(height: 12),
            PillButton(strings.expenseFixAction, filled: true, icon: Icons.edit_rounded, onTap: busy ? null : _correct),
            const SizedBox(height: 12),
            Opacity(opacity: busy ? 0.4 : 1, child: Pressable(radius: 27, onTap: busy ? null : _cancel, child: Container(
              height: 54, decoration: floating(g, radius: 27),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.close_rounded, color: g.danger),
                const SizedBox(width: 8),
                Text(strings.expenseCancelAction,
                    style: TextStyle(color: g.danger, fontSize: 17, fontWeight: FontWeight.w700)),
              ]),
            ))),
            const SizedBox(height: 12),
            Notice(strings.expenseExplain),
          ],
        ],
      ),
    );
  }
}

/// Opens the form for a new expense, or for the one that replaces [correcting]: a dialog on wide windows, a page on
/// phones.
Future<Expense?> openExpenseForm(BuildContext context, ClinicStore store, {Expense? correcting}) async {
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  final messenger = Notices.of(context), strings = context.strings;
  final page = ExpenseFormPage(store: store, correcting: correcting, inDialog: wide);
  final saved = wide
      ? await showDialog<Expense>(context: context, barrierDismissible: false, builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias, insetPadding: const EdgeInsets.all(24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520, maxHeight: 760), child: page)))
      : await open<Expense>(context, page);
  if (saved == null) return null;
  clinicDataRevision.value++;
  messenger.showSnackBar(SnackBar(content: Text(correcting == null ? strings.expenseSaved : strings.expenseFixed)));
  return saved;
}

class ExpenseFormPage extends StatefulWidget {
  const ExpenseFormPage({super.key, required this.store, this.correcting, this.inDialog = false});

  final ClinicStore store;
  final Expense? correcting;
  final bool inDialog;

  @override
  State<ExpenseFormPage> createState() => _ExpenseFormPageState();
}

class _ExpenseFormPageState extends State<ExpenseFormPage> {
  late final amount = TextEditingController(text: switch (widget.correcting?.amount) {
    final text? => text.endsWith('.00') ? text.substring(0, text.length - 3) : text,
    null => '',
  });
  late final note = TextEditingController(text: widget.correcting?.note);
  late final today = DateUtils.dateOnly(clinicNow(widget.store));
  late DateTime day = widget.correcting?.date ?? today;
  late Currency currency = widget.correcting?.currency ?? lastCurrency;
  late String? category = widget.correcting?.category;
  List<ExpenseCategory>? categories;
  Object? categoriesFailure;
  bool saving = false, uncertain = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    setState(() => categoriesFailure = null);
    try {
      final loaded = await widget.store.expenseCategories();
      if (mounted) _offer(loaded);
    } on Exception catch (failure) {
      if (mounted) setState(() => categoriesFailure = failure);
    }
  }

  void _offer(List<ExpenseCategory> loaded) => setState(() {
    categories = loaded;
    // A choice that was removed meanwhile is no longer offered, except the one the corrected expense has.
    if (category != widget.correcting?.category && !loaded.any((each) => each.name == category)) category = null;
  });

  Future<void> _manage() async {
    await open<void>(context, ExpenseCategoriesPage(store: widget.store));
    if (mounted) await _loadCategories();
  }

  Future<void> _newCategory() async {
    final added = await showDialog<(String, List<ExpenseCategory>)>(context: context,
        builder: (_) => _NewCategoryDialog(store: widget.store));
    if (added == null || !mounted) return;
    final key = foldArabic(added.$1);
    _offer(added.$2);
    setState(() {
      category = added.$2.where((each) => foldArabic(each.name) == key).firstOrNull?.name ?? category;
      error = null;
    });
  }

  Future<void> _pickDay() async {
    final picked = await askForDay(context, initial: day, today: today, last: today);
    if (picked != null && mounted) setState(() => day = picked);
  }

  Future<void> _save() async {
    if (saving) return;
    final strings = context.strings;
    final value = parseAmount(amount.text), chosen = category;
    if (value == null || chosen == null) {
      setState(() => error = value == null ? strings.amountInvalid : strings.expenseChooseCategory);
      return;
    }
    setState(() { saving = true; error = null; });
    try {
      final saved = await widget.store.recordExpense(amount: value, currency: currency, category: chosen, date: day,
          note: note.text, corrects: widget.correcting?.id);
      lastCurrency = currency;
      if (mounted) Navigator.pop(context, saved);
    } on Exception catch (failure) {
      if (!mounted) return;
      setState(() {
        saving = false;
        // The same expense is sent again with the same key, so pressing save again cannot count it twice.
        uncertain = failure is ApiFailure && failure.uncertain;
        error = _problem(failure, strings.moneySaveFailed);
      });
    }
  }

  Widget _tile({required String label, required IconData icon, required VoidCallback onTap, bool? selected}) {
    final g = context.glass;
    final on = selected ?? false;
    return Pressable(radius: 16, selected: selected, onTap: saving ? null : onTap, child: Container(
      constraints: const BoxConstraints(minHeight: 50), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: floating(g, radius: 16, selected: on, color: on ? g.brandSoft : null),
      child: Row(children: [
        Icon(icon, size: 20, color: on ? g.brandStrong : g.ink2),
        const SizedBox(width: 8),
        Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(
            color: on ? g.brandStrong : g.ink, fontSize: 15, height: 1.25, fontWeight: FontWeight.w700))),
      ]),
    ));
  }

  Widget _choices() {
    final strings = context.strings;
    final loaded = categories;
    if (categoriesFailure case final failure? when loaded == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Notice(_problem(failure, strings.categoriesFailed), error: true),
        TextButton(onPressed: _loadCategories, child: Text(strings.retry)),
      ]);
    }
    if (loaded == null) {
      return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
    }
    final kept = widget.correcting?.category;
    final names = [
      if (kept != null && !loaded.any((each) => each.name == kept)) kept,
      for (final each in loaded) each.name,
    ];
    final tiles = [
      for (final name in names) _tile(label: name, icon: _iconOf(name), selected: name == category,
          onTap: () => setState(() { category = name; error = null; })),
      _tile(label: strings.expenseNewCategory, icon: Icons.add_rounded, onTap: _newCategory),
    ];
    return Column(children: [
      for (var i = 0; i < tiles.length; i += 2) Padding(
        padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
        child: Row(children: [
          Expanded(child: tiles[i]),
          const SizedBox(width: 8),
          Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox.shrink()),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    Widget card(List<Widget> children) => Container(
      decoration: floating(g), padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    Widget heading(String text) => Semantics(header: true, child: Text(text,
        style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700)));
    return Scaffold(
      backgroundColor: g.background,
      bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : SaveBar(
          label: uncertain ? strings.retry : strings.expenseSave, busy: saving, error: error, onSave: _save),
      body: HeaderPage(
        maxWidth: 560,
        header: HeaderBar(
          title: widget.correcting == null ? strings.expenseNew : strings.expenseFix,
          subtitle: widget.store.me.clinicName,
          leading: HeaderButton(icon: widget.inDialog ? Icons.close_rounded : Icons.arrow_back_rounded,
              tooltip: widget.inDialog ? strings.close : strings.back, onTap: () => Navigator.maybePop(context)),
        ),
        children: [
          card([
            heading(strings.amountLabel),
            const SizedBox(height: 10),
            TextField(
              controller: amount, enabled: !saving, autofocus: widget.correcting == null,
              keyboardType: const TextInputType.numberWithOptions(decimal: true), textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
              decoration: InputDecoration(hintText: '0', suffixText: currency.symbol),
              onChanged: (_) { if (error != null) setState(() => error = null); },
            ),
            const SizedBox(height: 12),
            CurrencyChoice(value: currency, enabled: !saving, onChanged: (value) => setState(() => currency = value)),
          ]),
          const SizedBox(height: 12),
          card([
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              heading(strings.expenseOnWhat),
              TextButton.icon(onPressed: saving ? null : _manage, icon: const Icon(Icons.edit_rounded, size: 18),
                  label: Text(strings.expenseManage)),
            ]),
            const SizedBox(height: 6),
            _choices(),
          ]),
          const SizedBox(height: 12),
          card([
            Pressable(radius: 26, onTap: saving ? null : _pickDay, child: Container(
              height: 52, padding: const EdgeInsets.symmetric(horizontal: 14), decoration: floating(g, radius: 26),
              child: Row(children: [
                Icon(Icons.calendar_today_rounded, size: 20, color: g.brandStrong),
                const SizedBox(width: 8),
                Expanded(child: Text(day == today ? strings.expenseTodayIs(fullDate(day)) : fullDate(day), maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: g.ink, fontSize: 15.5, fontWeight: FontWeight.w700))),
              ]),
            )),
            const SizedBox(height: 12),
            TextField(controller: note, enabled: !saving, maxLength: 200,
                decoration: InputDecoration(labelText: strings.expenseNoteLabel, hintText: strings.expenseNoteHint)),
          ]),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

/// Adds one category from the form, without leaving it.
class _NewCategoryDialog extends StatefulWidget {
  const _NewCategoryDialog({required this.store});

  final ClinicStore store;

  @override
  State<_NewCategoryDialog> createState() => _NewCategoryDialogState();
}

class _NewCategoryDialogState extends State<_NewCategoryDialog> {
  final name = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final text = name.text.trim();
    if (busy || text.isEmpty) return;
    setState(() { busy = true; error = null; });
    try {
      final list = await widget.store.addExpenseCategory(text);
      if (mounted) Navigator.pop(context, (text, list));
    } on Exception catch (failure) {
      if (mounted) setState(() { busy = false; error = _problem(failure, context.strings.moneySaveFailed); });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.strings.expenseNewCategory),
    content: TextField(controller: name, enabled: !busy, autofocus: true, maxLength: 40, onSubmitted: (_) => _add(),
        decoration: InputDecoration(hintText: context.strings.categoriesHint, errorText: error, errorMaxLines: 3)),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.strings.cancel)),
      FilledButton(onPressed: busy ? null : _add, child: Text(context.strings.categoriesAdd)),
    ],
  );
}

/// The clinic's categories: add one, or remove one from the choices. Past expenses keep theirs.
class ExpenseCategoriesPage extends StatefulWidget {
  const ExpenseCategoriesPage({super.key, required this.store});

  final ClinicStore store;

  @override
  State<ExpenseCategoriesPage> createState() => _ExpenseCategoriesPageState();
}

class _ExpenseCategoriesPageState extends State<ExpenseCategoriesPage> {
  final name = TextEditingController();
  List<ExpenseCategory>? categories;
  Object? failure;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => failure = null);
    try {
      final loaded = await widget.store.expenseCategories();
      if (mounted) setState(() => categories = loaded);
    } on Exception catch (error) {
      if (mounted) setState(() => failure = error);
    }
  }

  /// Runs one change at a time; true when it was made.
  Future<bool> _change(Future<List<ExpenseCategory>> Function() change) async {
    if (busy || !mounted) return false;
    final messenger = Notices.of(context), failed = context.strings.moneySaveFailed;
    setState(() => busy = true);
    try {
      final list = await change();
      if (mounted) setState(() { categories = list; busy = false; });
      return true;
    } on Exception catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(_problem(error, failed))));
      if (mounted) setState(() => busy = false);
      return false;
    }
  }

  Future<void> _add() async {
    final text = name.text.trim();
    if (text.isEmpty) return;
    if (await _change(() async => widget.store.addExpenseCategory(text)) && mounted) name.clear();
  }

  Future<void> _remove(ExpenseCategory category) async {
    final messenger = Notices.of(context), strings = context.strings;
    if (!await _change(() async => widget.store.removeExpenseCategory(category.name))) return;
    messenger.showSnackBar(SnackBar(content: Text(strings.categoriesRemoved(category.name)),
        action: SnackBarAction(label: strings.categoriesUndo,
            onPressed: () => _change(() async => widget.store.addExpenseCategory(category.name)))));
  }

  Widget _row(ExpenseCategory category) {
    final g = context.glass;
    final strings = context.strings;
    final own = category.removable && !builtInExpenseCategories.contains(category.name);
    return Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), child: Row(children: [
      IconBubble(_iconOf(category.name), size: 40),
      const SizedBox(width: 12),
      Expanded(child: Text.rich(TextSpan(text: category.name, children: [
        if (own) TextSpan(text: ' · ${strings.categoriesOwn}',
            style: TextStyle(color: g.ink2, fontSize: 13, fontWeight: FontWeight.w500)),
      ]), style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700))),
      if (!category.removable) SizedBox(height: 44, child: Center(widthFactor: 1,
          child: Text(strings.categoriesFixed, style: TextStyle(color: g.ink2, fontSize: 14))))
      else Opacity(opacity: busy ? 0.5 : 1, child: Pressable(radius: 22, onTap: busy ? null : () => _remove(category),
        label: strings.categoriesRemove(category.name),
        child: Container(width: 44, height: 44, alignment: Alignment.center,
            decoration: BoxDecoration(color: g.dangerSoft, shape: BoxShape.circle),
            child: Icon(Icons.delete_outline_rounded, size: 21, color: g.danger)),
      )),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final loaded = categories;
    return Scaffold(
      backgroundColor: g.background,
      body: HeaderPage(
        maxWidth: 560,
        header: HeaderBar(title: strings.categoriesTitle, subtitle: widget.store.me.clinicName,
            leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
                onTap: () => Navigator.maybePop(context))),
        children: [
          Container(
            decoration: floating(g), padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(strings.expenseNewCategory,
                  style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Semantics(label: strings.expenseNewCategory, child: TextField(controller: name,
                    enabled: !busy, maxLength: 40, onSubmitted: (_) => _add(),
                    decoration: InputDecoration(hintText: strings.categoriesHint, counterText: '')))),
                const SizedBox(width: 8),
                SizedBox(width: 124, child: PillButton(strings.categoriesAdd, filled: true, height: 50,
                    icon: Icons.add_rounded, onTap: busy ? null : _add)),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          if (loaded != null) SettingCard(children: [for (final category in loaded) _row(category)])
          else if (failure case final error?) StateCard(icon: Icons.error_outline_rounded, tone: GlassTone.danger,
              title: _problem(error, strings.categoriesFailed), action: strings.retry, onAction: _load)
          else const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          const SizedBox(height: 12),
          Notice(strings.categoriesExplain),
        ],
      ),
    );
  }
}
