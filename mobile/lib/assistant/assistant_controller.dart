import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../api.dart';
import '../clinic.dart';
import '../shell.dart' show ShellBar;
import '../floating.dart';
import '../kit.dart' show StringsContext;
import '../l10n/app_strings.dart';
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
  void screenChanged() {
    hideNote();
    _changedAfterFrame();
  }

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
    hideNote();
    _capture = _Capture(scope, scope.snapshot());
    _phase = AssistantPhase.listening;
    seconds = 0;
    _changed();
    final input = await speech.next();
    if (attempt != _generation) return;
    if (input.needsServerAudio && !_capabilities.audioInput) {
      _finish(attempt, appStrings.assistantNoServerAudio);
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
      _finish(attempt, appStrings.assistantMicStartFailed);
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
      _finish(attempt, appStrings.assistantRecordingStopFailed);
      return;
    }
    if (attempt != _generation) return;
    if (utterance == null) {
      _finish(attempt, appStrings.assistantNothingHeard);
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
        title: appStrings.assistantCanDoTitle,
        text: appStrings.assistantHelpText,
        items: _capabilities.help));
    if (pick is SendRequest) await ask(pick.text);
  }

  /// Opens a box to type a request, for a noisy room or a device without a microphone.
  Future<void> openInput() async {
    final context = dialogContext;
    if (context == null || _phase != AssistantPhase.idle) return;
    final examples = [
      for (final item in _capabilities.help)
        if (item.examples.isNotEmpty) item.examples.first,
    ].take(4).toList();
    final text = await showAssistantInput(context, examples: examples);
    if (text != null) await ask(text);
  }

  /// Sends a typed request, an example phrase, or a follow-up from the current screen.
  Future<void> ask(String text, {String? action}) async {
    final scope = currentScope;
    final request = text.trim();
    if (_phase != AssistantPhase.idle || _client == null || scope == null || request.isEmpty) return;
    final attempt = ++_generation;
    hideNote();
    final capture = _Capture(scope, scope.snapshot(), typed: true, text: request);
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
      _finish(attempt, failure.message, retry: capture.text);
      return;
    }
    if (attempt != _generation) return;
    _input = null;
    _phase = AssistantPhase.idle;
    _changed();
    if (!capture.scope.mounted || !capture.scope.isCurrentRoute) {
      await _tell(appStrings.assistantScreenChanged, title: appStrings.assistantUnfinishedTitle,
          retry: capture.text);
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
          final choice = await _choose(appStrings.assistantWhichPatient, heard, result.choices, capture.typed);
          final patientId = choice?.patientId;
          final client = _client;
          if (patientId == null || client == null) return;
          _phase = AssistantPhase.analyzing;
          _changed();
          AssistantResult answered;
          try {
            answered = await client.answer(const Uuid().v4(), result.question!, patientId);
          } on ApiFailure catch (failure) {
            _finish(attempt, failure.message, retry: capture.text);
            return;
          }
          if (attempt != _generation) return;
          _phase = AssistantPhase.idle;
          _changed();
          await _handle(attempt, capture, answered, heardBefore: heard);
          return;
        }
        if (result.reason == 'INTENT_AMBIGUOUS') {
          final choice = await _choose(appStrings.assistantWhatMean, heard, result.choices, capture.typed);
          if (choice?.action == null) return;
          if (heard.isEmpty) {
            await _tell(appStrings.assistantRepeatRequest, title: appStrings.assistantPartlyHeardTitle);
            return;
          }
          _phase = AssistantPhase.analyzing;
          _changed();
          await _interpret(attempt, capture, SpokenText(heard), action: choice!.action);
          return;
        }
        final draft = result.draft;
        if (draft == null) return;
        final choice = await _choose(appStrings.assistantSeveralPatients, heard, result.choices,
            capture.typed);
        if (choice == null) return;
        final picked = choice.kind == 'PATIENT' && choice.patientId != null
            ? draft.withExistingPatient(choice.patientId!) : draft.asNewPatient();
        if (await _open(capture, picked)) {
          await _pageSettled();
          _showNote(capture, heard, picked, null, result.followUps);
        }
      case AssistantStatus.draft:
        final draft = result.draft;
        if (draft == null) return;
        if (await _open(capture, draft)) {
          await _pageSettled();
          _showNote(capture, heard, draft, result.reason, result.followUps);
        }
    }
  }

  /// What the assistant did, shown on a card above the opened screen until the doctor hides it,
  /// leaves that screen, or makes another request. Tasks open directly, so this is not a popup.
  void _showNote(_Capture capture, String heard, AssistantDraft draft, String? reason,
      List<AssistantFollowUp> followUps) {
    final warning = reason == 'PATIENT_NOT_FOUND' || reason == 'SIMILAR_PATIENT_EXISTS';
    final message = switch (reason) {
      'PATIENT_NOT_FOUND' => appStrings.assistantPatientNotFound,
      'SIMILAR_PATIENT_EXISTS' => appStrings.assistantSimilarPatient,
      _ => switch (draft.target) {
        AssistantScreen.today => appStrings.assistantShowedDay,
        AssistantScreen.patientSearch => appStrings.assistantSearchedPatients,
        AssistantScreen.patientRecord => appStrings.assistantOpenedRecord,
        AssistantScreen.more => appStrings.assistantOpenedMore,
        AssistantScreen.appointmentStatus => appStrings.assistantPreparedStatus,
        AssistantScreen.appointmentReschedule => appStrings.assistantPreparedTime,
        _ => appStrings.assistantPreparedScreen,
      },
    };
    _note = AssistantNote(heard: heard, typed: capture.typed, message: message, warning: warning,
        followUps: followUps);
    _changed();
  }

  AssistantNote? _note;
  PageRoute<dynamic>? _lastPage;

  /// The card about the last draft, or null.
  AssistantNote? get note => _note;

  /// Runs a request offered on the note.
  Future<void> runFollowUp(AssistantFollowUp followUp) async {
    hideNote();
    await ask(followUp.heard, action: followUp.action);
  }

  /// Waits until a page the draft pushed has finished sliding in, so the note appears on it.
  Future<void> _pageSettled() async {
    final animation = _lastPage?.animation;
    if (animation == null || animation.isCompleted || animation.isDismissed) return;
    final done = Completer<void>();
    void listen(AnimationStatus status) {
      if (status.isCompleted || status.isDismissed) {
        animation.removeStatusListener(listen);
        if (!done.isCompleted) done.complete();
      }
    }
    animation.addStatusListener(listen);
    await done.future;
  }

  /// Removes the note above the screen, if any.
  void hideNote() {
    if (_note == null) return;
    _note = null;
    _changed();
  }

  Future<void> _showAnswer(_Capture capture, String heard, AssistantAnswer answer,
      List<AssistantFollowUp> followUps) async {
    final context = dialogContext;
    if (context == null) return;
    final pick = await showAssistantAnswer(context, answer: answer, heard: heard, typed: capture.typed,
        followUps: followUps);
    switch (pick) {
      case SendRequest(:final text):
        await ask(text);
      case RunFollowUp(:final followUp):
        await ask(followUp.heard, action: followUp.action);
      case OpenAnswerAction():
        if (answer.actionDraft != null) await _open(capture, answer.actionDraft!);
      case null:
        break;
    }
  }

  /// Opens or fills the draft's screen. Returns false when it could not.
  Future<bool> _open(_Capture capture, AssistantDraft draft) async {
    final scope = capture.scope;
    final sameRecord = draft.patientId == null || scope.widget.patientId == null
        || scope.widget.patientId == draft.patientId;
    final onDraft = scope.widget.onDraft;
    if (scope.mounted && scope.isCurrentRoute && scope.widget.screen == draft.target && sameRecord) {
      // Already on this screen: fill it, or stay when there is nothing to fill.
      if (onDraft != null) await onDraft(draft);
      return true;
    }
    final destination = destinations[draft.target];
    if (destination == null) {
      await _tell(appStrings.assistantNoScreenYet);
      return false;
    }
    try {
      await destination(this, draft);
      return true;
    } on ApiFailure catch (failure) {
      await _tell(failure.message);
      return false;
    }
  }

  Future<AssistantChoice?> _choose(String title, String heard, List<AssistantChoice> choices, bool typed) async {
    final context = dialogContext;
    if (context == null || choices.isEmpty) return null;
    return showAssistantChoices(context, title: title, heard: heard, typed: typed, choices: choices);
  }

  /// A problem or a notice, in a window the doctor closes. A typed request can be sent again.
  Future<void> _tell(String message, {String? title, String? retry}) async {
    final context = dialogContext;
    if (context == null) return;
    final pick = await showAssistantAnswer(context, retry: retry,
        answer: AssistantAnswer(kind: 'ERROR', title: title ?? appStrings.assistantRequestFailedTitle, text: message));
    if (pick is SendRequest) await ask(pick.text);
  }

  void _finish(int attempt, String? message, {String? retry}) {
    if (attempt != _generation) return;
    _stopTimers();
    _input = null;
    _phase = AssistantPhase.idle;
    _changed();
    if (message != null) unawaited(_tell(message, retry: retry));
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
  const _Capture(this.scope, this.context, {this.typed = false, this.text});
  final AssistantScopeState scope;
  final AssistantContext context;

  /// Typed, an example, or a follow-up, rather than spoken.
  final bool typed;

  /// The typed text, so it can be sent again after a failure. Speech is never kept.
  final String? text;
}

class _RouteChanges extends NavigatorObserver {
  _RouteChanges(this.assistant);
  final AssistantController assistant;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // A new page ends the note: it was about the screen below.
    if (route is PageRoute) {
      assistant.hideNote();
      assistant._lastPage = route;
    }
    assistant._changedAfterFrame();
  }
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // Leaving a screen ends its note; closing a dialog or sheet does not.
    if (route is PageRoute) assistant.hideNote();
    assistant._changedAfterFrame();
  }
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

  /// On a tab above the phone's bottom bar, the microphone sits in the bar's middle.
  bool get docked => (context.getInheritedWidgetOfExactType<AssistantVisibility>()?.bottomBar ?? 0) > 0;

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

  /// Whether the microphone sits in the middle of the phone's bottom bar. Off for now (owner, 2026-12-20): the
  /// raised + button of the bar keeps that place. The assistant's own tests turn it on. The microphone of
  /// screens that have no bottom bar is not affected.
  static bool microphoneInBar = false;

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
        if (assistant.currentScope?.docked ?? false) {
          if (!microphoneInBar) return const SizedBox.shrink();
          return Positioned(
            left: 0, right: 0, bottom: ShellBar.buttonBottom(context),
            child: Center(child: AssistantButton(assistant: assistant, docked: true)),
          );
        }
        return PositionedDirectional(
          // The side rail sits at the start edge on wide windows.
          start: wide ? null : 16, end: wide ? 24 : null, bottom: bottom,
          child: AssistantButton(assistant: assistant),
        );
      }),
      ListenableBuilder(listenable: assistant, builder: (context, _) {
        final media = MediaQuery.of(context);
        final note = assistant.note;
        // Hidden while typing, so it never covers the field being edited, and while a dialog or
        // sheet is over the screen, so it never covers that window's buttons.
        if (note == null || media.viewInsets.bottom > 0 || assistant.currentScope == null) {
          return const SizedBox.shrink();
        }
        final wide = windowClass(media.size.width) != WindowClass.compact;
        final docked = assistant.currentScope?.docked ?? false;
        final micClear = assistant.visible ? 60 + 12 : 0;
        final bottom = docked ? ShellBar.buttonBottom(context) + micClear + 44 + 8
            : 16 + media.padding.bottom + (assistant.currentScope?.clearance ?? 0) + micClear;
        final card = _NoteCard(assistant: assistant, note: note);
        return wide
            ? PositionedDirectional(end: 24, bottom: bottom, width: 420, child: card)
            : Positioned(left: 16, right: 16, bottom: bottom, child: card);
      }),
    ]),
  );
}

/// What the assistant did with the last request, with what it heard and any other requests
/// from the same sentence.
class AssistantNote {
  const AssistantNote({required this.heard, required this.typed, required this.message, this.warning = false,
    this.followUps = const []});

  final String heard;
  final bool typed;
  final String message;

  /// The draft needs a closer look, such as a similar patient name.
  final bool warning;
  final List<AssistantFollowUp> followUps;
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.assistant, required this.note});

  final AssistantController assistant;
  final AssistantNote note;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final tone = note.warning ? g.warn : g.brandStrong;
    return Material(
      key: const ValueKey('assistant-note'),
      type: MaterialType.transparency,
      // Opaque in both themes: the note floats over page content, and the soft tones are
      // translucent in the dark theme.
      child: Container(
        decoration: floating(g, radius: 22, color: note.warning ? Color.alphaBlend(g.warnSoft, g.surface) : g.surface),
        child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 4, 8),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(note.warning ? Icons.warning_amber_rounded : Icons.auto_awesome_outlined, color: tone),
            ),
            const SizedBox(width: 10),
            Expanded(child: Semantics(
              container: true,
              liveRegion: true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (note.heard.isNotEmpty) Text(note.typed ? context.strings.assistantYouAsked(note.heard)
                    : context.strings.assistantYouSaid(note.heard), style: TextStyle(color: g.ink2, fontSize: 13)),
                Text(note.message, style: TextStyle(fontWeight: FontWeight.w600, color: g.ink)),
              ]),
            )),
            IconButton(
              tooltip: null,
              onPressed: assistant.hideNote,
              icon: Icon(Icons.close_rounded, color: g.ink2, size: 20,
                  semanticLabel: context.strings.assistantHideNote),
              visualDensity: VisualDensity.compact,
            ),
          ]),
          if (note.followUps.isNotEmpty) Padding(
            padding: const EdgeInsetsDirectional.only(end: 10, bottom: 4),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final followUp in note.followUps) Pressable(
                radius: 22, onTap: () => unawaited(assistant.runFollowUp(followUp)),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: floating(g, radius: 22),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.play_arrow_rounded, size: 20, color: g.brandStrong),
                    const SizedBox(width: 6),
                    Flexible(child: Text(followUp.label, style: TextStyle(color: g.ink, fontWeight: FontWeight.w600))),
                  ]),
                ),
              ),
            ]),
          ),
        ]),
        ),
      ),
    );
  }
}

class _AssistantInherited extends InheritedWidget {
  const _AssistantInherited({required this.assistant, required super.child});
  final AssistantController assistant;

  @override
  bool updateShouldNotify(_AssistantInherited oldWidget) => assistant != oldWidget.assistant;
}

/// Press and hold to speak; a short tap toggles listening for those who cannot hold.
class AssistantButton extends StatefulWidget {
  const AssistantButton({super.key, required this.assistant, this.docked = false});
  final AssistantController assistant;

  /// In the bottom bar: the typing button and the status go above the microphone, not beside it.
  final bool docked;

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
    final g = context.glass;
    final assistant = widget.assistant;
    final listening = assistant.phase == AssistantPhase.listening;
    final analyzing = assistant.phase == AssistantPhase.analyzing;
    final status = listening ? context.strings.assistantListening(assistant.seconds)
        : analyzing ? context.strings.assistantPreparing : null;
    final gap = widget.docked ? const EdgeInsets.only(bottom: 8) : const EdgeInsetsDirectional.only(start: 10);
    final parts = [
      // container: its own node. Without it the label merges into the screen's root node,
      // and screen readers announce the whole screen as this button.
      Semantics(
        container: true,
        button: true,
        excludeSemantics: true,
        label: listening ? context.strings.assistantStopAndSend : context.strings.assistantMicLabel,
        onTap: analyzing ? null : () => listening ? assistant.stop() : assistant.start(),
        child: Listener(
          onPointerDown: (_) => _pointerDown(),
          onPointerUp: (_) => _pointerUp(),
          onPointerCancel: (_) => assistant.cancel(),
          child: Material(
            key: const ValueKey('assistant-mic'),
            // The two ends of the brand fill: both are made to carry onBrand in either theme.
            color: listening ? g.fillStart : g.fillEnd,
            shape: CircleBorder(side: widget.docked ? BorderSide(color: g.background, width: 4) : BorderSide.none),
            child: SizedBox(width: 60, height: 60, child: Center(child: analyzing
                ? SizedBox(width: 26, height: 26,
                    child: CircularProgressIndicator(strokeWidth: 3, color: g.onBrand))
                : Icon(listening ? Icons.stop_rounded : Icons.mic_rounded, color: g.onBrand, size: 30))),
          ),
        ),
      ),
      if (status == null) Padding(
        padding: gap,
        // Typing, for a noisy room or a device without a microphone.
        child: Semantics(
          container: true,
          button: true,
          excludeSemantics: true,
          label: context.strings.assistantTypeButton,
          onTap: assistant.openInput,
          child: Material(
            key: const ValueKey('assistant-keyboard'),
            color: g.surface,
            shape: CircleBorder(side: BorderSide(color: g.stroke2)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: assistant.openInput,
              child: SizedBox(width: 44, height: 44,
                  child: Icon(Icons.keyboard_alt_outlined, color: g.brandStrong, size: 22)),
            ),
          ),
        ),
      ),
      if (status != null) Padding(
        padding: gap,
        child: Material(
          // Inverse pill, like the snack bar: ink fill with background-coloured text.
          color: g.ink,
          shape: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Semantics(container: true, liveRegion: true, child: Text(status, style: TextStyle(color: g.background))),
              // No tooltip: tooltips need an overlay, which this layer above the navigator lacks.
              if (listening) Semantics(container: true, label: context.strings.assistantCancelListening, button: true, excludeSemantics: true,
                child: IconButton(
                  onPressed: assistant.cancel,
                  icon: Icon(Icons.close_rounded, color: g.background, size: 20),
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(minimumSize: const Size(36, 36)),
                )) else const SizedBox(width: 8),
            ]),
          ),
        ),
      ),
    ];
    return widget.docked
        ? Column(mainAxisSize: MainAxisSize.min, children: parts.reversed.toList())
        : Row(mainAxisSize: MainAxisSize.min, children: parts);
  }
}
