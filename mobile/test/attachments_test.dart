import 'dart:typed_data';

import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final day = DateTime(2026, 11, 6, 9, 30);

// The first bytes decide the type, as on the server.
final png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0]);
final pdf = Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2d, 0x31, 0x2e, 0x34]);

Future<DemoClinicStore> pumpApp(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(() => attachmentPicker = pickFromDevice);
  final store = DemoClinicStore(day);
  await tester.pumpWidget(ClinicsApp(now: () => day, store: store));
  await tester.pumpAndSettle();
  return store;
}

/// The page's own scroll: on a narrow record the row of tabs scrolls too, sideways.
final pageScroll = find.byWidgetPredicate(
    (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down).first;

Future<void> openAddSheet(WidgetTester tester) async {
  await tester.tap(find.text('نور سالم'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('الملفات'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('الملفات'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text('إضافة ملف'), 200, scrollable: pageScroll);
  await tester.tap(find.text('إضافة ملف'));
  await tester.pumpAndSettle();
}

void main() {
  test('the type comes from the first bytes, and the size and type are checked before upload', () {
    expect(attachmentType(png), 'image/png');
    expect(attachmentType(pdf), 'application/pdf');
    expect(attachmentType(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0])), 'image/jpeg');
    expect(attachmentType(Uint8List.fromList([1, 2, 3])), isNull);
    expect(attachmentProblem(png), isNull);
    expect(attachmentProblem(Uint8List(0)), isNotNull);
    expect(attachmentProblem(Uint8List.fromList([1, 2, 3])), 'الأنواع المقبولة: PDF وJPG وPNG.');
    final large = Uint8List(maxAttachmentBytes + 1)..setAll(0, png);
    expect(attachmentProblem(large), contains('5 ميغابايت'));
    expect(sizeText(2048), '2 ك.ب');
    expect(sizeText(3 * 1024 * 1024), '3.0 م.ب');
  });

  testWidgets('a picked file is uploaded and listed; a wrong type is refused before upload', (tester) async {
    final store = await pumpApp(tester);
    attachmentPicker = (source) async => (name: 'أشعة.png', bytes: png);
    await openAddSheet(tester);
    await tester.tap(find.text('من الملفات'));
    await tester.pumpAndSettle();
    expect(store.attachments('1').single.filename, 'أشعة.png');
    expect(store.attachments('1').single.mediaType, 'image/png');
    await tester.scrollUntilVisible(find.text('أشعة.png'), 200, scrollable: pageScroll);
    expect(find.text('أشعة.png'), findsOneWidget);

    attachmentPicker = (source) async => (name: 'ملف.exe', bytes: Uint8List.fromList([1, 2, 3, 4]));
    await tester.ensureVisible(find.text('إضافة ملف'));
    await tester.drag(pageScroll, const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة ملف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('من الملفات'));
    await tester.pumpAndSettle();
    expect(find.text('الأنواع المقبولة: PDF وJPG وPNG.'), findsOneWidget);
    expect(store.attachments('1'), hasLength(1), reason: 'nothing was uploaded');
  });

  testWidgets('a cancelled pick changes nothing', (tester) async {
    final store = await pumpApp(tester);
    attachmentPicker = (source) async => null;
    await openAddSheet(tester);
    await tester.tap(find.text('التقاط صورة'));
    await tester.pumpAndSettle();
    expect(store.attachments('1'), isEmpty);
  });
}
