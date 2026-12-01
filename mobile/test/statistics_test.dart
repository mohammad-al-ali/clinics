import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final day = DateTime(2026, 11, 6, 9, 30);

Finder stat(String label) => find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.label == label);

void main() {
  test('periods use clinic days, weeks starting on Saturday', () {
    final friday = DateTime(2026, 11, 20, 14);
    expect(StatsPeriod.today.range(friday), (DateTime(2026, 11, 20), DateTime(2026, 11, 20)));
    expect(StatsPeriod.thisWeek.range(friday), (DateTime(2026, 11, 14), DateTime(2026, 11, 20)));
    expect(StatsPeriod.thisWeek.range(DateTime(2026, 11, 14)), (DateTime(2026, 11, 14), DateTime(2026, 11, 14)));
    expect(StatsPeriod.thisMonth.range(friday), (DateTime(2026, 11), DateTime(2026, 11, 20)));
    expect(StatsPeriod.lastMonth.range(friday), (DateTime(2026, 10), DateTime(2026, 10, 31)));
    expect(StatsPeriod.lastMonth.range(DateTime(2026, 1, 5)), (DateTime(2025, 12), DateTime(2025, 12, 31)));
    expect(StatsPeriod.custom.range(friday), isNull);
  });

  testWidgets('statistics count what happened and keep each currency apart', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final store = DemoClinicStore(day);
    store.changeStatus(store.today(day).first, ArrivalStatus.arrived);
    store.recordPayment('1', amount: '50000.00', currency: Currency.syp, date: day);
    store.recordPayment('1', amount: '20.00', currency: Currency.usd, date: day);
    await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('المزيد')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الإحصاءات'));
    await tester.pumpAndSettle();

    expect(stat('الكل: 2'), findsOneWidget);
    expect(stat('وصلوا: 1'), findsOneWidget);
    expect(find.text('50,000 ل.س'), findsOneWidget);
    expect(find.text(r'20 $'), findsOneWidget);

    await tester.tap(find.text('الشهر الماضي'));
    await tester.pumpAndSettle();
    expect(stat('الكل: 0'), findsOneWidget);
    expect(find.text('0 ل.س'), findsOneWidget);
  });
}
