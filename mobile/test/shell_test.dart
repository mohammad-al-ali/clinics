import 'dart:convert';

import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/kit.dart' show StatTile, initialsOf;
import 'package:clinics_mobile/l10n/strings.dart';
import 'package:clinics_mobile/l10n/strings_ar.dart';
import 'package:clinics_mobile/theme.dart' show Appearance, appearance, clinicsTheme, defaultHue;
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

Finder barItem(String label) => find.descendant(of: find.byType(ShellBar), matching: find.text(label));

void main() {
  testWidgets('phones get a bottom bar and wider windows a side rail', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    expect(find.byType(ShellBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(barItem('الرئيسية'), findsOneWidget);
    expect(barItem('المواعيد'), findsOneWidget);
    expect(barItem('المرضى'), findsOneWidget);
    expect(barItem('المزيد'), findsOneWidget);

    for (final (size, extended) in [(const Size(768, 1024), false), (const Size(1280, 800), true)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.byType(ShellBar), findsNothing);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, extended, reason: 'Labels sit beside icons from 1024 px');
      // RTL: the rail is on the right, the leading edge.
      expect(tester.getTopLeft(find.byType(NavigationRail)).dx, greaterThan(size.width / 2));
    }
  });

  testWidgets('tabs keep their state, and back returns home first', (tester) async {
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
    expect(tester.widget<ShellBar>(find.byType(ShellBar)).selected, ShellTab.home);
    expect(find.text('المريض التالي'), findsOneWidget);
  });

  testWidgets('the header search opens the patients tab', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    await tester.tap(find.byTooltip('بحث عن مريض'));
    await tester.pumpAndSettle();
    expect(tester.widget<ShellBar>(find.byType(ShellBar)).selected, ShellTab.patients);
    expect(find.text('اسم المريض أو رقم الهاتف'), findsOneWidget);
  });

  testWidgets('the tabs and the account fit phone, tablet and desktop widths in both themes',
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
        expect(find.text('المريض التالي'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size $mode home');

        await tester.tap(find.byTooltip('حسابي').first);
        await tester.pumpAndSettle();
        expect(find.byType(AccountPage), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size $mode account');
        await tester.tap(find.byTooltip('رجوع'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('المواعيد').first);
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

  testWidgets('home shows the day, marks the next patient arrived, and opens the day list', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    expect(find.text('د. سامر الخطيب'), findsOneWidget);
    expect(find.text('صباح الخير'), findsOneWidget);
    expect(find.text('مقبوض اليوم'), findsOneWidget);
    expect(find.descendant(of: tile('بالانتظار'), matching: find.text('2')), findsOneWidget);
    expect(find.text('نور سالم'), findsOneWidget);

    await tester.tap(find.text('وصل المريض'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: tile('بالانتظار'), matching: find.text('1')), findsOneWidget);
    expect(find.text('عمر عادل'), findsOneWidget, reason: 'The next one still waiting takes the card');

    await tester.tap(tile('بالانتظار'));
    await tester.pumpAndSettle();
    expect(tester.widget<ShellBar>(find.byType(ShellBar)).selected, ShellTab.appointments);
  });

  testWidgets('home hides money from an account without the finance permission', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final store = NoMoneyStore(day);
    await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
    await tester.pumpAndSettle();
    expect(find.text('مقبوض اليوم'), findsNothing);
    expect(find.text('دفعة'), findsNothing);
    expect(find.text('وصلوا'), findsOneWidget);
    expect(store.askedForMoney, isFalse, reason: 'It never asks the server for the total');
  });

  testWidgets('the round button books from any tab, on the viewed day from appointments', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    await tester.tap(barItem('المواعيد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('موعد جديد'));
    await tester.pumpAndSettle();
    expect(find.byType(BookingPage), findsOneWidget);
    expect(tester.widget<BookingPage>(find.byType(BookingPage)).day.day, 5);
  });

  testWidgets('the account changes the colour by preset, wheel and keyboard', (tester) async {
    addTearDown(() => appearance.hue = defaultHue);
    await pumpAt(tester, const Size(390, 844));
    await tester.tap(find.byTooltip('حسابي'));
    await tester.pumpAndSettle();
    expect(find.text('+963944000100'), findsOneWidget);
    expect(find.text('تسجيل الخروج'), findsNothing, reason: 'The demo has no sign-in');

    // The look of the app is under «المزيد» now.
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('المظهر والألوان'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المظهر والألوان'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('زمردي'));
    await tester.pumpAndSettle();
    expect((appearance.hue, appearance.solid), (162, true));
    await tester.tap(find.bySemanticsLabel('أخضر'));
    await tester.pumpAndSettle();
    expect((appearance.hue, appearance.solid), (150, false));

    await tester.ensureVisible(find.byType(HueWheel));
    await tester.pumpAndSettle();
    final wheel = tester.getRect(find.byType(HueWheel));
    await tester.tapAt(Offset(wheel.right - 14, wheel.center.dy));
    await tester.pumpAndSettle();
    expect(appearance.hue, 0);
    await tester.tapAt(Offset(wheel.center.dx, wheel.bottom - 14));
    await tester.pumpAndSettle();
    expect(appearance.hue, 90);
  });

  testWidgets('changing the PIN checks the new one and reports success', (tester) async {
    await pumpAt(tester, const Size(390, 1200));
    await tester.tap(find.byTooltip('حسابي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تغيير رمز الدخول'));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'حفظ');
    await tester.enterText(find.widgetWithText(TextField, 'الرمز الحالي'), '40718263');
    await tester.enterText(find.widgetWithText(TextField, 'الرمز الجديد'), '11111111');
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'An obvious PIN is refused');
    await tester.enterText(find.widgetWithText(TextField, 'الرمز الجديد'), '52907134');
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.textContaining('تغيّر رمز الدخول'), findsOneWidget);
  });

  testWidgets('the account photo is chosen, shown, and removed', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final store = DemoClinicStore(day);
    // A one-pixel PNG.
    final picture = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'), supportedLocales: Strings.supportedLocales,
      localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
      theme: clinicsTheme(Brightness.light),
      home: AccountPage(store: store, pickPhoto: (_) async => picture),
    ));
    expect(find.text('س خ'), findsOneWidget);
    await tester.tap(find.byTooltip('تغيير الصورة'));
    await tester.pumpAndSettle();
    expect(find.text('حذف الصورة'), findsNothing, reason: 'There is none yet');
    expect(tester.getSize(find.byType(BottomSheet)).height, lessThan(220), reason: 'The sheet is as tall as its choices');
    await tester.tap(find.text('اختيار من المعرض'));
    await tester.pumpAndSettle();
    expect(store.photo.value, picture);
    expect(find.byType(Image), findsOneWidget);

    await tester.tap(find.byTooltip('تغيير الصورة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف الصورة'));
    await tester.pumpAndSettle();
    expect(store.photo.value, isNull);
    expect(find.text('س خ'), findsOneWidget);
  });

  test('initials skip titles and the article, and short amounts are cut, not rounded up', () {
    expect(initialsOf('د. محمد العلي'), 'م ع');
    expect(initialsOf('رنا'), 'ر');
    expect(initialsOf(' '), '؟');
    final strings = StringsAr();
    expect(shortMoney(strings, '450000.00', Currency.syp), '450 ألف');
    expect(shortMoney(strings, '1299999.00', Currency.syp), '1.2 مليون');
    expect(shortMoney(strings, '999999.00', Currency.syp), '999.9 ألف');
    expect(shortMoney(strings, '20.50', Currency.usd), r'20.50 $');
  });

  test('the chosen look is restored, then saved on every change', () async {
    final look = Appearance();
    final saved = <String>[];
    await look.load(() async => 'dark 55', (text) async => saved.add(text));
    expect((look.mode, look.hue), (ThemeMode.dark, 55));
    look.hue = 370;
    look.mode = ThemeMode.light;
    look.pick(162, solid: true);
    expect(saved, ['dark 10', 'light 10', 'light 162 solid']);
    final again = Appearance();
    await again.load(() async => 'light 162 solid', (_) async {});
    expect((again.hue, again.solid), (162, true));
  });
}

Finder tile(String label) => find.widgetWithText(StatTile, label);

class NoMoneyStore extends DemoClinicStore {
  NoMoneyStore(super.day);
  bool askedForMoney = false;

  @override
  bool can(String permission) => !permission.startsWith('FINANCE');

  @override
  ClinicActivity activity(DateTime from, DateTime to) {
    askedForMoney = true;
    return super.activity(from, to);
  }
}
