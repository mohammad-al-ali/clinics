import 'codes.dart';

// What the clinic spends and what it received (D107). Amounts stay text per currency (D28).

Map<Currency, String> _totals(Object? rows) => {
  for (final currency in Currency.values) currency: '0.00',
  for (final row in rows as List? ?? const [])
    if (Currency.parse((row as Map)['currency']) case final currency?) currency: row['amount'] as String,
};

/// One expense. It is never edited: a mistake is cancelled, or corrected by another that names it in [correctsId].
class Expense {
  const Expense({required this.id, required this.amount, required this.currency, required this.category,
    required this.date, this.note, this.cancelled = false, this.correctsId, required this.recordedBy,
    required this.createdAt});

  factory Expense.fromJson(Map json, DateTime Function(DateTime instant) local) => Expense(
    id: json['id'] as String,
    amount: json['amount'] as String,
    currency: Currency.parse(json['currency']) ?? Currency.syp,
    category: json['category'] as String,
    date: DateTime.parse(json['date'] as String),
    note: json['note'] as String?,
    cancelled: json['cancelled'] == true,
    correctsId: json['correctsId'] as String?,
    recordedBy: json['recordedBy'] as String,
    createdAt: local(DateTime.parse(json['createdAt'] as String)),
  );

  final String id;
  final String amount;
  final Currency currency;

  /// The category's name as it was when recorded.
  final String category;
  final DateTime date;
  final String? note;

  /// It stays in the list and counts in no total.
  final bool cancelled;
  final String? correctsId;
  final String recordedBy;
  final DateTime createdAt;

  Expense cancel() => Expense(id: id, amount: amount, currency: currency, category: category, date: date, note: note,
      cancelled: true, correctsId: correctsId, recordedBy: recordedBy, createdAt: createdAt);
}

/// The totals of a period, per currency.
class ExpenseSummary {
  const ExpenseSummary({required this.expenses, required this.categories, this.income, this.net});

  factory ExpenseSummary.fromJson(Map json) => ExpenseSummary(
    expenses: _totals(json['expenses']),
    categories: [for (final row in json['categories'] as List)
      (name: (row as Map)['category'] as String, totals: _totals(row['totals']))],
    income: json['income'] == null ? null : _totals(json['income']),
    net: json['net'] == null ? null : _totals(json['net']),
  );

  final Map<Currency, String> expenses;
  final List<({String name, Map<Currency, String> totals})> categories;

  /// Null, not zero, for someone who may not see the clinic's income.
  final Map<Currency, String>? income;
  final Map<Currency, String>? net;
}

/// A category to choose from. «أخرى» is the one that cannot be removed.
class ExpenseCategory {
  const ExpenseCategory(this.name, {this.removable = true});

  factory ExpenseCategory.fromJson(Map json) =>
      ExpenseCategory(json['name'] as String, removable: json['removable'] == true);

  final String name;
  final bool removable;
}

/// The categories every clinic starts with, as on the server; «أخرى» comes after the clinic's own.
// i18n-ignore-start: names the server stores and matches, not interface text
const builtInExpenseCategories = ['إيجار', 'رواتب', 'مواد طبية', 'مخبر الأسنان', 'كهرباء وماء وإنترنت', 'صيانة وأجهزة'];
const otherExpenseCategory = 'أخرى';
// i18n-ignore-end

/// Money that changed hands with a patient: a payment or a refund, or the reversal of one.
class ReceivedPayment {
  const ReceivedPayment({required this.id, required this.patientId, required this.patientName, required this.refund,
    required this.amount, required this.currency, required this.date, this.method, this.reversal = false,
    this.reversed = false});

  factory ReceivedPayment.fromJson(Map json) => ReceivedPayment(
    id: json['id'] as String,
    patientId: json['patientId'] as String,
    patientName: json['patientName'] as String,
    refund: json['kind'] == 'REFUND',
    amount: json['amount'] as String,
    currency: Currency.parse(json['currency']) ?? Currency.syp,
    date: DateTime.parse(json['date'] as String),
    method: PaymentMethod.parse(json['method']),
    reversal: json['reversal'] == true,
    reversed: json['reversed'] == true,
  );

  final String id;
  final String patientId;
  final String patientName;
  final bool refund;
  final String amount;
  final Currency currency;
  final DateTime date;
  final PaymentMethod? method;
  final bool reversal;
  final bool reversed;

  /// It adds to the income: a payment, or a refund that was undone.
  bool get adds => refund == reversal;
}
