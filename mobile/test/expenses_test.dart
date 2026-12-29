import 'dart:convert';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/kit.dart';
import 'package:clinics_mobile/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

final day = DateTime(2026, 11, 6, 9, 30);

/// The demo with only some permissions.
class _Role extends DemoClinicStore {
  _Role(super.now, this.keys);
  final Set<String> keys;

  @override
  bool can(String permission) => keys.contains(permission);
}

Future<void> pump(WidgetTester tester, ClinicStore store, {Size size = const Size(390, 1000)}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
  await tester.pumpAndSettle();
}

Future<void> openExpenses(WidgetTester tester, [String title = 'الدخل والمصاريف']) async {
  await tester.tap(find.descendant(of: find.byType(ShellBar), matching: find.text('المزيد')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

/// The amount is the form's first field.
Future<void> typeAmount(WidgetTester tester, String text) => tester.enterText(
    find.descendant(of: find.byType(ExpenseFormPage), matching: find.byType(TextField)).first, text);

Finder total(String label) => find.byWidgetPredicate(
    (widget) => widget is Semantics && widget.properties.label == label);

void main() {
  testWidgets('the doctor records an expense and sees it beside the income, each currency apart', (tester) async {
    final store = DemoClinicStore(day);
    store.recordPayment('1', amount: '50000.00', currency: Currency.syp, date: day);
    await pump(tester, store);
    await openExpenses(tester);
    expect(find.text('لا مصاريف في هذه الفترة'), findsOneWidget);

    await tester.tap(find.text('إضافة مصروف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ المصروف'));
    await tester.pumpAndSettle();
    expect(find.textContaining('اكتب مبلغًا'), findsOneWidget);
    await typeAmount(tester, '٧٥٠٠٠');
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ المصروف'));
    await tester.pumpAndSettle();
    expect(find.text('اختر على ماذا صُرف المبلغ.'), findsOneWidget, reason: 'No category is chosen for the doctor');
    await tapText(tester, 'مواد طبية');
    await tester.tap(find.text('حفظ المصروف'));
    await tester.pumpAndSettle();

    expect(find.byType(ExpenseFormPage), findsNothing);
    expect(find.text('− 75,000 ل.س'), findsOneWidget);
    expect(total('الدخل: 50,000 ل.س'), findsOneWidget);
    expect(total('المصاريف: 75,000 ل.س'), findsOneWidget);
    expect(total('الصافي · ليرة سورية: -25,000 ل.س'), findsOneWidget);
    expect(total(r'الصافي · دولار: 0 $'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoicePill, 'الدخل'));
    await tester.pumpAndSettle();
    expect(find.text('+ 50,000 ل.س'), findsOneWidget);
    expect(find.text('− 75,000 ل.س'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('a correction replaces the amount, and a cancelled expense stays but stops counting', (tester) async {
    final store = DemoClinicStore(day);
    store.recordExpense(amount: '650000.00', currency: Currency.syp, category: 'رواتب', date: day, note: 'السكرتيرة');
    await pump(tester, store);
    await openExpenses(tester);
    await tester.tap(find.text('− 650,000 ل.س'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تصحيح'));
    await tester.pumpAndSettle();
    expect(find.text('650000'), findsOneWidget, reason: 'The form is filled with what was recorded');
    await typeAmount(tester, '65000');
    await tester.tap(find.text('حفظ المصروف'));
    await tester.pumpAndSettle();
    expect(find.text('− 65,000 ل.س'), findsOneWidget);
    expect(find.text('ملغى · لا يُحسب'), findsOneWidget);
    expect(total('المصاريف: 65,000 ل.س'), findsOneWidget);

    await tester.tap(find.text('− 65,000 ل.س'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء المصروف'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'إلغاء المصروف'));
    await tester.pumpAndSettle();
    expect(find.text('ملغى · لا يُحسب'), findsNWidgets(2));
    expect(total('المصاريف: 0 ل.س'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('the doctor adds and removes categories from the form, and can undo', (tester) async {
    final store = DemoClinicStore(day);
    await pump(tester, store);
    await openExpenses(tester);
    await tester.tap(find.text('إضافة مصروف'));
    await tester.pumpAndSettle();
    await tapText(tester, 'إدارة التصنيفات');
    final page = find.byType(ExpenseCategoriesPage);
    Finder inPage(String text) =>
        find.descendant(of: page, matching: find.textContaining(text, findRichText: true));

    await tester.enterText(find.descendant(of: page, matching: find.byType(TextField)), ' ضيافة ');
    await tester.tap(find.descendant(of: page, matching: find.text('إضافة')));
    await tester.pumpAndSettle();
    expect(inPage('ضيافة · أضافته العيادة'), findsOneWidget);
    expect(find.bySemanticsLabel('حذف أخرى'), findsNothing, reason: '«أخرى» always stays');

    await tester.tap(find.bySemanticsLabel('حذف رواتب'));
    await tester.pumpAndSettle();
    expect(store.expenseCategories().map((each) => each.name), isNot(contains('رواتب')));
    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(store.expenseCategories().map((each) => each.name), contains('رواتب'));

    await tester.tap(find.bySemanticsLabel('حذف إيجار'));
    // The notice is at the top, over the back button (D106), until it leaves.
    await tester.pumpAndSettle(const Duration(seconds: 7));
    await tester.tap(find.descendant(of: page, matching: find.byTooltip('رجوع')));
    await tester.pumpAndSettle();
    expect(find.text('ضيافة'), findsOneWidget, reason: 'The form offers the new one at once');
    expect(find.text('إيجار'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('only whom the doctor grants it sees expenses, and the income needs the money key', (tester) async {
    await pump(tester, _Role(day, {'PATIENTS_READ', 'FINANCE_READ', 'STATISTICS_READ'}));
    await tester.tap(find.descendant(of: find.byType(ShellBar), matching: find.text('المزيد')));
    await tester.pumpAndSettle();
    expect(find.text('الأرصدة'), findsOneWidget);
    expect(find.text('الدخل والمصاريف'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    final reader = _Role(day, {'PATIENTS_READ', 'EXPENSES_READ'});
    reader.recordPayment('1', amount: '50000.00', currency: Currency.syp, date: day);
    reader.recordExpense(amount: '30.00', currency: Currency.usd, category: 'إيجار', date: day);
    await pump(tester, reader);
    await openExpenses(tester, 'المصاريف');
    expect(find.text(r'− 30 $'), findsOneWidget);
    expect(find.text('الدخل'), findsNothing);
    expect(find.textContaining('الصافي'), findsNothing);
    expect(find.textContaining('50,000'), findsNothing);
    expect(find.text('إضافة مصروف'), findsNothing);
    await tester.tap(find.text(r'− 30 $'));
    await tester.pumpAndSettle();
    expect(find.text('تصحيح'), findsNothing);
  });

  testWidgets('a wide window shows where the money went', (tester) async {
    final store = DemoClinicStore(day);
    store.recordExpense(amount: '1200.50', currency: Currency.syp, category: 'إيجار', date: day);
    await pump(tester, store, size: const Size(1280, 900));
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الدخل والمصاريف'));
    await tester.pumpAndSettle();
    expect(find.text('أين ذهب المال؟'), findsOneWidget);
    expect(find.text('1,200.50'), findsNWidgets(2), reason: 'The category and the sum');
    expect(tester.takeException(), isNull);
  });

  test('a retry after a lost answer sends the same key, and the income is absent when the server omits it', () async {
    final keys = <String?>[];
    http.Response answer(Object body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status,
        headers: {'content-type': 'application/json'});
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/csrf') return answer({'token': 't', 'headerName': 'X-CSRF-TOKEN'});
      if (request.url.path == '/api/expenses/summary') {
        expect(request.url.queryParameters, {'from': '2026-11-01', 'to': '2026-11-06'});
        return answer({'from': '2026-11-01', 'to': '2026-11-06', 'expenses': [{'currency': 'SYP', 'amount': '5.00'}],
          'categories': []});
      }
      if (request.method == 'DELETE') {
        expect(request.url.queryParameters, {'name': 'مواد & طبية'});
        return answer({'categories': [{'name': 'أخرى', 'removable': false}]});
      }
      expect(request.url.path, '/api/expenses/old/correction');
      expect(jsonDecode(request.body),
          {'amount': '5.00', 'currency': 'SYP', 'category': 'إيجار', 'date': '2026-11-06', 'note': 'ملاحظة'});
      keys.add(request.headers['Idempotency-Key']);
      if (keys.length == 1) throw http.ClientException('lost');
      return answer({'id': 'new', 'amount': '5.00', 'currency': 'SYP', 'category': 'إيجار', 'date': '2026-11-06',
        'cancelled': false, 'correctsId': 'old', 'recordedBy': 'سامر', 'createdAt': '2026-11-06T07:00:00Z'}, 201);
    });
    final api = ClinicApi(client: client, origin: Uri.parse('https://clinic.example.test/'));
    addTearDown(api.close);
    final store = ApiClinicStore(api, {'name': 'عيادة', 'timezone': 'Asia/Damascus'});
    Future<Expense> correct() => store.recordExpense(amount: '5.00', currency: Currency.syp, category: 'إيجار',
        date: day, note: ' ملاحظة ', corrects: 'old');
    await expectLater(correct(), throwsA(isA<ApiFailure>().having((error) => error.uncertain, 'uncertain', isTrue)));
    final saved = await correct();
    expect((saved.correctsId, saved.createdAt.hour), ('old', 10));
    expect(keys, hasLength(2));
    expect(keys[0], isNotNull);
    expect(keys[1], keys[0]);

    final summary = await store.expenseSummary(DateTime(2026, 11), day);
    expect(summary.expenses[Currency.syp], '5.00');
    expect((summary.income, summary.net), (null, null));
    expect((await store.removeExpenseCategory('مواد & طبية')).single.removable, isFalse);
  });
}
