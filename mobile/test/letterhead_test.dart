import 'dart:convert';

import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/letterhead.dart';
import 'package:clinics_mobile/letterhead_page.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/prescriptions.dart';
import 'package:clinics_mobile/send/document.dart';
import 'package:clinics_mobile/send/pdf.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final day = DateTime(2026, 11, 6, 9, 30);

/// One transparent pixel.
final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

/// The demo as an account that is not the clinic's doctor sees it.
class _Staff extends DemoClinicStore {
  _Staff(super.now);

  @override
  Account get me => const Account(name: 'موظفة', clinicName: 'عيادة تجريبية', isClinicDoctor: false);
}

Future<void> pump(WidgetTester tester, ClinicStore store) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 2600);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(ShellBar), matching: find.text('المزيد')));
  await tester.pumpAndSettle();
}

void main() {
  final prescription = Prescription(id: 'p1', patientId: '1', number: 5, status: PrescriptionStatus.issued, issuedAt: day,
      issuedBy: 'd', lines: const [PrescriptionLine(medicine: 'Amoxicillin 500 mg')]);

  test('the contacts are on every document, and the clinic\'s line on prescriptions only', () async {
    final store = DemoClinicStore(day)..saveLetterhead(const Letterhead(doctorName: 'د. تجربة', phone: '+963 933 000 111',
        address: 'دمشق', footer: 'أحضر الوصفة معك'));
    final patient = store.getPatient('1');
    final sent = await withLetterhead(store, prescriptionDocument(store, patient, prescription, issuer: 'د. تجربة'));
    expect(sent.text, contains('الطبيب: د. تجربة'));
    expect(sent.text, contains('\u2066+963 933 000 111\u2069'));
    expect(sent.text, contains('أحضر الوصفة معك'));

    final payment = store.recordPayment('1', amount: '40.00', currency: Currency.usd);
    final receipt = await withLetterhead(store, receiptDocument(store, patient, payment));
    expect(receipt.text, contains('دمشق'));
    expect(receipt.text, isNot(contains('أحضر الوصفة معك')));
  });

  testWidgets('a page with a logo and every detail is still one page', (tester) async {
    // The real letters: the square ones of the test font are twice as wide.
    await tester.runAsync(() => (FontLoader('Tajawal')
      ..addFont(rootBundle.load('assets/fonts/tajawal/Tajawal-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/tajawal/Tajawal-Bold.ttf'))).load());
    final store = DemoClinicStore(day)
      ..saveLetterhead(Letterhead(doctorName: 'د. تجربة', credentials: 'اختصاص ' * 20, licenseNumber: '12', phone: '0933000111',
          address: 'دمشق ' * 30, workingHours: 'يوميًا ' * 15, footer: 'عبارة ' * 30))
      ..setClinicLogo(png);
    final document = await withLetterhead(store, prescriptionDocument(store, store.getPatient('1'), prescription));
    await tester.runAsync(() async {
      final pdf = await renderPdf(document, const Color(0xFF3355CC));
      expect(pdf.pages, hasLength(1));
      pdf.dispose();
    });
  });

  testWidgets('the doctor fills it under «المزيد», and leaving warns about what is not saved', (tester) async {
    final store = DemoClinicStore(day);
    await pump(tester, store);
    await tester.tap(find.text('معلومات الوصفة'));
    await tester.pumpAndSettle();
    expect(find.text('حفظ المعلومات'), findsNothing, reason: 'Nothing changed yet');
    await tester.enterText(find.widgetWithText(TextField, 'هاتف العيادة'), ' 0933000111 ');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    expect(find.text('لم تُحفظ المعلومات التي كتبتها.'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'متابعة التعديل'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('حفظ المعلومات'));
    await tester.pumpAndSettle();
    expect(store.letterhead().phone, '0933000111');
    expect(store.letterhead().doctorName, store.me.name, reason: 'Offered from the account at the first save');
    expect(store.letterhead().version, 1);
  });

  testWidgets('a logo is saved at once and keeps what is being typed', (tester) async {
    final store = DemoClinicStore(day);
    await pump(tester, store);
    Navigator.of(tester.element(find.byType(ShellBar))).push(MaterialPageRoute<void>(
        builder: (_) => LetterheadPage(store: store, pick: () async => Uint8List.fromList(png))));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'اسم الطبيب'), 'د. تجربة');
    await tester.runAsync(() async {
      await tester.tap(find.text('إضافة الشعار'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(store.letterhead().logoId, isNotNull);
    expect(find.text('حذف الشعار'), findsOneWidget);
    expect(find.text('د. تجربة'), findsOneWidget);
    expect(store.letterhead().doctorName, isNull, reason: 'The fields wait for the save button');
  });

  testWidgets('staff do not manage it', (tester) async {
    await pump(tester, _Staff(day));
    expect(find.text('معلومات الوصفة'), findsNothing);
  });
}
