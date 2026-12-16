import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/theme.dart' show appearance;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final day = DateTime(2026, 11, 6, 9, 30);

Future<DemoClinicStore> pumpApp(WidgetTester tester, {Size size = const Size(390, 844)}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final store = DemoClinicStore(day);
  await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
  await tester.pumpAndSettle();
  return store;
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Finder barItem(String label) => find.descendant(of: find.byType(ShellBar), matching: find.text(label));

void main() {
  testWidgets('a recorded history shows its alerts on the record, the day list and the patient list', (tester) async {
    final store = await pumpApp(tester);
    await tapText(tester, 'عمر عادل');
    expect(find.textContaining('لم يُسجَّل التاريخ الطبي بعد'), findsOneWidget);

    await tapText(tester, 'تسجيل التاريخ الطبي');
    await tapText(tester, 'حفظ التاريخ الطبي');
    expect(find.text('اختر الحالات الموجودة، أو «لا توجد حالات معروفة».'), findsOneWidget);
    await tapText(tester, 'مميعات دم');
    await tapText(tester, 'سكري');
    await tapText(tester, 'تدخين');
    await tester.enterText(find.widgetWithText(TextField, 'الأدوية الحالية'), 'وارفارين');
    await tapText(tester, 'حفظ التاريخ الطبي');

    expect(store.medicalHistory('3').conditions,
        [MedicalCondition.anticoagulant, MedicalCondition.diabetes, MedicalCondition.smoking]);
    expect(find.text('مميعات دم'), findsWidgets, reason: 'The red alert is in the header and the card');
    expect(find.text('مسجّل أيضًا: تدخين'), findsOneWidget, reason: 'Recorded-only items raise no alert');
    expect(find.text('الأدوية: وارفارين'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('مميعات دم +1'), findsOneWidget, reason: 'Home shows the first alert and a count');
    await tester.tap(barItem('المواعيد'));
    await tester.pumpAndSettle();
    expect(find.text('مميعات دم +1'), findsOneWidget, reason: 'The day list does too');
    await tester.tap(barItem('المرضى'));
    await tester.pumpAndSettle();
    expect(find.text('مميعات دم +1'), findsOneWidget);
  });

  testWidgets('the history and its editor fit phone, tablet and desktop widths in both themes', (tester) async {
    addTearDown(() => appearance.mode = ThemeMode.system);
    for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
      appearance.mode = mode;
      for (final size in const [Size(360, 640), Size(768, 1024), Size(1280, 720)]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(ClinicsApp(key: ValueKey((size, mode)), now: () => day, store: DemoClinicStore(day)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('المرضى').first);
        await tester.pumpAndSettle();
        await tapText(tester, 'نور سالم');
        expect(tester.takeException(), isNull, reason: '$size $mode card');
        await tapText(tester, 'تعديل');
        expect(find.text('التاريخ الطبي'), findsWidgets);
        expect(tester.takeException(), isNull, reason: '$size $mode editor');
        await tapText(tester, 'لا توجد حالات معروفة');
        expect(tester.takeException(), isNull, reason: '$size $mode none known');
      }
    }
  });

  testWidgets('pregnancy is not offered for a male patient', (tester) async {
    final store = await pumpApp(tester);
    await tester.tap(barItem('المرضى'));
    await tester.pumpAndSettle();
    await tapText(tester, '000-000-0202');
    await tapText(tester, 'تسجيل التاريخ الطبي');
    expect(find.text('سكري'), findsOneWidget);
    expect(find.text('حمل'), findsNothing);
    expect(store.getPatient('2').sex, Sex.male);
  });

  testWidgets('«لا تغيير» marks today\'s review and keeps the answers', (tester) async {
    final store = await pumpApp(tester);
    await tapText(tester, 'نور سالم');
    expect(find.text('آخر مراجعة: 01/09/2026'), findsOneWidget);
    await tapText(tester, 'لا تغيير');
    final history = store.medicalHistory('1');
    expect(history.version, 2);
    expect(history.conditions, [MedicalCondition.asthma, MedicalCondition.allergyPenicillin]);
    expect(find.text('سُجّلت مراجعة التاريخ الطبي اليوم'), findsOneWidget);
    expect(find.text('آخر مراجعة: ${longDate(DateTime.now())}'), findsOneWidget);
  });

  testWidgets('«لا توجد حالات معروفة» saves an empty answer', (tester) async {
    final store = await pumpApp(tester);
    await tapText(tester, 'عمر عادل');
    await tapText(tester, 'تسجيل التاريخ الطبي');
    await tapText(tester, 'لا توجد حالات معروفة');
    expect(find.text('سكري'), findsNothing, reason: 'The checklist folds away');
    await tapText(tester, 'حفظ التاريخ الطبي');
    expect(store.medicalHistory('3').recorded, isTrue);
    expect(store.medicalHistory('3').conditions, isEmpty);
    expect(find.text('لا توجد حالات معروفة.'), findsOneWidget);
  });

  testWidgets('a new patient can be added with medical answers in one save', (tester) async {
    final store = await pumpApp(tester);
    await tester.tap(barItem('المرضى'));
    await tester.pumpAndSettle();
    await tapText(tester, 'إضافة مريض جديد');
    await tester.enterText(find.widgetWithText(TextFormField, 'الاسم الكامل *'), 'رامي فارس');
    await tester.enterText(find.widgetWithText(TextFormField, 'رقم الهاتف *'), '0944111999');
    await tapText(tester, 'ذكر');
    await tester.enterText(find.byKey(const ValueKey('birth-date')), '3/4/1979');
    await tapText(tester, 'التاريخ الطبي (اختياري)');
    expect(find.text('حمل'), findsNothing, reason: 'The sex chosen above hides pregnancy');
    await tapText(tester, 'حساسية البنسلين');
    await tapText(tester, 'حفظ المريض');

    final patient = store.search('رامي').single;
    expect(store.medicalHistory(patient.id).conditions, [MedicalCondition.allergyPenicillin]);
    expect(find.text('ملف المريض'), findsOneWidget);
    expect(find.text('حساسية البنسلين'), findsWidgets);
  });
}
