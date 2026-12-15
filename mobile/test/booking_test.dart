import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final day = DateTime(2026, 11, 6, 9, 30);

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> pickArrival(WidgetTester tester) async {
  // In a short window the dialog scrolls, so bring the button into view first.
  await tester.ensureVisible(find.text('حدد وقت الوصول'));
  await tester.pumpAndSettle();
  await tapText(tester, 'حدد وقت الوصول');
  final picker = find.byType(TimePickerDialog);
  final ok = MaterialLocalizations.of(tester.element(picker)).okButtonLabel;
  await tester.tap(find.descendant(of: picker, matching: find.text(ok)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('books a new patient at an occupied arrival time and opens their record', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final store = DemoClinicStore(day);
    await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
    await tester.pumpAndSettle();
    await tapText(tester, 'المواعيد');
    expect(Directionality.of(tester.element(find.byType(TodayPage))), TextDirection.rtl);
    await tapText(tester, 'موعد جديد');
    await tester.enterText(find.byType(TextFormField).at(0), 'مريض تجريبي');
    await tester.enterText(find.byType(TextFormField).at(1), '000-000-0404');
    await pickArrival(tester);
    await tapText(tester, 'مراجعة الموعد');
    await tapText(tester, 'حفظ الموعد');
    expect(store.today(day).where((arrival) => arrival.at == day), hasLength(2));
    await tapText(tester, 'مريض تجريبي');
    expect(find.text('ملف المريض'), findsOneWidget);
    expect(find.text('000-000-0404'), findsOneWidget);
  });

  testWidgets('booking from a patient record reuses that record without searching again', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final store = DemoClinicStore(day);
    await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
    await tester.pumpAndSettle();

    await tapText(tester, 'نور سالم');
    await tester.ensureVisible(find.text('حجز موعد'));
    await tester.pumpAndSettle();
    await tapText(tester, 'حجز موعد');
    expect(find.text('000-000-0101'), findsOneWidget);
    await pickArrival(tester);
    await tapText(tester, 'مراجعة الموعد');
    await tapText(tester, 'حفظ الموعد');

    expect(store.today(day).where((arrival) => arrival.patient.id == '1'), hasLength(2));
    expect(store.search('نور سالم'), hasLength(2), reason: 'Only the two original patients share that name');
  });

  testWidgets('booking is a page on phones and a dialog over the list on wide windows', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final (size, dialogs) in [(const Size(390, 844), 0), (const Size(1280, 800), 1)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(ClinicsApp(key: ValueKey(size), now: () => day, store: DemoClinicStore(day)));
      await tester.pumpAndSettle();
      await tapText(tester, 'موعد جديد');
      expect(find.byType(Dialog), findsNWidgets(dialogs));
      expect(find.text('مراجعة الموعد'), findsOneWidget);
      // The arrival list stays on screen only behind the dialog.
      expect(find.text('عمر عادل'), findsNWidgets(dialogs));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('keeps patient input if saving fails', (tester) async {
    await tester.pumpWidget(ClinicsApp(now: () => day, store: FailingStore(day)));
    await tester.pumpAndSettle();
    await tapText(tester, 'موعد جديد');
    await tester.enterText(find.byType(TextFormField).at(0), 'مريض تجريبي');
    await tester.enterText(find.byType(TextFormField).at(1), '000-000-0404');
    await pickArrival(tester);
    await tapText(tester, 'مراجعة الموعد');
    await tapText(tester, 'حفظ الموعد');
    expect(find.text('تعذر حفظ الموعد. حاول مرة أخرى.'), findsOneWidget);
    expect(find.text('مريض تجريبي'), findsOneWidget);
    expect(find.text('000-000-0404'), findsOneWidget);
  });

  testWidgets('selects the intended existing patient when names match', (tester) async {
    final store = DemoClinicStore(day);
    await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
    await tester.pumpAndSettle();
    await tapText(tester, 'موعد جديد');
    await tapText(tester, 'مريض موجود');
    await tapText(tester, 'ابحث واختر مريضًا');
    await tester.enterText(find.byType(TextField), 'نور');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('نور سالم'), findsNWidgets(2));
    await tapText(tester, '000-000-0202');
    await pickArrival(tester);
    await tapText(tester, 'مراجعة الموعد');
    await tapText(tester, 'حفظ الموعد');
    expect(store.today(day).where((arrival) => arrival.patient.id == '2'), hasLength(1));
    expect(store.search('٠٢٠٢').single.id, '2');
    expect(store.search('نور'), hasLength(2));
  });
}

class FailingStore extends DemoClinicStore {
  FailingStore(super.day);

  @override
  Arrival book(DateTime at, {Patient? patient, String? name, String? phone, AppointmentReason? reason,
      String? note}) {
    throw Exception('Simulated save failure');
  }
}
