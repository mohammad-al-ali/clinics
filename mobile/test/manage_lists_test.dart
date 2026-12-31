import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/clinic_lists.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/kit.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/manage_lists.dart';
import 'package:clinics_mobile/patients/prescription_form.dart';
import 'package:clinics_mobile/price_list.dart';
import 'package:clinics_mobile/price_list_page.dart';
import 'package:clinics_mobile/visits.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final day = DateTime(2026, 11, 6, 9, 30);

/// The demo with only some permissions.
class _Role extends DemoClinicStore {
  _Role(super.now, this.keys);
  final Set<String> keys;

  @override
  bool can(String permission) => keys.contains(permission);
}

Future<void> pump(WidgetTester tester, ClinicStore store) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 2600);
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

Finder inPage(String text) => find.descendant(of: find.byType(ManageListPage), matching: find.text(text));

Finder rich(String text) => find.descendant(of: find.byType(ManageListPage),
    matching: find.textContaining(text, findRichText: true));

Future<void> openVisit(WidgetTester tester, DemoClinicStore store) async {
  openVisitForm(tester.element(find.byType(ShellBar)), store, store.getPatient('1') as Patient);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the doctor removes, adds, and brings back procedures, and the visit form follows', (tester) async {
    final store = DemoClinicStore(day);
    await pump(tester, store);
    await tapText(tester, 'المزيد');
    await tapText(tester, 'إدارة الإجراءات');
    expect(rich('أشعة'), findsOneWidget, reason: 'The built-in procedures are there without adding any');

    await tester.tap(find.byTooltip('حذف أشعة'));
    await tester.pumpAndSettle();
    expect(store.clinicList(ListKind.procedure).hidden, ['أشعة']);
    expect(find.text('المحذوفة'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'زراعة');
    await tester.pumpAndSettle();
    await tapText(tester, 'إضافة');
    expect(store.clinicList(ListKind.procedure).added, ['زراعة']);

    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    await openVisit(tester, store);
    final form = find.byType(VisitPage);
    expect(find.descendant(of: form, matching: find.text('أشعة')), findsNothing);
    expect(find.descendant(of: form, matching: find.text('زراعة')), findsOneWidget);

    await tapText(tester, 'إدارة الإجراءات');
    await tester.tap(inPage('إرجاع'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('رجوع').last);
    await tester.pumpAndSettle();
    expect(find.descendant(of: form, matching: find.text('أشعة')), findsOneWidget);
  });

  testWidgets('a favourite medicine is offered first in a prescription and a removed one is not', (tester) async {
    final store = DemoClinicStore(day);
    store.addToClinicList(ListKind.medicine, 'Cefixime 400 mg');
    store.removeFromClinicList(ListKind.medicine, 'Ibuprofen 400 mg');
    store.removeFromClinicList(ListKind.dose, 'مضمضة');
    store.addToClinicList(ListKind.dose, 'نصف حبة');
    await pump(tester, store);
    openPrescriptionForm(tester.element(find.byType(ShellBar)), store, store.getPatient('1') as Patient);
    await tester.pumpAndSettle();
    expect(find.text('نصف حبة'), findsOneWidget);
    expect(find.text('مضمضة'), findsNothing);
    final state = tester.state(find.byType(PrescriptionFormPage)) as dynamic;
    final names = await state.medicineNames('') as List<String>;
    expect(names.first, 'Cefixime 400 mg');
    expect(names, isNot(contains('Ibuprofen 400 mg')));
    expect(names, contains('Paracetamol 500 mg'));
  });

  testWidgets('a condition that raises an alert cannot be removed', (tester) async {
    final store = DemoClinicStore(day);
    await pump(tester, store);
    openManagedList(tester.element(find.byType(ShellBar)), store, ListKind.allergy);
    await tester.pumpAndSettle();
    expect(find.text('ثابت'), findsWidgets);
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
    expect(ListKind.disease.builtIn.where((name) => !ListKind.disease.isFixed(name)), isNotEmpty);
  });

  testWidgets('saving prices keeps the price of a removed procedure', (tester) async {
    final store = DemoClinicStore(day);
    store.savePriceList(const PriceList(currency: Currency.usd,
        items: [PriceItem('حشوة', '25.00'), PriceItem('تاج', '90.00')]));
    store.removeFromClinicList(ListKind.procedure, 'تاج');
    await pump(tester, store);
    openPriceList(tester.element(find.byType(ShellBar)), store);
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(PriceListPage), matching: find.text('تاج')), findsNothing);
    await tapText(tester, 'حفظ الأسعار');
    expect(store.priceList().priceOf('تاج'), '90.00');
    expect(store.priceList().priceOf('حشوة'), '25.00');
  });

  testWidgets('an account sees only the lists its permissions use', (tester) async {
    final store = _Role(day, {'PATIENTS_READ', 'PATIENTS_WRITE', 'APPOINTMENTS_READ', 'APPOINTMENTS_WRITE'});
    await pump(tester, store);
    await tapText(tester, 'المزيد');
    expect(find.text('إدارة الإجراءات'), findsNothing);
    expect(find.text('إدارة الأدوية'), findsNothing);
    await tapText(tester, 'قوائم أخرى');
    expect(find.text('أسباب الموعد'), findsOneWidget);
    expect(find.text('المهن'), findsOneWidget);
    expect(find.text('الأمراض'), findsNothing);
    expect(find.text('عبارات الجرعة'), findsNothing);
  });
}
