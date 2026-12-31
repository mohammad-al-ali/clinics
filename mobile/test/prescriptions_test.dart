import 'dart:convert';
import 'dart:io';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/floating.dart';
import 'package:clinics_mobile/l10n/strings.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/patients/prescription_form.dart';
import 'package:clinics_mobile/patients/prescriptions.dart';
import 'package:clinics_mobile/prescriptions.dart';
import 'package:clinics_mobile/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

final day = DateTime(2026, 11, 6, 9, 30);
final uuidPattern = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

/// A key of the shape the form chooses, for tests that call the store directly.
String keyOf(int n) => '10000000-0000-4000-8000-${'$n'.padLeft(12, '0')}';

const timeout = ApiFailure('NETWORK', 'تأخر الرد. قد يكون الحفظ قد تم؛ أعد المحاولة بالبيانات نفسها.', uncertain: true);

/// The demo store with what a test needs to see or to break: the calls it received, and failures on demand.
class RxStore extends DemoClinicStore {
  RxStore() : super(day);

  final issues = <({String id, List<String> medicines, String? note, String? visitId})>[];
  final checks = <List<String>>[];

  /// Thrown by the next issue, before anything is stored.
  ApiFailure? failIssue;

  /// The next issue is stored, and its answer is lost.
  bool loseAnswer = false;
  ApiFailure? failCancel;
  bool failChecks = false;
  bool failList = false;

  /// Answers without the allergy, as for a caller who may not read the medical history.
  bool hideAllergy = false;

  @override
  List<Prescription> prescriptions(String patientId, {int page = 0}) {
    if (failList) {
      failList = false;
      throw timeout;
    }
    return super.prescriptions(patientId, page: page);
  }

  @override
  Prescription issuePrescription(String patientId, String id, {required List<PrescriptionLine> lines, String? note,
      String? visitId}) {
    issues.add((id: id, medicines: [for (final line in lines) line.medicine], note: note, visitId: visitId));
    if (failIssue case final failure?) {
      failIssue = null;
      throw failure;
    }
    final saved = super.issuePrescription(patientId, id, lines: lines, note: note, visitId: visitId);
    if (loseAnswer) {
      loseAnswer = false;
      throw timeout;
    }
    return saved;
  }

  @override
  List<PrescriptionWarning> checkPrescription(String patientId, List<PrescriptionLine> lines) {
    checks.add([for (final line in lines) line.medicine]);
    if (failChecks) throw timeout;
    final found = super.checkPrescription(patientId, lines);
    return hideAllergy ? [for (final warning in found) PrescriptionWarning(line: warning.line)] : found;
  }

  @override
  Prescription cancelPrescription(String patientId, String prescriptionId, {required String reason}) {
    if (failCancel case final failure?) {
      failCancel = null;
      throw failure;
    }
    return super.cancelPrescription(patientId, prescriptionId, reason: reason);
  }
}

/// An account without some of the keys: a nurse holds PRESCRIPTIONS_READ only, a secretary neither.
class Denied extends RxStore {
  Denied(this.denied);

  final Set<String> denied;

  @override
  bool can(String permission) => !denied.contains(permission);
}

Future<void> setSize(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetViewInsets);
}

// A new key each time: a second call must build a fresh app, not reuse the route the first one left open.
MaterialApp appOf(Widget home, Brightness brightness) => MaterialApp(
  key: UniqueKey(), locale: const Locale('ar'), supportedLocales: Strings.supportedLocales,
  localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
  theme: clinicsTheme(brightness), home: home,
);

/// The list alone on a page, the way the patient record places it.
Future<void> pumpList(WidgetTester tester, ClinicStore store,
    {Size size = const Size(390, 844), Brightness brightness = Brightness.light, String patientId = '1'}) async {
  await setSize(tester, size);
  final who = await store.getPatient(patientId);
  await tester.pumpWidget(appOf(
      Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: PrescriptionsCard(store: store, patient: who))),
      brightness));
  await tester.pumpAndSettle();
}

/// What the form returned each time it closed.
final results = <Prescription?>[];

/// A page with one button that opens the form, so closing the form has somewhere to return to.
Future<void> openForm(WidgetTester tester, ClinicStore store,
    {Size size = const Size(390, 844), Brightness brightness = Brightness.light}) async {
  results.clear();
  await setSize(tester, size);
  final who = await store.getPatient('1');
  await tester.pumpWidget(appOf(Builder(builder: (context) => Scaffold(
      body: Center(child: TextButton(
          onPressed: () async => results.add(await openPrescriptionForm(context, store, who)),
          child: const Text('فتح'))))), brightness));
  await tester.pumpAndSettle();
  await tester.tap(find.text('فتح'));
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

/// For what sits in a scrolling page, which may be below the fold.
Future<void> tapVisible(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

Finder medicineField(int line) =>
    find.descendant(of: find.byKey(ValueKey('rx-medicine-$line')), matching: find.byType(TextField));

Finder field(String name, int line) => find.byKey(ValueKey('rx-$name-$line'));

Future<void> write(WidgetTester tester, Finder target, String text) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.enterText(target, text);
  // The suggestions wait for a pause in typing.
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

Future<void> blur(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

/// Chooses a medicine from the list under its field.
Future<void> chooseMedicine(WidgetTester tester, int line, String typed, String name) async {
  await write(tester, medicineField(line), typed);
  await tester.tap(find.descendant(of: find.byKey(ValueKey('rx-medicine-$line')), matching: find.text(name)));
  await tester.pumpAndSettle();
}

VoidCallback? buttonAction(WidgetTester tester, String label) =>
    tester.widget<PillButton>(find.widgetWithText(PillButton, label)).onTap;

const penicillinWarning = 'اسم الدواء يطابق نصًّا حساسية مسجّلة: حساسية البنسلين';
const genericWarning = 'للمريض حساسية مسجّلة قد تتعلق بهذا الدواء. راجع السجل الطبي.';
const caveat = 'هذا فحص مطابقة نصية فقط، وغياب التنبيه لا يعني أن الدواء آمن. القرار للطبيب.';

void main() {
  final yaml = File('../backend/openapi.yaml').readAsStringSync().replaceAll('\r\n', '\n');

  String schema(String name) =>
      RegExp('    $name:\\n((?:      [^\\n]*\\n|        [^\\n]*\\n)+)').firstMatch(yaml)!.group(1)!;
  Set<String> propertiesOf(String block) =>
      {for (final line in block.split('\n')) ?RegExp(r'^        (\w+): ').firstMatch(line)?.group(1)};
  Iterable<String> requiredOf(String block) =>
      RegExp(r'required: \[([^\]]+)\]').firstMatch(block)!.group(1)!.split(',').map((key) => key.trim());
  int limitOf(String block, String property) =>
      int.parse(RegExp('        $property: \\{[^}]*?max(?:Length|Items): (\\d+)').firstMatch(block)!.group(1)!);

  group('prescription requests follow openapi.yaml', () {
    late List<http.Request> requests;
    late ApiClinicStore store;
    String? refuseWith;
    int refuseStatus = 409;
    const issuedId = '3f2b6c1e-8a4d-4b7e-9c11-5d0a7e2f4b90';

    http.Response json(Object? value, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(value)), status,
        headers: {'content-type': 'application/json'});

    Map<String, Object?> rx({String id = issuedId, int number = 12, bool cancelled = false, bool withWarnings = false}) => {
      'id': id, 'patientId': 'p1', 'visitId': null, 'number': number, 'status': cancelled ? 'CANCELLED' : 'ISSUED',
      'issuedAt': '2026-11-08T07:30:00Z', 'issuedBy': '7b0a0c52-3c5f-4e0a-8a43-9f0c1d2e3f40',
      'cancelledAt': cancelled ? '2026-11-09T07:30:00Z' : null, 'cancelledBy': cancelled ? 'someone' : null,
      'cancelReason': cancelled ? 'كُتب الدواء لمريض آخر' : null, 'note': null, 'warningCount': withWarnings ? 2 : 0,
      'lines': [
        {'medicine': 'Amoxicillin 500 mg', 'dose': 'كبسولة', 'frequency': null, 'duration': null, 'note': null},
        {'medicine': 'Ibuprofen 400 mg', 'dose': null, 'frequency': 'عند الألم', 'duration': null, 'note': null},
      ],
      if (withWarnings) 'warnings': [
        {'line': 0, 'allergy': {'class': 'ALLERGY_PENICILLIN', 'reaction': 'RASH', 'severity': 'SEVERE', 'note': 'بنسلين'}},
        {'line': 1},
      ],
    };

    setUp(() {
      requests = [];
      refuseWith = null;
      final api = ClinicApi(origin: Uri.parse('https://clinic.example.test/'), client: MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') return json({'token': 't', 'headerName': 'X-CSRF-TOKEN'});
        requests.add(request);
        if (refuseWith != null) return json({'code': refuseWith, 'message': 'x'}, refuseStatus);
        final path = request.url.path;
        if (path == '/api/prescriptions/medicines') return json(['Ibuprofen 400 mg', 'Amoxicillin 500 mg']);
        if (path.endsWith('/check')) {
          return json({'warnings': [
            {'line': 0, 'allergy': {'class': 'ALLERGY_PENICILLIN', 'reaction': 'RASH', 'severity': 'SEVERE', 'note': 'بنسلين'}},
            {'line': 1},
          ]});
        }
        if (path.endsWith('/cancel')) return json(rx(cancelled: true));
        if (request.method == 'POST') return json(rx(withWarnings: true), 201);
        if (path.endsWith('/prescriptions')) return json([rx(), rx(id: 'a1', number: 11, cancelled: true)]);
        return json(rx());
      }));
      addTearDown(api.close);
      store = ApiClinicStore(api, {'name': 'عيادة', 'timezone': 'Asia/Baghdad',
        'permissions': ['PRESCRIPTIONS_READ', 'PRESCRIPTIONS_WRITE']});
    });

    test('the list is a page of the patient\'s prescriptions in the clinic\'s time, reading every nullable field', () async {
      final list = await store.prescriptions('p1');
      final request = requests.single;
      expect((request.method, request.url.path, request.url.query), ('GET', '/api/patients/p1/prescriptions', 'page=0&size=20'));
      await store.prescriptions('p1', page: 2);
      expect(requests.last.url.query, 'page=2&size=20');
      final first = list.first;
      expect((first.number, first.status, first.cancelled, first.warningCount), (12, PrescriptionStatus.issued, false, 0));
      expect(first.issuedAt.hour, 10, reason: '07:30 UTC is 10:30 in Baghdad');
      expect((first.visitId, first.note, first.cancelledAt, first.cancelReason), (null, null, null, null));
      expect(first.warnings, isEmpty, reason: 'A read leaves the warnings out');
      expect([for (final line in first.lines) (line.medicine, line.dose, line.frequency, line.duration, line.note)],
          [('Amoxicillin 500 mg', 'كبسولة', null, null, null), ('Ibuprofen 400 mg', null, 'عند الألم', null, null)]);
      final cancelled = list.last;
      expect((cancelled.cancelled, cancelled.cancelReason, cancelled.cancelledAt!.hour), (true, 'كُتب الدواء لمريض آخر', 10));
    });

    test('one prescription is read from its own path', () async {
      final one = await store.prescription('p1', issuedId);
      expect((requests.single.method, requests.single.url.path), ('GET', '/api/patients/p1/prescriptions/$issuedId'));
      expect((one.id, one.number), (issuedId, 12));
    });

    test('issuing sends the key as Idempotency-Key, trimmed lines without empty fields, the visit and the note', () async {
      final saved = await store.issuePrescription('p1', issuedId, visitId: 'v-1', note: ' مراجعة بعد خمسة أيام ', lines: const [
        PrescriptionLine(medicine: ' Amoxicillin 500 mg ', dose: 'كبسولة', frequency: 'كل ٨ ساعات', duration: ' ', note: ''),
        PrescriptionLine(medicine: 'Ibuprofen 400 mg'),
      ]);
      final request = requests.single;
      expect((request.method, request.url.path), ('POST', '/api/patients/p1/prescriptions'));
      expect(request.headers['Idempotency-Key'], issuedId);
      expect(request.headers['Idempotency-Key'], matches(uuidPattern));
      expect(request.headers['X-CSRF-TOKEN'], 't');
      expect(request.headers['Content-Type'], contains('application/json'));
      expect(jsonDecode(request.body), {
        'visitId': 'v-1',
        'lines': [
          {'medicine': 'Amoxicillin 500 mg', 'dose': 'كبسولة', 'frequency': 'كل ٨ ساعات'},
          {'medicine': 'Ibuprofen 400 mg'},
        ],
        'note': 'مراجعة بعد خمسة أيام',
      });
      expect(saved.id, issuedId);
      expect(saved.warnings.map((warning) => warning.line), [0, 1]);
      expect(saved.warnings.first.allergy!.text, 'حساسية البنسلين (شديدة، طفح جلدي): بنسلين');
      expect(saved.warnings.last.allergy, isNull, reason: 'The allergy is absent without MEDICAL_READ');

      await store.issuePrescription('p1', issuedId, lines: const [PrescriptionLine(medicine: 'Ibuprofen 400 mg')], note: '  ');
      expect(jsonDecode(requests.last.body), {'lines': [{'medicine': 'Ibuprofen 400 mg'}]},
          reason: 'No visit and a blank note are left out');
    });

    test('the check sends the medicine names only, and reads the warnings with or without the allergy', () async {
      final warnings = await store.checkPrescription('p1', const [
        PrescriptionLine(medicine: ' Penicillin V 500 ', dose: 'حبة'), PrescriptionLine(medicine: 'x ray'),
      ]);
      final request = requests.single;
      expect((request.method, request.url.path), ('POST', '/api/patients/p1/prescriptions/check'));
      expect(request.headers['X-CSRF-TOKEN'], 't');
      expect(jsonDecode(request.body), {'lines': [{'medicine': 'Penicillin V 500'}, {'medicine': 'x ray'}]});
      expect([for (final warning in warnings) (warning.line, warning.allergy?.label)], [(0, 'حساسية البنسلين'), (1, null)]);
      expect(warnings.first.allergy!.severity, AllergySeverity.severe);
      expect(warnings.first.allergy!.reaction, AllergyReaction.rash);
    });

    test('cancelling sends the trimmed reason to the cancel path and returns the cancelled prescription', () async {
      final cancelled = await store.cancelPrescription('p1', issuedId, reason: '  كُتب الدواء لمريض آخر ');
      final request = requests.single;
      expect((request.method, request.url.path), ('POST', '/api/patients/p1/prescriptions/$issuedId/cancel'));
      expect(request.headers['X-CSRF-TOKEN'], 't');
      expect(jsonDecode(request.body), {'reason': 'كُتب الدواء لمريض آخر'});
      expect((cancelled.cancelled, cancelled.number, cancelled.cancelReason), (true, 12, 'كُتب الدواء لمريض آخر'));
    });

    test('the medicine suggestions send the typed text and a limit, and none when nothing is typed', () async {
      expect(await store.medicineSuggestions(query: ' ibu '), ['Ibuprofen 400 mg', 'Amoxicillin 500 mg']);
      expect((requests.single.method, requests.single.url.path), ('GET', '/api/prescriptions/medicines'));
      expect(requests.single.url.queryParameters, {'q': 'ibu', 'limit': '20'});
      await store.medicineSuggestions();
      expect(requests.last.url.queryParameters, {'limit': '20'});
      await store.medicineSuggestions(query: 'بنسلين ${'ا' * 100}', limit: 99);
      expect(requests.last.url.queryParameters['q']!.length, 80, reason: 'The server takes 80 characters');
      expect(requests.last.url.queryParameters['limit'], '50');
    });

    test('every request body has only the fields of its schema and all the required ones, and the limits match', () async {
      await store.issuePrescription('p1', issuedId, visitId: 'v-1', note: 'ن', lines: const [
        PrescriptionLine(medicine: 'أ', dose: 'ب', frequency: 'ج', duration: 'د', note: 'ه'),
      ]);
      await store.checkPrescription('p1', const [PrescriptionLine(medicine: 'أ')]);
      await store.cancelPrescription('p1', issuedId, reason: 'س');
      final issue = jsonDecode(requests[0].body) as Map;
      final check = jsonDecode(requests[1].body) as Map;
      final cancel = jsonDecode(requests[2].body) as Map;
      void expectShape(String name, Map sent) {
        final block = schema(name);
        expect(propertiesOf(block), containsAll(sent.keys), reason: '$name: no field the contract does not know');
        expect(sent.keys, containsAll(requiredOf(block)), reason: '$name: every required field');
      }
      expectShape('PrescriptionInput', issue);
      expectShape('PrescriptionCheckInput', check);
      expectShape('PrescriptionCancelInput', cancel);
      expectShape('PrescriptionLineInput', (issue['lines'] as List).single as Map);
      expectShape('PrescriptionLineInput', (check['lines'] as List).single as Map);
      expect([for (final name in ['PrescriptionInput', 'PrescriptionCheckInput']) limitOf(schema(name), 'lines')],
          [maxPrescriptionLines, maxPrescriptionLines]);
      expect(limitOf(schema('PrescriptionInput'), 'note'), maxPrescriptionNoteLength);
      final line = schema('PrescriptionLineInput');
      expect([for (final name in ['medicine', 'dose', 'frequency', 'duration', 'note']) limitOf(line, name)],
          [maxMedicineLength, maxLineFieldLength, maxLineFieldLength, maxLineFieldLength, maxLineNoteLength]);
      expect(limitOf(schema('PrescriptionCancelInput'), 'reason'), maxCancelReasonLength);
    });

    test('the paths, operations, the required header, and the response fields exist in the contract', () {
      for (final path in const [
        '  /api/patients/{id}/prescriptions:', '  /api/patients/{id}/prescriptions/check:',
        '  /api/patients/{id}/prescriptions/{prescriptionId}:', '  /api/patients/{id}/prescriptions/{prescriptionId}/cancel:',
        '  /api/prescriptions/medicines:',
      ]) {
        expect(yaml, contains(path));
      }
      for (final operation in const ['issuePrescription', 'listPrescriptions', 'checkPrescription', 'getPrescription',
        'cancelPrescription', 'suggestMedicines']) {
        expect(yaml, contains('operationId: $operation'));
      }
      final issue = yaml.substring(yaml.indexOf('operationId: issuePrescription'), yaml.indexOf('operationId: listPrescriptions'));
      expect(issue, contains('name: Idempotency-Key'));
      expect(issue, contains('required: true'));
      final response = schema('Prescription');
      expect(propertiesOf(response), containsAll(['id', 'patientId', 'visitId', 'number', 'status', 'issuedAt', 'issuedBy',
        'cancelledAt', 'cancelledBy', 'cancelReason', 'note', 'warningCount', 'lines', 'warnings']));
      expect(yaml, contains('enum: [ISSUED, CANCELLED]'));
    });

    test('a conflict keeps its code and is not uncertain; a server failure is uncertain, so the same request may be sent again', () async {
      refuseWith = 'IDEMPOTENCY_CONFLICT';
      await expectLater(store.issuePrescription('p1', issuedId, lines: const [PrescriptionLine(medicine: 'أ')]),
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'IDEMPOTENCY_CONFLICT')
              .having((failure) => failure.uncertain, 'uncertain', isFalse)));
      refuseWith = 'INTERNAL_ERROR';
      refuseStatus = 503;
      addTearDown(() => refuseStatus = 409);
      await expectLater(store.issuePrescription('p1', issuedId, lines: const [PrescriptionLine(medicine: 'أ')]),
          throwsA(isA<ApiFailure>().having((failure) => failure.uncertain, 'uncertain', isTrue)));
    });
  });

  group('the pure rules', () {
    test('a medicine matches an allergy by its text only, and a missing warning proves nothing', () {
      const penicillin = PrescriptionAllergy(code: 'ALLERGY_PENICILLIN');
      List<int> lines(List<String> names, List<PrescriptionAllergy> allergies) => [
        for (final warning in matchAllergies([for (final name in names) PrescriptionLine(medicine: name)], allergies))
          warning.line,
      ];
      expect(lines(['Penicillin V 500', 'Amoxicillin 500 mg', 'بنسلين ٥٠٠', 'Ibuprofen'], const [penicillin]), [0, 2],
          reason: 'Amoxicillin is not found for a penicillin allergy: this is not a drug-class check');
      expect(lines(['PENICILLIN'], const [penicillin]), [0], reason: 'Case is folded');
      const other = PrescriptionAllergy(code: 'ALLERGY_OTHER', note: 'ibuprofen / أسبرين; مضاد حيوي');
      expect(lines(['Ibuprofen 400 mg', 'اسبرين', 'Paracetamol'], const [other]), [0, 1], reason: 'The note is split at slashes and semicolons');
      const named = PrescriptionAllergy(code: 'ALLERGY_OTHER', note: 'Ibuprofen 400 mg');
      expect(lines(['Ibu'], const [named]), [0], reason: 'A term that contains the whole name matches');
      expect(lines(['ib'], const [named]), isEmpty, reason: 'A name of fewer than three letters never matches');
      expect(lines(['Penicillin V 500'], const []), isEmpty);
    });

    test('names are compared without case, diacritics, hamza forms, and with digits folded', () {
      expect(foldMedicine('  أَمُوكسيسيلّين  ٥٠٠ '), foldMedicine('اموكسيسيلين 500'));
      expect(foldMedicine('Ibuprofen   400'), 'ibuprofen 400');
    });

    test('a line keeps only what was written, and the limits of the contract hold', () {
      expect(const PrescriptionLine(medicine: ' س ', dose: ' ', frequency: ' ص ').toJson(), {'medicine': 'س', 'frequency': 'ص'});
      PrescriptionLine of(String medicine, {String? dose, String? note}) => PrescriptionLine(medicine: medicine, dose: dose, note: note);
      expect(prescriptionFits([of('س')], null), isTrue);
      expect(prescriptionFits(const [], null), isFalse);
      expect(prescriptionFits([for (var i = 0; i < 20; i++) of('س$i')], null), isTrue);
      expect(prescriptionFits([for (var i = 0; i < 21; i++) of('س$i')], null), isFalse);
      expect(prescriptionFits([of('س' * 120)], null), isTrue);
      expect(prescriptionFits([of('س' * 121)], null), isFalse);
      expect(prescriptionFits([of(' ')], null), isFalse);
      expect(prescriptionFits([of('س', dose: 'د' * 61)], null), isFalse);
      expect(prescriptionFits([of('س', note: 'ن' * 201)], null), isFalse);
      expect(prescriptionFits([of('س')], 'ن' * 1001), isFalse);
    });
  });

  group('the demo store behaves like the server', () {
    test('the clinic\'s prescriptions are numbered without gaps across patients, newest first', () {
      final store = RxStore();
      expect([for (final item in store.prescriptions('1')) (item.number, item.cancelled, item.warningCount)],
          [(3, false, 1), (2, true, 0), (1, false, 0)]);
      expect(store.prescriptions('3'), isEmpty);
      final other = store.issuePrescription('3', keyOf(1), lines: const [PrescriptionLine(medicine: 'Ibuprofen 400 mg')]);
      expect(other.number, 4, reason: 'The next number of the clinic, not of the patient');
      final again = store.issuePrescription('1', keyOf(2), lines: const [PrescriptionLine(medicine: 'Ibuprofen 400 mg')]);
      expect(again.number, 5);
      expect(store.prescriptions('1').first.number, 5);
      store.cancelPrescription('1', again.id, reason: 'خطأ');
      expect(store.issuePrescription('3', keyOf(3), lines: const [PrescriptionLine(medicine: 'Ibuprofen 400 mg')]).number, 6,
          reason: 'A cancelled prescription keeps its number');
      expect(store.prescription('1', again.id).cancelled, isTrue);
    });

    test('issuing returns the warnings of that moment, stores only their count, and a missing warning proves nothing', () {
      final store = RxStore();
      final warned = store.issuePrescription('1', keyOf(1), lines: const [
        PrescriptionLine(medicine: 'Penicillin V 500'), PrescriptionLine(medicine: 'Amoxicillin 500 mg'),
      ]);
      expect([for (final warning in warned.warnings) (warning.line, warning.allergy?.label)], [(0, 'حساسية البنسلين')]);
      expect(warned.warningCount, 1);
      final stored = store.prescription('1', keyOf(1));
      expect(stored.warningCount, 1);
      expect(stored.warnings, isEmpty, reason: 'A read carries the count, not the warnings');
      expect(store.checkPrescription('1', const [PrescriptionLine(medicine: 'Amoxicillin 500 mg')]), isEmpty);
      expect(store.checkPrescription('2', const [PrescriptionLine(medicine: 'Penicillin V 500')]), isEmpty,
          reason: 'Another patient has no recorded allergy');
    });

    test('the same request with the same key returns the stored prescription; another request with that key is refused', () {
      final store = RxStore();
      const lines = [PrescriptionLine(medicine: 'Ibuprofen 400 mg', dose: 'حبة')];
      final first = store.issuePrescription('3', keyOf(1), lines: lines, note: 'ن');
      final second = store.issuePrescription('3', keyOf(1), lines: lines, note: 'ن');
      expect((second.id, second.number), (first.id, first.number));
      expect(store.prescriptions('3'), hasLength(1), reason: 'No second prescription');
      void expectConflict(void Function() call) => expect(call,
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'IDEMPOTENCY_CONFLICT')));
      expectConflict(() => store.issuePrescription('3', keyOf(1), lines: const [PrescriptionLine(medicine: 'Paracetamol')], note: 'ن'));
      expectConflict(() => store.issuePrescription('1', keyOf(1), lines: lines, note: 'ن'));
    });

    test('what the server refuses is refused: no lines, a blank or long medicine, 21 lines, a key that is not a UUID, an unknown visit', () {
      final store = RxStore();
      void expectRefused(void Function() call, String code) => expect(call,
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', code)));
      expectRefused(() => store.issuePrescription('1', keyOf(1), lines: const []), 'VALIDATION_FAILED');
      expectRefused(() => store.issuePrescription('1', keyOf(1), lines: const [PrescriptionLine(medicine: ' ')]), 'VALIDATION_FAILED');
      expectRefused(() => store.issuePrescription('1', keyOf(1), lines: [PrescriptionLine(medicine: 'س' * 121)]), 'VALIDATION_FAILED');
      expectRefused(() => store.issuePrescription('1', keyOf(1),
          lines: [for (var i = 0; i < 21; i++) PrescriptionLine(medicine: 'س$i')]), 'VALIDATION_FAILED');
      expectRefused(() => store.issuePrescription('1', 'not-a-uuid', lines: const [PrescriptionLine(medicine: 'س')]), 'VALIDATION_FAILED');
      expectRefused(() => store.issuePrescription('1', keyOf(1), lines: const [PrescriptionLine(medicine: 'س')], visitId: 'nope'),
          'HTTP_404');
      expect(store.prescriptions('1'), hasLength(3), reason: 'Nothing was stored');
      final visit = store.recordVisit('1', occurredAt: day.subtract(const Duration(days: 1)), notes: 'فحص');
      expect(store.issuePrescription('1', keyOf(1), lines: const [PrescriptionLine(medicine: 'س')], visitId: visit.id).visitId, visit.id);
      expectRefused(() => store.issuePrescription('3', keyOf(2), lines: const [PrescriptionLine(medicine: 'س')], visitId: visit.id), 'HTTP_404');
    });

    test('cancelling needs a reason, keeps the number and the lines, and cancelling twice keeps the first reason', () {
      final store = RxStore();
      final id = store.prescriptions('1').first.id;
      expect(() => store.cancelPrescription('1', id, reason: '  '), throwsA(isA<ApiFailure>()));
      expect(() => store.cancelPrescription('1', id, reason: 'س' * 501), throwsA(isA<ApiFailure>()));
      expect(store.prescription('1', id).cancelled, isFalse);
      final cancelled = store.cancelPrescription('1', id, reason: ' كُتبت بالخطأ ');
      expect((cancelled.cancelled, cancelled.number, cancelled.cancelReason, cancelled.lines.length), (true, 3, 'كُتبت بالخطأ', 2));
      expect(cancelled.cancelledAt, isNotNull);
      final twice = store.cancelPrescription('1', id, reason: 'سبب آخر');
      expect(twice.cancelReason, 'كُتبت بالخطأ');
      expect(() => store.cancelPrescription('1', keyOf(9), reason: 'س'), throwsA(isA<ApiFailure>()));
    });

    test('the suggestions are the clinic\'s own names, the most used first, never from a cancelled prescription', () {
      final store = RxStore();
      final all = store.medicineSuggestions();
      expect(all.take(2), ['Ibuprofen 400 mg', 'Penicillin V 500'], reason: 'Written twice, then the most recent of the rest');
      expect(all, hasLength(4));
      expect(all, containsAll(['Chlorhexidine 0.2%', 'Paracetamol 500 mg']));
      expect(all, isNot(contains('Amoxicillin 500 mg')), reason: 'It is only on a cancelled prescription');
      expect(store.medicineSuggestions(query: 'ibu'), ['Ibuprofen 400 mg']);
      expect(store.medicineSuggestions(query: 'HEXI'), ['Chlorhexidine 0.2%'], reason: 'A name that only contains the text still comes');
      expect(store.medicineSuggestions(query: 'amox'), isEmpty);
      expect(store.medicineSuggestions(limit: 2), hasLength(2));
      store.issuePrescription('3', keyOf(1), lines: const [PrescriptionLine(medicine: 'Amoxicillin 500 mg')]);
      expect(store.medicineSuggestions(query: 'amox'), ['Amoxicillin 500 mg']);
      store.cancelPrescription('3', keyOf(1), reason: 'خطأ');
      expect(store.medicineSuggestions(query: 'amox'), isEmpty, reason: 'Cancelled prescriptions are not suggested');
      expect(RxStore().medicineSuggestions(query: 'zzz'), isEmpty, reason: 'No bundled list');
    });
  });

  group('the list in the record', () {
    testWidgets('shows the prescriptions newest first with number, date and time, names, count, status and the warning mark', (tester) async {
      await pumpList(tester, RxStore());
      expect(find.text('وصفة جديدة'), findsOneWidget);
      final dys = [for (final number in [3, 2, 1]) tester.getCenter(find.text('وصفة رقم $number')).dy];
      expect(dys[0], lessThan(dys[1]));
      expect(dys[1], lessThan(dys[2]));
      expect(find.text('${fullDate(day.subtract(const Duration(days: 3)))} · 9:30 صباحًا'), findsOneWidget);
      expect(find.text('Penicillin V 500، Ibuprofen 400 mg'), findsOneWidget);
      expect(find.text('Ibuprofen 400 mg، Chlorhexidine 0.2%، Paracetamol 500 mg'), findsOneWidget);
      expect(find.text('دواءان'), findsOneWidget);
      expect(find.text('دواء واحد'), findsOneWidget);
      expect(find.text('٣ أدوية'), findsOneWidget);
      expect(find.text('سارية'), findsNWidgets(2));
      expect(find.text('ملغاة'), findsOneWidget);
      expect(find.text('تنبيه حساسية'), findsOneWidget, reason: 'Only the prescription that was issued with a warning');
    });

    testWidgets('a patient with none sees an empty state; an account that cannot issue sees no button and a plainer hint', (tester) async {
      await pumpList(tester, RxStore(), patientId: '3');
      expect(find.text('لا توجد وصفات بعد'), findsOneWidget);
      expect(find.text('اضغط «وصفة جديدة» لتكتب أدوية هذا المريض.'), findsOneWidget);
      expect(find.text('وصفة جديدة'), findsOneWidget, reason: 'Only the button, not the hint');

      await pumpList(tester, Denied({'PRESCRIPTIONS_WRITE'}), patientId: '3');
      expect(find.text('لم تُصدر أي وصفة لهذا المريض بعد.'), findsOneWidget);
      expect(find.text('وصفة جديدة'), findsNothing);
      await pumpList(tester, Denied({'PRESCRIPTIONS_WRITE'}));
      expect(find.text('وصفة رقم 3'), findsOneWidget, reason: 'A nurse still reads the list');
      expect(find.text('وصفة جديدة'), findsNothing);
    });

    testWidgets('a failed load says so, and the retry loads the list', (tester) async {
      await pumpList(tester, RxStore()..failList = true);
      expect(find.text('تعذّر تحميل الوصفات.'), findsOneWidget);
      expect(find.text('وصفة جديدة'), findsNothing);
      await tapText(tester, 'إعادة المحاولة');
      expect(find.text('وصفة رقم 3'), findsOneWidget);
    });

    testWidgets('twenty at a time: a full page offers older ones, and the last page does not', (tester) async {
      final store = RxStore();
      for (var i = 0; i < 22; i++) {
        store.issuePrescription('1', keyOf(i + 1), lines: [PrescriptionLine(medicine: 'Drug $i')]);
      }
      await pumpList(tester, store);
      expect(find.textContaining('وصفة رقم'), findsNWidgets(20));
      await tapVisible(tester, 'عرض وصفات أقدم');
      expect(find.textContaining('وصفة رقم'), findsNWidgets(25));
      expect(find.text('عرض وصفات أقدم'), findsNothing);
    });
  });

  group('one prescription', () {
    testWidgets('shows its lines in the doctor\'s words, the note, who issued it, and the allergy-warning note', (tester) async {
      await pumpList(tester, RxStore());
      await tapText(tester, 'وصفة رقم 3');
      expect(find.text('الجرعة: حبة'), findsOneWidget);
      expect(find.text('التكرار: كل ٦ ساعات'), findsOneWidget);
      expect(find.text('المدة: ٥ أيام'), findsOneWidget);
      expect(find.text('ملاحظة الدواء: بعد الأكل'), findsOneWidget);
      expect(find.text('مراجعة بعد خمسة أيام'), findsOneWidget);
      expect(find.text('أصدرها: د. سامر الخطيب'), findsOneWidget, reason: 'The doctor may read the staff list, so the id has a name');
      expect(find.textContaining('نُبّه عند إصدارها إلى احتمال حساسية'), findsOneWidget);
      expect(find.text('إلغاء الوصفة'), findsOneWidget);
    });

    testWidgets('a cancelled one shows the reason and no cancel action; an account that cannot write sees neither', (tester) async {
      await pumpList(tester, RxStore());
      await tapText(tester, 'وصفة رقم 2');
      expect(find.text('سبب الإلغاء: كُتب الدواء لمريض آخر'), findsOneWidget);
      expect(find.textContaining('أُلغيت:'), findsOneWidget);
      expect(find.text('إلغاء الوصفة'), findsNothing);

      await pumpList(tester, Denied({'PRESCRIPTIONS_WRITE', 'STAFF_MANAGE'}));
      await tapText(tester, 'وصفة رقم 3');
      expect(find.text('إلغاء الوصفة'), findsNothing);
      expect(find.text('للعرض فقط: لا تملك صلاحية إصدار الوصفات أو إلغائها.'), findsOneWidget);
      expect(find.textContaining('أصدرها:'), findsNothing, reason: 'The data carries an id, and nobody may read the name');
      expect(find.text('Penicillin V 500'), findsOneWidget);
    });

    testWidgets('cancelling asks for a reason, warns that it cannot be undone, and refreshes the sheet and the list', (tester) async {
      final store = RxStore();
      await pumpList(tester, store);
      await tapText(tester, 'وصفة رقم 3');
      await tapText(tester, 'إلغاء الوصفة');
      expect(find.text('إلغاء الوصفة رقم 3'), findsOneWidget);
      expect(find.textContaining('لا يمكن التراجع عن الإلغاء'), findsOneWidget);
      expect(find.textContaining('إصدار وصفة جديدة'), findsOneWidget, reason: 'A correction is a cancellation plus a new one');

      await tapText(tester, 'تأكيد الإلغاء');
      expect(find.text('اكتب سبب الإلغاء.'), findsOneWidget);
      expect(store.prescriptions('1').first.cancelled, isFalse, reason: 'Nothing is sent without a reason');

      await tapText(tester, 'تراجع');
      expect(find.text('إلغاء الوصفة رقم 3'), findsNothing);
      expect(find.text('إلغاء الوصفة'), findsOneWidget, reason: 'Nothing changed');

      await tapText(tester, 'إلغاء الوصفة');
      await tester.enterText(find.byKey(const ValueKey('rx-cancel-reason')), '  كُتبت بالخطأ  ');
      await tapText(tester, 'تأكيد الإلغاء');
      final stored = store.prescriptions('1').first;
      expect((stored.number, stored.cancelled, stored.cancelReason), (3, true, 'كُتبت بالخطأ'));
      expect(find.text('أُلغيت الوصفة رقم 3.'), findsOneWidget);
      expect(find.text('سبب الإلغاء: كُتبت بالخطأ'), findsOneWidget);
      expect(find.text('إلغاء الوصفة'), findsNothing);
      expect(find.text('ملغاة'), findsNWidgets(3), reason: 'The sheet and both cancelled cards of the list behind it');
    });

    testWidgets('a failed cancellation keeps the reason and says so; trying again works', (tester) async {
      final store = RxStore()..failCancel = timeout;
      await pumpList(tester, store);
      await tapText(tester, 'وصفة رقم 3');
      await tapText(tester, 'إلغاء الوصفة');
      await tester.enterText(find.byKey(const ValueKey('rx-cancel-reason')), 'كُتبت بالخطأ');
      await tapText(tester, 'تأكيد الإلغاء');
      expect(find.text(timeout.message), findsOneWidget);
      expect(find.text('كُتبت بالخطأ'), findsOneWidget, reason: 'The reason is still in the field');
      expect(store.prescriptions('1').first.cancelled, isFalse);
      await tapText(tester, 'تأكيد الإلغاء');
      expect(store.prescriptions('1').first.cancelled, isTrue);
    });
  });

  group('the new prescription form', () {
    testWidgets('lines are added and removed, and at twenty the button stops', (tester) async {
      await openForm(tester, RxStore());
      expect(find.text('الدواء ١'), findsOneWidget);
      expect(find.byTooltip('حذف هذا الدواء'), findsNothing, reason: 'One line stays');
      await tapVisible(tester, 'إضافة دواء');
      expect(find.text('الدواء ٢'), findsOneWidget);
      expect(find.byTooltip('حذف هذا الدواء'), findsNWidgets(2));

      await write(tester, medicineField(2), 'Ibuprofen 400 mg');
      // Typing scrolled the page to the second line: bring the first line's button back into view before pressing it.
      await tester.ensureVisible(find.byTooltip('حذف هذا الدواء').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('حذف هذا الدواء').first);
      await tester.pumpAndSettle();
      expect(find.text('الدواء ٢'), findsNothing);
      expect(find.text('الدواء ١'), findsOneWidget, reason: 'The second line took the first one\'s place');
      expect(tester.widget<TextField>(medicineField(2)).controller!.text, 'Ibuprofen 400 mg', reason: 'With its text');
      expect(find.byTooltip('حذف هذا الدواء'), findsNothing);

      for (var i = 0; i < 19; i++) {
        await tapVisible(tester, 'إضافة دواء');
      }
      await tester.ensureVisible(find.text('وصلت إلى الحد الأعلى: ٢٠ دواءً في الوصفة.'));
      expect(find.text('وصلت إلى الحد الأعلى: ٢٠ دواءً في الوصفة.'), findsOneWidget);
      expect(buttonAction(tester, 'إضافة دواء'), isNull);
    });

    testWidgets('the medicine field suggests the clinic\'s own names, closes with ×, stays closed while typing, and opens when pressed', (tester) async {
      await openForm(tester, RxStore());
      await tester.tap(medicineField(1));
      await tester.pumpAndSettle();
      expect(find.text('أدوية عيادتك وأدوية شائعة'), findsOneWidget);
      expect(tester.getCenter(find.text('Ibuprofen 400 mg')).dy, lessThan(tester.getCenter(find.text('Penicillin V 500')).dy),
          reason: 'The most used first');
      expect(find.text('Amoxicillin 500 mg'), findsOneWidget, reason: 'Common medicines follow the clinic\'s own');

      await write(tester, medicineField(1), 'pen');
      expect(find.text('Ibuprofen 400 mg'), findsNothing);
      expect(find.text('Penicillin V 500'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('إخفاء القائمة'));
      await tester.pumpAndSettle();
      expect(find.text('أدوية عيادتك وأدوية شائعة'), findsNothing);
      await write(tester, medicineField(1), 'peni');
      expect(find.text('أدوية عيادتك وأدوية شائعة'), findsNothing, reason: 'Typing does not bring it back');
      await tester.tap(medicineField(1));
      await tester.pumpAndSettle();
      expect(find.text('أدوية عيادتك وأدوية شائعة'), findsOneWidget);
    });

    testWidgets('a new name is accepted as typed, and the doctor\'s own words are sent as written', (tester) async {
      final store = RxStore();
      await openForm(tester, store);
      await write(tester, medicineField(1), 'دواء لم يُوصف من قبل');
      await write(tester, field('dose', 1), 'نصف حبة');
      await write(tester, field('frequency', 1), 'صباحًا ومساءً');
      await write(tester, field('duration', 1), 'أسبوع');
      await write(tester, field('note', 1), 'مع الماء');
      await write(tester, find.byKey(const ValueKey('rx-note')), 'مراجعة بعد أسبوع');
      await tapVisible(tester, 'معاينة وإصدار');
      expect(find.text('المريض: نور سالم'), findsOneWidget);
      expect(find.text('دواء لم يُوصف من قبل'), findsOneWidget);
      expect(find.text('نصف حبة · صباحًا ومساءً · أسبوع'), findsOneWidget);
      expect(find.text('مراجعة بعد أسبوع'), findsOneWidget);
      expect(find.text('بعد الإصدار لا يمكن تعديل الوصفة ولا حذفها. تصحيحها يكون بإلغائها وإصدار وصفة جديدة.'), findsOneWidget);
      await tapText(tester, 'إصدار الوصفة');
      final sent = store.issues.single;
      expect(sent.medicines, ['دواء لم يُوصف من قبل']);
      expect(sent.note, 'مراجعة بعد أسبوع');
      final saved = store.prescriptions('1').first;
      expect(saved.number, 4);
      expect((saved.lines.single.dose, saved.lines.single.frequency, saved.lines.single.duration, saved.lines.single.note),
          ('نصف حبة', 'صباحًا ومساءً', 'أسبوع', 'مع الماء'));
      expect(results.single!.id, sent.id);
      expect(find.text('صدرت الوصفة رقم 4.'), findsOneWidget);
    });

    testWidgets('a line is checked when the doctor leaves it, once for the same name, and no panel shows when nothing matched', (tester) async {
      final store = RxStore();
      await openForm(tester, store);
      await write(tester, medicineField(1), 'Amoxicillin 500 mg');
      expect(store.checks, isEmpty, reason: 'Still typing');
      await blur(tester);
      expect(store.checks, [['Amoxicillin 500 mg']]);
      expect(find.text('تنبيه حساسية محتمل'), findsNothing, reason: 'Amoxicillin is not found for a penicillin allergy');
      await tester.tap(medicineField(1));
      await tester.pumpAndSettle();
      await blur(tester);
      expect(store.checks, hasLength(1), reason: 'The same name is not asked again');
      await write(tester, medicineField(1), 'Amoxicillin 250 mg');
      await blur(tester);
      expect(store.checks.last, ['Amoxicillin 250 mg']);
    });

    testWidgets('a warning shows under its line in amber with the allergy named, says it is a text match only, and never blocks', (tester) async {
      final store = RxStore();
      await openForm(tester, store);
      await chooseMedicine(tester, 1, 'pen', 'Penicillin V 500');
      expect(store.checks, [['Penicillin V 500']], reason: 'Choosing a name finishes the line');
      expect(find.text('تنبيه حساسية محتمل'), findsOneWidget);
      expect(find.text(penicillinWarning), findsOneWidget);
      expect(find.text(caveat), findsOneWidget);

      // Typing on takes the stale warning away until the new name is checked.
      await write(tester, medicineField(1), 'Penicillin V 250');
      expect(find.text('تنبيه حساسية محتمل'), findsNothing);
      await blur(tester);
      expect(find.text('تنبيه حساسية محتمل'), findsOneWidget);

      await tapVisible(tester, 'معاينة وإصدار');
      expect(find.text('تنبيه حساسية محتمل'), findsOneWidget, reason: 'The review shows it again');
      expect(find.text(caveat), findsOneWidget);
      expect(buttonAction(tester, 'إصدار الوصفة'), isNull, reason: 'Issuing waits for the doctor\'s own confirmation');
      await tapText(tester, 'اطّلعتُ على التنبيهات وأريد إصدار الوصفة رغم ذلك');
      expect(buttonAction(tester, 'إصدار الوصفة'), isNotNull);
      await tapText(tester, 'إصدار الوصفة');
      expect(results.single!.warningCount, 1, reason: 'It was issued anyway');
      expect(results.single!.warnings, hasLength(1));
      expect(store.prescriptions('1').first.warningCount, 1);
      expect(find.text('تنبيهات ظهرت عند الإصدار'), findsNothing, reason: 'The doctor had seen it');
    });

    testWidgets('an answer without the allergy gets the generic wording, and a review with no warning does not say the medicines are safe', (tester) async {
      final store = RxStore()..hideAllergy = true;
      await openForm(tester, store);
      await chooseMedicine(tester, 1, 'pen', 'Penicillin V 500');
      expect(find.text(genericWarning), findsOneWidget);
      expect(find.textContaining('اسم الدواء يطابق'), findsNothing);
      expect(find.text(caveat), findsOneWidget);

      await write(tester, medicineField(1), 'Amoxicillin 500 mg');
      await tapVisible(tester, 'معاينة وإصدار');
      expect(find.text('لم يظهر تنبيه حساسية. هذا لا يعني أن الأدوية آمنة، فالفحص مطابقة نصية فقط. راجع السجل الطبي.'), findsOneWidget);
      expect(buttonAction(tester, 'إصدار الوصفة'), isNotNull, reason: 'Nothing to confirm');
    });

    testWidgets('when the check cannot run the doctor is told, on the line and in the review, and can still issue', (tester) async {
      final store = RxStore()..failChecks = true;
      await openForm(tester, store);
      await write(tester, medicineField(1), 'Amoxicillin 500 mg');
      await blur(tester);
      expect(find.text('تعذّر فحص الحساسية لهذا الدواء. راجع السجل الطبي.'), findsOneWidget);
      await tapVisible(tester, 'معاينة وإصدار');
      expect(find.text('تعذّر فحص الحساسية الآن. راجع السجل الطبي قبل الإصدار.'), findsOneWidget);
      expect(find.textContaining('لم يظهر تنبيه حساسية'), findsNothing);
      await tapText(tester, 'إصدار الوصفة');
      expect(results.single!.number, 4);
    });

    testWidgets('a lost answer says the retry is safe, keeps the input, and the retry sends the same key and makes one prescription', (tester) async {
      final store = RxStore()..loseAnswer = true;
      await openForm(tester, store);
      await write(tester, medicineField(1), 'Amoxicillin 500 mg');
      await write(tester, field('dose', 1), 'كبسولة');
      await tapVisible(tester, 'معاينة وإصدار');
      await tapText(tester, 'إصدار الوصفة');
      expect(find.textContaining('لم يصل رد الخادم، فقد تكون الوصفة صدرت.'), findsOneWidget);
      expect(find.textContaining('الطلب نفسه لا يُنشئ وصفتين'), findsOneWidget);
      expect(store.prescriptions('1'), hasLength(4), reason: 'It did reach the server');
      expect(results, isEmpty);

      // The doctor looks at what he wrote, then tries again.
      await tapText(tester, 'رجوع للتعديل');
      expect(find.text('Amoxicillin 500 mg'), findsOneWidget);
      expect(find.text('كبسولة'), findsOneWidget);
      await tapVisible(tester, 'معاينة وإصدار');
      expect(find.text('إصدار الوصفة'), findsOneWidget, reason: 'A fresh review asks to issue, not to retry');
      await tapText(tester, 'إصدار الوصفة');
      expect(store.issues, hasLength(2));
      expect(store.issues.first.id, matches(uuidPattern));
      expect(store.issues.last.id, store.issues.first.id, reason: 'The key is chosen once, when the form opens');
      expect(store.prescriptions('1'), hasLength(4), reason: 'The same request cannot make two');
      expect(results.single!.id, store.issues.first.id);
    });

    testWidgets('a failure that is not a lost answer keeps the input too, and the same key is used again', (tester) async {
      final store = RxStore()..failIssue = const ApiFailure('VALIDATION_FAILED', 'راجع الحقول المطلوبة وصيغتها.');
      await openForm(tester, store);
      await write(tester, medicineField(1), 'Amoxicillin 500 mg');
      await tapVisible(tester, 'معاينة وإصدار');
      await tapText(tester, 'إصدار الوصفة');
      expect(find.text('راجع الحقول المطلوبة وصيغتها. ما كتبته ما زال هنا.'), findsOneWidget);
      expect(store.prescriptions('1'), hasLength(3));
      await tapText(tester, 'رجوع للتعديل');
      expect(find.text('Amoxicillin 500 mg'), findsOneWidget);
      await tapVisible(tester, 'معاينة وإصدار');
      await tapText(tester, 'إصدار الوصفة');
      expect(store.issues.map((sent) => sent.id).toSet(), hasLength(1));
      expect(results.single!.number, 4);
    });

    testWidgets('a key that is already used says to look at the list first', (tester) async {
      final store = RxStore()..failIssue = const ApiFailure('IDEMPOTENCY_CONFLICT', 'x');
      await openForm(tester, store);
      await write(tester, medicineField(1), 'Amoxicillin 500 mg');
      await tapVisible(tester, 'معاينة وإصدار');
      await tapText(tester, 'إصدار الوصفة');
      expect(find.textContaining('ربما صدرت هذه الوصفة فعلًا'), findsOneWidget);
      expect(store.prescriptions('1'), hasLength(3));
    });

    testWidgets('an empty form, a line with no medicine and a line with a dose only are not reviewed', (tester) async {
      final store = RxStore();
      await openForm(tester, store);
      await tapText(tester, 'معاينة وإصدار');
      expect(find.text('أضف دواءً واحدًا على الأقل.'), findsOneWidget);
      await write(tester, field('dose', 1), 'حبة');
      await tapText(tester, 'معاينة وإصدار');
      expect(find.text('الدواء ١: اكتب اسم الدواء أو احذف هذا السطر.'), findsOneWidget);
      expect(find.text('المريض: نور سالم'), findsNothing);
      expect(store.checks, isEmpty);

      await write(tester, medicineField(1), 'Amoxicillin 500 mg');
      await tapVisible(tester, 'إضافة دواء');
      await tapText(tester, 'معاينة وإصدار');
      await tapText(tester, 'إصدار الوصفة');
      expect(store.issues.single.medicines, ['Amoxicillin 500 mg'], reason: 'The empty second line is left out');
    });

    testWidgets('a prescription can be linked to one of the patient\'s latest visits, and is not when the account cannot read visits', (tester) async {
      final store = RxStore();
      final visit = store.recordVisit('1', occurredAt: day.subtract(const Duration(days: 1)),
          procedures: const [VisitItem('حشوة', '46')], notes: 'فحص');
      await openForm(tester, store);
      await write(tester, medicineField(1), 'Amoxicillin 500 mg');
      await tapVisible(tester, 'ربط بمراجعة (اختياري)');
      expect(find.text('اختر المراجعة'), findsOneWidget);
      expect(find.text('بدون ربط بمراجعة'), findsOneWidget);
      await tapText(tester, '${fullDate(visit.occurredAt)} · 9:30 صباحًا');
      expect(find.text('مرتبطة بمراجعة ${fullDate(visit.occurredAt)}'), findsOneWidget);
      await tapVisible(tester, 'معاينة وإصدار');
      expect(find.text('مرتبطة بمراجعة ${fullDate(visit.occurredAt)}'), findsOneWidget, reason: 'The review says it too');
      await tapText(tester, 'إصدار الوصفة');
      expect(store.issues.single.visitId, visit.id);
      expect(results.single!.visitId, visit.id);

      await openForm(tester, Denied({'VISITS_READ'}));
      expect(find.text('ربط بمراجعة (اختياري)'), findsNothing);
    });

    testWidgets('leaving with something written asks first, and an empty form closes at once', (tester) async {
      final store = RxStore();
      await openForm(tester, store);
      await tester.tap(find.byTooltip('رجوع'));
      await tester.pumpAndSettle();
      expect(find.text('فتح'), findsOneWidget, reason: 'Nothing was written');
      expect(results, [null]);

      await openForm(tester, store);
      await write(tester, medicineField(1), 'Cefalexin 500 mg');
      // The longer form may have scrolled its back button away: the system's back asks the same question.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('تجاهل التغييرات؟'), findsOneWidget);
      expect(find.text('لم تُصدر هذه الوصفة بعد. إن خرجت الآن فسيضيع ما كتبته.'), findsOneWidget);
      await tapText(tester, 'متابعة التعديل');
      expect(find.text('Cefalexin 500 mg'), findsOneWidget);
      // The longer form may have scrolled its back button away: the system's back asks the same question.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapText(tester, 'تجاهل');
      expect(results, [null]);
      expect(store.issues, isEmpty);
    });
  });

  group('in the patient record', () {
    Future<void> openRecord(WidgetTester tester, ClinicStore store, Size size) async {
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

    testWidgets('the tab is there for an account that reads prescriptions, and new and cancel are there only for one that writes', (tester) async {
      await openRecord(tester, RxStore(), const Size(390, 844));
      expect(find.text('الوصفات'), findsOneWidget);
      await tapVisible(tester, 'الوصفات');
      expect(find.text('وصفة رقم 3'), findsOneWidget);
      expect(find.text('وصفة جديدة'), findsOneWidget);

      await openRecord(tester, Denied({'PRESCRIPTIONS_WRITE', 'STAFF_MANAGE'}), const Size(390, 844));
      await tapVisible(tester, 'الوصفات');
      expect(find.text('وصفة رقم 3'), findsOneWidget, reason: 'A nurse reads');
      expect(find.text('وصفة جديدة'), findsNothing);
      await tapText(tester, 'وصفة رقم 3');
      expect(find.text('إلغاء الوصفة'), findsNothing);

      await openRecord(tester, Denied({'PRESCRIPTIONS_READ', 'PRESCRIPTIONS_WRITE'}), const Size(390, 844));
      expect(find.text('الوصفات'), findsNothing, reason: 'A secretary has no such tab');
      expect(find.text('المراجعات'), findsWidgets, reason: 'The other tabs are still there');
    });

    testWidgets('the tab, a prescription, the form and its review fit phone, tablet and desktop in both themes', (tester) async {
      addTearDown(() => appearance.mode = ThemeMode.system);
      for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
        appearance.mode = mode;
        for (final size in const [Size(360, 640), Size(375, 667), Size(768, 1024), Size(1280, 720)]) {
          await openRecord(tester, RxStore(), size);
          await tapVisible(tester, 'الوصفات');
          expect(tester.takeException(), isNull, reason: '$size $mode tab');

          await tapText(tester, 'وصفة رقم 3');
          expect(find.text('الجرعة: حبة'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: '$size $mode sheet');
          await tester.tap(find.byTooltip('إغلاق'));
          await tester.pumpAndSettle();

          await tapText(tester, 'وصفة جديدة');
          expect(find.text('الدواء ١'), findsOneWidget);
          await chooseMedicine(tester, 1, 'pen', 'Penicillin V 500');
          await tapVisible(tester, 'إضافة دواء');
          await write(tester, field('dose', 1), 'حبة');
          expect(find.text('تنبيه حساسية محتمل'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: '$size $mode form');
          await tapVisible(tester, 'معاينة وإصدار');
          expect(find.text('المريض: نور سالم'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: '$size $mode review');
        }
      }
    });
  });
}
