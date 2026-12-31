import 'dart:convert';
import 'dart:io';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/diagnosis.dart';
import 'package:clinics_mobile/floating.dart';
import 'package:clinics_mobile/l10n/strings.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/patients/diagnosis.dart';
import 'package:clinics_mobile/patients/diagnosis_form.dart';
import 'package:clinics_mobile/patients/diagnosis_suggest.dart';
import 'package:clinics_mobile/patients/tooth_look.dart';
import 'package:clinics_mobile/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

final day = DateTime(2026, 11, 6, 9, 30);
const patient = Patient('1', 'نور سالم', '000-000-0101');

/// A template with every field type, so each kind of input is exercised.
final allTypes = DiagnosisTemplate.tryParse({
  'id': 'tpl-all', 'code': 'ALL', 'version': 1, 'name': 'نموذج كامل', 'builtIn': false, 'latest': true,
  'definition': {'reviewed': true, 'sections': [
    {'id': 's1', 'title': 'الأساسيات', 'fields': [
      {'id': 'complaint', 'type': 'text', 'label': 'الشكوى', 'required': true, 'maxLength': 40},
      {'id': 'level', 'type': 'choice', 'label': 'الشدة', 'options': [
        {'value': 'LOW', 'label': 'منخفضة'}, {'value': 'HIGH', 'label': 'مرتفعة'}]},
      {'id': 'kinds', 'type': 'multi_choice', 'label': 'الأنواع', 'options': [
        {'value': 'A', 'label': 'نوع أ'}, {'value': 'B', 'label': 'نوع ب'}]},
    ]},
    {'id': 's2', 'title': 'القياسات', 'fields': [
      {'id': 'count', 'type': 'number', 'label': 'العدد', 'min': 0, 'max': 10},
      {'id': 'seen', 'type': 'date', 'label': 'تاريخ المعاينة'},
      {'id': 'main', 'type': 'tooth', 'label': 'السن الرئيسي'},
    ]},
    {'id': 's3', 'title': 'الأسنان', 'fields': [
      {'id': 'findings', 'type': 'tooth_findings', 'label': 'تشخيص كل سن', 'options': [
        {'value': 'DEEP', 'label': 'نخر عميق', 'suggestsState': 'CARIES'},
        {'value': 'NONE', 'label': 'بلا اقتراح'}]},
    ]},
  ]},
})!;

/// Remembers what was saved, and can refuse the next save of a form or of a tooth.
class FormsStore extends DemoClinicStore {
  FormsStore() : super(day);

  final saves = <({String formId, Map<String, Object?> answers, int version, bool complete})>[];
  final toothSaves = <({String tooth, ToothState state, int version})>[];
  ApiFailure? failNext;
  final failTeeth = <String>{};

  @override
  DiagnosisForm saveDiagnosisForm(String patientId, String formId, {required String templateId,
      required Map<String, Object?> answers, String? visitId, required int version, bool complete = false}) {
    saves.add((formId: formId, answers: answers, version: version, complete: complete));
    if (failNext case final failure?) {
      failNext = null;
      throw failure;
    }
    return super.saveDiagnosisForm(patientId, formId, templateId: templateId, answers: answers, visitId: visitId,
        version: version, complete: complete);
  }

  @override
  Tooth saveTooth(String patientId, String tooth, {required ToothState state,
      List<ToothSurface> surfaces = const [], String? note, required int version}) {
    toothSaves.add((tooth: tooth, state: state, version: version));
    if (failTeeth.contains(tooth)) throw const ApiFailure('NETWORK', 'تعذّر الاتصال بالخادم.', uncertain: true);
    return super.saveTooth(patientId, tooth, state: state, surfaces: surfaces, note: note, version: version);
  }
}

class AllTypesStore extends FormsStore {
  @override
  List<DiagnosisTemplate> diagnosisTemplates() => [allTypes];
}

/// A secretary: reads visits, never writes them.
class ReadOnlyFormsStore extends FormsStore {
  @override
  bool can(String permission) => permission != 'VISITS_WRITE';
}

class NoVisitsStore extends DemoClinicStore {
  NoVisitsStore() : super(day);

  @override
  bool can(String permission) => !permission.startsWith('VISITS_');
}

/// The list fails once, then loads.
class FlakyFormsStore extends DemoClinicStore {
  FlakyFormsStore() : super(day);

  bool failed = false;

  @override
  List<DiagnosisFormSummary> diagnosisForms(String patientId) {
    if (!failed) {
      failed = true;
      throw const ApiFailure('NETWORK', 'تعذّر الاتصال بالخادم. تحقق من الاتصال وحاول مجددًا.', uncertain: true);
    }
    return super.diagnosisForms(patientId);
  }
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

/// The list of forms alone on a page, the way the patient record places it.
Future<void> pumpList(WidgetTester tester, ClinicStore store,
    {Size size = const Size(390, 844), Brightness brightness = Brightness.light, String patientId = '1'}) async {
  await setSize(tester, size);
  final who = await store.getPatient(patientId);
  await tester.pumpWidget(appOf(
      Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: DiagnosisCard(store: store, patient: who))),
      brightness));
  await tester.pumpAndSettle();
}

/// A page with one button that opens the form, so closing the form has somewhere to return to.
Future<void> pumpHost(WidgetTester tester, Future<void> Function(BuildContext context) opener,
    {Size size = const Size(390, 844), Brightness brightness = Brightness.light}) async {
  await setSize(tester, size);
  await tester.pumpWidget(appOf(Builder(builder: (context) => Scaffold(
      body: Center(child: TextButton(onPressed: () => opener(context), child: const Text('فتح'))))), brightness));
  await tester.pumpAndSettle();
  await tester.tap(find.text('فتح'));
  await tester.pumpAndSettle();
}

Future<void> openNew(WidgetTester tester, ClinicStore store, DiagnosisTemplate template,
    {Size size = const Size(390, 844), Brightness brightness = Brightness.light}) =>
    pumpHost(tester, (context) => openDiagnosisForm(context, store, patient, template: template),
        size: size, brightness: brightness);

Future<void> openExisting(WidgetTester tester, ClinicStore store, String formId,
    {Size size = const Size(390, 844), Brightness brightness = Brightness.light}) async {
  final summary = (await store.diagnosisForms('1')).firstWhere((form) => form.id == formId);
  await pumpHost(tester, (context) => openDiagnosisForm(context, store, patient, existing: summary),
      size: size, brightness: brightness);
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

/// For what sits in the scrolling page, which may be below the fold.
Future<void> tapVisible(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

Future<void> typeInto(WidgetTester tester, String text, {int index = 0}) async {
  await tester.enterText(find.byType(TextField).at(index), text);
  await tester.pumpAndSettle();
}

/// Picks a tooth in the tooth picker by its code.
Future<void> pickCode(WidgetTester tester, String code) async {
  // The picker is the last route in the tree: a row of the page behind it may show the same tooth code, so `.last`.
  await tester.ensureVisible(find.text(code).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(code).last);
  await tester.pumpAndSettle();
}

/// Goes to the last step of the dental form (five sections).
Future<void> nextTimes(WidgetTester tester, int times) async {
  for (var i = 0; i < times; i++) {
    await tapText(tester, 'التالي');
  }
}

String savedMessage(String message) => '$message ما كتبته ما زال هنا.';

void main() {
  final yaml = File('../backend/openapi.yaml').readAsStringSync().replaceAll('\r\n', '\n');

  group('the dental template and the pure rules', () {
    test('the built-in set has the five sections of the server and stays a draft', () {
      expect([for (final section in dentalTemplate.sections) section.id],
          ['complaint', 'examination', 'teeth', 'radiographic', 'plan']);
      expect(dentalTemplate.reviewed, isFalse);
      expect((dentalTemplate.code, dentalTemplate.version, dentalTemplate.builtIn), ('DENTAL', 1, true));
      final findings = dentalTemplate.field('teethFindings')!;
      expect(findings.type, FieldType.toothFindings);
      expect(findings.option('CARIES_DEEP')!.suggestsState, ToothState.caries);
      expect(findings.option('NEEDS_EXTRACTION')!.suggestsState, ToothState.extractionNeeded);
      expect(findings.option('APICAL_PERIODONTITIS')!.suggestsState, isNull);
      expect(dentalTemplate.field('chiefComplaint')!.required, isTrue);
    });

    test('a field of an unknown type is left out, so a newer template still opens', () {
      final template = DiagnosisTemplate.tryParse({
        'definition': {'sections': [
          {'fields': [
            {'label': 'توقيع', 'type': 'signature', 'id': 'sign'},
            {'label': 'ألم', 'type': 'choice', 'id': 'pain', 'options': [
              {'label': 'خفيف', 'value': 'MILD', 'suggestsState': 'NOT_A_STATE'}]},
          ], 'title': 'أولى', 'id': 'one'},
        ], 'reviewed': true},
        'name': 'قالب', 'version': 2, 'code': 'X', 'id': 't', 'latest': false,
      })!;
      expect(template.fields.map((field) => field.id), ['pain'], reason: 'The order of the keys does not matter');
      expect(template.fields.single.options.single.suggestsState, isNull);
      expect((template.reviewed, template.latest, template.version), (true, false, 2));
    });

    test('numbers are read with Arabic digits and either separator, and nothing else', () {
      expect(parseDiagnosisNumber('٣'), 3);
      expect(parseDiagnosisNumber(' 2,5 '), 2.5);
      expect(parseDiagnosisNumber('١٫٥'), 1.5);
      expect(parseDiagnosisNumber('-4'), -4);
      expect(parseDiagnosisNumber('0x10'), isNull);
      expect(parseDiagnosisNumber('abc'), isNull);
      expect(parseDiagnosisNumber(''), isNull);
      expect(diagnosisNumberText(3.0), '3');
      expect(diagnosisNumberText(2.5), '2.5');
    });

    test('the chart suggestions leave out a tooth that already has the state, and a tooth never examined is offered one', () {
      final store = DemoClinicStore(day);
      final suggestions = toothSuggestions(dentalTemplate, {
        'teethFindings': [
          {'tooth': '36', 'finding': 'CARIES_DEEP'},
          {'tooth': '12', 'finding': 'CARIES_SUPERFICIAL'},
          {'tooth': '16', 'finding': 'FRACTURE'},
          {'tooth': '47', 'finding': 'APICAL_PERIODONTITIS'},
        ],
      }, store.toothChart('1'));
      expect([for (final item in suggestions) (item.tooth, item.proposed, item.current?.state)],
          [('12', ToothState.caries, null), ('16', ToothState.fractured, ToothState.filled)],
          reason: '36 is caries already, and a finding with no state suggests nothing');
    });

    test('two findings on one tooth give one suggestion, the one that needs more attention', () {
      final suggestions = toothSuggestions(dentalTemplate, {
        'teethFindings': [
          {'tooth': '21', 'finding': 'PULP_NECROSIS'},
          {'tooth': '21', 'finding': 'NEEDS_EXTRACTION'},
          {'tooth': '22', 'finding': 'IMPACTED'},
          {'tooth': '22', 'finding': 'CARIES_MODERATE'},
        ],
      }, ToothChart.empty);
      expect([for (final item in suggestions) (item.tooth, item.proposed)],
          [('21', ToothState.extractionNeeded), ('22', ToothState.caries)]);
    });
  });

  group('the demo store behaves like the server', () {
    test('it holds a completed form and a draft with findings for the first patient, newest first', () {
      final store = DemoClinicStore(day);
      final forms = store.diagnosisForms('1');
      expect([for (final form in forms) (form.id, form.completed, form.findingsCount)], [('f2', false, 3), ('f1', true, 2)]);
      expect(store.diagnosisForms('3'), isEmpty);
      expect(store.diagnosisForm('1', 'f2').answers['chiefComplaint'], 'حساسية عند البارد في الأعلى');
      expect(() => store.diagnosisForm('1', 'nope'),
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'HTTP_404')));
    });

    test('a new form is version 0, a stale version is refused, and a repeat returns the stored form', () {
      final store = DemoClinicStore(day);
      final first = store.saveDiagnosisForm('1', 'x1', templateId: dentalTemplateId,
          answers: {'pain': 'MILD'}, version: 0);
      expect((first.version, first.completed), (1, false));
      expect(store.saveDiagnosisForm('1', 'x1', templateId: dentalTemplateId, answers: {'pain': 'MILD'}, version: 0).version, 1,
          reason: 'The same request again after a lost answer');
      expect(() => store.saveDiagnosisForm('1', 'x1', templateId: dentalTemplateId, answers: {'pain': 'SEVERE'}, version: 0),
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'STALE_VERSION')));
      expect(store.saveDiagnosisForm('1', 'x1', templateId: dentalTemplateId, answers: {'pain': 'SEVERE'}, version: 1).version, 2);
    });

    test('required fields count only when completing, and a wrong option is refused', () {
      final store = DemoClinicStore(day);
      expect(store.saveDiagnosisForm('1', 'x2', templateId: dentalTemplateId, answers: const {}, version: 0).version, 1,
          reason: 'A draft may be empty');
      expect(() => store.saveDiagnosisForm('1', 'x2', templateId: dentalTemplateId, answers: const {}, version: 1, complete: true),
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'VALIDATION_FAILED')));
      expect(() => store.saveDiagnosisForm('1', 'x3', templateId: dentalTemplateId, answers: {'pain': 'FOREVER'}, version: 0),
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'VALIDATION_FAILED')));
      expect(() => store.saveDiagnosisForm('1', 'x3', templateId: 'unknown', answers: const {}, version: 0),
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'HTTP_404')));
      expect(() => store.saveDiagnosisForm('2', 'f1', templateId: dentalTemplateId, answers: const {}, version: 0),
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'IDEMPOTENCY_CONFLICT')),
          reason: 'The id belongs to another patient\'s form');
    });

    test('a completed form refuses a draft, and completing it again corrects it', () {
      final store = DemoClinicStore(day);
      store.saveDiagnosisForm('1', 'x4', templateId: dentalTemplateId, answers: {'chiefComplaint': 'ألم'}, version: 0);
      final done = store.saveDiagnosisForm('1', 'x4', templateId: dentalTemplateId,
          answers: {'chiefComplaint': 'ألم'}, version: 1, complete: true);
      expect((done.version, done.completed), (2, true));
      expect(() => store.saveDiagnosisForm('1', 'x4', templateId: dentalTemplateId, answers: {'chiefComplaint': 'ألم'}, version: 2),
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'FORM_COMPLETED')));
      expect(() => store.saveDiagnosisForm('1', 'x4', templateId: dentalTemplateId, answers: {'chiefComplaint': 'ألم'}, version: 1),
          throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', 'STALE_VERSION')));
      final corrected = store.saveDiagnosisForm('1', 'x4', templateId: dentalTemplateId,
          answers: {'chiefComplaint': 'ألم شديد'}, version: 2, complete: true);
      expect((corrected.version, corrected.completed, corrected.answers['chiefComplaint']), (3, true, 'ألم شديد'));
    });

    test('a form never changes the tooth chart by itself', () {
      final store = DemoClinicStore(day);
      store.saveDiagnosisForm('1', 'x5', templateId: dentalTemplateId, version: 0, complete: true, answers: {
        'chiefComplaint': 'ألم', 'teethFindings': [{'tooth': '12', 'finding': 'CARIES_DEEP'}],
      });
      expect(store.toothChart('1')['12'], isNull);
    });
  });

  group('diagnosis requests follow openapi.yaml', () {
    late List<http.Request> requests;
    late ApiClinicStore store;
    String? refuseWith;

    http.Response json(Object? value, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(value)), status,
        headers: {'content-type': 'application/json'});

    Map<String, Object?> formJson({int version = 1, bool complete = false, Map<String, Object?> answers = const {}}) => {
      'id': 'f-1', 'patientId': 'p1', 'visitId': null, 'templateId': 't-1', 'templateCode': 'DENTAL', 'templateVersion': 1,
      'answers': answers, 'completedAt': complete ? '2026-11-08T07:30:00Z' : null, 'version': version,
      'createdAt': '2026-11-08T07:00:00Z', 'updatedAt': '2026-11-08T07:30:00Z',
    };

    setUp(() {
      requests = [];
      refuseWith = null;
      final api = ClinicApi(origin: Uri.parse('https://clinic.example.test/'), client: MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') return json({'token': 't', 'headerName': 'X-CSRF-TOKEN'});
        requests.add(request);
        final path = request.url.path;
        if (request.method == 'PUT') {
          if (refuseWith != null) return json({'code': refuseWith, 'message': 'x'}, 409);
          final body = jsonDecode(request.body) as Map;
          return json(formJson(version: (body['version'] as int) + 1, complete: body['complete'] == true,
              answers: Map<String, Object?>.from(body['answers'] as Map)));
        }
        if (path == '/api/diagnosis/templates') {
          return json([
            {'id': 't-1', 'code': 'DENTAL', 'version': 1, 'name': 'التشخيص السني', 'builtIn': true, 'latest': false,
              'definition': {'sections': [{'id': 's', 'title': 'أولى', 'fields': [
                {'id': 'pain', 'type': 'choice', 'label': 'الألم', 'options': [{'value': 'MILD', 'label': 'خفيف'}]},
                {'id': 'sign', 'type': 'signature', 'label': 'توقيع'},
              ]}], 'reviewed': false}},
            {'id': 't-2', 'code': 'DENTAL', 'version': 2, 'name': 'التشخيص السني', 'builtIn': false, 'latest': true,
              'definition': {'reviewed': true, 'sections': []}},
          ]);
        }
        if (path.endsWith('/diagnosis-forms')) {
          return json([{
            'id': 'f-1', 'visitId': null, 'templateId': 't-1', 'templateCode': 'DENTAL', 'templateVersion': 1,
            'completedAt': null, 'version': 2, 'createdAt': '2026-11-08T07:00:00Z', 'updatedAt': '2026-11-08T07:30:00Z',
          }]);
        }
        return json(formJson(version: 2, answers: {'pain': 'MILD'}));
      }));
      addTearDown(api.close);
      store = ApiClinicStore(api, {'name': 'عيادة', 'timezone': 'Asia/Baghdad', 'permissions': ['VISITS_READ', 'VISITS_WRITE']});
    });

    test('the templates are read from /api/diagnosis/templates, whatever the order of their keys', () async {
      final templates = await store.diagnosisTemplates();
      expect((requests.single.method, requests.single.url.path), ('GET', '/api/diagnosis/templates'));
      expect([for (final template in templates) (template.id, template.version, template.builtIn, template.latest, template.reviewed)],
          [('t-1', 1, true, false, false), ('t-2', 2, false, true, true)]);
      expect(templates.first.fields.map((field) => field.id), ['pain'], reason: 'A field of an unknown type is skipped');
    });

    test('the forms of a patient are summaries in the clinic\'s time, with no count of findings', () async {
      final forms = await store.diagnosisForms('p1');
      expect((requests.single.method, requests.single.url.path), ('GET', '/api/patients/p1/diagnosis-forms'));
      final form = forms.single;
      expect((form.id, form.version, form.completed), ('f-1', 2, false));
      expect(form.findingsCount, isNull);
      expect(form.updatedAt.hour, 10, reason: '07:30 UTC is 10:30 in Baghdad');
    });

    test('one form is read with its answers', () async {
      final form = await store.diagnosisForm('p1', 'f-1');
      expect((requests.single.method, requests.single.url.path), ('GET', '/api/patients/p1/diagnosis-forms/f-1'));
      expect(form.version, 2);
      expect(form.answers, {'pain': 'MILD'});
    });

    test('saving sends the template, the answers, the version read and complete, and a visit only when there is one', () async {
      final saved = await store.saveDiagnosisForm('p1', 'f-1', templateId: 't-1', answers: {'pain': 'MILD'}, version: 0);
      var request = requests.single;
      expect((request.method, request.url.path), ('PUT', '/api/patients/p1/diagnosis-forms/f-1'));
      expect(request.headers['X-CSRF-TOKEN'], 't');
      expect(request.headers['Content-Type'], contains('application/json'));
      expect(jsonDecode(request.body), {'templateId': 't-1', 'answers': {'pain': 'MILD'}, 'version': 0, 'complete': false});
      expect((saved.version, saved.completed), (1, false));

      final completed = await store.saveDiagnosisForm('p1', 'f-1', templateId: 't-1', answers: {'pain': 'MILD'},
          visitId: 'v-1', version: 1, complete: true);
      request = requests.last;
      expect(jsonDecode(request.body),
          {'templateId': 't-1', 'answers': {'pain': 'MILD'}, 'visitId': 'v-1', 'version': 1, 'complete': true});
      expect((completed.version, completed.completed), (2, true));
    });

    test('a save sends only the fields of DiagnosisFormInput, with the required ones', () async {
      await store.saveDiagnosisForm('p1', 'f-1', templateId: 't-1', answers: const {}, visitId: 'v-1', version: 0, complete: true);
      final block = RegExp(r'    DiagnosisFormInput:\n((?:      [^\n]*\n|        [^\n]*\n)+)').firstMatch(yaml)!.group(1)!;
      final properties = {for (final line in block.split('\n')) ?RegExp(r'^        (\w+): ').firstMatch(line)?.group(1)};
      final required = RegExp(r'required: \[([^\]]+)\]').firstMatch(block)!.group(1)!.split(',').map((key) => key.trim());
      final sent = (jsonDecode(requests.single.body) as Map).keys.toSet();
      expect(properties, containsAll(sent), reason: 'additionalProperties is false');
      expect(sent, containsAll(required));
      expect(yaml, contains('  /api/patients/{id}/diagnosis-forms/{formId}:'));
      expect(yaml, contains('operationId: saveDiagnosisForm'));
      expect(yaml, contains('operationId: listDiagnosisForms'));
      expect(yaml, contains('operationId: getDiagnosisForm'));
      expect(yaml, contains('operationId: getDiagnosisTemplates'));
    });

    test('the 409 answers keep their codes, and each has a message for the doctor', () async {
      for (final code in const ['STALE_VERSION', 'FORM_COMPLETED', 'IDEMPOTENCY_CONFLICT']) {
        refuseWith = code;
        await expectLater(store.saveDiagnosisForm('p1', 'f-1', templateId: 't-1', answers: const {}, version: 1),
            throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', code)
                .having((failure) => failure.message, 'message', isNotEmpty)
                .having((failure) => failure.uncertain, 'uncertain', isFalse)));
      }
    });
  });

  group('the list in the record', () {
    testWidgets('shows the forms newest first with a badge, the template and the number of findings', (tester) async {
      await pumpList(tester, DemoClinicStore(day));
      expect(find.text('تشخيص جديد'), findsOneWidget);
      expect(find.text('التشخيص السني'), findsNWidgets(2));
      expect(find.text('مسودة'), findsOneWidget);
      expect(find.text('مكتمل'), findsOneWidget);
      expect(tester.getCenter(find.text('مسودة')).dy, lessThan(tester.getCenter(find.text('مكتمل')).dy),
          reason: 'The draft was saved after the completed form');
      expect(find.text('٣ أسنان مشخَّصة'), findsOneWidget);
      expect(find.text('سنّان مشخَّصان'), findsOneWidget);
      expect(find.textContaining('آخر حفظ:'), findsOneWidget);
      expect(find.textContaining('اكتمل:'), findsOneWidget);
    });

    testWidgets('a patient with no forms sees an empty state, and a secretary sees no button to start one', (tester) async {
      await pumpList(tester, DemoClinicStore(day), patientId: '3');
      expect(find.text('لا توجد نماذج تشخيص بعد'), findsOneWidget);
      expect(find.text('اضغط «تشخيص جديد» لتسجّل الفحص والتشخيص خطوة بخطوة.'), findsOneWidget);
      expect(find.text('تشخيص جديد'), findsOneWidget, reason: 'Only the button, not the hint');

      await pumpList(tester, ReadOnlyFormsStore(), patientId: '3');
      expect(find.text('لم يسجّل الطبيب أي نموذج تشخيص لهذا المريض.'), findsOneWidget);
      expect(find.text('تشخيص جديد'), findsNothing);
      await pumpList(tester, ReadOnlyFormsStore());
      expect(find.text('تشخيص جديد'), findsNothing);
      expect(find.text('مسودة'), findsOneWidget, reason: 'A secretary still reads the list');
    });

    testWidgets('a failed load says so, and the retry loads the list', (tester) async {
      await pumpList(tester, FlakyFormsStore());
      expect(find.text('تعذّر تحميل نماذج التشخيص.'), findsOneWidget);
      expect(find.text('تشخيص جديد'), findsNothing);
      await tapText(tester, 'إعادة المحاولة');
      expect(find.text('مسودة'), findsOneWidget);
    });

    testWidgets('«تشخيص جديد» opens the dental form with its first step and the note that the wording is a draft',
        (tester) async {
      await pumpList(tester, FormsStore());
      await tapText(tester, 'تشخيص جديد');
      expect(find.text('الخطوة ١ من ٥'), findsOneWidget);
      expect(find.text('الشكوى الرئيسية'), findsWidgets);
      expect(find.text('صياغة هذا النموذج مسودة بانتظار مراجعة أطباء الأسنان.'), findsOneWidget);
      expect(find.text('حفظ كمسودة'), findsOneWidget);
    });
  });

  group('the form page', () {
    testWidgets('fills every kind of field through the steps and completes with the answers the server expects', (tester) async {
      final store = AllTypesStore();
      await openNew(tester, store, allTypes);
      expect(find.text('الخطوة ١ من ٣'), findsOneWidget);
      expect(find.text('الأساسيات'), findsWidgets);
      expect(tester.widget<Pressable>(find.ancestor(of: find.text('رجوع').last, matching: find.byType(Pressable)).first).onTap,
          isNull, reason: 'Nothing before the first step');

      await typeInto(tester, 'ألم عند البارد');
      await tapVisible(tester, 'مرتفعة');
      await tapVisible(tester, 'نوع أ');
      await tapVisible(tester, 'نوع ب');
      await tapText(tester, 'التالي');
      expect(find.text('الخطوة ٢ من ٣'), findsOneWidget);

      await typeInto(tester, '٣');
      await tapVisible(tester, 'اختر التاريخ');
      await tester.tap(find.byWidgetPredicate((widget) => widget is Pressable && widget.label == fullDate(DateTime(2026, 11, 15))));
      await tester.pumpAndSettle();
      expect(find.text(fullDate(DateTime(2026, 11, 15))), findsOneWidget);
      await tapVisible(tester, 'اختر السن');
      await pickCode(tester, '46');
      expect(find.text('في المخطط: معالجة جذور'), findsOneWidget, reason: 'The chart\'s state of the tooth, for context');
      await tapText(tester, 'التالي');
      expect(find.text('الخطوة ٣ من ٣'), findsOneWidget);

      await tapVisible(tester, 'إضافة سن');
      await pickCode(tester, '36');
      expect(find.text('تشخيص السن 36'), findsOneWidget);
      expect(find.text('يقترح: نخر'), findsOneWidget, reason: 'The finding says which state it suggests');
      await tapText(tester, 'نخر عميق');
      expect(find.text('في المخطط: نخر'), findsOneWidget);
      await typeInto(tester, 'قرب اللب');
      await tapVisible(tester, 'إضافة سن');
      await pickCode(tester, '12');
      await tapText(tester, 'بلا اقتراح');
      expect(find.text('في المخطط: لم يُفحص'), findsOneWidget);

      await tapText(tester, 'إكمال');
      final save = store.saves.single;
      expect((save.version, save.complete), (0, true));
      expect(save.answers, {
        'complaint': 'ألم عند البارد', 'level': 'HIGH', 'kinds': ['A', 'B'], 'count': 3, 'seen': '2026-11-15', 'main': '46',
        'findings': [
          {'tooth': '36', 'finding': 'DEEP', 'note': 'قرب اللب'},
          {'tooth': '12', 'finding': 'NONE'},
        ],
      });
      expect(find.text('اكتمل التشخيص وحُفظ.'), findsOneWidget);
      expect(find.text('الخطوة ١ من ٣'), findsNothing, reason: 'The form closes');
      expect(store.toothSaves, isEmpty, reason: 'Neither finding changes the chart');
    });

    testWidgets('a tooth is never listed twice with the same finding, and a row can be deleted', (tester) async {
      final store = AllTypesStore();
      await openNew(tester, store, allTypes);
      await nextTimes(tester, 2);
      for (var i = 0; i < 2; i++) {
        await tapVisible(tester, 'إضافة سن');
        await pickCode(tester, '36');
        // The row of the first round shows the same label behind the chooser (a sheet on phones, a dialog on wide
        // windows): the chooser is the last route in the tree, so its label is the last match.
        await tester.tap(find.text('نخر عميق').last);
        await tester.pumpAndSettle();
      }
      expect(find.text('هذا التشخيص مسجّل لهذا السن.'), findsOneWidget);
      expect(find.byTooltip('حذف هذا السن من التشخيص'), findsOneWidget, reason: 'One row only');
      await tester.tap(find.byTooltip('حذف هذا السن من التشخيص'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('حذف هذا السن من التشخيص'), findsNothing);
      expect(find.text('لم تُضف أسنان بعد. اضغط «إضافة سن».'), findsOneWidget);
    });

    testWidgets('a number out of range is flagged, and nothing is saved until it is fixed', (tester) async {
      final store = AllTypesStore();
      await openNew(tester, store, allTypes);
      await typeInto(tester, 'ألم');
      await tapText(tester, 'التالي');
      await typeInto(tester, '25');
      expect(find.text('أدخل رقمًا بين 0 و10.'), findsOneWidget);
      await tapText(tester, 'حفظ كمسودة');
      expect(store.saves, isEmpty);
      expect(find.text('صحّح الرقم المدخل في الحقل: العدد'), findsOneWidget);
      await typeInto(tester, '7');
      await tapText(tester, 'حفظ كمسودة');
      expect(store.saves.single.answers['count'], 7);
    });

    testWidgets('«إكمال» with a required field missing goes back to it and names it; nothing is saved', (tester) async {
      final store = AllTypesStore();
      await openNew(tester, store, allTypes);
      await nextTimes(tester, 2);
      expect(find.text('الخطوة ٣ من ٣'), findsOneWidget);
      await tapText(tester, 'إكمال');
      expect(find.text('الخطوة ١ من ٣'), findsOneWidget, reason: 'The step of the missing field');
      expect(find.text('أكمل الحقل المطلوب: الشكوى'), findsOneWidget);
      expect(find.text('هذا الحقل مطلوب.'), findsOneWidget);
      expect(store.saves, isEmpty);

      await typeInto(tester, 'ألم');
      expect(find.text('هذا الحقل مطلوب.'), findsNothing);
      await nextTimes(tester, 2);
      await tapText(tester, 'إكمال');
      expect(store.saves.single.complete, isTrue);
    });

    testWidgets('«حفظ كمسودة» keeps the answers, needs no required field, and the next save sends the version it got',
        (tester) async {
      final store = AllTypesStore();
      await openNew(tester, store, allTypes);
      await tapText(tester, 'حفظ كمسودة');
      expect(store.saves.single.answers, isEmpty, reason: 'An empty draft is allowed');
      expect(find.text('حُفظت المسودة.'), findsOneWidget);
      expect(find.text('الخطوة ١ من ٣'), findsOneWidget, reason: 'The form stays open');

      await typeInto(tester, 'ألم متقطع');
      await tapVisible(tester, 'منخفضة');
      await tapText(tester, 'حفظ كمسودة');
      expect([for (final save in store.saves) save.version], [0, 1]);
      expect(store.saves.last.formId, store.saves.first.formId);
      expect(store.saves.last.answers, {'complaint': 'ألم متقطع', 'level': 'LOW'});
      expect(store.saves.last.complete, isFalse);
      expect(store.diagnosisForms('1').first.completed, isFalse);
    });

    testWidgets('a failed save keeps the input, explains, and a retry sends the same form id and version', (tester) async {
      final store = AllTypesStore();
      await openNew(tester, store, allTypes);
      await typeInto(tester, 'ألم متقطع');
      const message = 'تعذّر الاتصال بالخادم. تحقق من الاتصال وحاول مجددًا.';
      store.failNext = const ApiFailure('NETWORK', message, uncertain: true);
      await tapText(tester, 'حفظ كمسودة');
      expect(find.text(savedMessage(message)), findsOneWidget);
      expect(find.text('ألم متقطع'), findsOneWidget, reason: 'The text is still in the field');
      expect(find.text('الخطوة ١ من ٣'), findsOneWidget);

      await tapText(tester, 'حفظ كمسودة');
      expect(store.saves.map((save) => (save.version, save.answers['complaint'])),
          [(0, 'ألم متقطع'), (0, 'ألم متقطع')]);
      expect(store.saves.first.formId, store.saves.last.formId);
      expect(find.text('حُفظت المسودة.'), findsOneWidget);
    });

    testWidgets('a stale version or a form completed elsewhere gets a clear message and a reload that shows the stored form',
        (tester) async {
      final store = FormsStore();
      await openExisting(tester, store, 'f2');
      expect(find.text('حساسية عند البارد في الأعلى'), findsOneWidget);
      await typeInto(tester, 'تعديل لم يُحفظ');

      store.failNext = const ApiFailure('STALE_VERSION', 'x');
      await tapText(tester, 'حفظ كمسودة');
      expect(find.textContaining('تغيّر هذا النموذج منذ فتحته'), findsOneWidget);
      expect(find.text('تعديل لم يُحفظ'), findsOneWidget, reason: 'The input stays until the doctor reloads');
      store.failNext = const ApiFailure('FORM_COMPLETED', 'x');
      await tapText(tester, 'حفظ كمسودة');
      expect(find.textContaining('اكتمل هذا النموذج من جهاز آخر'), findsOneWidget);

      await tapText(tester, 'إعادة التحميل');
      expect(find.text('حساسية عند البارد في الأعلى'), findsOneWidget);
      expect(find.text('تعديل لم يُحفظ'), findsNothing);
      expect(find.text('حُمّلت آخر نسخة من النموذج.'), findsOneWidget);
      expect(find.text('إعادة التحميل'), findsNothing);
    });

    testWidgets('a completed form is read only until «تصحيح», and the correction is saved as a completion', (tester) async {
      final store = FormsStore();
      await openExisting(tester, store, 'f1');
      expect(find.text('هذا النموذج مكتمل. اضغط «تصحيح» لتعديله؛ يبقى مكتملًا بعد الحفظ.'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField).first).readOnly, isTrue);
      expect(find.text('حفظ كمسودة'), findsNothing);
      expect(find.text('إكمال'), findsNothing);

      await tapText(tester, 'تصحيح');
      expect(find.text('أنت تصحّح نموذجًا مكتملًا. يُحفظ التصحيح كاملًا ولا يعود النموذج مسودة.'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField).first).readOnly, isFalse);
      expect(find.text('حفظ كمسودة'), findsNothing, reason: 'A completed form takes no draft');
      await typeInto(tester, 'ألم في الأسفل عند الأكل والشرب');
      await tapText(tester, 'حفظ التصحيح');
      final save = store.saves.single;
      expect((save.version, save.complete), (2, true));
      expect(save.answers['chiefComplaint'], 'ألم في الأسفل عند الأكل والشرب');
      expect(store.diagnosisForm('1', 'f1').version, 3);
      expect(store.diagnosisForm('1', 'f1').completed, isTrue);
    });

    testWidgets('a caller who cannot write sees the form read only, with no way to save', (tester) async {
      final store = ReadOnlyFormsStore();
      await openExisting(tester, store, 'f2');
      expect(find.text('للعرض فقط: لا تملك صلاحية تسجيل المراجعات.'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField).first).readOnly, isTrue);
      expect(find.text('حفظ كمسودة'), findsNothing);
      expect(find.text('إكمال'), findsNothing);
      expect(find.text('تصحيح'), findsNothing);
      expect(find.text('التالي'), findsOneWidget, reason: 'The steps can still be read');
      await nextTimes(tester, 2);
      expect(find.text('الخطوة ٣ من ٥'), findsOneWidget);
      expect(find.text('نخر عميق'), findsOneWidget);
      expect(find.byTooltip('حذف هذا السن من التشخيص'), findsNothing);
      expect(find.text('إضافة سن'), findsNothing);
      expect(store.saves, isEmpty);
    });

    testWidgets('leaving with unsaved input asks first', (tester) async {
      final store = AllTypesStore();
      await openNew(tester, store, allTypes);
      await tester.tap(find.byTooltip('رجوع'));
      await tester.pumpAndSettle();
      expect(find.text('الخطوة ١ من ٣'), findsNothing, reason: 'Nothing was typed, so it closes at once');

      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();
      await typeInto(tester, 'ألم');
      await tester.tap(find.byTooltip('رجوع'));
      await tester.pumpAndSettle();
      expect(find.text('تجاهل التغييرات؟'), findsOneWidget);
      await tapText(tester, 'متابعة التعديل');
      expect(find.text('الخطوة ١ من ٣'), findsOneWidget);
      await tester.tap(find.byTooltip('رجوع'));
      await tester.pumpAndSettle();
      await tapText(tester, 'تجاهل');
      expect(find.text('الخطوة ١ من ٣'), findsNothing);
      expect(store.saves, isEmpty);
    });
  });

  group('the chart suggestion after a completion', () {
    /// Completes the demo draft f2: its findings suggest 12 and 16, and 36 already is caries.
    Future<FormsStore> completeDraft(WidgetTester tester) async {
      final store = FormsStore();
      await openExisting(tester, store, 'f2');
      await nextTimes(tester, 4);
      await tapText(tester, 'إكمال');
      return store;
    }

    testWidgets('lists what differs from the chart, all ticked, and changes nothing before a tap', (tester) async {
      final store = await completeDraft(tester);
      expect(find.text('تحديث مخطط الأسنان؟'), findsOneWidget);
      expect(find.text('السن 12: نخر (الحالة الحالية: لم يُفحص)'), findsOneWidget);
      expect(find.text('السن 16: مكسور (الحالة الحالية: محشو)'), findsOneWidget);
      expect(find.textContaining('السن 36:'), findsNothing, reason: 'Tooth 36 is caries in the chart already');
      expect(find.text('تطبيق المحدد (٢)'), findsOneWidget);
      expect(store.toothSaves, isEmpty);
      expect(store.toothChart('1')['12'], isNull);
      expect(store.diagnosisForm('1', 'f2').completed, isTrue, reason: 'The form is saved before the sheet opens');
    });

    testWidgets('applies only the ticked teeth, each with the version read, and says what worked', (tester) async {
      final store = await completeDraft(tester);
      await tapText(tester, 'السن 16: مكسور (الحالة الحالية: محشو)');
      expect(find.text('تطبيق المحدد (١)'), findsOneWidget);
      await tapText(tester, 'تطبيق المحدد (١)');
      expect(store.toothSaves.map((save) => (save.tooth, save.state, save.version)), [('12', ToothState.caries, 0)]);
      expect(store.toothChart('1')['12']!.state, ToothState.caries);
      expect(store.toothChart('1')['16']!.state, ToothState.filled, reason: 'Unticked, so unchanged');
      expect(find.text('تم تحديث السن'), findsOneWidget);
      expect(find.text('حُدّث ١ من ١.'), findsOneWidget);
      await tapText(tester, 'تم');
      expect(find.text('اكتمل التشخيص وحُفظ.'), findsOneWidget);
      expect(find.text('الخطوة ٥ من ٥'), findsNothing, reason: 'The form closes');
    });

    testWidgets('«ليس الآن» changes nothing in the chart', (tester) async {
      final store = await completeDraft(tester);
      await tapText(tester, 'ليس الآن');
      expect(store.toothSaves, isEmpty);
      expect(store.toothChart('1')['12'], isNull);
      expect(store.toothChart('1')['16']!.state, ToothState.filled);
      expect(find.text('اكتمل التشخيص وحُفظ.'), findsOneWidget);
    });

    testWidgets('a tooth that fails is named, the others still apply, and the failed one can be tried again', (tester) async {
      final store = FormsStore()..failTeeth.add('16');
      await openExisting(tester, store, 'f2');
      await nextTimes(tester, 4);
      await tapText(tester, 'إكمال');
      await tapText(tester, 'تطبيق المحدد (٢)');
      expect(store.toothChart('1')['12']!.state, ToothState.caries);
      expect(store.toothChart('1')['16']!.state, ToothState.filled);
      expect(find.text('تم تحديث السن'), findsOneWidget);
      expect(find.textContaining('تعذّر: '), findsOneWidget);
      expect(find.text('حُدّث ١ من ٢.'), findsOneWidget);
      expect(find.text('إعادة محاولة المتعثر (١)'), findsOneWidget);

      store.failTeeth.clear();
      await tapText(tester, 'إعادة محاولة المتعثر (١)');
      expect(store.toothChart('1')['16']!.state, ToothState.fractured);
      expect(store.toothSaves.where((save) => save.tooth == '12'), hasLength(1), reason: '12 is not sent twice');
      expect(find.text('تم'), findsOneWidget);
    });

    testWidgets('a form with nothing to suggest closes without a sheet', (tester) async {
      final store = FormsStore();
      await openExisting(tester, store, 'f1');
      await tapText(tester, 'تصحيح');
      await tapText(tester, 'حفظ التصحيح');
      expect(find.text('تحديث مخطط الأسنان؟'), findsNothing);
      expect(find.text('اكتمل التشخيص وحُفظ.'), findsOneWidget);
    });
  });

  group('the layout fits the window', () {
    testWidgets('a phone shows one step at a time and a wide window shows the sections side by side', (tester) async {
      await openExisting(tester, FormsStore(), 'f2', size: const Size(1280, 800));
      expect(find.text('التالي'), findsNothing, reason: 'No steps on a wide window');
      for (final title in const ['الشكوى الرئيسية', 'الفحص السريري', 'تشخيص الأسنان', 'الفحص الشعاعي', 'الخطة']) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
      final complaint = tester.getTopLeft(find.text('الشكوى الرئيسية')), exam = tester.getTopLeft(find.text('الفحص السريري'));
      expect(complaint.dy, exam.dy, reason: 'The first two sections share a row');
      expect(complaint.dx, greaterThan(exam.dx), reason: 'The first one is at the start, which is the right in Arabic');
      expect(tester.getTopLeft(find.text('تشخيص الأسنان')).dy, greaterThan(complaint.dy), reason: 'The teeth take a row of their own');
      expect(find.text('حفظ كمسودة'), findsOneWidget);
      expect(find.text('إكمال'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the list, the form in every step and the suggestion sheet do not overflow at 360 px, in both themes',
        (tester) async {
      for (final brightness in Brightness.values) {
        for (final size in const [Size(360, 640), Size(768, 1024), Size(1280, 720)]) {
          await pumpList(tester, DemoClinicStore(day), size: size, brightness: brightness);
          expect(tester.takeException(), isNull, reason: 'list $size $brightness');

          final store = FormsStore();
          await openExisting(tester, store, 'f2', size: size, brightness: brightness);
          expect(tester.takeException(), isNull, reason: 'form $size $brightness');
          if (size.width < diagnosisWideFrom) {
            for (var i = 0; i < 4; i++) {
              await tapText(tester, 'التالي');
              expect(tester.takeException(), isNull, reason: 'step ${i + 2} $size $brightness');
            }
          }
          await tapText(tester, 'إكمال');
          expect(find.text('تحديث مخطط الأسنان؟'), findsOneWidget, reason: 'sheet $size $brightness');
          expect(tester.takeException(), isNull, reason: 'sheet $size $brightness');
          await tapText(tester, 'ليس الآن');
        }
      }
    });

    testWidgets('a new form with every field type fits at 360 px, in both themes', (tester) async {
      for (final brightness in Brightness.values) {
        await openNew(tester, AllTypesStore(), allTypes, size: const Size(360, 640), brightness: brightness);
        await tapVisible(tester, 'نوع أ');
        await tapText(tester, 'التالي');
        await tapVisible(tester, 'اختر السن');
        await pickCode(tester, '46');
        await tapText(tester, 'التالي');
        await tapVisible(tester, 'إضافة سن');
        await pickCode(tester, '36');
        await tapText(tester, 'نخر عميق');
        expect(tester.takeException(), isNull, reason: '$brightness');
      }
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

    testWidgets('a caller who reads visits gets the tab «التشخيص», and one who cannot does not', (tester) async {
      await openRecord(tester, DemoClinicStore(day), const Size(390, 844));
      await tapVisible(tester, 'التشخيص');
      expect(find.text('تشخيص جديد'), findsOneWidget);
      expect(find.text('مسودة'), findsOneWidget);

      await openRecord(tester, NoVisitsStore(), const Size(390, 844));
      expect(find.text('التشخيص'), findsNothing);
    });

    testWidgets('the tabs stay in one row: all inside a wide window, and on a phone a row that scrolls and brings '
        'the chosen tab into view', (tester) async {
      for (final size in const [Size(360, 640), Size(390, 844), Size(1280, 720)]) {
        await openRecord(tester, DemoClinicStore(day), size);
        final labels = ['نظرة عامة', 'المراجعات', 'الأسنان', 'التشخيص', 'المال', 'الملفات'];
        final tops = <double>{};
        for (final label in labels) {
          final box = tester.getRect(find.widgetWithText(Pressable, label).first);
          if (size.width >= 1000) {
            expect(box.left, greaterThanOrEqualTo(0), reason: '$label at $size');
            expect(box.right, lessThanOrEqualTo(size.width), reason: '$label at $size');
          }
          tops.add(box.top.roundToDouble());
        }
        if (size.width < 1000) {
          // The row is wider than the phone, so the last tab in view is cut: that says there are more.
          final inside = [for (final label in labels) tester.getRect(find.widgetWithText(Pressable, label).first)]
              .where((box) => box.left >= 0 && box.right <= size.width);
          expect(inside.length, lessThan(labels.length), reason: 'the row scrolls at $size');
          await tester.ensureVisible(find.widgetWithText(Pressable, 'التشخيص').first);
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(Pressable, 'التشخيص').first);
          await tester.pumpAndSettle();
          final chosen = tester.getRect(find.widgetWithText(Pressable, 'التشخيص').first);
          expect(chosen.left, greaterThanOrEqualTo(0), reason: 'the chosen tab at $size');
          expect(chosen.right, lessThanOrEqualTo(size.width), reason: 'the chosen tab at $size');
        }
        expect(tops, hasLength(1), reason: 'one row at $size');
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });
  });

  test('every chart state a finding can suggest has its own look', () {
    final suggested = {
      for (final field in dentalTemplate.fields)
        for (final option in field.options) ?option.suggestsState,
    };
    expect(suggested, {ToothState.caries, ToothState.fractured, ToothState.extractionNeeded, ToothState.impacted});
    expect({for (final state in suggested) state.icon}, hasLength(suggested.length));
  });
}
