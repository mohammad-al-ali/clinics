import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/money.dart';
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

/// The page's own scroll: on a narrow record the row of tabs scrolls too, sideways.
final pageScroll = find.byWidgetPredicate(
    (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down).first;

Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: pageScroll);
  await tester.pumpAndSettle();
}

/// The record shows its parts as tabs; the accounts are on «المال».
Future<void> openMoneyTab(WidgetTester tester) async {
  await tester.ensureVisible(find.text('المال'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('المال'));
  await tester.pumpAndSettle();
}

Future<void> openRecord(WidgetTester tester) async {
  await tester.tap(find.text('نور سالم'));
  await tester.pumpAndSettle();
}

void main() {
  test('amounts are text: parsed from any digits, never rounded, and formatted for reading', () {
    expect(parseAmount('٥٠٫٥'), '50.50');
    expect(parseAmount('1,234'), '1234.00');
    expect(parseAmount('12,5'), '12.50');
    expect(parseAmount(' 75 '), '75.00');
    expect(parseAmount('0'), isNull);
    expect(parseAmount('0.00'), isNull);
    expect(parseAmount('1.234'), isNull);
    expect(parseAmount('-5'), isNull);
    expect(parseAmount('abc'), isNull);
    expect(parseAmount('1234567890123'), isNull);
    expect(formatMoney('50000.00', Currency.syp), '50,000 ل.س');
    expect(formatMoney('20.50', Currency.usd), r'20.50 $');
    expect(balanceText('250000.00', Currency.syp), 'عليه 250,000 ل.س');
    expect(balanceText('-20.00', Currency.usd), r'له 20 $');
    expect(balanceText('0.00', Currency.usd), 'لا رصيد');
    expect(fromCents(toCents('-20.05')), '-20.05');
  });

  test('each currency keeps its own balance, and a reversal restores it', () {
    final store = DemoClinicStore(day);
    store.recordPayment('1', amount: '50000.00', currency: Currency.syp);
    store.addCharge('1', amount: '20.50', currency: Currency.usd);
    expect(store.balances('1'), {Currency.syp: '-50000.00', Currency.usd: '20.50'});
    final payment = store.ledger('1').last;
    store.reverseEntry('1', payment.id, reason: 'خطأ');
    expect(store.balances('1')[Currency.syp], '0.00');
    expect(() => store.reverseEntry('1', payment.id), throwsA(anything), reason: 'only once');
    expect(() => store.reverseEntry('1', store.ledger('1').first.id), throwsA(anything), reason: 'not a reversal');
    expect(() => store.recordPayment('1', amount: '1.234', currency: Currency.usd), throwsA(anything));
  });

  testWidgets('a payment is reviewed, saved, shown on the account, and can be reversed', (tester) async {
    final store = await pumpApp(tester);
    await openRecord(tester);
    await scrollTo(tester, find.text('تسجيل دفعة'));
    await tester.tap(find.text('تسجيل دفعة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '٥٠٠٠٠');
    await tester.pumpAndSettle();
    expect(find.textContaining('الرصيد بعد الدفعة: له 50,000 ل.س'), findsOneWidget);
    await tester.tap(find.text('متابعة وحفظ'));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الدفعة؟'), findsOneWidget);
    expect(store.ledger('1'), isEmpty, reason: 'nothing is saved before confirming');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pumpAndSettle();

    expect(store.balances('1')[Currency.syp], '-50000.00');
    // The confirmation floats over the top of the page, the tabs included, until it times out.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    await openMoneyTab(tester);
    await scrollTo(tester, find.text('له 50,000 ل.س').first);
    expect(find.text('له 50,000 ل.س'), findsWidgets);

    await scrollTo(tester, find.byTooltip('خيارات القيد'));
    await tester.tap(find.byTooltip('خيارات القيد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عكس القيد'));
    await tester.pumpAndSettle();
    expect(find.textContaining('لن يُحذف شيء'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'عكس القيد'));
    await tester.pumpAndSettle();
    expect(store.balances('1')[Currency.syp], '0.00');
    expect(store.ledger('1'), hasLength(2), reason: 'the original stays');
  });

  testWidgets('a payment opens on the only currency owed, else on the last one used', (tester) async {
    addTearDown(() => lastCurrency = Currency.syp);
    for (final (owed, last, expected) in const [
      (<Currency>[Currency.usd], Currency.syp, Currency.usd),
      (<Currency>[Currency.syp], Currency.usd, Currency.syp),
      (<Currency>[Currency.syp, Currency.usd], Currency.usd, Currency.usd),
      (<Currency>[], Currency.usd, Currency.usd),
    ]) {
      lastCurrency = last;
      final store = await pumpApp(tester);
      for (final currency in owed) {
        store.addCharge('1', amount: '30.00', currency: currency);
      }
      await openRecord(tester);
      await scrollTo(tester, find.text('تسجيل دفعة'));
      await tester.tap(find.text('تسجيل دفعة'));
      await tester.pumpAndSettle();
      final choice = tester.widget<CurrencyChoice>(find.byType(CurrencyChoice));
      expect(choice.value, expected, reason: 'owed $owed');
      expect(choice.first ?? lastCurrency, expected, reason: 'listed first, owed $owed');
      // A fresh app for the next case.
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('an invalid amount is refused with a message', (tester) async {
    final store = await pumpApp(tester);
    await openRecord(tester);
    await openMoneyTab(tester);
    await scrollTo(tester, find.text('تعديل الحساب'));
    await tester.tap(find.text('تعديل الحساب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة مستحق'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '1.234');
    await tester.tap(find.text('متابعة وحفظ'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.'), findsOneWidget);
    expect(store.ledger('1'), isEmpty);
  });

  testWidgets('the account, the payment form and the statistics fit phone, tablet and desktop in both themes', (tester) async {
    addTearDown(() => appearance.mode = ThemeMode.system);
    for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
      appearance.mode = mode;
      for (final size in const [Size(360, 640), Size(768, 1024), Size(1280, 720)]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final store = DemoClinicStore(day);
        store.recordPayment('1', amount: '50000.00', currency: Currency.syp, date: day);
        store.addCharge('1', amount: '20.50', currency: Currency.usd);
        await tester.pumpWidget(ClinicsApp(key: ValueKey((size, mode)), now: () => day, store: store));
        await tester.pumpAndSettle();
        await tester.tap(find.text('المرضى').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('نور سالم').first);
        await tester.pumpAndSettle();
        await openMoneyTab(tester);
        expect(tester.takeException(), isNull, reason: '$size $mode account');
        await scrollTo(tester, find.text('تسجيل دفعة'));
        await tester.tap(find.text('تسجيل دفعة'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, '1000');
        await tester.pumpAndSettle();
        expect(find.textContaining('الرصيد بعد الدفعة'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size $mode payment form');
      }
    }
  });

  testWidgets('the statistics screen fits every width in both themes', (tester) async {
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
        await tester.tap(find.text('المزيد').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('الإحصاءات'));
        await tester.pumpAndSettle();
        expect(find.text('المقبوض'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size $mode statistics');
      }
    }
  });

  testWidgets('a visit fee becomes a charge on the account', (tester) async {
    final store = await pumpApp(tester);
    await openRecord(tester);
    await scrollTo(tester, find.text('تسجيل مراجعة'));
    await tester.tap(find.text('تسجيل مراجعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فحص'));
    await tester.pumpAndSettle();
    final fee = find.widgetWithText(TextField, 'أجر المراجعة (اختياري)');
    await tester.ensureVisible(fee);
    await tester.enterText(fee, '75');
    await tester.tap(find.text('دولار'));
    await tester.pumpAndSettle();
    // The fee is taken as paid now unless the doctor says otherwise (D97).
    expect(find.widgetWithText(TextField, '75'), findsNWidgets(2), reason: 'the fee and «المدفوع الآن»');
    await tester.ensureVisible(find.text('لم يدفع الآن'));
    await tester.tap(find.text('لم يدفع الآن'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ المراجعة'));
    await tester.pumpAndSettle();
    expect(find.textContaining(r'سيُضاف أجر 75 $'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ المراجعة').last);
    await tester.pumpAndSettle();
    expect(store.balances('1')[Currency.usd], '75.00');
    expect(store.ledger('1').single.visitId, store.visits('1').single.id);
  });

  testWidgets('a visit fee is paid in the same visit unless the doctor says otherwise', (tester) async {
    final store = await pumpApp(tester);
    await openRecord(tester);
    await scrollTo(tester, find.text('تسجيل مراجعة'));
    await tester.tap(find.text('تسجيل مراجعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فحص'));
    await tester.pumpAndSettle();
    final fee = find.widgetWithText(TextField, 'أجر المراجعة (اختياري)');
    await tester.ensureVisible(fee);
    await tester.enterText(fee, '75');
    await tester.tap(find.text('دولار'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ المراجعة'));
    await tester.pumpAndSettle();
    expect(find.textContaining(r'وستُسجَّل دفعة 75 $'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ المراجعة').last);
    await tester.pumpAndSettle();
    expect(store.balances('1')[Currency.usd], '0.00');
    expect(store.ledger('1').map((entry) => entry.kind), unorderedEquals([LedgerKind.charge, LedgerKind.payment]));
  });
}
