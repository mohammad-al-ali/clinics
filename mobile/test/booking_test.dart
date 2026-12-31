import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/pickers.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final day = DateTime(2026, 11, 6, 9, 30);

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

/// «موعد جديد» on the home page sits under the day's list, so on a small phone it is scrolled to first.
Future<void> tapNewAppointment(WidgetTester tester) async {
  // On a phone the tile is gone and «+» in the bar books (D100).
  if (find.byTooltip('موعد جديد').evaluate().isNotEmpty) {
    await tester.tap(find.byTooltip('موعد جديد'));
    await tester.pumpAndSettle();
    return;
  }
  final target = find.text('موعد جديد');
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, 200, scrollable: find.byType(Scrollable).first);
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The patient field, which finds a patient or names a new one.
final patientField = find.descendant(of: find.byType(SuggestField<Patient>), matching: find.byType(TextField));
final reasonField = find.descendant(of: find.byType(SuggestField<String>), matching: find.byType(TextField));
final phoneField = find.byKey(const ValueKey('new-patient-phone'));

/// Brings a field up the page, clear of the booking bar, as a person scrolls before tapping it.
Future<void> reveal(WidgetTester tester, Finder field) async {
  await Scrollable.ensureVisible(tester.element(field), alignment: 0.3);
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, Finder field, String text) async {
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  // The patient search waits for a pause in typing.
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

/// Turns one column of the time wheel by [steps] rows: up is later.
Future<void> turn(WidgetTester tester, String column, int steps) async {
  final wheel = find.byKey(ValueKey('wheel-$column'));
  await tester.ensureVisible(wheel);
  await tester.pumpAndSettle();
  await tester.timedDrag(wheel, Offset(0, -46.0 * steps), const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

String summary(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('booking-summary'))).data!;

Future<DemoClinicStore> pumpBooking(WidgetTester tester, {DemoClinicStore? store}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  final used = store ?? DemoClinicStore(day);
  await tester.pumpWidget(ClinicsApp(now: () => day, store: used));
  await tester.pumpAndSettle();
  await tapNewAppointment(tester);
  return used;
}

void main() {
  testWidgets('books a new patient by name alone at an occupied arrival time and opens their record', (tester) async {
    final store = await pumpBooking(tester);
    expect(Directionality.of(tester.element(find.byType(BookingPage))), TextDirection.rtl);
    expect(phoneField, findsOneWidget, reason: 'The number is there from the start, and optional');
    await type(tester, patientField, 'مريض تجريبي');
    expect(find.text('مريض جديد: سيُحفظ بهذا الاسم'), findsOneWidget);
    expect(phoneField, findsOneWidget);
    expect(summary(tester), 'مريض تجريبي · الجمعة 06/11/2026 · 9:30 صباحًا');
    await tapText(tester, 'حجز الموعد');
    expect(find.text('تم حجز الموعد'), findsOneWidget);
    expect(store.today(day).where((arrival) => arrival.at == day), hasLength(2));
    final saved = store.today(day).firstWhere((arrival) => arrival.patient.name == 'مريض تجريبي');
    expect(saved.patient.phone, isEmpty);

    await tapText(tester, 'المواعيد');
    await tapText(tester, 'مريض تجريبي');
    expect(find.text('ملف المريض'), findsOneWidget);
    expect(find.text('بلا رقم هاتف'), findsOneWidget);
    expect(find.byTooltip('اتصال'), findsNothing);
    expect(find.byTooltip('واتساب'), findsNothing);
  });

  testWidgets('a name is required, and a number is not taken as a name', (tester) async {
    final store = await pumpBooking(tester);
    final before = store.today(day).length;
    await tapText(tester, 'حجز الموعد');
    expect(find.text('اكتب اسم المريض أولًا.'), findsOneWidget);
    await type(tester, patientField, '٠٩٤٤٠٠٠٩٩٩');
    await tapText(tester, 'حجز الموعد');
    expect(find.textContaining('لا يوجد مريض بهذا الرقم'), findsWidgets);
    expect(store.today(day), hasLength(before));
  });

  testWidgets('one field finds the intended patient when names match, by name or by phone', (tester) async {
    final store = await pumpBooking(tester);
    await type(tester, patientField, 'نور');
    expect(find.text('مرضى مشابهون'), findsOneWidget);
    expect(find.text('نور سالم').hitTestable(), findsNWidgets(2));
    await tapText(tester, '000-000-0202');
    expect(find.text('مرضى مشابهون'), findsNothing);
    expect(find.textContaining('مريض سابق'), findsOneWidget);
    expect(phoneField, findsNothing);

    // Editing the name by hand lets go of the chosen patient, and an equal name is pointed out.
    await type(tester, patientField, 'نور');
    await type(tester, patientField, 'نور سالم');
    expect(find.textContaining('يوجد مريض بهذا الاسم'), findsOneWidget);
    await type(tester, patientField, '0202');
    await tapText(tester, 'نور سالم');
    await tapText(tester, 'حجز الموعد');
    expect(store.today(day).where((arrival) => arrival.patient.id == '2'), hasLength(1));
    expect(store.search('نور'), hasLength(2), reason: 'No new patient was made');
  });

  testWidgets('the list closes with ×, stays closed while typing, and reopens when the field is pressed',
      (tester) async {
    await pumpBooking(tester);
    await type(tester, patientField, 'نو');
    await tester.tap(find.bySemanticsLabel('إخفاء القائمة'));
    await tester.pumpAndSettle();
    expect(find.text('مرضى مشابهون'), findsNothing);
    await type(tester, patientField, 'نور');
    expect(find.text('مرضى مشابهون'), findsNothing);
    await tester.tap(patientField);
    await tester.pumpAndSettle();
    expect(find.text('مرضى مشابهون'), findsOneWidget);

    // The keyboard chooses as well.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('مريض سابق'), findsOneWidget);
  });

  testWidgets('a new visit reason is saved as typed and is offered next time', (tester) async {
    final store = await pumpBooking(tester);
    await type(tester, patientField, 'مريض تجريبي');
    await type(tester, reasonField, 'تلبيسة مؤقتة');
    expect(find.textContaining('سبب جديد'), findsOneWidget);
    await tapText(tester, 'حجز الموعد');
    expect(store.today(day).map((arrival) => arrival.reason), contains('تلبيسة مؤقتة'));

    await tapNewAppointment(tester);
    await reveal(tester, reasonField);
    await tester.tap(reasonField);
    await tester.pumpAndSettle();
    expect(find.text('أسباب المراجعة'), findsOneWidget);
    await type(tester, reasonField, 'تلبيسه');
    await tapText(tester, 'تلبيسة مؤقتة');
    expect(find.textContaining('سبب جديد'), findsNothing);
    expect(summary(tester), endsWith('تلبيسة مؤقتة'));
  });

  testWidgets('what opens under a field is scrolled clear of the bottom bar', (tester) async {
    await pumpBooking(tester);
    final bar = tester.getTopLeft(find.byKey(const ValueKey('booking-summary'))).dy;
    await reveal(tester, reasonField);
    await tester.tap(reasonField);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('فحص')).dy, lessThan(bar));
    expect(find.text('فحص').hitTestable(), findsOneWidget);
  });

  testWidgets('the hour sets morning or evening until it is changed by hand', (tester) async {
    final store = await pumpBooking(tester);
    await type(tester, patientField, 'مريض تجريبي');
    expect(summary(tester), contains('9:30 صباحًا'));
    await turn(tester, 'hour', 4);
    expect(summary(tester), contains('1:30 مساءً'));
    await turn(tester, 'minute', 5);
    expect(summary(tester), contains('1:35 مساءً'));
    await turn(tester, 'period', -1);
    expect(summary(tester), contains('1:35 صباحًا'));
    await turn(tester, 'hour', 1);
    expect(summary(tester), contains('2:35 صباحًا'), reason: 'A choice by hand stays');
    await turn(tester, 'period', 1);
    await tapText(tester, 'حجز الموعد');
    expect(store.today(day).last.at, DateTime(2026, 11, 6, 14, 35));
  });

  testWidgets('the day is today, tomorrow, or a calendar day, never a past one', (tester) async {
    final store = await pumpBooking(tester);
    await type(tester, patientField, 'مريض تجريبي');
    await tapText(tester, 'غدًا');
    expect(summary(tester), contains('السبت 07/11/2026 · 10:00 صباحًا'));
    await tapText(tester, 'تاريخ آخر');
    final calendar = find.byType(MonthCalendar);
    expect(find.descendant(of: calendar, matching: find.text('11 / 2026')), findsOneWidget);
    await tester.tap(find.descendant(of: calendar, matching: find.text('5')));
    await tester.pumpAndSettle();
    expect(calendar, findsOneWidget, reason: 'A past day cannot be chosen');
    await tester.ensureVisible(find.bySemanticsLabel('الشهر التالي'));
    await tester.tap(find.bySemanticsLabel('الشهر التالي'));
    await tester.pumpAndSettle();
    final days = find.descendant(of: calendar, matching: find.text('15'));
    await tester.ensureVisible(days);
    await tester.tap(days);
    await tester.pumpAndSettle();
    expect(calendar, findsNothing);
    expect(find.text('الثلاثاء 15/12/2026'), findsOneWidget);
    await tapText(tester, 'حجز الموعد');
    expect(store.today(DateTime(2026, 12, 15)).single.at, DateTime(2026, 12, 15, 10));
  });

  testWidgets('the calendar week starts on Saturday and 1 November 2026 stands under Sunday', (tester) async {
    await pumpBooking(tester);
    await type(tester, patientField, 'مريض تجريبي');
    await tapText(tester, 'تاريخ آخر');
    final calendar = find.byType(MonthCalendar);
    double centre(Finder finder) => tester.getCenter(finder).dx;
    Finder inCalendar(String text) => find.descendant(of: calendar, matching: find.text(text));
    // Right to left: the first column, on the right, is Saturday; Sunday is the second.
    expect(centre(inCalendar('سبت')), greaterThan(centre(inCalendar('أحد'))));
    expect(centre(inCalendar('أحد')), greaterThan(centre(inCalendar('اثنين'))));
    expect(centre(inCalendar('1')), closeTo(centre(inCalendar('أحد')), 2));
  });

  test('the first free time is the next half hour inside the day, and typed names ignore diacritics and digit forms', () {
    expect(firstTime(DateTime(2026, 11, 6), DateTime(2026, 11, 6, 9, 31)), const TimeOfDay(hour: 10, minute: 0));
    expect(firstTime(DateTime(2026, 11, 6), DateTime(2026, 11, 6, 13, 5)), const TimeOfDay(hour: 13, minute: 30));
    expect(firstTime(DateTime(2026, 11, 6), DateTime(2026, 11, 6, 20, 10)), const TimeOfDay(hour: 20, minute: 30));
    expect(firstTime(DateTime(2026, 11, 7), DateTime(2026, 11, 6, 20, 10)), const TimeOfDay(hour: 10, minute: 0));
    expect(foldArabic(' أُسامة  عيسى ٠٩٣ '), 'اسامه عيسي 093');
  });

  testWidgets('booking from a patient record reuses that record without searching again', (tester) async {
    final store = DemoClinicStore(day);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
    await tester.pumpAndSettle();

    await tapText(tester, 'نور سالم');
    await tester.ensureVisible(find.text('حجز موعد'));
    await tester.pumpAndSettle();
    await tapText(tester, 'حجز موعد');
    expect(find.textContaining('000-000-0101'), findsOneWidget);
    await tapText(tester, 'حجز الموعد');

    expect(store.today(day).where((arrival) => arrival.patient.id == '1'), hasLength(2));
    expect(store.search('نور سالم'), hasLength(2), reason: 'Only the two original patients share that name');
  });

  testWidgets('booking is a page on phones and a dialog over the list on wide windows', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (size, dialogs) in [(const Size(360, 640), 0), (const Size(768, 1024), 1), (const Size(1280, 700), 1)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(ClinicsApp(key: ValueKey(size), now: () => day, store: DemoClinicStore(day)));
      await tester.pumpAndSettle();
      await tapNewAppointment(tester);
      expect(find.byType(Dialog), findsNWidgets(dialogs));
      expect(find.text('حجز الموعد'), findsOneWidget);
      // The arrival list stays on screen only behind the dialog.
      expect(find.text('عمر عادل'), findsNWidgets(dialogs));
      await tester.ensureVisible(find.text('تاريخ آخر'));
      await tester.pumpAndSettle();
      await tapText(tester, 'تاريخ آخر');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('keeps patient input if saving fails', (tester) async {
    await pumpBooking(tester, store: FailingStore(day));
    await type(tester, patientField, 'مريض تجريبي');
    await type(tester, phoneField, '000-000-0404');
    await tapText(tester, 'حجز الموعد');
    expect(find.text('تعذّر حفظ الموعد. حاول مرة أخرى.'), findsOneWidget);
    expect(find.text('مريض تجريبي'), findsOneWidget);
    expect(find.text('000-000-0404'), findsOneWidget);
  });

  testWidgets('a failed patient search is explained and the name can still be booked', (tester) async {
    final store = await pumpBooking(tester, store: NoSearchStore(day));
    await type(tester, patientField, 'مريض تجريبي');
    expect(find.text('تعذّر البحث في المرضى. يمكنك متابعة الكتابة.'), findsOneWidget);
    await tapText(tester, 'حجز الموعد');
    expect(store.today(day).map((arrival) => arrival.patient.name), contains('مريض تجريبي'));
  });
}

class NoSearchStore extends DemoClinicStore {
  NoSearchStore(super.day);

  @override
  List<Patient> search(String query, {int page = 0}) => throw Exception('Simulated search failure');
}

class FailingStore extends DemoClinicStore {
  FailingStore(super.day);

  @override
  Arrival book(DateTime at, {Patient? patient, String? name, String? phone, String? reason,
      String? note}) {
    throw Exception('Simulated save failure');
  }
}
