import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const patientSpeech = MethodChannel('clinics/patient_speech');

bool get androidVoiceAvailable =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

typedef PatientDraft = ({String? name, String? phone});

PatientDraft parsePatientSpeech(String transcript) {
  final text = transcript.trim();
  final markers = RegExp(r'(?:^|[\s،,؛:])(?:و\s*)?(اسم المريض|اسم المريضة|اسمها|اسمه|الاسم|رقم الهاتف|رقم الجوال|رقم الموبايل|رقمها|رقمه|الهاتف)(?=$|[\s،,؛:])');
  final parts = markers.allMatches(text).toList();
  String? name;
  String? phone;
  for (var i = 0; i < parts.length; i++) {
    final marker = parts[i];
    final end = i + 1 == parts.length ? text.length : parts[i + 1].start;
    final value = text.substring(marker.end, end)
        .replaceFirst(RegExp(r'^\s*[:،,؛]?\s*(?:هو\s+|هي\s+)?'), '')
        .replaceFirst(RegExp(r'[\s،,؛.؟!]+$'), '');
    if (marker[1]!.startsWith('اسم') || marker[1] == 'الاسم') {
      if (value.isNotEmpty && value.length <= 160 &&
          RegExp(r'^[\p{L}\p{M}\s-]+$', unicode: true).hasMatch(value)) {
        name = value;
      }
    } else {
      phone = _phone(value);
    }
  }
  return (name: name, phone: phone);
}

String? _phone(String value) {
  const words = {
    'صفر': '0', 'واحد': '1', 'اثنين': '2', 'إثنين': '2', 'اثنان': '2', 'اتنين': '2',
    'ثلاثة': '3', 'ثلاثه': '3', 'تلاتة': '3', 'تلاته': '3', 'أربعة': '4', 'اربعة': '4',
    'خمسة': '5', 'خمس': '5', 'ستة': '6', 'سته': '6', 'سبعة': '7', 'سبعه': '7',
    'ثمانية': '8', 'تمانية': '8', 'تمانيه': '8', 'تسعة': '9', 'تسعه': '9',
  };
  var normalized = value.replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
    final code = match[0]!.codeUnitAt(0);
    return (code >= 0x6f0 ? code - 0x6f0 : code - 0x660).toString();
  });
  normalized = normalized.replaceAllMapped(RegExp(r'[\p{L}\p{M}]+', unicode: true),
      (match) => words[match[0]] ?? match[0]!);
  normalized = normalized.replaceAll(RegExp(r'[\s().،,\-]'), '');
  return RegExp(r'^\+?[0-9]{7,15}$').hasMatch(normalized) ? normalized : null;
}

class PatientVoiceButton extends StatefulWidget {
  const PatientVoiceButton({super.key, required this.name, required this.phone});

  final TextEditingController name;
  final TextEditingController phone;

  @override
  State<PatientVoiceButton> createState() => _PatientVoiceButtonState();
}

enum _VoiceState { idle, listening, processing }

class _PatientVoiceButtonState extends State<PatientVoiceButton> with WidgetsBindingObserver {
  _VoiceState state = _VoiceState.idle;
  String? message;
  int generation = 0;
  Timer? limit;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    limit?.cancel();
    if (state != _VoiceState.idle) unawaited(_signal('cancel'));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState next) {
    if (next == AppLifecycleState.paused || next == AppLifecycleState.detached) cancel();
  }

  Future<void> _signal(String command) async {
    try {
      await patientSpeech.invokeMethod<void>(command);
    } on PlatformException {
      // Recognition completion owns the user-facing error.
    } on MissingPluginException {
      // The manual form stays usable without the native adapter.
    }
  }

  void cancel() {
    if (state == _VoiceState.idle) return;
    generation++;
    limit?.cancel();
    unawaited(_signal('cancel'));
    setState(() => state = _VoiceState.idle);
  }

  void stop() {
    if (state != _VoiceState.listening) return;
    limit?.cancel();
    setState(() => state = _VoiceState.processing);
    unawaited(_signal('stop'));
  }

  Future<void> start() async {
    if (state != _VoiceState.idle) return;
    FocusScope.of(context).unfocus();
    final attempt = ++generation;
    final originalName = widget.name.text;
    final originalPhone = widget.phone.text;
    setState(() { state = _VoiceState.listening; message = null; });
    limit = Timer(const Duration(seconds: 15), stop);
    try {
      final transcript = await patientSpeech.invokeMethod<String>('recognize');
      if (!mounted || attempt != generation || ModalRoute.of(context)?.isCurrent == false) return;
      final draft = parsePatientSpeech(transcript ?? '');
      bool filled = false;
      if (draft.name != null && originalName.isEmpty && widget.name.text == originalName) {
        widget.name.text = draft.name!;
        filled = true;
      }
      if (draft.phone != null && originalPhone.isEmpty && widget.phone.text == originalPhone) {
        widget.phone.text = draft.phone!;
        filled = true;
      }
      message = filled ? 'راجع الحقول المقترحة قبل المتابعة.' : 'لم تُضف بيانات. أملِ الحقول الفارغة أو عدّلها يدويًا.';
    } on PlatformException catch (error) {
      if (attempt == generation) {
        message = switch (error.code) {
          'permission_granted' => 'تم السماح بالميكروفون. اضغط مطوّلًا مرة أخرى.',
          'permission_denied' => 'اسمح بالميكروفون من إعدادات التطبيق أو أكمل يدويًا.',
          'language' => 'التعرّف المحلي بالعربية غير متاح. تحقّق من لغات الإملاء على الجهاز.',
          'unavailable' => 'التعرّف الصوتي المحلي غير متاح على هذا الجهاز.',
          'cancelled' => null,
          _ => 'لم نتعرّف على الكلام. حاول مرة أخرى أو اكتب البيانات.',
        };
      }
    } on MissingPluginException {
      message = 'التعرّف الصوتي غير متاح في هذه النسخة.';
    } finally {
      if (mounted && attempt == generation) {
        limit?.cancel();
        setState(() => state = _VoiceState.idle);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = switch (state) {
      _VoiceState.idle => 'اضغط مطوّلًا للإملاء',
      _VoiceState.listening => 'تكلّم الآن ثم ارفع إصبعك',
      _VoiceState.processing => 'جارٍ التعرّف على الكلام',
    };
    final colors = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GestureDetector(
        excludeFromSemantics: true,
        onLongPressStart: (_) => unawaited(start()),
        onLongPressEnd: (_) => stop(),
        child: FilledButton.tonal(
          onPressed: switch (state) {
            _VoiceState.idle => start,
            _VoiceState.listening => stop,
            _VoiceState.processing => null,
          },
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 60),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            backgroundColor: state == _VoiceState.listening
                ? colors.errorContainer : colors.primaryContainer,
            foregroundColor: state == _VoiceState.listening
                ? colors.onErrorContainer : colors.onPrimaryContainer,
          ),
          child: Row(children: [
            Icon(state == _VoiceState.listening ? Icons.stop_circle_outlined : Icons.mic_none),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
          ]),
        ),
      ),
      if (state == _VoiceState.listening) TextButton(onPressed: cancel, child: const Text('إلغاء الإملاء')),
      if (message != null) Padding(padding: const EdgeInsets.only(top: 8),
        child: Semantics(liveRegion: true, child: Text(message!))),
    ]);
  }
}
