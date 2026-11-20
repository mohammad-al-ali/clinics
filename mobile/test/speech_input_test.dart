import 'dart:typed_data';

import 'package:clinics_mobile/assistant/speech_input.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Input implements SpeechInput {
  _Input(this.name);
  final String name;
  @override
  bool get needsServerAudio => name == 'server';
  @override
  Future<void> start() async {}
  @override
  Future<Utterance?> stop() async => null;
  @override
  Future<void> cancel() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = DeviceSpeech.speechChannel;
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('uses the device recognizer when Arabic is installed, the server otherwise', () async {
    Future<String> pick(bool ready) async =>
        ((await SpeechInputs(server: () => _Input('server'), device: () => _Input('device'),
            deviceReady: () async => ready).next()) as _Input).name;
    expect(await pick(true), 'device');
    expect(await pick(false), 'server');

    final inputs = SpeechInputs(server: () => _Input('server'), device: () => _Input('device'),
        deviceReady: () async => true);
    expect(((await inputs.next()) as _Input).name, 'device');
    inputs.deviceFailed();
    expect(((await inputs.next()) as _Input).name, 'server');
    expect(((await SpeechInputs(server: () => _Input('server')).next()) as _Input).name, 'server');
  });

  test('reads availability from the native channel', () async {
    for (final (status, ready) in [('ready', true), ('unknown', true), ('unavailable', false)]) {
      messenger.setMockMethodCallHandler(channel, (call) async => {'status': status});
      expect(await DeviceSpeech.ready(), ready, reason: status);
    }
    messenger.setMockMethodCallHandler(channel, null);
    expect(await DeviceSpeech.ready(), isFalse, reason: 'No native adapter');
  });

  test('returns the transcript after release and reports a missing Arabic model', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => switch (call.method) {
      'recognize' => 'افتح ملف ليلى',
      _ => null,
    });
    final speech = DeviceSpeech();
    await speech.start();
    expect(((await speech.stop()) as SpokenText).text, 'افتح ملف ليلى');

    messenger.setMockMethodCallHandler(channel, (call) async =>
        call.method == 'recognize' ? throw PlatformException(code: 'language') : null);
    final failing = DeviceSpeech();
    await failing.start();
    await expectLater(failing.stop(),
        throwsA(isA<SpeechProblem>().having((problem) => problem.deviceUnavailable, 'deviceUnavailable', isTrue)));
  });

  test('wraps PCM in a WAV header and detects silence', () {
    final pcm = Uint8List(32000);
    final wav = wavFromPcm16(pcm, 16000);
    final header = ByteData.sublistView(wav);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(header.getUint32(24, Endian.little), 16000);
    expect(header.getUint16(34, Endian.little), 16);
    expect(header.getUint32(40, Endian.little), 32000);
    expect(wav.length, 44 + 32000);
    expect(isSilent(pcm), isTrue);
    final loud = Uint8List(4);
    ByteData.sublistView(loud).setInt16(2, 4000, Endian.little);
    expect(isSilent(loud), isFalse);
  });
}
