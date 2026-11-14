import 'dart:async';

import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/patient_voice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses labeled Arabic fields and preserves leading zero', () {
    expect(parsePatientSpeech('اسم المريضة لينا حسن، ورقم الهاتف ٠٩٤٤١٢٣٤٥٦'),
        (name: 'لينا حسن', phone: '0944123456'));
    expect(parsePatientSpeech('رقم الهاتف صفر تسعة واحد اثنين ثلاثة أربعة خمسة'),
        (name: null, phone: '0912345'));
    expect(parsePatientSpeech('رقم الهاتف ٤٤ أعتقد أو ٧٧'),
        (name: null, phone: null));
  });

  testWidgets('holding and releasing drafts fields without overwriting or saving', (tester) async {
    final calls = <String>[];
    final transcript = Completer<String>();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(patientSpeech, (call) async {
      calls.add(call.method);
      if (call.method == 'recognize') return transcript.future;
      if (call.method == 'stop') transcript.complete('الاسم لينا حسن رقم الهاتف ٠٩٤٤١٢٣٤٥٦');
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(patientSpeech, null));
    final day = DateTime(2026, 11, 14);
    final store = DemoClinicStore(day);
    await tester.pumpWidget(MaterialApp(home: BookingPage(store: store, day: day, enableVoice: true)));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'اسم اكتبه الطبيب');
    final mic = find.text('اضغط مطوّلًا للإملاء');
    await tester.ensureVisible(mic);
    final gesture = await tester.startGesture(tester.getCenter(mic));
    await tester.pump(const Duration(milliseconds: 650));
    expect(calls, ['recognize']);
    expect(tester.widget<TextFormField>(fields.last).controller!.text, isEmpty);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, ['recognize', 'stop']);
    expect(tester.widget<TextFormField>(fields.first).controller!.text, 'اسم اكتبه الطبيب');
    expect(tester.widget<TextFormField>(fields.last).controller!.text, '0944123456');
    expect(store.search('0944123456'), isEmpty);
  });
}
