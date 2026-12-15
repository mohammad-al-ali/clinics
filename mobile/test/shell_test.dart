import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/theme.dart' show appearance;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final day = DateTime(2026, 11, 6, 9, 30);

Future<void> pumpAt(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(ClinicsApp(now: () => day, store: DemoClinicStore(day)));
  await tester.pumpAndSettle();
}

Finder barItem(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

void main() {
  testWidgets('phones get a bottom bar and wider windows a side rail', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(barItem('المواعيد'), findsOneWidget);
    expect(barItem('المرضى'), findsOneWidget);
    expect(barItem('المزيد'), findsOneWidget);

    for (final (size, extended) in [(const Size(768, 1024), false), (const Size(1280, 800), true)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsNothing);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, extended, reason: 'Labels sit beside icons from 1024 px');
      // RTL: the rail is on the right, the leading edge.
      expect(tester.getTopLeft(find.byType(NavigationRail)).dx, greaterThan(size.width / 2));
    }
  });

  testWidgets('tabs keep their state, and back returns to appointments first', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    await tester.tap(barItem('المرضى'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'نور');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(barItem('المواعيد'));
    await tester.pumpAndSettle();
    expect(find.text('مواعيد العيادة'), findsOneWidget);
    await tester.tap(barItem('المرضى'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'نور'), findsOneWidget, reason: 'The query survives switching tabs');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
    expect(find.text('مواعيد العيادة'), findsOneWidget);
  });

  testWidgets('the header search opens the patients tab', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    await tester.tap(find.byTooltip('بحث عن مريض'));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
    expect(find.text('اسم المريض أو رقم الهاتف'), findsOneWidget);
  });

  testWidgets('the appointments and patients tabs fit phone, tablet and desktop widths in both themes',
      (tester) async {
    addTearDown(() => appearance.mode = ThemeMode.system);
    for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
      appearance.mode = mode;
      for (final size in const [Size(360, 640), Size(768, 1024), Size(1280, 720)]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final store = DemoClinicStore(day);
        // A cancellation adds the fifth counter, the narrowest tiles.
        store.changeStatus(store.today(day).last, ArrivalStatus.cancelled, statusNote: 'سافر');
        await tester.pumpWidget(ClinicsApp(key: ValueKey((size, mode)), now: () => day, store: store));
        await tester.pumpAndSettle();
        expect(find.text('ملغاة'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size $mode appointments');

        await tester.tap(find.text('المرضى').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size $mode patients');
        await tester.enterText(find.byType(TextField), 'لا أحد بهذا الاسم');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        expect(find.text('لم نجد مريضًا بهذا الاسم أو الرقم.'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size $mode no patients');
      }
    }
  });

  testWidgets('the more tab offers about and no sign-out in the demo', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    await tester.tap(barItem('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('حول التطبيق'), findsOneWidget);
    expect(find.text('تسجيل الخروج'), findsNothing);
    expect(find.text('ماذا يستطيع المساعد؟'), findsNothing, reason: 'The demo has no assistant');
  });
}
