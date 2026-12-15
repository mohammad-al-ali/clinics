import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/floating.dart';
import 'package:clinics_mobile/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final day = DateTime(2026, 11, 6, 9, 30);

Future<DemoClinicStore> pumpApp(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final store = DemoClinicStore(day);
  await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
  await tester.pumpAndSettle();
  // The app opens on الرئيسية; these tests are about the day list.
  await tapText(tester, 'المواعيد');
  return store;
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Finder card(String name) => find.ancestor(of: find.text(name), matching: find.byType(ArrivalCard));

Finder arrivedButton(String name) =>
    find.descendant(of: card(name), matching: find.widgetWithText(FilledButton, 'وصل'));

/// The count on the day's counter tile with [label].
int counter(WidgetTester tester, String label) =>
    tester.widget<CounterTile>(find.widgetWithText(CounterTile, label)).count;

Future<void> openMenu(WidgetTester tester, String name) async {
  await tester.tap(find.descendant(of: card(name), matching: find.byTooltip('إجراءات الموعد')));
  await tester.pumpAndSettle();
}

void main() {
  test('status changes follow the server rules', () {
    // The same matrix as AppointmentService.changeStatus.
    const booked = ArrivalStatus.booked, arrived = ArrivalStatus.arrived;
    const cancelled = ArrivalStatus.cancelled, noShow = ArrivalStatus.noShow;
    Set<ArrivalStatus> targets(ArrivalStatus from, {required bool dayHasCome}) =>
        {for (final to in ArrivalStatus.values) if (from.canBecome(to, dayHasCome: dayHasCome)) to};
    expect({for (final from in ArrivalStatus.values) from: targets(from, dayHasCome: true)}, {
      booked: {arrived, cancelled, noShow},
      arrived: {booked},
      cancelled: {booked},
      noShow: {arrived, booked},
    });
    expect(targets(booked, dayHasCome: false), {cancelled});
    expect(targets(noShow, dayHasCome: false), {booked});
  });

  testWidgets('«وصل» marks the arrival, the counters follow, and undo returns it', (tester) async {
    final store = await pumpApp(tester);
    expect((counter(tester, 'الكل'), counter(tester, 'بالانتظار')), (2, 2));
    expect(find.text('ملغاة'), findsNothing, reason: 'shown only when there are cancellations');
    expect(find.text('تنظيف'), findsOneWidget, reason: 'the reason shows on the card');

    await tester.tap(arrivedButton('نور سالم'));
    await tester.pumpAndSettle();
    expect(store.today(day).first.status, ArrivalStatus.arrived);
    expect(counter(tester, 'وصلوا'), 1);
    expect(find.text('نور سالم: سُجّل الوصول.'), findsOneWidget);
    expect(arrivedButton('نور سالم'), findsNothing);

    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(store.today(day).first.status, ArrivalStatus.booked);
    expect(counter(tester, 'بالانتظار'), 2);

    // The undo lasts five seconds.
    await tester.tap(arrivedButton('عمر عادل'));
    await tester.pumpAndSettle();
    expect(find.text('تراجع'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('تراجع'), findsNothing);

    // A counter shows only its arrivals.
    await tester.tap(find.text('وصلوا'));
    await tester.pumpAndSettle();
    expect(card('نور سالم'), findsNothing);
    expect(card('عمر عادل'), findsOneWidget);
    await tester.tap(find.text('لم يحضروا'));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد مواعيد بهذه الحالة.'), findsOneWidget);
  });

  testWidgets('cancelling asks first, keeps an optional reason, and can be reversed', (tester) async {
    final store = await pumpApp(tester);
    await openMenu(tester, 'عمر عادل');
    await tapText(tester, 'إلغاء الموعد');
    expect(find.text('إلغاء موعد عمر عادل؟'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'سافر');
    await tester.tap(find.widgetWithText(PillButton, 'إلغاء الموعد'));
    await tester.pumpAndSettle();

    final cancelled = store.today(day).last;
    expect((cancelled.status, cancelled.statusNote), (ArrivalStatus.cancelled, 'سافر'));
    expect(find.text('سبب الإلغاء: سافر'), findsOneWidget);
    expect(counter(tester, 'ملغاة'), 1);
    expect(arrivedButton('عمر عادل'), findsNothing);

    // The «تراجع» notice floats over the list for five seconds. With the test font it wraps and
    // covers this card's menu, so wait for it to leave, as a doctor reading it would.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await openMenu(tester, 'عمر عادل');
    expect(find.text('لم يحضر'), findsNothing);
    await tapText(tester, 'إرجاع إلى «محجوز»');
    expect((store.today(day).last.status, store.today(day).last.statusNote), (ArrivalStatus.booked, null));
  });

  testWidgets('a later day cannot be marked arrived or missed yet', (tester) async {
    final store = await pumpApp(tester);
    store.book(DateTime(2026, 11, 13, 10), patient: store.getPatient('1'));
    await tester.tap(find.byTooltip('الأسبوع التالي'));
    await tester.pumpAndSettle();
    expect(card('نور سالم'), findsOneWidget);
    expect(arrivedButton('نور سالم'), findsNothing);
    await openMenu(tester, 'نور سالم');
    expect(find.text('تغيير الوقت'), findsOneWidget);
    expect(find.text('إلغاء الموعد'), findsOneWidget);
    expect(find.text('لم يحضر'), findsNothing);
  });

  testWidgets('changing the time moves a booked arrival to the chosen day', (tester) async {
    final store = await pumpApp(tester);
    await openMenu(tester, 'عمر عادل');
    await tapText(tester, 'تغيير الوقت');
    expect(find.text('تغيير وقت الموعد'), findsOneWidget);
    final save = find.widgetWithText(PillButton, 'حفظ الوقت الجديد');
    expect(tester.widget<PillButton>(save).onTap, isNull, reason: 'nothing changed yet');

    await tester.tap(find.text(fullDate(day)).last);
    await tester.pumpAndSettle();
    final picker = find.byType(DatePickerDialog);
    final labels = MaterialLocalizations.of(tester.element(picker));
    await tester.tap(find.descendant(of: picker, matching: find.text(labels.formatDecimal(10))));
    await tester.tap(find.descendant(of: picker, matching: find.text(labels.okButtonLabel)));
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(store.getAppointment('a2').at, DateTime(2026, 11, 10, 11));
    expect(card('عمر عادل'), findsNothing, reason: 'the arrival left this day');
    expect(find.textContaining('الموعد الجديد'), findsOneWidget);
  });

  testWidgets('a booking keeps an optional reason and note, shown on the card', (tester) async {
    final store = await pumpApp(tester);
    await tapText(tester, 'موعد جديد');
    await tester.enterText(find.byType(TextFormField).at(0), 'مريض تجريبي');
    await tester.enterText(find.byType(TextFormField).at(1), '000-000-0404');
    await tapText(tester, 'حدد وقت الوصول');
    final picker = find.byType(TimePickerDialog);
    final ok = MaterialLocalizations.of(tester.element(picker)).okButtonLabel;
    await tester.tap(find.descendant(of: picker, matching: find.text(ok)));
    await tester.pumpAndSettle();
    await tapText(tester, 'حشوة');
    final note = find.widgetWithText(TextFormField, 'ملاحظة للموعد (اختياري)');
    await tester.ensureVisible(note);
    await tester.enterText(note, ' يفضّل الصباح ');
    await tapText(tester, 'مراجعة الموعد');
    expect(find.text('السبب: حشوة'), findsOneWidget);
    expect(find.text('ملاحظة: يفضّل الصباح'), findsOneWidget);
    await tapText(tester, 'حفظ الموعد');

    final saved = store.today(day).firstWhere((arrival) => arrival.patient.name == 'مريض تجريبي');
    expect((saved.reason, saved.note), (AppointmentReason.filling, 'يفضّل الصباح'));
    expect(find.descendant(of: card('مريض تجريبي'), matching: find.text('يفضّل الصباح')), findsOneWidget);
  });

  testWidgets('the record lists upcoming and past appointments with their actions', (tester) async {
    final store = await pumpApp(tester);
    store.book(DateTime(2026, 11, 2, 10), patient: store.getPatient('1'), reason: AppointmentReason.checkup);
    await tester.tap(find.text('نور سالم'));
    await tester.pumpAndSettle();
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('السابقة'), 200, scrollable: list);
    await tester.pumpAndSettle();
    expect(find.text('القادمة'), findsOneWidget);
    expect(find.text('فحص'), findsOneWidget);

    // From the record, «وصل» is in the menu of today's arrival.
    final upcoming = find.ancestor(of: find.text(fullDate(day)), matching: find.byType(Row)).first;
    final menu = find.descendant(of: upcoming, matching: find.byTooltip('إجراءات الموعد'));
    await tester.ensureVisible(menu);
    await tester.pumpAndSettle();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('وصل').last);
    await tester.pumpAndSettle();
    expect(store.today(day).first.status, ArrivalStatus.arrived);
    await tester.scrollUntilVisible(find.text('القادمة'), 200, scrollable: list);
    expect(find.descendant(of: find.byType(PatientAppointments), matching: find.text('وصل')), findsOneWidget);
  });
}
