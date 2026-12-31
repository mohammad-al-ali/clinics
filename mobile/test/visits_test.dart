import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/l10n/strings.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/theme.dart';
import 'package:clinics_mobile/tooth_picker.dart';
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

Future<void> scrollTo(WidgetTester tester, String text) async {
  await tester.scrollUntilVisible(find.text(text), 200, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  test('FDI helpers follow the dentist\'s view of the patient', () {
    expect(Fdi.chart(primary: false), [[1, 2], [4, 3]]);
    expect(Fdi.chart(primary: true), [[5, 6], [8, 7]]);
    // The patient's right side runs from the back teeth to the midline; the left from the midline out.
    expect(Fdi.teeth(1), ['18', '17', '16', '15', '14', '13', '12', '11']);
    expect(Fdi.teeth(2), ['21', '22', '23', '24', '25', '26', '27', '28']);
    expect(Fdi.teeth(8), ['85', '84', '83', '82', '81']);
    expect(Fdi.parse('٤٦'), '46');
    expect(Fdi.parse('49'), isNull);
    expect(Fdi.parse('56'), isNull);
    expect(Fdi.parse('85'), '85');
  });

  testWidgets('the tooth picker shows every tooth, the patient\'s right on the left, and returns the one tapped', (tester) async {
    await pumpApp(tester);
    ToothChoice? result;
    await tester.pumpWidget(MaterialApp(locale: const Locale('ar'), supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
        theme: clinicsTheme(Brightness.light),
        home: Builder(builder: (context) => Scaffold(body: Center(child: ElevatedButton(
            onPressed: () async => result = await pickTooth(context), child: const Text('فتح')))))));
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    final right = tester.getTopLeft(find.text('11'));
    final left = tester.getTopLeft(find.text('21'));
    final lower = tester.getTopLeft(find.text('46'));
    expect(tester.getTopLeft(find.text('18')).dx, lessThan(right.dx));
    expect(lower.dy, greaterThan(right.dy));
    expect(left.dy, greaterThan(right.dy), reason: 'Each quadrant has its own line');
    await tester.tap(find.text('46'));
    await tester.pumpAndSettle();
    expect(result?.code, '46');
  });

  testWidgets('a visit is saved with procedures, teeth and notes, and appears in the record', (tester) async {
    final store = await pumpApp(tester);
    await tester.tap(find.text('نور سالم'));
    await tester.pumpAndSettle();
    await scrollTo(tester, 'تسجيل مراجعة');
    await tapText(tester, 'تسجيل مراجعة');
    await tapText(tester, 'حشوة');
    await tapText(tester, 'اختر السن');
    await tapText(tester, '46');
    await tapText(tester, 'تأكيد (1)');
    await tapText(tester, 'فحص');
    await tester.enterText(find.widgetWithText(TextField, 'ملاحظات (اختياري)'), 'ألم عند البرودة');
    await tapText(tester, 'حفظ المراجعة');
    expect(find.text('حفظ المراجعة؟'), findsOneWidget);
    expect(store.visits('1'), isEmpty, reason: 'nothing is saved before confirming');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ المراجعة').last);
    await tester.pumpAndSettle();
    await tapText(tester, 'بلا موعد الآن');

    final saved = store.visits('1').single;
    expect([for (final item in saved.procedures) item.text], ['حشوة · 46', 'فحص']);
    expect(saved.notes, 'ألم عند البرودة');
    await tester.tap(find.text('المراجعات'));
    await tester.pumpAndSettle();
    await scrollTo(tester, 'حشوة · 46');
    expect(find.text('حشوة · 46'), findsOneWidget);
  });

  testWidgets('the visit form, tooth picker and record tabs fit phone, tablet and desktop in both themes', (tester) async {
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
        await tester.tap(find.text('نور سالم').first);
        await tester.pumpAndSettle();
        await tapText(tester, 'الملفات');
        expect(tester.takeException(), isNull, reason: '$size $mode files');
        await tapText(tester, 'المراجعات');
        await tapText(tester, 'تسجيل مراجعة');
        await tapText(tester, 'حشوة');
        await tapText(tester, 'اختر السن');
        expect(tester.takeException(), isNull, reason: '$size $mode tooth picker');
        await tapText(tester, '46');
        await tapText(tester, 'تأكيد (1)');
        expect(find.text('السن 46'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size $mode visit form');
      }
    }
  });

  testWidgets('several teeth give one line each, and the tooth chart follows the visit', (tester) async {
    final store = await pumpApp(tester);
    await tester.tap(find.text('نور سالم'));
    await tester.pumpAndSettle();
    await scrollTo(tester, 'تسجيل مراجعة');
    await tapText(tester, 'تسجيل مراجعة');
    await tapText(tester, 'تاج');
    await tapText(tester, 'اختر السن');
    await tapText(tester, '14');
    await tapText(tester, '16');
    await tapText(tester, 'تأكيد (2)');
    await tapText(tester, 'حفظ المراجعة');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ المراجعة').last);
    await tester.pumpAndSettle();
    expect([for (final item in store.visits('1').single.procedures) item.text], ['تاج · 14', 'تاج · 16']);
    final chart = await store.toothChart('1');
    for (final code in ['14', '16']) {
      expect(chart.teeth.where((tooth) => tooth.code == code).single.state, ToothState.crown);
    }
  });

  testWidgets('an empty visit is refused', (tester) async {
    final store = await pumpApp(tester);
    await tester.tap(find.text('نور سالم'));
    await tester.pumpAndSettle();
    await scrollTo(tester, 'تسجيل مراجعة');
    await tapText(tester, 'تسجيل مراجعة');
    await tapText(tester, 'حفظ المراجعة');
    expect(find.text('أضف إجراءً واحدًا على الأقل أو اكتب ملاحظات.'), findsOneWidget);
    expect(store.visits('1'), isEmpty);
  });
}
