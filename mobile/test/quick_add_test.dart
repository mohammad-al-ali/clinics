import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final day = DateTime(2026, 11, 6, 9, 30);

/// The demo with only some permissions, as a secretary or a nurse has.
class _Role extends DemoClinicStore {
  _Role(super.now, this.keys);
  final Set<String> keys;

  @override
  bool can(String permission) => keys.contains(permission);
}

Future<void> pumpApp(WidgetTester tester, {ClinicStore? store, Size size = const Size(390, 844)}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(ClinicsApp(now: () => day, store: store ?? DemoClinicStore(day)));
  await tester.pumpAndSettle();
}

final addButton = find.byTooltip('موعد جديد');
final tray = find.byKey(const Key('quick-add-tray'));
const labels = ['موعد جديد', 'مريض جديد', 'دفعة', 'زيارة'];
Finder inTray(String label) => find.descendant(of: tray, matching: find.text(label));

/// Presses the + button and holds until the tray is open; returns the finger, still down.
Future<TestGesture> hold(WidgetTester tester) async {
  final finger = await tester.startGesture(tester.getCenter(addButton));
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump(const Duration(milliseconds: 250));
  return finger;
}

void main() {
  testWidgets('a tap on + opens a new appointment, and no tray', (tester) async {
    await pumpApp(tester);
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    expect(find.byType(BookingPage), findsOneWidget);
    expect(tray, findsNothing);
  });

  testWidgets('hold, slide onto an option and let go chooses it', (tester) async {
    await pumpApp(tester);
    final finger = await hold(tester);
    expect(tray, findsOneWidget);
    for (final label in labels) {
      expect(inTray(label), findsOneWidget, reason: 'The doctor sees all four');
    }
    expect(find.byType(BookingPage), findsNothing, reason: 'Holding alone does not book');

    await finger.moveTo(tester.getCenter(inTray('مريض جديد')));
    await tester.pump(const Duration(milliseconds: 200));
    await finger.up();
    await tester.pumpAndSettle();

    expect(find.byType(PatientCreatePage), findsOneWidget);
    expect(tray, findsNothing, reason: 'The tray closes when an option is chosen');
  });

  testWidgets('letting go away from every option closes the tray and does nothing', (tester) async {
    await pumpApp(tester);
    final finger = await hold(tester);
    await finger.moveTo(const Offset(40, 150));
    await tester.pump(const Duration(milliseconds: 100));
    await finger.up();
    await tester.pumpAndSettle();

    expect(tray, findsNothing);
    expect(find.byType(BookingPage), findsNothing);
    expect(find.byType(PatientCreatePage), findsNothing);
  });

  testWidgets('letting go on the button itself keeps the tray open for a tap', (tester) async {
    await pumpApp(tester);
    final finger = await hold(tester);
    await finger.up();
    await tester.pumpAndSettle();
    expect(tray, findsOneWidget, reason: 'A mouse or a slow thumb can still choose by tapping');

    await tester.tap(inTray('زيارة'));
    await tester.pumpAndSettle();
    expect(tray, findsNothing);
    // A visit belongs to a patient, so the patient picker comes first.
    expect(find.text('اسم المريض أو رقم الهاتف'), findsOneWidget);
  });

  testWidgets('Escape and a tap outside close an open tray', (tester) async {
    await pumpApp(tester);
    var finger = await hold(tester);
    await finger.up();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tray, findsNothing);

    finger = await hold(tester);
    await finger.up();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(30, 120));
    await tester.pumpAndSettle();
    expect(tray, findsNothing);
    expect(find.byType(BookingPage), findsNothing);
  });

  testWidgets('a secretary is offered no payment and no visit', (tester) async {
    final store = _Role(day, {'APPOINTMENTS_READ', 'APPOINTMENTS_WRITE', 'PATIENTS_READ', 'PATIENTS_WRITE'});
    await pumpApp(tester, store: store);
    final finger = await hold(tester);
    expect(inTray('موعد جديد'), findsOneWidget);
    expect(inTray('مريض جديد'), findsOneWidget);
    expect(inTray('دفعة'), findsNothing, reason: 'D33: a secretary never starts or sees a payment');
    expect(inTray('زيارة'), findsNothing);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a role that cannot book gets the tray from a tap, and one with no action gets no button',
      (tester) async {
    final nurse = _Role(day, {'APPOINTMENTS_READ', 'PATIENTS_READ', 'VISITS_READ', 'VISITS_WRITE'});
    await pumpApp(tester, store: nurse);
    expect(find.byTooltip('إضافة سريعة'), findsOneWidget);
    await tester.tap(find.byTooltip('إضافة سريعة'));
    await tester.pumpAndSettle();
    expect(tray, findsOneWidget);
    expect(inTray('زيارة'), findsOneWidget);
    expect(inTray('موعد جديد'), findsNothing);
    expect(find.byType(BookingPage), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpApp(tester, store: _Role(day, {'APPOINTMENTS_READ', 'PATIENTS_READ'}));
    expect(find.byTooltip('إضافة سريعة'), findsNothing);
    expect(addButton, findsNothing);
  });

  testWidgets('the actions sit on a half circle above the button, the first on the right in Arabic', (tester) async {
    await pumpApp(tester);
    final finger = await hold(tester);
    final centre = tester.getCenter(addButton);
    final spots = [for (final label in labels) tester.getCenter(inTray(label))];
    final tiles = [for (final label in labels) tester.getRect(inTray(label))];
    // Every tile is above the button, and the first one is the right-most.
    for (final tile in tiles) {
      expect(tile.bottom, lessThan(centre.dy), reason: 'The half circle is above the button');
    }
    for (var i = 1; i < spots.length; i++) {
      expect(spots[i].dx, lessThan(spots[i - 1].dx), reason: 'Right to left: the list order of the home tiles');
    }
    // A circle: the two in the middle are higher than the two at the ends, and the ends are level.
    expect(spots[1].dy, lessThan(spots[0].dy));
    expect(spots[2].dy, lessThan(spots[3].dy));
    expect((spots[0].dy - spots[3].dy).abs(), lessThan(3));
    expect((spots[1].dy - spots[2].dy).abs(), lessThan(3));
    // Neighbouring labels do not touch.
    for (var i = 1; i < tiles.length; i++) {
      expect(tiles[i].overlaps(tiles[i - 1]), isFalse, reason: 'Neighbours do not overlap');
    }
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('the half circle stays inside a 360 px screen in light and dark', (tester) async {
    for (final dark in [false, true]) {
      await pumpApp(tester, size: const Size(360, 740));
      if (dark) {
        // Same app, the dark theme from the platform.
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await tester.pumpAndSettle();
      }
      final finger = await hold(tester);
      for (final label in labels) {
        final box = tester.getRect(inTray(label));
        expect(box.left, greaterThanOrEqualTo(0), reason: label);
        expect(box.right, lessThanOrEqualTo(360), reason: label);
        expect(box.top, greaterThanOrEqualTo(0), reason: label);
        expect(box.bottom, lessThan(tester.getTopLeft(addButton).dy), reason: 'Above the button: $label');
      }
      expect(tester.takeException(), isNull);
      await finger.up();
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(30, 120));
      await tester.pumpAndSettle();
    }
  });
}
