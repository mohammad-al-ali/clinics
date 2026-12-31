import 'dart:convert';
import 'dart:typed_data';

import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/next_visit.dart';
import 'package:clinics_mobile/pickers.dart';
import 'package:clinics_mobile/prescriptions.dart';
import 'package:clinics_mobile/send/document.dart';
import 'package:clinics_mobile/send/pdf.dart';
import 'package:clinics_mobile/send/send_sheet.dart';
import 'package:clinics_mobile/send/sender.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final day = DateTime(2026, 11, 6, 9, 30);

/// Records what was handed over instead of opening another app.
class _Sender implements DocumentSender {
  final sent = <(String, String?)>[];
  Handed answer = Handed.passed;

  @override
  Future<Handed> text(String message, String? number) async {
    sent.add((message, number));
    return answer;
  }

  @override
  Future<Handed> pdf(Uint8List bytes, String filename, String? number) async {
    sent.add((filename, number));
    return answer;
  }

  @override
  Future<bool> open(Uint8List bytes, String filename) async => true;
}

/// The demo with only some permissions.
class _Role extends DemoClinicStore {
  _Role(super.now, this.keys);
  final Set<String> keys;

  @override
  bool can(String permission) => keys.contains(permission);
}

Future<void> pump(WidgetTester tester, ClinicStore store) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 1400);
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

/// Saves a visit of [patient] with one check-up, from the home page.
Future<void> saveVisit(WidgetTester tester, ClinicStore store, Patient patient, {PlanItem? session, String? fee}) async {
  openVisitForm(tester.element(find.byType(ShellBar)), store, patient, session: session);
  await tester.pumpAndSettle();
  if (session == null) await tapText(tester, 'فحص');
  if (fee != null) {
    await tester.enterText(find.widgetWithText(TextField, 'أجر المراجعة (اختياري)'), fee);
    await tester.pumpAndSettle();
  }
  await tapText(tester, 'حفظ المراجعة');
  await tester.tap(find.widgetWithText(FilledButton, 'حفظ المراجعة').last);
  await tester.pumpAndSettle();
}

void main() {
  late _Sender sender;
  setUp(() {
    documentSender = sender = _Sender();
    lastSendFormat = SendFormat.message;
  });

  test('a number is used only when it is complete', () {
    expect(whatsAppNumber('0944 000 303', '963'), '963944000303');
    expect(whatsAppNumber('+964 770 123 4567', '963'), '9647701234567');
    expect(whatsAppNumber('00963944000303', null), '963944000303');
    expect(whatsAppNumber('0944000303', null), isNull);
    expect(whatsAppNumber('123', '963'), isNull);
    expect(whatsAppMessage('أ & ب', '963944000303').queryParameters, {'phone': '963944000303', 'text': 'أ & ب'});
  });

  test('a month ahead stays inside a shorter month', () {
    expect(monthsAhead(DateTime(2027, 1, 31), 1), DateTime(2027, 2, 28));
    expect(monthsAhead(DateTime(2026, 12, 15), 1), DateTime(2027, 1, 15));
  });

  test('a statement adds up, hides what was reversed, and never carries the clinic\'s notes', () {
    final store = DemoClinicStore(day);
    final patient = store.getPatient('1');
    store.addCharge('1', amount: '100.00', currency: Currency.usd, note: 'ملاحظة داخلية');
    final wrong = store.recordPayment('1', amount: '70.00', currency: Currency.usd);
    store.reverseEntry('1', wrong.id);
    store.recordPayment('1', amount: '40.00', currency: Currency.usd);

    final text = statementDocument(store, patient, store.ledger('1'), store.balances('1'), day).text;
    expect(text, contains(r'100 $'));
    expect(text, contains(r'40 $'));
    expect(text, contains(r'المتبقي: 60 $'));
    expect(text, isNot(contains(r'70 $')));
    expect(text, isNot(contains('ملاحظة داخلية')));

    // Only the last entry was read: the rest is one line, so the statement still adds up.
    final part = statementDocument(store, patient, store.ledger('1').take(1).toList(), store.balances('1'), day).text;
    expect(part, contains(r'متبقٍّ من قبل: 100 $'));
  });

  test('only money received that still counts has a receipt', () {
    final store = DemoClinicStore(day);
    final payment = store.recordPayment('1', amount: '40.00', currency: Currency.usd);
    expect(hasReceipt(payment), isTrue);
    expect(hasReceipt(store.addCharge('1', amount: '5.00', currency: Currency.usd)), isFalse);
    final reversal = store.reverseEntry('1', payment.id);
    expect(hasReceipt(reversal), isFalse);
    expect(hasReceipt(store.ledger('1').firstWhere((entry) => entry.id == payment.id)), isFalse);
  });

  testWidgets('the PDF is a whole file with a page for all that does not fit on one', (tester) async {
    final store = DemoClinicStore(day);
    PatientDocument prescription(int lines) => PatientDocument(title: 'وصفة', sendTitle: 'إرسال', clinicName: 'عيادة',
        patientName: store.getPatient('1').name, date: day, signature: true,
        lines: [for (var i = 0; i < lines; i++) DocItem('دواء $i', details: ['الجرعة: حبة', 'المدة: 5 أيام'])]);
    await tester.runAsync(() async {
      for (final (lines, pages) in [(1, 1), (8, 2)]) {
        final pdf = await renderPdf(prescription(lines), const Color(0xFF3355CC));
        expect(pdf.pages, hasLength(pages));
        final file = latin1.decode(pdf.bytes);
        expect(file, startsWith('%PDF-1.4'));
        expect(file, endsWith('%%EOF\n'));
        expect(RegExp(r'/Type /Page /Parent').allMatches(file), hasLength(pages));
        // The table at the end points at real objects, or readers refuse the file.
        final start = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(file)!.group(1)!);
        expect(file.substring(start, start + 4), 'xref');
        final offsets = [for (final match in RegExp(r'(\d{10}) 00000 n').allMatches(file)) int.parse(match.group(1)!)];
        for (final (index, offset) in offsets.indexed) {
          expect(file.substring(offset, offset + 9), startsWith('${index + 1} 0 obj'));
        }
        pdf.dispose();
      }
    });
  });

  testWidgets('after a visit the next one is booked in two taps, for the rest of the treatment', (tester) async {
    final store = DemoClinicStore(day);
    await pump(tester, store);
    final patient = store.getPatient('2');
    final session = store.savePlanItem('2', const PlanItem(id: 'x1', description: 'علاج عصب', plannedVisits: 3));
    await saveVisit(tester, store, patient, session: session);

    expect(find.text('تم حفظ المراجعة'), findsOneWidget);
    expect(find.textContaining('علاج عصب: المراجعة 1 من 3'), findsOneWidget);
    expect(find.text('إرسال الإيصال'), findsNothing, reason: 'Nothing was paid');
    await tapText(tester, 'بعد أسبوع');
    expect(find.textContaining('لا مواعيد في هذا اليوم بعد'), findsOneWidget);
    await tapText(tester, 'حجز الموعد');

    final next = store.patientAppointments('2', upcoming: true).single;
    expect(next.at, DateTime(2026, 11, 13, 9, 30));
    expect(next.reason, 'علاج عصب');
    expect(find.byType(AfterVisitSheet), findsNothing);
    expect(find.textContaining('حُجز الموعد: الجمعة 13/11/2026'), findsOneWidget);
  });

  testWidgets('another date is chosen from the same calendar as booking, and the time on the same wheel', (tester) async {
    final store = DemoClinicStore(day);
    await pump(tester, store);
    await saveVisit(tester, store, store.getPatient('2'));
    expect(find.byType(TimeWheel), findsNothing, reason: 'Nothing more to fill until a day is chosen');
    await tapText(tester, 'تاريخ آخر');
    await tester.tap(find.descendant(of: find.byType(MonthCalendar), matching: find.text('20')));
    await tester.pumpAndSettle();
    expect(find.byType(MonthCalendar), findsNothing);
    expect(find.byType(TimeWheel), findsOneWidget);
    await tapText(tester, 'حجز الموعد');
    expect(store.patientAppointments('2', upcoming: true).single.at, DateTime(2026, 11, 20, 9, 30));
  });

  testWidgets('an appointment already booked is shown instead of asking again', (tester) async {
    final store = DemoClinicStore(day);
    await pump(tester, store);
    store.book(DateTime(2026, 11, 10, 12), patient: store.getPatient('2'), reason: 'تنظيف');
    await saveVisit(tester, store, store.getPatient('2'));
    expect(find.textContaining('محجوز: الثلاثاء 10/11/2026'), findsOneWidget);
    expect(find.text('بعد أسبوع'), findsNothing);
    await tapText(tester, 'إضافة موعد آخر');
    expect(find.text('بعد أسبوع'), findsOneWidget);
    await tapText(tester, 'بلا موعد الآن');
    expect(store.patientAppointments('2', upcoming: true), hasLength(1));
  });

  testWidgets('an account that may not book is not asked to', (tester) async {
    final store = _Role(day, {'PATIENTS_READ', 'VISITS_READ', 'VISITS_WRITE'});
    await pump(tester, store);
    await saveVisit(tester, store, store.getPatient('2'));
    expect(find.text('تم حفظ المراجعة'), findsOneWidget);
    expect(find.text('الموعد القادم'), findsNothing);
    expect(find.text('كتابة وصفة'), findsNothing);
  });

  testWidgets('the receipt of a visit goes to the patient\'s own number as a message', (tester) async {
    final store = DemoClinicStore(day);
    await pump(tester, store);
    final patient = store.getPatient('1');
    await saveVisit(tester, store, patient, fee: '75');
    await tapText(tester, 'إرسال الإيصال');
    expect(find.byKey(const ValueKey('send-preview')), findsOneWidget);
    expect(sender.sent, isEmpty, reason: 'Nothing leaves before the doctor sends it');
    await tapText(tester, 'إرسال عبر واتساب');
    final (message, number) = sender.sent.single;
    expect(message, contains('إيصال دفع'));
    expect(message, contains('المبلغ المدفوع: 75'));
    expect(number, patientNumber(store, patient));
    expect(find.byType(SendSheet), findsNothing);
    expect(find.byType(AfterVisitSheet), findsOneWidget, reason: 'The next appointment is still there to book');
  });

  testWidgets('a failure to open WhatsApp is said and keeps the document', (tester) async {
    sender.answer = Handed.failed;
    final store = DemoClinicStore(day);
    await pump(tester, store);
    final prescription = Prescription(id: 'p1', patientId: '1', number: 5, status: PrescriptionStatus.issued, issuedAt: day,
        issuedBy: 'd', lines: const [PrescriptionLine(medicine: 'Amoxicillin 500 mg', dose: 'حبة واحدة')]);
    openSendSheet(tester.element(find.byType(ShellBar)), store, store.getPatient('1'),
        prescriptionDocument(store, store.getPatient('1'), prescription));
    await tester.pumpAndSettle();
    expect(find.textContaining('1. Amoxicillin 500 mg'), findsOneWidget);
    await tapText(tester, 'إرسال عبر واتساب');
    expect(find.text('تعذّر فتح واتساب على هذا الجهاز.'), findsOneWidget);
    expect(find.byType(SendSheet), findsOneWidget);
  });
}
