import 'dart:convert';
import 'dart:io';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/floating.dart';
import 'package:clinics_mobile/l10n/strings.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/patients/tooth_chart.dart';
import 'package:clinics_mobile/patients/tooth_look.dart';
import 'package:clinics_mobile/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

final day = DateTime(2026, 11, 6, 9, 30);

/// Remembers what the sheet saved, and can refuse the next save.
class RecordingStore extends DemoClinicStore {
  RecordingStore() : super(day);

  final saves = <({String tooth, ToothState state, List<ToothSurface> surfaces, String? note, int version})>[];
  ApiFailure? failNext;

  @override
  Tooth saveTooth(String patientId, String tooth, {required ToothState state,
      List<ToothSurface> surfaces = const [], String? note, required int version}) {
    saves.add((tooth: tooth, state: state, surfaces: surfaces, note: note, version: version));
    if (failNext case final failure?) {
      failNext = null;
      throw failure;
    }
    return super.saveTooth(patientId, tooth, state: state, surfaces: surfaces, note: note, version: version);
  }
}

/// A caller who may read visits and the chart but not change them, as a secretary.
class ReadOnlyStore extends RecordingStore {
  @override
  bool can(String permission) => permission != 'VISITS_WRITE';
}

class NoVisitsStore extends DemoClinicStore {
  NoVisitsStore() : super(day);

  @override
  bool can(String permission) => !permission.startsWith('VISITS_');
}

Future<void> setSize(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetViewInsets);
}

/// The chart alone on a page, the way the patient record places it.
Future<void> pumpChart(WidgetTester tester, ClinicStore store,
    {Size size = const Size(390, 844), Brightness brightness = Brightness.light, String patientId = '1'}) async {
  await setSize(tester, size);
  final patient = await store.getPatient(patientId);
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('ar'), supportedLocales: Strings.supportedLocales,
    localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
    theme: clinicsTheme(brightness),
    home: Scaffold(body: SingleChildScrollView(child: ToothChartCard(store: store, patient: patient))),
  ));
  await tester.pumpAndSettle();
}

Finder cell(String code) =>
    find.byWidgetPredicate((widget) => widget is Pressable && (widget.label?.startsWith('السن $code:') ?? false));

String cellLabel(WidgetTester tester, String code) => tester.widget<Pressable>(cell(code)).label!;

Finder chip(String label) => find.widgetWithText(Pressable, label);

Future<void> tapCell(WidgetTester tester, String code) async {
  await tester.ensureVisible(cell(code));
  await tester.pumpAndSettle();
  await tester.tap(cell(code));
  await tester.pumpAndSettle();
}

Future<void> tapChip(WidgetTester tester, String label) async {
  await tester.ensureVisible(chip(label));
  await tester.pumpAndSettle();
  await tester.tap(chip(label));
  await tester.pumpAndSettle();
}

Future<void> tapSave(WidgetTester tester, [String label = 'حفظ حالة السن']) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

/// The first demo patient's chart, as the demo store holds it.
const examined = {
  '11': 'سليم', '16': 'محشو', '18': 'مفقود', '25': 'زرعة', '26': 'تاج', '36': 'نخر، يحتاج علاجًا',
  '38': 'يحتاج قلع، يحتاج علاجًا', '46': 'معالجة جذور', '47': 'نخر، يحتاج علاجًا',
};

List<String> permanentCodes() => [for (var q = 1; q <= 4; q++) for (var p = 1; p <= 8; p++) '$q$p'];

void main() {
  final yaml = File('../backend/openapi.yaml').readAsStringSync().replaceAll('\r\n', '\n');

  group('tooth chart requests follow openapi.yaml', () {
    late List<http.Request> requests;
    late ApiClinicStore store;

    Map<String, Object?> row(String code, String state, {List<String> surfaces = const [], String? note, int version = 1}) => {
      'tooth': code, 'state': state, 'surfaces': surfaces, if (note != null) 'note': note,
      'needsTreatment': state == 'CARIES', 'updatedAt': '2026-11-08T07:30:00Z', 'version': version,
    };

    http.Response json(Object? value, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(value)), status,
        headers: {'content-type': 'application/json'});

    setUp(() {
      requests = [];
      final api = ClinicApi(origin: Uri.parse('https://clinic.example.test/'), client: MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') return json({'token': 't', 'headerName': 'X-CSRF-TOKEN'});
        requests.add(request);
        final path = request.url.path;
        if (request.method == 'GET' && path.endsWith('/history')) {
          return json([
            {'version': 2, 'state': 'CARIES', 'surfaces': ['OCCLUSAL'], 'note': 'عميق', 'savedAt': '2026-11-08T07:30:00Z',
              'savedBy': 'د. سامر'},
            {'version': 1, 'state': 'FUTURE_STATE', 'surfaces': [], 'savedAt': '2026-10-08T07:30:00Z', 'savedBy': 'د. سامر'},
            {'version': 1, 'state': 'SOUND', 'surfaces': [], 'savedAt': '2026-10-08T07:30:00Z', 'savedBy': 'ليلى'},
          ]);
        }
        if (request.method == 'GET') {
          return json({'teeth': [
            row('46', 'ROOT_CANAL'),
            row('36', 'CARIES', surfaces: ['OCCLUSAL', 'DISTAL', 'NEW_SURFACE'], note: 'عميق', version: 2),
            row('37', 'FUTURE_STATE'),
          ]});
        }
        if (path.endsWith('/37')) return json({'code': 'STALE_VERSION', 'message': 'x'}, 409);
        return json(row(path.split('/').last, (jsonDecode(request.body) as Map)['state'] as String, version: 3));
      }));
      addTearDown(api.close);
      store = ApiClinicStore(api, {'name': 'عيادة', 'timezone': 'Asia/Baghdad', 'permissions': ['VISITS_READ', 'VISITS_WRITE']});
    });

    test('the chart is read from the patient\'s tooth-chart and keeps only the teeth it understands', () async {
      final chart = await store.toothChart('p1');
      expect((requests.single.method, requests.single.url.path), ('GET', '/api/patients/p1/tooth-chart'));
      expect([for (final tooth in chart.teeth) tooth.code], ['36', '46'], reason: 'Ordered by code; an unknown state is skipped');
      final tooth = chart['36']!;
      expect(tooth.state, ToothState.caries);
      expect(tooth.surfaces, [ToothSurface.distal, ToothSurface.occlusal], reason: 'In the order of the enum; an unknown surface is dropped');
      expect((tooth.note, tooth.needsTreatment, tooth.version), ('عميق', true, 2));
      expect(tooth.updatedAt.hour, 10, reason: 'Shown in the clinic\'s time: 07:30 UTC is 10:30 in Baghdad');
      expect(chart['16'], isNull, reason: 'A tooth with no entry was never examined');
    });

    test('saving sends the state, the surfaces by name, the trimmed note, and the version read', () async {
      final saved = await store.saveTooth('p1', '36', state: ToothState.caries,
          surfaces: [ToothSurface.occlusal, ToothSurface.distal], note: ' عميق ', version: 2);
      final request = requests.single;
      expect((request.method, request.url.path), ('PUT', '/api/patients/p1/tooth-chart/36'));
      expect(request.headers['X-CSRF-TOKEN'], 't');
      expect(request.headers['Content-Type'], contains('application/json'));
      expect(jsonDecode(request.body), {'state': 'CARIES', 'surfaces': ['DISTAL', 'OCCLUSAL'], 'note': 'عميق', 'version': 2});
      expect((saved.code, saved.version), ('36', 3));

      await store.saveTooth('p1', '18', state: ToothState.missing, note: '  ', version: 0);
      expect(jsonDecode(requests.last.body), {'state': 'MISSING', 'surfaces': <String>[], 'version': 0},
          reason: 'A blank note is left out; a tooth with no entry is version 0');
    });

    test('a save sends only the fields of ToothInput, with the required ones', () async {
      await store.saveTooth('p1', '36', state: ToothState.filled, surfaces: [ToothSurface.mesial], note: 'ن', version: 1);
      final block = RegExp(r'    ToothInput:\n((?:      [^\n]*\n|        [^\n]*\n)+)').firstMatch(yaml)!.group(1)!;
      final properties = {for (final line in block.split('\n')) ?RegExp(r'^        (\w+): ').firstMatch(line)?.group(1)};
      final required = RegExp(r'required: \[([^\]]+)\]').firstMatch(block)!.group(1)!.split(',').map((key) => key.trim());
      final sent = (jsonDecode(requests.single.body) as Map).keys.toSet();
      expect(properties, containsAll(sent), reason: 'additionalProperties is false');
      expect(sent, containsAll(required));
      expect(yaml, contains('  /api/patients/{id}/tooth-chart/{tooth}:'));
      expect(yaml, contains('operationId: saveTooth'));
    });

    test('a stale version is a STALE_VERSION failure', () async {
      await expectLater(store.saveTooth('p1', '37', state: ToothState.filled, version: 1),
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'STALE_VERSION')));
    });

    test('the history of a tooth keeps its order, who, and when', () async {
      final changes = await store.toothHistory('p1', '36');
      expect((requests.single.method, requests.single.url.path), ('GET', '/api/patients/p1/tooth-chart/36/history'));
      expect([for (final change in changes) (change.version, change.state, change.savedBy)],
          [(2, ToothState.caries, 'د. سامر'), (1, ToothState.sound, 'ليلى')]);
      expect(changes.first.note, 'عميق');
    });
  });

  group('the demo store behaves like the server', () {
    test('a new tooth is version 0, and a stale version is refused', () {
      final store = DemoClinicStore(day);
      expect(store.toothChart('1')['12'], isNull);
      final saved = store.saveTooth('1', '12', state: ToothState.filled, surfaces: const [ToothSurface.mesial], version: 0);
      expect(saved.version, 1);
      expect(() => store.saveTooth('1', '12', state: ToothState.caries, version: 0),
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'STALE_VERSION')));
      expect(store.saveTooth('1', '12', state: ToothState.caries, version: 1).version, 2);
      expect(store.toothHistory('1', '12').map((change) => change.version), [2, 1], reason: 'Newest first');
    });

    test('the same request sent again returns the stored tooth, and surfaces are refused for MISSING and IMPLANT', () {
      final store = DemoClinicStore(day);
      final first = store.saveTooth('1', '12', state: ToothState.filled, version: 0);
      expect(store.saveTooth('1', '12', state: ToothState.filled, version: 0).version, first.version);
      expect(store.toothHistory('1', '12'), hasLength(1));
      for (final state in const [ToothState.missing, ToothState.implant]) {
        expect(() => store.saveTooth('1', '13', state: state, surfaces: const [ToothSurface.occlusal], version: 0),
            throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'VALIDATION_FAILED')));
      }
      expect(() => store.saveTooth('1', '14', state: ToothState.filled, note: 'ن' * 301, version: 0), throwsA(isA<ApiFailure>()));
    });
  });

  test('every state has its own icon, so colour is never the only sign', () {
    expect({for (final state in ToothState.values) state.icon}, hasLength(ToothState.values.length));
    expect(arabicDigits(30), '٣٠');
  });

  testWidgets('the chart shows 32 permanent teeth: examined ones with their state, the rest as not examined, never sound',
      (tester) async {
    await pumpChart(tester, DemoClinicStore(day));
    for (final code in permanentCodes()) {
      expect(cell(code), findsOneWidget, reason: 'tooth $code');
      final icons = find.descendant(of: cell(code), matching: find.byType(Icon));
      if (examined.containsKey(code)) {
        expect(cellLabel(tester, code), 'السن $code: ${examined[code]}');
        expect(icons, findsOneWidget, reason: 'An examined tooth carries its state\'s icon');
      } else {
        expect(cellLabel(tester, code), 'السن $code: لم يُفحص');
        expect(icons, findsNothing, reason: 'A tooth never examined has no icon and is not drawn as sound');
      }
    }
    expect(find.byWidgetPredicate((widget) => widget is Pressable && (widget.label?.endsWith(': سليم') ?? false)),
        findsOneWidget, reason: 'Only tooth 11 was recorded as sound');
    expect(cell('55'), findsNothing, reason: 'Primary teeth are on the other side of the switch');
    expect(find.text('أعلى يمين المريض'), findsOneWidget);
    expect(find.text('أسفل يسار المريض'), findsOneWidget);
  });

  testWidgets('the summary counts each state in Arabic digits, and a count filters the chart', (tester) async {
    await pumpChart(tester, DemoClinicStore(day));
    expect(find.text('٢ نخور'), findsOneWidget);
    expect(find.text('١ محشو'), findsOneWidget);
    expect(find.text('١ يحتاج قلع'), findsOneWidget);
    expect(find.text('١ تاج'), findsOneWidget);
    expect(find.text('ما يحتاج علاجًا (٣)'), findsOneWidget);

    double opacityOf(String code) => tester.widgetList<Opacity>(find.ancestor(of: cell(code), matching: find.byType(Opacity)))
        .map((widget) => widget.opacity).reduce((a, b) => a < b ? a : b);
    expect(opacityOf('16'), 1);
    await tester.tap(find.text('٢ نخور'));
    await tester.pumpAndSettle();
    expect([for (final code in ['36', '47']) opacityOf(code)], [1, 1]);
    expect([for (final code in ['16', '38', '12']) opacityOf(code)], [0.3, 0.3, 0.3], reason: 'The others fade');
    await tester.tap(find.text('٢ نخور'));
    await tester.pumpAndSettle();
    expect(opacityOf('16'), 1, reason: 'The same count again clears the filter');

    await tester.tap(find.text('ما يحتاج علاجًا (٣)'));
    await tester.pumpAndSettle();
    expect([for (final code in ['36', '47', '38']) opacityOf(code)], [1, 1, 1]);
    expect([for (final code in ['16', '46', '11']) opacityOf(code)], [0.3, 0.3, 0.3]);
  });

  testWidgets('the switch shows the primary teeth, which have their own cells', (tester) async {
    await pumpChart(tester, DemoClinicStore(day));
    await tester.tap(find.text('لبنية'));
    await tester.pumpAndSettle();
    for (final code in ['51', '55', '61', '65', '71', '75', '81', '85']) {
      expect(cellLabel(tester, code), 'السن $code: لم يُفحص');
    }
    expect(cell('16'), findsNothing);
    expect(find.byWidgetPredicate((widget) => widget is Pressable && (widget.label?.startsWith('السن ') ?? false)), findsNWidgets(20));
  });

  testWidgets('the dentition follows the chart, then the age: a small child starts on the primary teeth', (tester) async {
    final store = DemoClinicStore(day);
    final child = store.createPatient(PatientDetails(name: 'ريم', phone: '000-000-0404', sex: Sex.female,
        birthDate: DateTime(2023, 5, 1)));
    await pumpChart(tester, store, patientId: child.id);
    expect(cell('55'), findsOneWidget);
    expect(cell('16'), findsNothing);

    store.saveTooth('3', '54', state: ToothState.caries, version: 0);
    await pumpChart(tester, store, patientId: '3');
    expect(cell('54'), findsOneWidget, reason: 'Only primary teeth were examined');
    expect(find.text('١ نخر'), findsOneWidget);

    await pumpChart(tester, store, patientId: '2');
    expect(cell('16'), findsOneWidget, reason: 'An adult, or someone with no birth date, starts on the permanent teeth');
  });

  testWidgets('an empty chart says nothing was examined and still shows every tooth', (tester) async {
    await pumpChart(tester, DemoClinicStore(day), patientId: '3');
    expect(find.text('لم يُفحص أي سن بعد. اضغط على سن لتسجيل حالته.'), findsOneWidget);
    for (final code in permanentCodes()) {
      expect(cellLabel(tester, code), 'السن $code: لم يُفحص');
    }
  });

  testWidgets('a failed load says so, and the retry loads the chart', (tester) async {
    final store = _FlakyChartStore();
    await pumpChart(tester, store);
    expect(find.text('تعذّر تحميل مخطط الأسنان.'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(cell('36'), findsOneWidget);
  });

  group('the sheet of one tooth', () {
    testWidgets('opens on a tap with the tooth, its state, its surfaces, and its history', (tester) async {
      await pumpChart(tester, RecordingStore());
      await tapCell(tester, '36');
      expect(find.text('السن 36'), findsOneWidget);
      expect(find.text('أسفل يسار المريض'), findsWidgets);
      for (final state in ToothState.values) {
        expect(chip(state.label), findsWidgets, reason: state.wire);
      }
      expect(tester.widget<Pressable>(chip('نخر')).selected, isTrue, reason: 'The current state is chosen');
      expect(tester.widget<Pressable>(chip('محشو')).selected, isFalse);
      for (final surface in ToothSurface.values) {
        final cross = find.byWidgetPredicate((widget) => widget is Pressable && widget.label == '${surface.letter} ${surface.label}');
        expect(cross, findsOneWidget);
        expect(tester.widget<Pressable>(cross).selected, const [ToothSurface.occlusal, ToothSurface.distal].contains(surface));
      }
      expect(find.textContaining('نخر · د. سامر الخطيب'), findsOneWidget);
      expect(find.textContaining('سليم · د. سامر الخطيب'), findsOneWidget, reason: 'The earlier change is in the history too');
      expect(find.text('عميق'), findsWidgets);
      expect(find.text('تسجيل معالجة'), findsOneWidget);
    });

    testWidgets('the cross puts mesial towards the midline, as the chart does', (tester) async {
      await pumpChart(tester, RecordingStore());
      Finder surface(ToothSurface value) => find.byWidgetPredicate(
          (widget) => widget is Pressable && widget.label == '${value.letter} ${value.label}');
      await tapCell(tester, '16');
      expect(tester.getCenter(surface(ToothSurface.mesial)).dx, greaterThan(tester.getCenter(surface(ToothSurface.distal)).dx),
          reason: 'On the patient\'s right the midline is at the right of the chart');
      expect(tester.getCenter(surface(ToothSurface.buccal)).dy, lessThan(tester.getCenter(surface(ToothSurface.occlusal)).dy));
      expect(tester.getCenter(surface(ToothSurface.lingual)).dy, greaterThan(tester.getCenter(surface(ToothSurface.occlusal)).dy));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tapCell(tester, '36');
      expect(tester.getCenter(surface(ToothSurface.mesial)).dx, lessThan(tester.getCenter(surface(ToothSurface.distal)).dx));
    });

    testWidgets('choosing a state for a tooth never examined saves it as version 0', (tester) async {
      final store = RecordingStore();
      await pumpChart(tester, store);
      await tapCell(tester, '12');
      expect(find.text('اختر حالة السن ثم احفظ.'), findsOneWidget);
      expect(tester.widget<Pressable>(find.ancestor(of: find.text('حفظ حالة السن'), matching: find.byType(Pressable)).first).onTap,
          isNull, reason: 'Nothing to save before a state is chosen');
      await tapChip(tester, 'محشو');
      await tester.tap(find.byWidgetPredicate((widget) => widget is Pressable && widget.label == 'O ${ToothSurface.occlusal.label}'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'حشوة ضوئية');
      await tapSave(tester);

      final save = store.saves.single;
      expect((save.tooth, save.state, save.note, save.version), ('12', ToothState.filled, 'حشوة ضوئية', 0));
      expect(save.surfaces, [ToothSurface.occlusal]);
      expect(find.text('حفظ حالة السن'), findsNothing, reason: 'The sheet closes');
      expect(find.text('حُفظت حالة السن 12'), findsOneWidget);
      expect(cellLabel(tester, '12'), 'السن 12: محشو', reason: 'The chart under it reloads');
      expect(store.toothChart('1')['12']!.version, 1);
    });

    testWidgets('changing an examined tooth sends the version it was read at', (tester) async {
      final store = RecordingStore();
      await pumpChart(tester, store);
      await tapCell(tester, '36');
      expect(tester.widget<Pressable>(find.ancestor(of: find.text('حفظ حالة السن'), matching: find.byType(Pressable)).first).onTap,
          isNull, reason: 'Unchanged, there is nothing to save');
      await tapChip(tester, 'محشو');
      await tapSave(tester);
      expect(store.saves.single.version, 2);
      expect(store.saves.single.state, ToothState.filled);
      expect(store.saves.single.surfaces, [ToothSurface.distal, ToothSurface.occlusal]);
      expect(store.saves.single.note, 'عميق');
      expect(cellLabel(tester, '36'), 'السن 36: محشو');
      expect(store.toothHistory('1', '36').map((change) => change.version), [3, 2, 1]);
    });

    testWidgets('a missing tooth or an implant takes no surfaces', (tester) async {
      final store = RecordingStore();
      await pumpChart(tester, store);
      await tapCell(tester, '36');
      Finder surface(ToothSurface value) => find.byWidgetPredicate(
          (widget) => widget is Pressable && widget.label == '${value.letter} ${value.label}');
      expect(tester.widget<Pressable>(surface(ToothSurface.mesial)).onTap, isNotNull);
      for (final state in const [ToothState.missing, ToothState.implant]) {
        await tapChip(tester, state.label);
        expect(find.text('لا أسطح لسن مفقود أو زرعة.'), findsOneWidget);
        for (final value in ToothSurface.values) {
          expect(tester.widget<Pressable>(surface(value)).onTap, isNull, reason: '${state.wire} ${value.wire}');
          expect(tester.widget<Pressable>(surface(value)).selected, isFalse, reason: 'The marked ones are cleared');
        }
      }
      await tapSave(tester);
      expect(store.saves.single.state, ToothState.implant);
      expect(store.saves.single.surfaces, isEmpty);
    });

    testWidgets('a caller who cannot write visits sees the sheet read-only, with no save', (tester) async {
      final store = ReadOnlyStore();
      await pumpChart(tester, store);
      await tapCell(tester, '36');
      expect(find.text('السن 36'), findsOneWidget);
      expect(find.text('للعرض فقط: لا تملك صلاحية تسجيل المراجعات.'), findsOneWidget);
      expect(find.text('حفظ حالة السن'), findsNothing);
      expect(find.text('تسجيل معالجة'), findsNothing);
      expect(tester.widget<Pressable>(chip('نخر')).selected, isTrue, reason: 'The state is still shown');
      expect(tester.widget<Pressable>(chip('محشو')).onTap, isNull);
      expect(find.textContaining('نخر · د. سامر الخطيب'), findsOneWidget, reason: 'The history is readable');
      await tester.tap(chip('محشو'));
      await tester.pumpAndSettle();
      expect(store.saves, isEmpty);
    });

    testWidgets('a stale version reloads the tooth, says so, and the next save goes through', (tester) async {
      final store = RecordingStore();
      await pumpChart(tester, store);
      await tapCell(tester, '36');
      // Someone else changes the tooth while the sheet is open.
      store.saveTooth('1', '36', state: ToothState.filled, version: 2);
      store.saves.clear();

      await tapChip(tester, 'مكسور');
      await tapSave(tester);
      expect(store.saves.single.version, 2);
      expect(find.text('تغيّرت بيانات هذا السن منذ فتحته. حُدِّث المخطط؛ راجع الحالة ثم احفظ.'), findsOneWidget);
      expect(find.text('حفظ حالة السن'), findsOneWidget, reason: 'The sheet stays open');
      expect(tester.widget<Pressable>(chip('محشو')).selected, isTrue, reason: 'It shows what is stored now');
      expect(cellLabel(tester, '36'), 'السن 36: محشو', reason: 'The chart reloaded too');

      await tapChip(tester, 'مكسور');
      await tapSave(tester);
      expect(store.saves.last.version, 3);
      expect(store.toothChart('1')['36']!.state, ToothState.fractured);
    });

    testWidgets('a failed network keeps the sheet open with the message and a retry that saves the same thing', (tester) async {
      final store = RecordingStore();
      await pumpChart(tester, store);
      await tapCell(tester, '12');
      await tapChip(tester, 'نخر');
      store.failNext = const ApiFailure('NETWORK', 'تعذّر الاتصال بالخادم. تحقق من الاتصال وحاول مجددًا.', uncertain: true);
      await tapSave(tester);
      expect(find.text('تعذّر الاتصال بالخادم. تحقق من الاتصال وحاول مجددًا.'), findsOneWidget);
      expect(find.text('السن 12'), findsOneWidget, reason: 'The sheet stays open');
      expect(find.text('حفظ حالة السن'), findsNothing);

      await tapSave(tester, 'إعادة المحاولة');
      expect(store.saves.map((save) => (save.state, save.version)), [(ToothState.caries, 0), (ToothState.caries, 0)]);
      expect(store.toothChart('1')['12']!.state, ToothState.caries);
      expect(find.text('إعادة المحاولة'), findsNothing, reason: 'The sheet closes after the retry');
    });

    testWidgets('a refused save shows the server\'s message and keeps the sheet', (tester) async {
      final store = RecordingStore();
      await pumpChart(tester, store);
      await tapCell(tester, '12');
      await tapChip(tester, 'نخر');
      store.failNext = ApiFailure('VALIDATION_FAILED', apiMessage('VALIDATION_FAILED')!);
      await tapSave(tester);
      expect(find.text('راجع الحقول المطلوبة وصيغتها.'), findsOneWidget);
      expect(find.text('حفظ حالة السن'), findsOneWidget, reason: 'Not a network failure, so the label stays');
    });

    testWidgets('Escape and the close button close it without saving', (tester) async {
      final store = RecordingStore();
      await pumpChart(tester, store);
      await tapCell(tester, '12');
      await tapChip(tester, 'محشو');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('السن 12'), findsNothing);
      await tapCell(tester, '12');
      expect(find.text('السن 12'), findsOneWidget);
      await tester.tap(find.byTooltip('إغلاق'));
      await tester.pumpAndSettle();
      expect(find.text('السن 12'), findsNothing);
      expect(store.saves, isEmpty);
    });

    testWidgets('the note stays above the keyboard', (tester) async {
      await pumpChart(tester, RecordingStore(), size: const Size(360, 640));
      await tapCell(tester, '36');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byType(TextField)).bottom, lessThanOrEqualTo(640 - 300));
      expect(find.text('حفظ حالة السن'), findsOneWidget);
      expect(tester.getRect(find.text('حفظ حالة السن')).bottom, lessThanOrEqualTo(640 - 300));
    });

    testWidgets('«تسجيل معالجة» opens the visit form with this tooth', (tester) async {
      final store = RecordingStore();
      await pumpChart(tester, store);
      await tapCell(tester, '36');
      await tester.tap(find.text('تسجيل معالجة'));
      await tester.pumpAndSettle();
      expect(find.text('المعالجات التي تضيفها هنا تُسجَّل على السن 36.'), findsOneWidget);
      expect(find.text('إضافة إلى خطة العلاج'), findsNothing, reason: 'Treatment plans do not exist yet');

      await tester.tap(find.widgetWithText(Pressable, 'حشوة'));
      await tester.pumpAndSettle();
      expect(find.text('السن 36'), findsOneWidget, reason: 'The new row starts on the tooth');
      await tester.tap(find.text('حفظ المراجعة'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ المراجعة'));
      await tester.pumpAndSettle();
      final visit = store.visits('1').single;
      expect([for (final item in visit.procedures) (item.description, item.toothCode)], [('حشوة', '36')]);
    });
  });

  group('the chart fits the window', () {
    testWidgets('a phone shows four rows with every tooth at least 44 wide and tall', (tester) async {
      for (final width in const [360.0, 375.0, 390.0, 412.0, 600.0]) {
        await pumpChart(tester, DemoClinicStore(day), size: Size(width, 800));
        final tops = <double>{};
        for (final code in permanentCodes()) {
          final box = tester.getRect(cell(code));
          expect(box.width, greaterThanOrEqualTo(44), reason: '$code at $width');
          expect(box.height, greaterThanOrEqualTo(44), reason: '$code at $width');
          expect(box.right, lessThanOrEqualTo(width + 0.01), reason: '$code at $width');
          tops.add(box.top.roundToDouble());
        }
        expect(tops, hasLength(4), reason: 'One row for each quadrant at $width');
        // The patient's right is on the viewer's left, whatever the text direction.
        expect(tester.getCenter(cell('18')).dx, lessThan(tester.getCenter(cell('11')).dx));
        expect(tester.getCenter(cell('21')).dx, lessThan(tester.getCenter(cell('28')).dx));
        expect(tester.getCenter(cell('48')).dx, lessThan(tester.getCenter(cell('41')).dx));
        expect(tester.takeException(), isNull, reason: 'overflow at $width');
      }
    });

    testWidgets('a wide window shows the two arches with the patient\'s sides named', (tester) async {
      for (final width in const [720.0, 768.0, 1280.0]) {
        await pumpChart(tester, DemoClinicStore(day), size: Size(width, 800));
        final tops = {for (final code in permanentCodes()) tester.getRect(cell(code)).top.roundToDouble()};
        expect(tops, hasLength(2), reason: 'Upper and lower arch at $width');
        expect(find.text('يمين المريض'), findsOneWidget);
        expect(find.text('يسار المريض'), findsOneWidget);
        expect(tester.getCenter(find.text('يمين المريض')).dx, lessThan(tester.getCenter(find.text('يسار المريض')).dx));
        expect(tester.getCenter(cell('11')).dx, lessThan(tester.getCenter(cell('21')).dx), reason: 'The midline is in the middle');
        expect(tester.getCenter(cell('18')).dy, tester.getCenter(cell('28')).dy);
        expect(tester.getRect(cell('36')).width, greaterThanOrEqualTo(40));
        expect(tester.takeException(), isNull, reason: 'overflow at $width');
      }
    });

    testWidgets('the primary teeth fit too, and the sheet opens in both themes at every width', (tester) async {
      for (final brightness in Brightness.values) {
        for (final size in const [Size(360, 640), Size(768, 1024), Size(1280, 720)]) {
          await pumpChart(tester, DemoClinicStore(day), size: size, brightness: brightness);
          await tester.tap(find.text('لبنية'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'primary $size $brightness');
          await tester.tap(find.text('دائمة'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('ما يحتاج علاجًا (٣)'));
          await tester.pumpAndSettle();
          await tapCell(tester, '36');
          expect(find.text('السن 36'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'sheet $size $brightness');
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.text('السن 36'), findsNothing, reason: 'closes at $size');
        }
      }
    });
  });

  group('in the patient record', () {
    Future<void> openTeethTab(WidgetTester tester, ClinicStore store, Size size) async {
      await setSize(tester, size);
      await tester.pumpWidget(ClinicsApp(key: UniqueKey(), now: () => day, store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('المرضى').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('نور سالم').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('نور سالم').last);
      await tester.pumpAndSettle();
    }

    testWidgets('a caller who reads visits gets the tab, a caller who cannot does not', (tester) async {
      await openTeethTab(tester, DemoClinicStore(day), const Size(390, 844));
      expect(find.text('الأسنان'), findsOneWidget);
      await tester.ensureVisible(find.text('الأسنان'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الأسنان'));
      await tester.pumpAndSettle();
      expect(cell('36'), findsOneWidget);
      expect(find.text('٢ نخور'), findsOneWidget);

      await openTeethTab(tester, NoVisitsStore(), const Size(390, 844));
      expect(find.text('المراجعات'), findsNothing);
      expect(find.text('الأسنان'), findsNothing);
    });

    testWidgets('the tab fits phone, tablet and desktop in both themes, with 44 pixel teeth on a phone', (tester) async {
      addTearDown(() => appearance.mode = ThemeMode.system);
      for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
        appearance.mode = mode;
        for (final size in const [Size(360, 640), Size(375, 667), Size(768, 1024), Size(1280, 720)]) {
          await openTeethTab(tester, DemoClinicStore(day), size);
          await tester.ensureVisible(find.text('الأسنان'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('الأسنان'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$size $mode chart');
          for (final code in permanentCodes()) {
            final box = tester.getRect(cell(code));
            expect(box.width, greaterThanOrEqualTo(size.width < 720 ? 44 : 40), reason: '$code at $size');
            expect(box.height, greaterThanOrEqualTo(44), reason: '$code at $size');
            expect(box.left, greaterThanOrEqualTo(-0.01), reason: '$code at $size');
            expect(box.right, lessThanOrEqualTo(size.width + 0.01), reason: '$code at $size');
          }
          await tapCell(tester, '36');
          expect(find.text('السن 36'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: '$size $mode sheet');
        }
      }
    });
  });
}

/// The chart fails once, then loads.
class _FlakyChartStore extends DemoClinicStore {
  _FlakyChartStore() : super(day);

  bool failed = false;

  @override
  ToothChart toothChart(String patientId) {
    if (!failed) {
      failed = true;
      throw const ApiFailure('NETWORK', 'تعذّر الاتصال بالخادم. تحقق من الاتصال وحاول مجددًا.', uncertain: true);
    }
    return super.toothChart(patientId);
  }
}
