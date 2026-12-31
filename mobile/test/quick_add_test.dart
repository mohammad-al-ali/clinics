import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/main.dart';
import 'dart:ui' show Tristate;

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
const labels = ['موعد جديد', 'مريض جديد', 'دفعة', 'مراجعة', 'مصروف'];
Finder inTray(String label) => find.descendant(of: tray, matching: find.text(label));

/// Whether the action named [label] is the lit one: the choice a finger lifted now would take.
bool lit(WidgetTester tester, String label) =>
    tester.getSemantics(inTray(label)).getSemanticsData().flagsCollection.isSelected == Tristate.isTrue;

/// Presses the + button and holds until the tray is open; returns the finger, still down.
Future<TestGesture> hold(WidgetTester tester) async {
  final finger = await tester.startGesture(tester.getCenter(addButton));
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump(const Duration(milliseconds: 300));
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
      expect(inTray(label), findsOneWidget, reason: 'The doctor sees all five');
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

  testWidgets('a new appointment is lit from the start, and letting go without moving takes it', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester);
    final finger = await hold(tester);
    expect(lit(tester, 'موعد جديد'), isTrue, reason: 'The default is chosen before the finger moves');
    for (final other in labels.skip(1)) {
      expect(lit(tester, other), isFalse, reason: other);
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.byType(BookingPage), findsOneWidget);
    expect(tray, findsNothing);
    semantics.dispose();
  });

  testWidgets('the lit action follows the finger, and nothing is lit over empty space', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester);
    final finger = await hold(tester);

    await finger.moveTo(tester.getCenter(inTray('دفعة')));
    await tester.pump(const Duration(milliseconds: 160));
    expect(lit(tester, 'دفعة'), isTrue);
    expect(lit(tester, 'موعد جديد'), isFalse, reason: 'Only one is lit at a time');

    await finger.moveTo(const Offset(40, 150));
    await tester.pump(const Duration(milliseconds: 160));
    for (final label in labels) {
      expect(lit(tester, label), isFalse, reason: 'Over empty space nothing is chosen: $label');
    }

    // Back on the button the default is lit again.
    await finger.moveTo(tester.getCenter(addButton));
    await tester.pump(const Duration(milliseconds: 160));
    expect(lit(tester, 'موعد جديد'), isTrue);
    await finger.up();
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  testWidgets('a light vibration at each change of the lit action, and none while it stays', (tester) async {
    final vibrations = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') vibrations.add(call.arguments as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await pumpApp(tester);
    final finger = await hold(tester);
    vibrations.clear();

    await finger.moveTo(tester.getCenter(inTray('مريض جديد')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(vibrations, ['HapticFeedbackType.lightImpact'], reason: 'One tick when it moves onto another action');

    await finger.moveBy(const Offset(1, 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(vibrations, hasLength(1), reason: 'Staying on the same action adds nothing');

    await finger.moveTo(tester.getCenter(inTray('مراجعة')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(vibrations, hasLength(2));
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a role with no default action keeps the tray open when the finger is lifted over the button',
      (tester) async {
    final nurse = _Role(day, {'APPOINTMENTS_READ', 'PATIENTS_READ', 'VISITS_READ', 'VISITS_WRITE'});
    await pumpApp(tester, store: nurse);
    final finger = await tester.startGesture(tester.getCenter(find.byTooltip('إضافة سريعة')));
    // Lifted as soon as it opens, while the actions are still flying out from the button: still nothing chosen.
    await tester.pump(const Duration(milliseconds: 330));
    expect(tray, findsOneWidget);
    await finger.up();
    await tester.pumpAndSettle();
    expect(tray, findsOneWidget, reason: 'Nothing is chosen for them; the tray waits for a tap');
    await tester.tap(inTray('مراجعة'));
    await tester.pumpAndSettle();
    expect(tray, findsNothing);
  });

  testWidgets('lifting the finger the moment the half circle opens takes the new appointment', (tester) async {
    await pumpApp(tester);
    final finger = await tester.startGesture(tester.getCenter(addButton));
    await tester.pump(const Duration(milliseconds: 330));
    expect(tray, findsOneWidget);
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.byType(BookingPage), findsOneWidget, reason: 'Not whichever action happens to start nearest');
  });

  testWidgets('Escape and a tap outside close an open tray', (tester) async {
    // A role with no default action, whose tap opens the tray and leaves it open.
    final nurse = _Role(day, {'APPOINTMENTS_READ', 'PATIENTS_READ', 'VISITS_READ', 'VISITS_WRITE'});
    await pumpApp(tester, store: nurse);
    await tester.tap(find.byTooltip('إضافة سريعة'));
    await tester.pumpAndSettle();
    expect(tray, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tray, findsNothing);

    await tester.tap(find.byTooltip('إضافة سريعة'));
    await tester.pumpAndSettle();
    expect(tray, findsOneWidget);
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
    expect(inTray('مراجعة'), findsNothing);
    expect(inTray('مصروف'), findsNothing, reason: 'D107: only whom the doctor grants it');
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
    expect(inTray('مراجعة'), findsOneWidget);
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
    // A circle: it rises to the one in the middle and comes down again, and the ends are level.
    expect(spots[1].dy, lessThan(spots[0].dy));
    expect(spots[2].dy, lessThan(spots[1].dy));
    expect(spots[2].dy, lessThan(spots[3].dy));
    expect(spots[3].dy, lessThan(spots[4].dy));
    // (The lit first action is scaled up about its own centre, so its label sits a little lower.)
    expect((spots[0].dy - spots[4].dy).abs(), lessThan(6));
    // (Labels that are too wide for their tile are scaled down, so their centres differ by a few pixels.)
    expect((spots[1].dy - spots[3].dy).abs(), lessThan(8));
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
      // Let go over empty space: closes without choosing (lifting on the button would open the booking).
      await finger.moveTo(const Offset(30, 120));
      await tester.pump(const Duration(milliseconds: 100));
      await finger.up();
      await tester.pumpAndSettle();
      expect(tray, findsNothing);
    }
  });
}
