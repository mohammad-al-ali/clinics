import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../api.dart';
import '../clinic.dart';
import '../theme.dart';
import 'assistant_client.dart';
import 'assistant_models.dart';
import 'assistant_popup.dart';
import 'speech_input.dart';

/// Opens a screen for a draft. Every [AssistantScreen] needs one; see main.dart.
typedef AssistantDestination = Future<void> Function(AssistantController assistant, AssistantDraft draft);

enum AssistantPhase { idle, listening, analyzing }

/// Lets destinations switch the app's main tabs. The navigation shell implements it.
abstract interface class AssistantTabs {
  void showAppointments();
  void showPatients();
  void showMore();
}

/// Marks part of the app as shown or hidden, such as a tab. Screens in a hidden part never take
/// drafts, and the microphone keeps [bottomBar] clear for a bottom navigation bar.
class AssistantVisibility extends InheritedWidget {
  const AssistantVisibility({super.key, required this.visible, this.bottomBar = 0, required super.child});

  final bool visible;
  final double bottomBar;

  @override
  bool updateShouldNotify(AssistantVisibility oldWidget) =>
      visible != oldWidget.visible || bottomBar != oldWidget.bottomBar;
}

/// Runs the app-wide assistant: one press, one request, one draft. It never saves.
class AssistantController extends ChangeNotifier {
  AssistantController({SpeechInputs? speech, this.destinations = const {}})
      : speech = speech ?? SpeechInputs.platform();

  final SpeechInputs speech;
  Map<AssistantScreen, AssistantDestination> destinations;
  final navigatorKey = GlobalKey<NavigatorState>();

  /// The main tabs, while the signed-in shell is shown.
  AssistantTabs? tabs;
  final messengerKey = GlobalKey<ScaffoldMessengerState>();
  late final NavigatorObserver observer = _RouteChanges(this);

  AssistantClient? _client;
  ClinicStore? _store;
  AssistantCapabilities _capabilities = AssistantCapabilities.off;
  final _scopes = <AssistantScopeState>[];
  AssistantPhase _phase = AssistantPhase.idle;
  int _generation = 0;
  int seconds = 0;
  Timer? _limit;
  Timer? _ticker;
  SpeechInput? _input;
  _Capture? _capture;
  bool _disposed = false;

  AssistantPhase get phase => _phase;
  ClinicStore? get store => _store;
  AssistantCapabilities get capabilities => _capabilities;
  NavigatorState? get navigator => navigatorKey.currentState;
  BuildContext? get dialogContext => navigatorKey.currentContext;

  /// Shown only when signed in, enabled on the server, and on a screen that takes drafts.
  bool get visible => _client != null && _capabilities.enabled && currentScope != null;

  AssistantScopeState? get currentScope {
    for (final scope in _scopes.reversed) {
      if (scope.mounted && scope.isCurrentRoute) return scope;
    }
    return null;
  }

  AssistantScopeState? scopeFor(AssistantScreen screen) {
    for (final scope in _scopes.reversed) {
      if (scope.mounted && scope.widget.screen == screen) return scope;
    }
    return null;
  }

  /// Called after sign-in. The assistant stays hidden if the server reports it disabled.
  Future<void> attach(AssistantClient client, ClinicStore store) async {
    _client = client;
    _store = store;
    try {
      _capabilities = await client.capabilities();
    } on Exception {
      _capabilities = AssistantCapabilities.off;
    }
    if (_client == client) _changed();
  }

  void detach() {
    cancel();
    _client = null;
    _store = null;
    _capabilities = AssistantCapabilities.off;
    _changed();
  }

  /// Called when what is shown changes without a route change, such as switching tabs.
  void screenChanged() => _changedAfterFrame();

  void register(AssistantScopeState scope) {
    _scopes.add(scope);
    _changedAfterFrame();
  }

  void unregister(AssistantScopeState scope) {
    _scopes.remove(scope);
    _changedAfterFrame();
  }

  Future<void> start() async {
    final scope = currentScope;
    if (_phase != AssistantPhase.idle || _client == null || scope == null) return;
    final attempt = ++_generation;
    _capture = _Capture(scope, scope.snapshot());
    _phase = AssistantPhase.listening;
    seconds = 0;
    _changed();
    final input = await speech.next();
    if (attempt != _generation) return;
    if (input.needsServerAudio && !_capabilities.audioInput) {
      _finish(attempt, 'التعرّف بالعربية غير متاح على هذا الجهاز، والخادم لا يقبل الصوت حاليًا. أكمل يدويًا.');
      return;
    }
    _input = input;
    try {
      await input.start();
    } on SpeechProblem catch (problem) {
      if (problem.deviceUnavailable) speech.deviceFailed();
      _finish(attempt, problem.message);
      return;
    } on Exception {
      _finish(attempt, 'تعذّر تشغيل الميكروفون. أكمل يدويًا.');
      return;
    }
    if (attempt != _generation) {
      unawaited(input.cancel());
      return;
    }
    _limit = Timer(const Duration(seconds: 15), stop);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      seconds++;
      _changed();
    });
  }

  Future<void> stop() async {
    final input = _input;
    final capture = _capture;
    if (_phase != AssistantPhase.listening || input == null || capture == null) return;
    final attempt = _generation;
    _stopTimers();
    _phase = AssistantPhase.analyzing;
    _changed();
    Utterance? utterance;
    try {
      utterance = await input.stop();
    } on SpeechProblem catch (problem) {
      if (problem.deviceUnavailable) speech.deviceFailed();
      _finish(attempt, problem.message);
      return;
    } on Exception {
      _finish(attempt, 'تعذّر إنهاء التسجيل. حاول مرة أخرى.');
      return;
    }
    if (attempt != _generation) return;
    if (utterance == null) {
      _finish(attempt, 'لم أسمع طلبًا واضحًا. اضغط مطوّلًا وتكلّم.');
      return;
    }
    await _interpret(attempt, capture, utterance);
  }

  /// Shows what the assistant can do, from the list the server sent at sign-in. Sends nothing
  /// unless the doctor taps an example.
  Future<void> showHelp() async {
    final context = dialogContext;
    if (context == null) return;
    final pick = await showAssistantAnswer(context, answer: AssistantAnswer(kind: 'HELP',
        title: 'ماذا أستطيع أن أفعل؟',
        text: 'اضغط على الميكروفون مطوّلًا وتكلّم. أجهّز لك الشاشة وتراجعها أنت وتحفظ. اضغط مثالًا لتجربته:',
        items: _capabilities.help));
    if (pick is RunExample) await ask(pick.text);
  }

  /// Sends a typed request, an example phrase, or a follow-up from the current screen.
  Future<void> ask(String text, {String? action}) async {
    final scope = currentScope;
    final request = text.trim();
    if (_phase != AssistantPhase.idle || _client == null || scope == null || request.isEmpty) return;
    final attempt = ++_generation;
    final capture = _Capture(scope, scope.snapshot(), typed: true);
    _capture = capture;
    _phase = AssistantPhase.analyzing;
    _changed();
    await _interpret(attempt, capture, SpokenText(request), action: action);
  }

  /// Discards the current capture; a late answer to it is ignored.
  void cancel() {
    if (_phase == AssistantPhase.idle) return;
    _generation++;
    _stopTimers();
    final input = _input;
    _input = null;
    if (input != null) unawaited(input.cancel());
    _phase = AssistantPhase.idle;
    _changed();
  }

  Future<void> _interpret(int attempt, _Capture capture, Utterance utterance, {String? action}) async {
    final client = _client;
    if (client == null) return;
    AssistantResult result;
    try {
      result = await client.interpret(const Uuid().v4(), capture.context,
          transcript: utterance is SpokenText ? utterance.text : null,
          wav: utterance is SpokenAudio ? utterance.wav : null, action: action);
    } on ApiFailure catch (failure) {
      _finish(attempt, failure.message);
      return;
    }
    if (attempt != _generation) return;
    _input = null;
    _phase = AssistantPhase.idle;
    _changed();
    if (!capture.scope.mounted || !capture.scope.isCurrentRoute) {
      say('تغيّرت الشاشة أثناء التحليل. أعد الطلب إن لزم.');
      return;
    }
    await _handle(attempt, capture, result);
  }

  Future<void> _handle(int attempt, _Capture capture, AssistantResult result, {String? heardBefore}) async {
    final heard = (heardBefore ?? result.heard).trim();
    switch (result.status) {
      case AssistantStatus.answer:
        await _showAnswer(capture, heard, result.answer ?? AssistantAnswer.notUnderstood, result.followUps);
      case AssistantStatus.needsClarification:
        if (result.question != null) {
          // A question about a patient whose name several records share.
          final choice = await _choose('أي مريض تقصد؟', heard, result.choices);
          final patientId = choice?.patientId;
          final client = _client;
          if (patientId == null || client == null) return;
          _phase = AssistantPhase.analyzing;
          _changed();
          AssistantResult answered;
          try {
            answered = await client.answer(const Uuid().v4(), result.question!, patientId);
          } on ApiFailure catch (failure) {
            _finish(attempt, failure.message);
            return;
          }
          if (attempt != _generation) return;
          _phase = AssistantPhase.idle;
          _changed();
          await _handle(attempt, capture, answered, heardBefore: heard);
          return;
        }
        if (result.reason == 'INTENT_AMBIGUOUS') {
          final choice = await _choose('ماذا تقصد؟', heard, result.choices);
          if (choice?.action == null) return;
          if (heard.isEmpty) {
            say('أعد الطلب بصوتك من فضلك.');
            return;
          }
          _phase = AssistantPhase.analyzing;
          _changed();
          await _interpret(attempt, capture, SpokenText(heard), action: choice!.action);
          return;
        }
        final draft = result.draft;
        if (draft == null) return;
        final choice = await _choose('يوجد أكثر من مريض بهذا الاسم. اختر المقصود:', heard, result.choices);
        if (choice == null) return;
        await _open(capture, choice.kind == 'PATIENT' && choice.patientId != null
            ? draft.withExistingPatient(choice.patientId!) : draft.asNewPatient());
        _offerFollowUps(result.followUps);
      case AssistantStatus.draft:
        final draft = result.draft;
        if (draft == null) return;
        final note = switch (result.reason) {
          'PATIENT_NOT_FOUND' => 'لم أجد مريضًا بهذا الاسم، ففتحت البحث.',
          'SIMILAR_PATIENT_EXISTS' => 'يوجد مريض بالاسم نفسه. تأكّد قبل الحفظ.',
          _ => 'راجع الحقول المقترحة ثم احفظ بنفسك.',
        };
        say(_withHeard(heard, note));
        await _open(capture, draft);
        _offerFollowUps(result.followUps);
    }
  }

  Future<void> _showAnswer(_Capture capture, String heard, AssistantAnswer answer,
      List<AssistantFollowUp> followUps) async {
    final context = dialogContext;
    if (context == null) return;
    final pick = await showAssistantAnswer(context, answer: answer, heard: heard, typed: capture.typed,
        followUps: followUps);
    switch (pick) {
      case RunExample(:final text):
        await ask(text);
      case RunFollowUp(:final followUp):
        await ask(followUp.heard, action: followUp.action);
      case OpenAnswerAction():
        if (answer.actionDraft != null) await _open(capture, answer.actionDraft!);
      case null:
        break;
    }
  }

  /// Other requests from the same utterance, offered after the first one opened its screen.
  void _offerFollowUps(List<AssistantFollowUp> followUps) {
    if (followUps.isEmpty) return;
    final next = followUps.first;
    say('طلبتَ أيضًا: ${next.label}.', actionLabel: 'تنفيذ',
        onAction: () => unawaited(ask(next.heard, action: next.action)));
  }

  Future<void> _open(_Capture capture, AssistantDraft draft) async {
    final scope = capture.scope;
    final sameRecord = draft.patientId == null || scope.widget.patientId == null
        || scope.widget.patientId == draft.patientId;
    final onDraft = scope.widget.onDraft;
    if (scope.mounted && scope.isCurrentRoute && scope.widget.screen == draft.target && sameRecord) {
      // Already on this screen: fill it, or stay when there is nothing to fill.
      if (onDraft != null) await onDraft(draft);
      return;
    }
    final destination = destinations[draft.target];
    if (destination == null) {
      say('لا توجد شاشة لهذا الطلب بعد.');
      return;
    }
    try {
      await destination(this, draft);
    } on ApiFailure catch (failure) {
      say(failure.message);
    }
  }

  Future<AssistantChoice?> _choose(String title, String heard, List<AssistantChoice> choices) async {
    final context = dialogContext;
    if (context == null || choices.isEmpty) return null;
    return showModalBottomSheet<AssistantChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          if (heard.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4),
            child: Text('سمعت: «$heard»', style: const TextStyle(color: inkMuted))),
          const SizedBox(height: 8),
          for (final choice in choices) ListTile(
            contentPadding: EdgeInsets.zero,
            leading: switch (choice.kind) {
              'PATIENT' => InitialAvatar(name: choice.name ?? ''),
              'NEW_PATIENT' => const CircleAvatar(backgroundColor: primarySoft,
                  child: Icon(Icons.person_add_alt_1_outlined, color: primary)),
              _ => const CircleAvatar(backgroundColor: primarySoft, child: Icon(Icons.bolt_outlined, color: primary)),
            },
            title: Text(switch (choice.kind) {
              'PATIENT' => choice.name ?? '',
              'NEW_PATIENT' => 'مريض جديد',
              _ => choice.label ?? choice.action ?? '',
            }),
            subtitle: switch (choice.kind) {
              'PATIENT' when choice.phone != null =>
                  Text(choice.phone!, textDirection: TextDirection.ltr, textAlign: TextAlign.end),
              'NEW_PATIENT' => Text([choice.name, choice.phone].whereType<String>().join(' · ')),
              _ => null,
            },
            onTap: () => Navigator.pop(sheet, choice),
          ),
          TextButton(onPressed: () => Navigator.pop(sheet), child: const Text('إلغاء')),
        ],
      )),
    );
  }

  void say(String message, {String? actionLabel, VoidCallback? onAction}) {
    final messenger = messengerKey.currentState;
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(content: Text(message),
        action: actionLabel == null || onAction == null ? null : SnackBarAction(label: actionLabel, onPressed: onAction)));
  }

  static String _withHeard(String heard, String message) =>
      heard.isEmpty ? message : 'سمعت: «$heard». $message';

  void _finish(int attempt, String? message) {
    if (attempt != _generation) return;
    _stopTimers();
    _input = null;
    _phase = AssistantPhase.idle;
    _changed();
    if (message != null) say(message);
  }

  void _stopTimers() {
    _limit?.cancel();
    _ticker?.cancel();
    _limit = null;
    _ticker = null;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _changedAfterFrame() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _changed());

  @override
  void dispose() {
    _disposed = true;
    _stopTimers();
    super.dispose();
  }
}

class _Capture {
  const _Capture(this.scope, this.context, {this.typed = false});
  final AssistantScopeState scope;
  final AssistantContext context;

  /// Typed, an example, or a follow-up, rather than spoken.
  final bool typed;
}

class _RouteChanges extends NavigatorObserver {
  _RouteChanges(this.assistant);
  final AssistantController assistant;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => assistant._changedAfterFrame();
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => assistant._changedAfterFrame();
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => assistant._changedAfterFrame();
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => assistant._changedAfterFrame();
}

/// Marks a screen the assistant can open or fill. Wrap each screen's body in one.
class AssistantScope extends StatefulWidget {
  const AssistantScope({super.key, required this.screen, required this.child, this.patientId, this.viewedDate,
    this.filledFields, this.onDraft, this.micClearance = 0});

  final AssistantScreen screen;
  final Widget child;

  /// The open patient record, so "book him tomorrow" works.
  final String? patientId;

  /// The day the screen shows.
  final DateTime? viewedDate;

  /// Names of fields that currently hold a value. Values are never sent.
  final Set<AssistantField> Function()? filledFields;

  /// Fills this screen when a draft targets it. Without it the destination opens instead.
  final Future<void> Function(AssistantDraft draft)? onDraft;

  /// Extra space to keep the microphone above a bottom action bar.
  final double micClearance;

  @override
  State<AssistantScope> createState() => AssistantScopeState();
}

class AssistantScopeState extends State<AssistantScope> {
  AssistantController? _assistant;

  bool get isCurrentRoute => (ModalRoute.of(context)?.isCurrent ?? true)
      && (context.getInheritedWidgetOfExactType<AssistantVisibility>()?.visible ?? true);

  /// Space to keep below the microphone: the screen's own bar plus any bottom navigation bar.
  double get clearance => widget.micClearance
      + (context.getInheritedWidgetOfExactType<AssistantVisibility>()?.bottomBar ?? 0);

  AssistantContext snapshot() => AssistantContext(widget.screen,
      filledFields: widget.filledFields?.call() ?? const {}, patientId: widget.patientId,
      viewedDate: widget.viewedDate);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final assistant = AssistantHost.maybeOf(context);
    if (assistant != _assistant) {
      _assistant?.unregister(this);
      _assistant = assistant?..register(this);
    }
  }

  @override
  void dispose() {
    _assistant?.unregister(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Provides the assistant to the screens and draws the microphone above the navigator.
class AssistantHost extends StatelessWidget {
  const AssistantHost({super.key, required this.assistant, required this.child});

  final AssistantController assistant;
  final Widget child;

  static AssistantController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_AssistantInherited>()?.assistant;

  @override
  Widget build(BuildContext context) => _AssistantInherited(
    assistant: assistant,
    child: Stack(children: [
      Positioned.fill(child: child),
      ListenableBuilder(listenable: assistant, builder: (context, _) {
        final media = MediaQuery.of(context);
        // Keep the keyboard and the screen's own bottom bar clear.
        if (!assistant.visible || media.viewInsets.bottom > 0) return const SizedBox.shrink();
        final wide = windowClass(media.size.width) != WindowClass.compact;
        final bottom = 16 + media.padding.bottom + (assistant.currentScope?.clearance ?? 0);
        return PositionedDirectional(
          // The side rail sits at the start edge on wide windows.
          start: wide ? null : 16, end: wide ? 24 : null, bottom: bottom,
          child: AssistantButton(assistant: assistant),
        );
      }),
    ]),
  );
}

class _AssistantInherited extends InheritedWidget {
  const _AssistantInherited({required this.assistant, required super.child});
  final AssistantController assistant;

  @override
  bool updateShouldNotify(_AssistantInherited oldWidget) => assistant != oldWidget.assistant;
}

/// Press and hold to speak; a short tap toggles listening for those who cannot hold.
class AssistantButton extends StatefulWidget {
  const AssistantButton({super.key, required this.assistant});
  final AssistantController assistant;

  @override
  State<AssistantButton> createState() => _AssistantButtonState();
}

class _AssistantButtonState extends State<AssistantButton> {
  Timer? _hold;
  bool _held = false;
  bool _toggle = false;

  void _pointerDown() {
    final assistant = widget.assistant;
    if (assistant.phase == AssistantPhase.listening && _toggle) {
      _toggle = false;
      unawaited(assistant.stop());
      return;
    }
    if (assistant.phase != AssistantPhase.idle) return;
    _toggle = false;
    _held = false;
    _hold?.cancel();
    _hold = Timer(const Duration(milliseconds: 300), () => _held = true);
    unawaited(assistant.start());
  }

  void _pointerUp() {
    final hold = _hold;
    _hold = null;
    hold?.cancel();
    final assistant = widget.assistant;
    if (assistant.phase != AssistantPhase.listening || hold == null || _toggle) return;
    if (_held) {
      unawaited(assistant.stop());
    } else {
      // A short tap starts listening until the next tap, for doctors who cannot hold.
      _toggle = true;
    }
  }

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final assistant = widget.assistant;
    final listening = assistant.phase == AssistantPhase.listening;
    final analyzing = assistant.phase == AssistantPhase.analyzing;
    final status = listening ? 'أستمع… ${assistant.seconds} ث' : analyzing ? 'أجهّز الطلب…' : null;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      // container: its own node. Without it the label merges into the screen's root node,
      // and screen readers announce the whole screen as this button.
      Semantics(
        container: true,
        button: true,
        excludeSemantics: true,
        label: listening ? 'إيقاف الاستماع وإرسال الطلب' : 'المساعد الصوتي: اضغط مطوّلًا وتكلّم',
        onTap: analyzing ? null : () => listening ? assistant.stop() : assistant.start(),
        child: Listener(
          onPointerDown: (_) => _pointerDown(),
          onPointerUp: (_) => _pointerUp(),
          onPointerCancel: (_) => assistant.cancel(),
          child: Material(
            key: const ValueKey('assistant-mic'),
            color: listening ? accent : primary,
            shape: const CircleBorder(),
            elevation: 6,
            child: SizedBox(width: 60, height: 60, child: Center(child: analyzing
                ? const SizedBox(width: 26, height: 26,
                    child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                : Icon(listening ? Icons.stop_rounded : Icons.mic_rounded, color: Colors.white, size: 30))),
          ),
        ),
      ),
      if (status != null) Padding(
        padding: const EdgeInsetsDirectional.only(start: 10),
        child: Material(
          color: ink,
          shape: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Semantics(container: true, liveRegion: true, child: Text(status, style: const TextStyle(color: Colors.white))),
              // No tooltip: tooltips need an overlay, which this layer above the navigator lacks.
              if (listening) Semantics(container: true, label: 'إلغاء الاستماع', button: true, excludeSemantics: true,
                child: IconButton(
                  onPressed: assistant.cancel,
                  icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(minimumSize: const Size(36, 36)),
                )) else const SizedBox(width: 8),
            ]),
          ),
        ),
      ),
    ]);
  }
}
