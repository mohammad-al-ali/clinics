import 'dart:async';
import 'dart:typed_data';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/assistant/assistant_client.dart';
import 'package:clinics_mobile/assistant/assistant_controller.dart';
import 'package:clinics_mobile/assistant/assistant_models.dart';
import 'package:clinics_mobile/assistant/speech_input.dart';
import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/floating.dart' show Pressable;
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/pickers.dart';
import 'package:material_ui/material_ui.dart';
import 'dart:ui' show Tristate;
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
  Future<AssistantCapabilities> capabilities() async => AssistantCapabilities(enabled: enabled, audioInput: true,
      help: const [AssistantAnswerItem(title: 'عرض مواعيد يوم', examples: ['مواعيد بكرا'])]);

  @override
  Future<AssistantResult> interpret(String requestId, AssistantContext context,
      {String? transcript, Uint8List? wav, String? action}) async {
    sent.add((context: context, transcript: transcript, wav: wav, action: action));
    return answers.removeAt(0)();
  }

  final asked = <({Map<String, Object?> question, String patientId})>[];

  @override
  Future<AssistantResult> answer(String requestId, Map<String, Object?> question, String patientId) async {
    asked.add((question: question, patientId: patientId));
    return answers.removeAt(0)();
  }
}

AssistantResult answer(AssistantAnswer answer, {String heard = 'طلب تجريبي'}) =>
    AssistantResult(requestId: 'r', status: AssistantStatus.answer, heard: heard, answer: answer);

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
  // The microphone is out of the bar for now, so that the + button keeps the middle (AssistantHost.microphoneInBar).
  // These tests are about the assistant itself and put it back.
  setUp(() => AssistantHost.microphoneInBar = true);
  tearDown(() => AssistantHost.microphoneInBar = false);

  testWidgets('with the microphone out of the bar, the + button keeps the middle even when the assistant is on',
      (tester) async {
    AssistantHost.microphoneInBar = false;
    await pumpApp(tester);
    expect(find.byKey(mic), findsNothing);
    expect(find.byTooltip('موعد جديد'), findsOneWidget);
  });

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
    expect(find.widgetWithText(TextField, 'لينا حسن'), findsOneWidget);
    expect(find.text('0944555666'), findsOneWidget);
    expect(find.textContaining('10:30 صباحًا'), findsOneWidget);
    expect(find.text('مقترح من المساعد'), findsWidgets);
    expect(store.today(day), hasLength(before), reason: 'The assistant must not save');

    await tapText(tester, 'حجز الموعد');
    expect(store.today(day), hasLength(before + 1));
  });

  testWidgets('filling an open form keeps what the doctor typed unless they confirm', (tester) async {
    final (_, client, _) = await pumpApp(tester);
    await tester.tap(find.byTooltip('موعد جديد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'سامي يدوي');
    await tester.pumpAndSettle();
    client.answers.add(() => draft(AssistantDraft(target: AssistantScreen.bookingCreate, patientMatch: 'NEW',
        fields: {AssistantField.name: 'لينا حسن', AssistantField.phone: '0944555666'})));

    await speak(tester);

    final context = client.sent.single.context;
    expect(context.screen, AssistantScreen.bookingCreate);
    expect(context.filledFields, contains(AssistantField.name));
    expect(find.text('استبدال ما كتبته؟'), findsOneWidget);
    await tapText(tester, 'إبقاء ما كتبته');
    expect(find.widgetWithText(TextField, 'سامي يدوي'), findsOneWidget);
    expect(find.widgetWithText(TextField, '0944555666'), findsOneWidget, reason: 'Empty fields are filled');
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
    expect(find.textContaining('000-000-0202'), findsOneWidget);
    expect(find.text('افتراضي من المساعد — تحقّق منه'), findsOneWidget);
    await tapText(tester, 'حجز الموعد');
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

    expect(find.text('حجز الموعد'), findsNothing);
    expect(find.text('تغيّرت الشاشة أثناء التحليل، فلم أفتح شيئًا. أعد الطلب إن لزم.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing, reason: 'Assistant messages appear in a window');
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

  testWidgets('errors are explained in a window and the manual path stays available', (tester) async {
    final (assistant, client, _) = await pumpApp(tester);
    client.answers.add(() => throw const ApiFailure('ASSISTANT_UNAVAILABLE', 'المساعد غير متاح الآن. أكمل يدويًا.'));
    await speak(tester);
    expect(find.text('المساعد غير متاح الآن. أكمل يدويًا.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('حاول مجددًا'), findsNothing, reason: 'Speech is not kept, so there is nothing to resend');
    expect(assistant.phase, AssistantPhase.idle);
    await tapText(tester, 'إغلاق');
    await tester.tap(find.byTooltip('موعد جديد'));
    await tester.pumpAndSettle();
    expect(find.text('حجز الموعد'), findsOneWidget);
  });

  testWidgets('a typed request is sent as text, and the opened form notes what was asked', (tester) async {
    final (_, client, store) = await pumpApp(tester);
    final before = store.today(day).length;
    await tester.tap(find.byKey(const ValueKey('assistant-keyboard')));
    await tester.pumpAndSettle();
    expect(find.text('اكتب طلبك'), findsOneWidget);
    expect(find.text('مواعيد بكرا'), findsOneWidget, reason: 'Examples come from the capability list');

    client.answers.add(() => draft(AssistantDraft(target: AssistantScreen.bookingCreate, patientMatch: 'NEW',
        fields: {AssistantField.name: 'لينا حسن', AssistantField.date: isoDate(day), AssistantField.time: '10:30'}),
        heard: 'احجز للينا حسن الساعة عشرة ونص'));
    await tester.enterText(find.byType(TextField).last, 'احجز للينا حسن الساعة عشرة ونص');
    await tapText(tester, 'إرسال');

    expect(client.sent.single.transcript, 'احجز للينا حسن الساعة عشرة ونص');
    expect(client.sent.single.wav, isNull);
    expect(find.widgetWithText(TextField, 'لينا حسن'), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-note')), findsOneWidget);
    expect(find.text('طلبت: «احجز للينا حسن الساعة عشرة ونص»'), findsOneWidget);
    expect(find.text('جهّزتُ الشاشة. راجِع الحقول المقترحة ثم احفظ بنفسك.'), findsOneWidget);
    expect(store.today(day), hasLength(before), reason: 'Typing saves nothing either');

    await tester.tap(find.bySemanticsLabel('إخفاء الملاحظة'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('assistant-note')), findsNothing);
  });

  testWidgets('the note offers the other request from the same sentence', (tester) async {
    final (_, client, _) = await pumpApp(tester);
    client.answers.add(() => AssistantResult(requestId: 'r', status: AssistantStatus.draft,
        heard: 'مواعيد بكرا وافتح ملف سامر',
        draft: AssistantDraft(target: AssistantScreen.today,
            fields: {AssistantField.date: isoDate(day.add(const Duration(days: 1)))}),
        followUps: const [AssistantFollowUp(action: 'open_patient', label: 'فتح ملف مريض', heard: 'افتح ملف سامر')]));
    await speak(tester);
    expect(find.text('عرضتُ مواعيد اليوم المطلوب.'), findsOneWidget);

    client.answers.add(() => answer(const AssistantAnswer(kind: 'PATIENT_NOT_FOUND', title: 'لم أجد المريض',
        text: 'لم أجد مريضًا باسم أو رقم «سامر».')));
    await tapText(tester, 'فتح ملف مريض');
    expect(client.sent.last.transcript, 'افتح ملف سامر');
    expect(client.sent.last.action, 'open_patient');
    expect(find.byKey(const ValueKey('assistant-note')), findsNothing, reason: 'A new request clears the old note');
    expect(find.text('لم أجد المريض'), findsOneWidget);
  });

  testWidgets('a failed typed request can be sent again from the window', (tester) async {
    final (assistant, client, _) = await pumpApp(tester);
    client.answers.add(() => throw const ApiFailure('ASSISTANT_TIMEOUT', 'لم يرد المساعد في الوقت المحدد.'));
    await assistant.ask('كم موعد عندي بكرا؟');
    await tester.pumpAndSettle();
    expect(find.text('لم يرد المساعد في الوقت المحدد.'), findsOneWidget);

    client.answers.add(() => answer(const AssistantAnswer(kind: 'DATA', title: 'مواعيد الغد', text: 'غدًا: لا مواعيد.')));
    await tapText(tester, 'حاول مجددًا');
    expect(client.sent.map((request) => request.transcript), ['كم موعد عندي بكرا؟', 'كم موعد عندي بكرا؟']);
    expect(find.text('غدًا: لا مواعيد.'), findsOneWidget);
  });

  testWidgets('asking what the assistant can do lists its capabilities, and an example runs when tapped',
      (tester) async {
    final (_, client, _) = await pumpApp(tester);
    client.answers.add(() => answer(const AssistantAnswer(kind: 'HELP', title: 'ماذا أستطيع أن أفعل؟',
        text: 'أجهّز لك الشاشة المطلوبة وتراجعها أنت وتحفظ.', items: [
          AssistantAnswerItem(title: 'عرض مواعيد يوم', detail: 'يفتح قائمة المواعيد لليوم الذي تذكره.',
              examples: ['مواعيد بكرا']),
          AssistantAnswerItem(title: 'أسئلة عن العيادة', examples: ['كم موعد عندي بكرا؟']),
        ]), heard: 'بماذا تستطيع مساعدتي'));
    await speak(tester);

    expect(find.text('ماذا أستطيع أن أفعل؟'), findsOneWidget);
    expect(find.text('سمعت: «بماذا تستطيع مساعدتي»'), findsOneWidget);
    expect(find.text('عرض مواعيد يوم'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing, reason: 'Answers stay in a window until closed');

    client.answers.add(() => draft(AssistantDraft(target: AssistantScreen.today,
        fields: {AssistantField.date: isoDate(day.add(const Duration(days: 1)))}), heard: 'مواعيد بكرا'));
    await tester.tap(find.text('مواعيد بكرا'));
    await tester.pumpAndSettle();

    expect(client.sent.last.transcript, 'مواعيد بكرا', reason: 'An example is sent as written');
    expect(find.text('ماذا أستطيع أن أفعل؟'), findsNothing);
    expect(find.text('لا توجد مواعيد في هذا اليوم.'), findsOneWidget);
  });

  testWidgets('a medical question gets the fixed reply in a window and opens nothing', (tester) async {
    final (_, client, store) = await pumpApp(tester);
    final before = store.today(day).length;
    client.answers.add(() => answer(const AssistantAnswer(kind: 'MEDICAL_DECLINED', title: 'سؤال طبي',
        text: 'عذرًا، لا أجيب عن الأسئلة الطبية ولا أقدّم نصائح علاجية حاليًا.')));
    await speak(tester);
    expect(find.text('سؤال طبي'), findsOneWidget);
    await tapText(tester, 'إغلاق');
    expect(find.text('سؤال طبي'), findsNothing);
    expect(store.today(day), hasLength(before));
  });

  testWidgets('a question about a shared name asks which patient, then shows the server answer', (tester) async {
    final (_, client, _) = await pumpApp(tester);
    client.answers.add(() => const AssistantResult(requestId: 'r', status: AssistantStatus.needsClarification,
      reason: 'PATIENT_AMBIGUOUS', heard: 'متى موعد نور سالم', question: {'metric': 'NEXT_APPOINTMENT'},
      choices: [
        AssistantChoice(kind: 'PATIENT', patientId: '1', name: 'نور سالم', phone: '000-000-0101'),
        AssistantChoice(kind: 'PATIENT', patientId: '2', name: 'نور سالم', phone: '000-000-0202'),
      ]));
    client.answers.add(() => AssistantResult(requestId: 'r', status: AssistantStatus.answer,
      answer: AssistantAnswer(kind: 'DATA', title: 'الموعد القادم', text: 'نور سالم: الموعد القادم غدًا الساعة 10:30.',
          actionLabel: 'عرض مواعيد الغد', actionDraft: AssistantDraft(target: AssistantScreen.today,
              fields: {AssistantField.date: isoDate(day.add(const Duration(days: 1)))}))));

    await speak(tester);
    await tapText(tester, '000-000-0202');

    expect(client.asked.single.patientId, '2');
    expect(client.asked.single.question, {'metric': 'NEXT_APPOINTMENT'});
    expect(find.text('نور سالم: الموعد القادم غدًا الساعة 10:30.'), findsOneWidget);
    expect(find.text('سمعت: «متى موعد نور سالم»'), findsOneWidget);
    await tapText(tester, 'عرض مواعيد الغد');
    expect(find.text('لا توجد مواعيد في هذا اليوم.'), findsOneWidget);
    expect(client.sent, hasLength(1), reason: 'Picking the patient does not call the model again');
  });

  testWidgets('the more tab shows what the assistant can do without a request', (tester) async {
    final (_, client, _) = await pumpApp(tester);
    await tester.tap(find.descendant(of: find.byType(ShellBar), matching: find.text('المزيد')));
    await tester.pumpAndSettle();
    expect(find.byKey(mic), findsOneWidget, reason: 'The microphone stays on every tab');
    await tapText(tester, 'ماذا يستطيع المساعد؟');
    expect(find.text('عرض مواعيد يوم'), findsOneWidget);
    expect(client.sent, isEmpty, reason: 'The list comes from the capabilities read at sign-in');

    client.answers.add(() => draft(AssistantDraft(target: AssistantScreen.today,
        fields: {AssistantField.date: isoDate(day.add(const Duration(days: 1)))})));
    await tester.tap(find.text('مواعيد بكرا'));
    await tester.pumpAndSettle();
    expect(client.sent.single.transcript, 'مواعيد بكرا');
    expect(client.sent.single.context.screen, AssistantScreen.more);
    expect(tester.widget<ShellBar>(find.byType(ShellBar)).selected, ShellTab.appointments,
        reason: 'A day draft returns to the appointments tab');
    expect(find.text('لا توجد مواعيد في هذا اليوم.'), findsOneWidget);
  });

  testWidgets('a medical-history draft adds the said conditions and saves nothing', (tester) async {
    final (_, client, store) = await pumpApp(tester);
    client.answers.add(() => draft(const AssistantDraft(target: AssistantScreen.medicalHistoryEdit, patientId: '1',
        patientMatch: 'EXISTING', fields: {AssistantField.conditions: 'DIABETES,ANTICOAGULANT',
          AssistantField.medications: 'وارفارين'}), heard: 'نور سالم عندها سكري وبتاخد مميع'));
    await speak(tester);

    // What a screen reader would say: each condition is a choice that is selected or not.
    final semantics = tester.ensureSemantics();
    bool ticked(String label) => tester.getSemantics(find.widgetWithText(Pressable, label))
        .getSemanticsData().flagsCollection.isSelected == Tristate.isTrue;
    expect(ticked('سكري'), isTrue);
    expect(ticked('مميعات دم'), isTrue);
    expect(ticked('ربو'), isTrue, reason: 'What was already recorded stays ticked');
    expect(store.medicalHistory('1').conditions, hasLength(2), reason: 'Nothing is saved before the doctor saves');

    await tapText(tester, 'حفظ التاريخ الطبي');
    expect(store.medicalHistory('1').conditions, [MedicalCondition.anticoagulant, MedicalCondition.diabetes,
        MedicalCondition.asthma, MedicalCondition.allergyPenicillin]);
    expect(store.medicalHistory('1').medications, 'وارفارين');
    semantics.dispose();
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
        fields: {AssistantField.name: 'سامر خليل', AssistantField.phone: '0944111222', AssistantField.sex: 'MALE',
          AssistantField.age: '41', AssistantField.occupation: 'محاسب'}),
        reason: 'SIMILAR_PATIENT_EXISTS'));
    await speak(tester);
    expect(find.text('مريض جديد'), findsWidgets);
    expect(find.text('يوجد مريض بالاسم نفسه. تأكّد قبل الحفظ.'), findsOneWidget);
    expect(find.widgetWithText(TextField, '41'), findsOneWidget, reason: 'A said age opens the age field');
    expect(find.widgetWithText(TextField, 'محاسب'), findsOneWidget, reason: 'Extra fields unfold when filled');
    expect(store.search('سامر'), isEmpty, reason: 'Nothing is saved before the doctor saves');
    await tapText(tester, 'حفظ المريض');
    final saved = store.search('سامر').single;
    expect(saved.phone, '0944111222');
    expect(saved.birthDateEstimated, isTrue);
    expect(saved.ageOn(DateTime.now()), 41, reason: "The demo clinic's today is the device's");
    expect(find.text('ملف المريض'), findsOneWidget);
    expect(find.text('41 سنة تقريبًا · ذكر'), findsOneWidget);
  });

  testWidgets('a spoken status change waits for the doctor to confirm it', (tester) async {
    final (assistant, client, store) = await pumpApp(tester);
    client.answers.add(() => draft(AssistantDraft(target: AssistantScreen.appointmentStatus, patientId: '3',
        patientMatch: 'EXISTING', fields: {AssistantField.status: 'ARRIVED', AssistantField.date: isoDate(day)}),
        heard: 'عمر عادل وصل'));
    await speak(tester);
    expect(find.text('تأكيد حالة الموعد'), findsOneWidget);
    expect(assistant.note?.message, 'جهّزتُ تغيير حالة الموعد. لن يُحفظ حتى تضغط زر التأكيد.');
    expect(store.today(day).last.status, ArrivalStatus.booked, reason: 'Nothing is saved before the doctor confirms');
    await tapText(tester, 'تأكيد: وصل');
    expect(store.today(day).last.status, ArrivalStatus.arrived);
    expect(find.text('عمر عادل: سُجّل الوصول.'), findsOneWidget);
    expect(assistant.note, isNull, reason: 'The note goes with the window it was about');

    // Said again, the window explains instead of offering the same change.
    client.answers.add(() => draft(AssistantDraft(target: AssistantScreen.appointmentStatus, patientId: '3',
        patientMatch: 'EXISTING', fields: {AssistantField.status: 'ARRIVED', AssistantField.date: isoDate(day)})));
    await speak(tester);
    expect(find.text('مسجّل «وصل» مسبقًا.'), findsOneWidget);
    expect(find.textContaining('تأكيد:'), findsNothing);
  });

  testWidgets('a spoken new time opens the reschedule window prefilled, also after a patient choice',
      (tester) async {
    final (assistant, client, store) = await pumpApp(tester);
    client.answers.add(() => draft(const AssistantDraft(target: AssistantScreen.appointmentReschedule,
        patientId: '3', patientMatch: 'EXISTING', appointmentId: 'a2', fields: {AssistantField.time: '17:00'}),
        heard: 'أجّل موعد عمر عادل للساعة خمسة'));
    await speak(tester);
    expect(find.text('تغيير وقت الموعد'), findsOneWidget);
    expect(tester.widget<TimeWheel>(find.byType(TimeWheel)).value, const TimeOfDay(hour: 17, minute: 0));
    expect(find.text('مقترح من المساعد'), findsOneWidget);
    expect(store.getAppointment('a2').at.hour, 11, reason: 'Nothing is saved before the doctor saves');
    await tapText(tester, 'حفظ الوقت الجديد');
    expect(store.getAppointment('a2').at, DateTime(2026, 11, 6, 17));
    expect(assistant.note, isNull);

    // Without an appointment id the patient's next booked arrival is used, and a day alone keeps the time.
    client.answers.add(() => draft(AssistantDraft(target: AssistantScreen.appointmentReschedule, patientId: '3',
        patientMatch: 'EXISTING', fields: {AssistantField.date: isoDate(DateTime(2026, 11, 9))},
        missing: const {AssistantField.time})));
    await speak(tester);
    expect(find.text('لم يُذكر وقت، فأبقيتُ الوقت الحالي. غيّره إن لزم.'), findsOneWidget);
    await tapText(tester, 'حفظ الوقت الجديد');
    expect(store.getAppointment('a2').at, DateTime(2026, 11, 9, 17));
  });
}
