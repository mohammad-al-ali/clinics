import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/theme.dart' show appearance;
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
  return store;
}

/// The demo with only some permissions, as a secretary has.
class _Limited extends DemoClinicStore {
  _Limited(super.now, this.keys);
  final Set<String> keys;

  @override
  bool can(String permission) => keys.contains(permission);
}

Finder barItem(String label) => find.descendant(of: find.byType(ShellBar), matching: find.text(label));

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> openNewPatientForm(WidgetTester tester) async {
  await tester.tap(barItem('المرضى'));
  await tester.pumpAndSettle();
  await tapText(tester, 'إضافة مريض جديد');
}

void main() {
  test('birth dates are read as the doctor types them', () {
    expect(parseBirthDate('15/3/1990'), DateTime(1990, 3, 15));
    expect(parseBirthDate('١٥/٣/١٩٩٠'), DateTime(1990, 3, 15));
    expect(parseBirthDate(' 15 - 03 - 1990 '), DateTime(1990, 3, 15));
    expect(parseBirthDate('1990-03-15'), DateTime(1990, 3, 15));
    expect(parseBirthDate('31/2/1990'), isNull, reason: 'No such day');
    expect(parseBirthDate('15/3/90'), isNull, reason: 'A two-digit year is ambiguous');
    expect(parseBirthDate('مواليد 1990'), isNull);
  });

  test('ages, summaries, and WhatsApp links', () {
    final patient = Patient('1', 'ليلى', '0944 000 111', sex: Sex.female, birthDate: DateTime(1990, 11, 7));
    expect(patient.ageOn(DateTime(2026, 11, 6)), 35, reason: 'The birthday is tomorrow');
    expect(patient.ageOn(DateTime(2026, 11, 7)), 36);
    expect(patient.summary(DateTime(2026, 11, 7)), '36 سنة · أنثى');
    expect(const Patient('2', 'عمر', '0').profileIncomplete, isTrue);
    expect(whatsAppLink('0944 000 111', '963'), 'https://wa.me/963944000111');
    expect(whatsAppLink('+964 770 000 1111', '963'), 'https://wa.me/9647700001111');
    expect(whatsAppLink('00963944000111', null), 'https://wa.me/963944000111');
    expect(whatsAppLink('0944000111', null), isNull, reason: 'Without a country code the link would be wrong');
  });

  testWidgets('the record and each of its tabs fit phone, tablet and desktop widths in both themes', (tester) async {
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
        await tester.tap(find.text('نور سالم'));
        await tester.pumpAndSettle();
        expect(find.text('ملف المريض'), findsOneWidget);
        for (final tab in const ['نظرة عامة', 'المراجعات', 'المال', 'الملفات']) {
          await tester.ensureVisible(find.text(tab));
          await tester.pumpAndSettle();
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$size $mode $tab');
        }
      }
    }
  });

  testWidgets('the new-patient form fits phone, tablet and desktop widths in both themes, open and with errors',
      (tester) async {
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
        await tapText(tester, 'إضافة مريض جديد');
        await tapText(tester, 'بيانات إضافية (اختيارية)');
        await tapText(tester, 'التاريخ الطبي (اختياري)');
        await tapText(tester, 'أعرف العمر فقط');
        await tapText(tester, 'أنثى');
        await tapText(tester, 'حفظ المريض');
        expect(find.text('أدخل اسم المريض.'), findsOneWidget, reason: '$size $mode');
        expect(tester.takeException(), isNull, reason: '$size $mode');
      }
    }
  });

  testWidgets('a secretary without money sees no balance and no money tab, and one without visits no visits tab',
      (tester) async {
    final store = _Limited(day, {'PATIENTS_READ', 'PATIENTS_WRITE', 'APPOINTMENTS_READ', 'FILES_READ'});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نور سالم'));
    await tester.pumpAndSettle();
    expect(find.text('ملف المريض'), findsOneWidget);
    expect(find.text('الرصيد المستحق'), findsNothing);
    expect(find.text('المال'), findsNothing);
    expect(find.text('المراجعات'), findsNothing);
    expect(find.text('الملفات'), findsOneWidget);
    expect(find.text('تسجيل مراجعة'), findsNothing, reason: 'No VISITS_WRITE');
  });

  testWidgets('the full patient form requires only the name, starts male, and saves the rest', (tester) async {
    final store = await pumpApp(tester);
    await openNewPatientForm(tester);
    expect(find.text('الاسم الكامل *'), findsOneWidget);
    expect(find.text('الجنس *'), findsOneWidget);

    await tapText(tester, 'حفظ المريض');
    expect(find.text('أدخل اسم المريض.'), findsOneWidget);
    expect(find.text('أدخل رقم الهاتف.'), findsNothing);
    expect(find.text('اختر الجنس.'), findsNothing, reason: 'A new patient starts as male');

    await tester.enterText(find.widgetWithText(TextFormField, 'الاسم الكامل *'), 'سلمى ناصر');
    await tester.enterText(find.widgetWithText(TextFormField, 'رقم الهاتف'), '0944777000');
    await tapText(tester, 'أنثى');
    await tapText(tester, 'أعرف العمر فقط');
    await tester.enterText(find.widgetWithText(TextFormField, 'العمر بالسنوات'), '34');
    await tapText(tester, 'بيانات إضافية (اختيارية)');
    // The governorate starts as الحسكة; the area is typed, or picked from its list.
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('patient-area')),
        matching: find.byType(EditableText)), 'المزة');
    await tapText(tester, 'حفظ المريض');

    final saved = store.search('سلمى').single;
    expect(saved.sex, Sex.female);
    expect(saved.birthDateEstimated, isTrue);
    expect(saved.address, 'الحسكة، المزة');
    expect(store.clinicList(ListKind.area).added, ['المزة'], reason: 'A typed area is offered next time');
    expect(find.text('ملف المريض'), findsOneWidget);
    expect(find.text('34 سنة تقريبًا · أنثى'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('الحسكة، المزة'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('الحسكة، المزة'), findsOneWidget);
  });

  testWidgets('a patient is saved with a name alone', (tester) async {
    final store = await pumpApp(tester);
    await openNewPatientForm(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'الاسم الكامل *'), 'هادي بلا هاتف');
    await tapText(tester, 'حفظ المريض');

    final saved = store.search('هادي').single;
    expect(saved.sex, Sex.male);
    expect(saved.birthDate, isNull);
    expect(saved.profileIncomplete, isTrue);
  });

  testWidgets('leaving a form with unsaved changes asks first', (tester) async {
    await pumpApp(tester);
    await openNewPatientForm(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'الاسم الكامل *'), 'اسم لم يُحفظ');
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('تجاهل التغييرات؟'), findsOneWidget);
    await tapText(tester, 'متابعة التعديل');
    expect(find.widgetWithText(TextFormField, 'اسم لم يُحفظ'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tapText(tester, 'تجاهل');
    expect(find.text('مريض جديد'), findsNothing);
    expect(find.text('اسم المريض أو رقم الهاتف'), findsOneWidget);
  });

  testWidgets('an incomplete record says so and is completed from the edit form', (tester) async {
    final store = await pumpApp(tester);
    await tapText(tester, 'عمر عادل');
    expect(find.text('ملف ناقص: أكمِل الجنس وتاريخ الميلاد'), findsOneWidget);
    await tapText(tester, 'ملف ناقص: أكمِل الجنس وتاريخ الميلاد');
    expect(find.text('تعديل بيانات المريض'), findsWidgets);

    await tapText(tester, 'ذكر');
    await tester.enterText(find.byKey(const ValueKey('birth-date')), '1/1/1980');
    await tester.pump();
    expect(find.textContaining('العمر:'), findsOneWidget, reason: 'The age shows as the date is typed');
    await tapText(tester, 'حفظ التعديل');

    expect(store.getPatient('3').profileIncomplete, isFalse);
    expect(find.text('ملف ناقص: أكمِل الجنس وتاريخ الميلاد'), findsNothing);
    expect(find.textContaining('سنة · ذكر'), findsOneWidget);
  });

  testWidgets('the list shows age, sex and incomplete records, and an empty search offers to add the name',
      (tester) async {
    await pumpApp(tester);
    await tester.tap(barItem('المرضى'));
    await tester.pumpAndSettle();
    expect(find.text('ناقص'), findsOneWidget, reason: 'عمر عادل was booked without sex or birth date');
    expect(find.text('34 سنة · أنثى'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'سلمى');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tapText(tester, 'إضافة «سلمى» كمريض جديد');
    expect(find.widgetWithText(TextFormField, 'سلمى'), findsOneWidget);
  });

  testWidgets('adding a name that already exists shows a warning, without blocking', (tester) async {
    await pumpApp(tester);
    await openNewPatientForm(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'الاسم الكامل *'), 'نور سالم');
    await tester.tap(find.widgetWithText(TextFormField, 'رقم الهاتف'));
    await tester.pumpAndSettle();
    expect(find.textContaining('يوجد مريض بالاسم نفسه'), findsOneWidget);
    expect(find.text('فتح ملفه'), findsOneWidget);
  });
}
