import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/kit.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/patients/plan.dart';
import 'package:clinics_mobile/price_list.dart';
import 'package:clinics_mobile/price_list_page.dart';
import 'package:clinics_mobile/visits.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final day = DateTime(2026, 11, 6, 9, 30);

const usual = PriceList(currency: Currency.usd, items: [PriceItem('حشوة', '25.00'), PriceItem('تاج', '90.00')]);

/// The demo with only some permissions.
class _Role extends DemoClinicStore {
  _Role(super.now, this.keys);
  final Set<String> keys;

  @override
  bool can(String permission) => keys.contains(permission);
}

Future<void> pump(WidgetTester tester, ClinicStore store) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 1600);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> tapTip(WidgetTester tester, String tooltip) async {
  await tester.tap(find.byTooltip(tooltip));
  await tester.pumpAndSettle();
}

/// The button of a procedure, above the rows already added.
Future<void> addProcedure(WidgetTester tester, String name) async {
  await tester.tap(find.descendant(of: find.byType(VisitPage), matching: find.text(name)).first);
  await tester.pumpAndSettle();
}

Future<void> openVisit(WidgetTester tester, DemoClinicStore store, {PlanItem? session}) async {
  openVisitForm(tester.element(find.byType(ShellBar)), store, store.getPatient('1') as Patient, session: session);
  await tester.pumpAndSettle();
}

String field(WidgetTester tester, String label) =>
    tester.widget<TextField>(find.widgetWithText(TextField, label)).controller!.text;

String fee(WidgetTester tester) => field(tester, 'أجر المراجعة (اختياري)');

void main() {
  testWidgets('the doctor prices procedures and adds a new one', (tester) async {
    final store = DemoClinicStore(day);
    await pump(tester, store);
    await tester.tap(find.descendant(of: find.byType(ShellBar), matching: find.text('المزيد')));
    await tester.pumpAndSettle();
    await tapText(tester, 'قائمة الأسعار');
    await tapText(tester, 'دولار');
    Finder price(String name) => find.descendant(
        of: find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.label == 'سعر $name'),
        matching: find.byType(TextField));
    await tester.enterText(price('حشوة'), '٢٥');
    await tester.enterText(price('تاج'), '0');
    await tapText(tester, 'حفظ الأسعار');
    expect(find.textContaining('سعر تاج: اكتب مبلغًا'), findsOneWidget);
    await tester.enterText(price('تاج'), '');
    await tester.enterText(find.widgetWithText(TextField, 'إجراء جديد'), 'قشور خزفية');
    await tapText(tester, 'إضافة');
    await tester.enterText(price('قشور خزفية'), '120.5');
    await tapText(tester, 'حفظ الأسعار');

    expect(find.byType(PriceListPage), findsNothing);
    final saved = store.priceList();
    expect(saved.currency, Currency.usd);
    expect({for (final item in saved.items) item.name: item.price}, {'حشوة': '25.00', 'قشور خزفية': '120.50'});
  });

  testWidgets('another currency asks first and clears the prices', (tester) async {
    final store = DemoClinicStore(day)..savePriceList(usual);
    await pump(tester, store);
    openPriceList(tester.element(find.byType(ShellBar)), store);
    await tester.pumpAndSettle();
    expect(find.text('25'), findsOneWidget);
    await tapText(tester, 'ليرة سورية');
    await tapText(tester, 'إلغاء');
    expect(find.text('25'), findsOneWidget);
    await tapText(tester, 'ليرة سورية');
    await tapText(tester, 'تغيير ومسح الأسعار');
    expect(find.text('25'), findsNothing);
    expect(store.priceList().currency, Currency.usd, reason: 'Nothing changes before saving');
  });

  testWidgets('a repeated procedure counts up, fills the fee, and is stored tooth by tooth', (tester) async {
    final store = DemoClinicStore(day)..savePriceList(usual);
    await pump(tester, store);
    await openVisit(tester, store);
    for (var times = 0; times < 3; times++) { await addProcedure(tester, 'حشوة'); }
    expect(find.textContaining('3 × 25'), findsOneWidget);
    expect(fee(tester), '75');
    expect(field(tester, 'المدفوع الآن (اختياري)'), '75');

    await tapText(tester, 'اختر الأسنان');
    await tapText(tester, '14');
    await tapText(tester, '15');
    await tapText(tester, 'تأكيد (2)');
    expect(find.text('الأسنان 14، 15 · بقي 1'), findsOneWidget);
    await tapTip(tester, 'إنقاص حشوة');
    expect(find.text('الأسنان 14، 15'), findsOneWidget);
    expect(fee(tester), '50');

    await addProcedure(tester, 'فحص');
    expect(find.text('لا يشمل ما لا سعر له: فحص'), findsOneWidget);
    await tapText(tester, 'أضف سعرًا');
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '5');
    await tapText(tester, 'حفظ السعر');
    expect(fee(tester), '55');
    expect(store.priceList().priceOf('فحص'), '5.00');

    await tapText(tester, 'حفظ المراجعة');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ المراجعة').last);
    await tester.pumpAndSettle();
    final saved = store.visits('1').single;
    expect([for (final item in saved.procedures) item.text], ['حشوة · 14', 'حشوة · 15', 'فحص']);
    expect(procedureLines(saved.procedures), ['حشوة · 14، 15', 'فحص']);
    expect(store.ledger('1').map((entry) => entry.amount), everyElement('55.00'));
  });

  testWidgets('a fee the doctor typed stays until asked otherwise', (tester) async {
    final store = DemoClinicStore(day)..savePriceList(usual);
    await pump(tester, store);
    await openVisit(tester, store);
    await addProcedure(tester, 'حشوة');
    await tester.enterText(find.widgetWithText(TextField, 'أجر المراجعة (اختياري)'), '20');
    await tester.pumpAndSettle();
    await addProcedure(tester, 'تاج');
    expect(fee(tester), '20');
    await tapText(tester, r'مجموع القائمة: 115 $');
    expect(fee(tester), '115');
    await tapText(tester, 'ليرة سورية');
    expect(fee(tester), '', reason: '115 dollars are not 115 pounds');
    await tapText(tester, 'دولار');
    expect(fee(tester), '115');
  });

  testWidgets('a session of a treatment keeps its share, and a new treatment starts from the price', (tester) async {
    final store = DemoClinicStore(day)..savePriceList(usual);
    await pump(tester, store);
    final item = store.savePlanItem('1', const PlanItem(id: 'x1', description: 'تاج', plannedVisits: 3,
        status: PlanStatus.accepted, estimate: Money('90.00', Currency.usd)));
    await openVisit(tester, store, session: item);
    expect(fee(tester), '30');
    await addProcedure(tester, 'حشوة');
    expect(fee(tester), '30');
    expect(find.textContaining('سجّله في مراجعة منفصلة'), findsOneWidget);
    await tapTip(tester, 'رجوع');

    openPlanForm(tester.element(find.byType(ShellBar)), store, store.getPatient('1') as Patient);
    await tester.pumpAndSettle();
    await tapText(tester, 'تاج');
    expect(field(tester, 'كلفة العلاج كاملًا'), '90');
    await tapText(tester, 'حشوة');
    expect(field(tester, 'كلفة العلاج كاملًا'), '25');
  });

  testWidgets('without the money keys there are no prices anywhere', (tester) async {
    final store = _Role(day, {'PATIENTS_READ', 'APPOINTMENTS_READ', 'VISITS_READ', 'VISITS_WRITE'})
      ..savePriceList(usual);
    await pump(tester, store);
    await openVisit(tester, store);
    await addProcedure(tester, 'حشوة');
    expect(find.textContaining('25'), findsNothing);
    expect(find.text('الأجر والدفع'), findsNothing);
    await tapTip(tester, 'رجوع');
    await tester.tap(find.descendant(of: find.byType(ShellBar), matching: find.text('المزيد')));
    await tester.pumpAndSettle();
    expect(find.text('قائمة الأسعار'), findsNothing);
  });
}
