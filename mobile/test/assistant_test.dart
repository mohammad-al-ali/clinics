import 'dart:async';
import 'dart:typed_data';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/assistant/assistant_client.dart';
import 'package:clinics_mobile/assistant/assistant_controller.dart';
import 'package:clinics_mobile/assistant/assistant_models.dart';
import 'package:clinics_mobile/assistant/speech_input.dart';
import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final day = DateTime(2026, 11, 6, 9, 30);
const mic = ValueKey('assistant-mic');

/// Answers queued per test; records what the client sent. No network, no model.
class FakeAssistantClient implements AssistantClient {
  FakeAssistantClient({this.enabled = true});

  final bool enabled;
  final sent = <({AssistantContext context, String? transcript, Uint8List? wav, String? action})>[];
  final answers = <FutureOr<AssistantResult> Function()>[];

  @override
  Future<AssistantCapabilities> capabilities() async => AssistantCapabilities(enabled: enabled, audioInput: true);

  @override
  Future<AssistantResult> interpret(String requestId, AssistantContext context,
      {String? transcript, Uint8List? wav, String? action}) async {
    sent.add((context: context, transcript: transcript, wav: wav, action: action));
    return answers.removeAt(0)();
  }
}

/// Stands in for the microphone; returns a fixed transcript.
class FakeSpeech implements SpeechInput {
  @override
  bool get needsServerAudio => false;
  @override
  Future<void> start() async {}
  @override
  Future<Utterance?> stop() async => const SpokenText('طلب تجريبي');
  @override
  Future<void> cancel() async {}
}

AssistantResult draft(AssistantDraft draft, {String heard = 'طلب تجريبي', String? reason}) =>
    AssistantResult(requestId: 'r', status: AssistantStatus.draft, heard: heard, draft: draft, reason: reason);

Future<(AssistantController, FakeAssistantClient, DemoClinicStore)> pumpApp(WidgetTester tester,
    {bool enabled = true}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final store = DemoClinicStore(day);
  final client = FakeAssistantClient(enabled: enabled);
  final assistant = AssistantController(speech: SpeechInputs(server: FakeSpeech.new));
  addTearDown(assistant.dispose);
  await assistant.attach(client, store);
  await tester.pumpWidget(ClinicsApp(now: () => day, store: store, assistant: assistant));
  await tester.pumpAndSettle();
  return (assistant, client, store);
}

/// Press and hold the microphone, then release.
Future<void> speak(WidgetTester tester, {bool settle = true}) async {
  final gesture = await tester.startGesture(tester.getCenter(find.byKey(mic)));
  await tester.pump(const Duration(milliseconds: 500));
  await gesture.up();
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('voice booking opens a prefilled form and saves nothing until the doctor saves', (tester) async {
    final (_, client, store) = await pumpApp(tester);
    client.answers.add(() => draft(AssistantDraft(target: AssistantScreen.bookingCreate, patientMatch: 'NEW',
        fields: {AssistantField.name: 'لينا حسن', AssistantField.phone: '0944555666',
          AssistantField.date: isoDate(day), AssistantField.time: '10:30'}), heard: 'احجز للينا حسن'));
    final before = store.today(day).length;

    await speak(tester);

    expect(client.sent.single.context.screen, AssistantScreen.today);
    expect(client.sent.single.context.viewedDate, day);
    expect(client.sent.single.transcript, 'طلب تجريبي');
    expect(find.widgetWithText(TextFormField, 'لينا حسن'), findsOneWidget);
    expect(find.text('0944555666'), findsOneWidget);
    expect(find.text('10:30'), findsOneWidget);
    expect(find.text('مقترح من المساعد'), findsWidgets);
    expect(store.today(day), hasLength(before), reason: 'The assistant must not save');

    await tapText(tester, 'مراجعة الموعد');
    await tapText(tester, 'حفظ الموعد');
    expect(store.today(day), hasLength(before + 1));
  });

  testWidgets('filling an open form keeps what the doctor typed unless they confirm', (tester) async {
    final (_, client, _) = await pumpApp(tester);
    await tapText(tester, 'موعد جديد');
    await tester.enterText(find.byType(TextFormField).at(0), 'سامي يدوي');
    await tester.pump();
    client.answers.add(() => draft(AssistantDraft(target: AssistantScreen.bookingCreate, patientMatch: 'NEW',
        fields: {AssistantField.name: 'لينا حسن', AssistantField.phone: '0944555666'})));

    await speak(tester);

    final context = client.sent.single.context;
    expect(context.screen, AssistantScreen.bookingCreate);
    expect(context.filledFields, contains(AssistantField.name));
    expect(find.text('استبدال ما كتبته؟'), findsOneWidget);
    await tapText(tester, 'إبقاء ما كتبته');
    expect(find.widgetWithText(TextFormField, 'سامي يدوي'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '0944555666'), findsOneWidget, reason: 'Empty fields are filled');
  });

  testWidgets('choosing between patients who share a name completes the draft on the device', (tester) async {
    final (_, client, store) = await pumpApp(tester);
    client.answers.add(() => AssistantResult(requestId: 'r', status: AssistantStatus.needsClarification,
      reason: 'PATIENT_AMBIGUOUS', heard: 'احجز لنور سالم الساعة ٤',
      draft: AssistantDraft(target: AssistantScreen.bookingCreate,
          fields: {AssistantField.name: 'نور سالم', AssistantField.date: isoDate(day), AssistantField.time: '16:00'},
          assumed: {AssistantField.time}),
      choices: const [
        AssistantChoice(kind: 'PATIENT', patientId: '1', name: 'نور سالم', phone: '000-000-0101'),
        AssistantChoice(kind: 'PATIENT', patientId: '2', name: 'نور سالم', phone: '000-000-0202'),
        AssistantChoice(kind: 'NEW_PATIENT', name: 'نور سالم'),
      ]));

    await speak(tester);
    expect(find.text('000-000-0101'), findsOneWidget);
    await tapText(tester, '000-000-0202');

    expect(client.sent, hasLength(1), reason: 'A pick needs no second request');
    expect(find.text('000-000-0202'), findsOneWidget);
    expect(find.text('افتراضي من المساعد — تحقّق منه'), findsOneWidget);
    await tapText(tester, 'مراجعة الموعد');
    await tapText(tester, 'حفظ الموعد');
    expect(store.today(day).where((arrival) => arrival.patient.id == '2' && arrival.at.hour == 16), hasLength(1));
  });

  testWidgets('an answer that arrives after the screen changed is not applied', (tester) async {
    final (assistant, client, _) = await pumpApp(tester);
    final answer = Completer<AssistantResult>();
    client.answers.add(() => answer.future);

    await speak(tester, settle: false);
    expect(assistant.phase, AssistantPhase.analyzing);
    await tester.tap(find.byTooltip('بحث عن مريض'));
    await tester.pump(const Duration(seconds: 1));
    answer.complete(draft(const AssistantDraft(target: AssistantScreen.bookingCreate,
        fields: {AssistantField.time: '10:00'})));
    await tester.pumpAndSettle();

    expect(find.text('مراجعة الموعد'), findsNothing);
    expect(find.text('تغيّرت الشاشة أثناء التحليل. أعد الطلب إن لزم.'), findsOneWidget);
  });

  testWidgets('the microphone is its own accessible button, not the whole screen', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester);
    final node = tester.getSemantics(find.bySemanticsLabel('المساعد الصوتي: اضغط مطوّلًا وتكلّم'));
    expect(node.rect.size, const Size(60, 60));
    expect(node.flagsCollection.isButton, isTrue);
    semantics.dispose();
  });

  testWidgets('a short tap keeps listening and cancelling sends nothing', (tester) async {
    final (assistant, client, _) = await pumpApp(tester);
    await tester.tap(find.byKey(mic));
    await tester.pump();
    expect(assistant.phase, AssistantPhase.listening);
    await tester.tap(find.bySemanticsLabel('إلغاء الاستماع'));
    await tester.pumpAndSettle();
    expect(assistant.phase, AssistantPhase.idle);
    expect(client.sent, isEmpty);
  });

  testWidgets('errors are explained and the manual path stays available', (tester) async {
    final (assistant, client, _) = await pumpApp(tester);
    client.answers.add(() => throw const ApiFailure('ASSISTANT_UNAVAILABLE', 'المساعد غير متاح الآن. أكمل يدويًا.'));
    await speak(tester);
    expect(find.text('المساعد غير متاح الآن. أكمل يدويًا.'), findsOneWidget);
    expect(assistant.phase, AssistantPhase.idle);
    await tapText(tester, 'موعد جديد');
    expect(find.text('مراجعة الموعد'), findsOneWidget);
  });

  testWidgets('no microphone when the assistant is off or in the in-memory demo', (tester) async {
    await pumpApp(tester, enabled: false);
    expect(find.byKey(mic), findsNothing);
    await tester.pumpWidget(ClinicsApp(key: UniqueKey(), now: () => day, store: DemoClinicStore(day)));
    await tester.pumpAndSettle();
    expect(find.byKey(mic), findsNothing);
  });

  testWidgets('a day request switches the list, and a new-patient draft opens the form', (tester) async {
    final (_, client, store) = await pumpApp(tester);
    client.answers.add(() => draft(AssistantDraft(target: AssistantScreen.today,
        fields: {AssistantField.date: isoDate(day.add(const Duration(days: 1)))})));
    await speak(tester);
    expect(find.text('لا توجد مواعيد في هذا اليوم.'), findsOneWidget);

    client.answers.add(() => draft(const AssistantDraft(target: AssistantScreen.patientCreate, patientMatch: 'NEW',
        fields: {AssistantField.name: 'سامر خليل', AssistantField.phone: '0944111222'}),
        reason: 'SIMILAR_PATIENT_EXISTS'));
    await speak(tester);
    expect(find.text('مريض جديد'), findsWidgets);
    expect(store.search('سامر'), isEmpty, reason: 'Nothing is saved before the doctor saves');
    await tapText(tester, 'حفظ المريض');
    expect(store.search('سامر').single.phone, '0944111222');
    expect(find.text('ملف المريض'), findsOneWidget);
  });
}
