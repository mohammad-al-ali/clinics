import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

/// What one press produced: text from the device recognizer, or a clip for the server.
sealed class Utterance {
  const Utterance();
}

final class SpokenText extends Utterance {
  const SpokenText(this.text);
  final String text;
}

final class SpokenAudio extends Utterance {
  const SpokenAudio(this.wav);
  final Uint8List wav;
}

/// A capture problem with an Arabic message for the doctor (null when cancelled).
class SpeechProblem implements Exception {
  const SpeechProblem(this.message, {this.deviceUnavailable = false});
  final String? message;

  /// The on-device recognizer cannot handle Arabic; use the server from now on.
  final bool deviceUnavailable;
}

abstract interface class SpeechInput {
  /// True when this input sends audio to the server.
  bool get needsServerAudio;

  Future<void> start();

  /// Finishes the capture. Returns null when nothing usable was heard.
  Future<Utterance?> stop();

  Future<void> cancel();
}

/// Picks the input for each press: the device recognizer when Arabic is installed,
/// otherwise a recording for the server. After a device failure it stays on the server.
class SpeechInputs {
  SpeechInputs({required this.server, this.device, this.deviceReady});

  factory SpeechInputs.platform() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return SpeechInputs(server: RecordedSpeech.new, device: DeviceSpeech.new, deviceReady: DeviceSpeech.ready);
    }
    return SpeechInputs(server: RecordedSpeech.new);
  }

  final SpeechInput Function() server;
  final SpeechInput Function()? device;
  final Future<bool> Function()? deviceReady;
  bool _deviceFailed = false;
  bool? _ready;

  Future<SpeechInput> next() async {
    final device = this.device;
    if (device == null || _deviceFailed) return server();
    _ready ??= await (deviceReady?.call() ?? Future.value(false));
    return _ready! ? device() : server();
  }

  void deviceFailed() => _deviceFailed = true;
}

/// Android's on-device recognizer through the app's own channel. Audio never leaves the
/// phone, and it never falls back to a cloud recognizer.
class DeviceSpeech implements SpeechInput {
  DeviceSpeech({MethodChannel? channel}) : _channel = channel ?? speechChannel;

  static const speechChannel = MethodChannel('clinics/speech');
  final MethodChannel _channel;
  Future<({String? text, Object? error})>? _pending;

  /// Ready when an Arabic on-device model is installed. Older Android versions report
  /// "unknown"; the first attempt then decides.
  static Future<bool> ready({MethodChannel channel = speechChannel}) async {
    try {
      final answer = await channel.invokeMapMethod<String, Object?>('availability');
      return answer?['status'] == 'ready' || answer?['status'] == 'unknown';
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  bool get needsServerAudio => false;

  @override
  Future<void> start() async {
    // The result arrives after stop(); keep errors inside the record so none goes unhandled.
    _pending = _channel.invokeMethod<String>('recognize')
        .then<({String? text, Object? error})>((text) => (text: text, error: null),
            onError: (Object error) => (text: null, error: error));
  }

  @override
  Future<Utterance?> stop() async {
    final pending = _pending;
    if (pending == null) return null;
    await _signal('stop');
    final outcome = await pending;
    _pending = null;
    final error = outcome.error;
    if (error is PlatformException) throw _problem(error.code);
    if (error != null) throw const SpeechProblem('التعرّف الصوتي غير متاح في هذه النسخة.', deviceUnavailable: true);
    final text = outcome.text?.trim() ?? '';
    return text.isEmpty ? null : SpokenText(text);
  }

  @override
  Future<void> cancel() async {
    _pending = null;
    await _signal('cancel');
  }

  Future<void> _signal(String command) async {
    try {
      await _channel.invokeMethod<void>(command);
    } on PlatformException {
      // The pending recognition reports the error.
    } on MissingPluginException {
      // Manual entry stays available without the native adapter.
    }
  }

  static SpeechProblem _problem(String code) => switch (code) {
    'permission_granted' => const SpeechProblem('تم السماح بالميكروفون. اضغط مطوّلًا مرة أخرى.'),
    'permission_denied' => const SpeechProblem('اسمح بالميكروفون من إعدادات التطبيق، أو أكمل يدويًا.'),
    'language' || 'unavailable' => const SpeechProblem(
        'التعرّف بالعربية غير متاح على هذا الجهاز. اضغط مرة أخرى وسيُرسل الصوت إلى الخادم.', deviceUnavailable: true),
    'cancelled' => const SpeechProblem(null),
    _ => const SpeechProblem('لم أسمع طلبًا واضحًا. حاول مرة أخرى.'),
  };
}

/// Records 16 kHz mono PCM into memory and wraps it as WAV. Nothing is written to disk.
class RecordedSpeech implements SpeechInput {
  RecordedSpeech({AudioRecorder Function()? recorder}) : _create = recorder ?? AudioRecorder.new;

  static const sampleRate = 16000;
  final AudioRecorder Function() _create;
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _subscription;
  final _bytes = BytesBuilder(copy: false);
  Completer<void>? _done;

  @override
  bool get needsServerAudio => true;

  @override
  Future<void> start() async {
    final recorder = _recorder = _create();
    if (!await recorder.hasPermission()) {
      await _release();
      throw const SpeechProblem('اسمح بالميكروفون من إعدادات المتصفح أو الجهاز، أو أكمل يدويًا.');
    }
    final done = _done = Completer<void>();
    final stream = await recorder.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits, sampleRate: sampleRate, numChannels: 1));
    _subscription = stream.listen(_bytes.add,
        onDone: () { if (!done.isCompleted) done.complete(); },
        onError: (Object _) { if (!done.isCompleted) done.complete(); });
  }

  @override
  Future<Utterance?> stop() async {
    final recorder = _recorder;
    if (recorder == null) return null;
    await recorder.stop();
    await _done?.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    final pcm = _bytes.takeBytes();
    await _release();
    // Under half a second, or silence, is not a request.
    if (pcm.length < sampleRate || isSilent(pcm)) return null;
    return SpokenAudio(wavFromPcm16(pcm, sampleRate));
  }

  @override
  Future<void> cancel() async {
    try {
      await _recorder?.cancel();
    } finally {
      _bytes.clear();
      await _release();
    }
  }

  Future<void> _release() async {
    await _subscription?.cancel();
    _subscription = null;
    final recorder = _recorder;
    _recorder = null;
    await recorder?.dispose();
  }
}

/// Wraps 16-bit little-endian mono PCM in a WAV header.
Uint8List wavFromPcm16(Uint8List pcm, int sampleRate) {
  final header = ByteData(44)
    ..setUint32(0, 0x52494646) // RIFF
    ..setUint32(4, 36 + pcm.length, Endian.little)
    ..setUint32(8, 0x57415645) // WAVE
    ..setUint32(12, 0x666d7420) // "fmt "
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x64617461) // data
    ..setUint32(40, pcm.length, Endian.little);
  return (BytesBuilder(copy: false)
        ..add(header.buffer.asUint8List())
        ..add(pcm))
      .takeBytes();
}

/// True when no sample reaches about 2% of full scale.
bool isSilent(Uint8List pcm) {
  final samples = ByteData.sublistView(pcm);
  for (var offset = 0; offset + 1 < pcm.length; offset += 2) {
    if (samples.getInt16(offset, Endian.little).abs() > 600) return false;
  }
  return true;
}
