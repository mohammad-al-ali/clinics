import 'package:material_ui/material_ui.dart';

import '../floating.dart';
import '../kit.dart';
import '../theme.dart';
import 'assistant_models.dart';

/// What the doctor picked in an assistant window.
sealed class AssistantPick {
  const AssistantPick();
}

/// Send text as a new request: a typed request, a tapped example, or a retry.
class SendRequest extends AssistantPick {
  const SendRequest(this.text);
  final String text;
}

/// Open the screen behind the answer's button.
class OpenAnswerAction extends AssistantPick {
  const OpenAnswerAction();
}

/// Run another request heard in the same utterance.
class RunFollowUp extends AssistantPick {
  const RunFollowUp(this.followUp);
  final AssistantFollowUp followUp;
}

/// Shows an answer, a fixed reply, or an error in one simple window. It stays until the doctor
/// closes it, and lets them type the next request.
Future<AssistantPick?> showAssistantAnswer(BuildContext context, {required AssistantAnswer answer,
    String heard = '', bool typed = false, List<AssistantFollowUp> followUps = const [], String? retry}) =>
    showDialog<AssistantPick>(context: context, builder: (_) => AssistantAnswerDialog(answer: answer, heard: heard,
        typed: typed, followUps: followUps, retry: retry));

/// Asks the doctor to pick a patient or an action. Returns null when they cancel.
Future<AssistantChoice?> showAssistantChoices(BuildContext context, {required String title,
    required List<AssistantChoice> choices, String heard = '', bool typed = false}) =>
    showDialog<AssistantChoice>(context: context, builder: (dialog) => _Window(
      icon: Icons.help_outline_rounded,
      title: title,
      heard: heard,
      typed: typed,
      body: [
        for (final choice in choices) Padding(padding: const EdgeInsets.only(bottom: 8), child: _ChoiceRow(
          leading: switch (choice.kind) {
            'PATIENT' => InitialAvatar(name: choice.name ?? ''),
            'NEW_PATIENT' => const IconBubble(Icons.person_add_alt_1_rounded, size: 44),
            _ => const IconBubble(Icons.bolt_rounded, size: 44, tone: GlassTone.warn),
          },
          title: switch (choice.kind) {
            'PATIENT' => choice.name ?? '',
            'NEW_PATIENT' => dialog.strings.assistantNewPatientChoice,
            _ => choice.label ?? choice.action ?? '',
          },
          subtitle: switch (choice.kind) {
            'PATIENT' => choice.phone,
            'NEW_PATIENT' => [choice.name, choice.phone].whereType<String>().join(' · '),
            _ => null,
          },
          phone: choice.kind == 'PATIENT',
          onTap: () => Navigator.pop(dialog, choice),
        )),
      ],
      actions: [PillButton(dialog.strings.cancel, height: 46, onTap: () => Navigator.pop(dialog))],
    ));

/// A text box for a typed request, with examples from the capability list.
Future<String?> showAssistantInput(BuildContext context, {List<String> examples = const []}) =>
    showDialog<String>(context: context, builder: (_) => _InputDialog(examples: examples));

class AssistantAnswerDialog extends StatelessWidget {
  const AssistantAnswerDialog({super.key, required this.answer, this.heard = '', this.typed = false,
    this.followUps = const [], this.retry});

  final AssistantAnswer answer;
  final String heard;
  final bool typed;
  final List<AssistantFollowUp> followUps;

  /// A typed request to offer again after a failure.
  final String? retry;

  @override
  Widget build(BuildContext context) => _Window(
    icon: _icon(answer.kind),
    tone: answer.kind == 'ERROR' ? GlassTone.danger : GlassTone.brand,
    title: answer.title,
    heard: heard,
    typed: typed,
    body: [
      if (answer.text.isNotEmpty) Text(answer.text,
          style: TextStyle(fontSize: 15, height: 1.6, color: context.glass.ink)),
      for (final item in answer.items) _Item(item: item),
      if (followUps.isNotEmpty) Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.strings.assistantAlsoAsked, style: TextStyle(color: context.glass.ink2)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final followUp in followUps) _Suggestion(
              icon: Icons.play_arrow_rounded, label: followUp.label,
              onTap: () => Navigator.pop(context, RunFollowUp(followUp)),
            ),
          ]),
        ]),
      ),
    ],
    typing: true,
    actions: [
      PillButton(context.strings.close, height: 46, onTap: () => Navigator.pop(context)),
      if (retry != null) PillButton(context.strings.assistantRetry, height: 46,
          onTap: () => Navigator.pop(context, SendRequest(retry!))),
      if (answer.hasAction) PillButton(answer.actionLabel!, filled: true, height: 46,
          onTap: () => Navigator.pop(context, const OpenAnswerAction())),
    ],
  );

  static IconData _icon(String kind) => switch (kind) {
    'HELP' => Icons.lightbulb_outline_rounded,
    'DATA' => Icons.insights_rounded,
    'GREETING' => Icons.waving_hand_outlined,
    'THANKS' => Icons.favorite_border_rounded,
    'MEDICAL_DECLINED' => Icons.medical_information_outlined,
    'OUT_OF_SCOPE' => Icons.do_not_disturb_alt_outlined,
    'NO_SPEECH' => Icons.mic_off_outlined,
    'PATIENT_NOT_FOUND' => Icons.person_search_outlined,
    'ERROR' => Icons.error_outline_rounded,
    _ => Icons.help_outline_rounded,
  };
}

/// The shared window: icon and title, what was heard, a scrolling body, an optional box to type
/// the next request, and the buttons.
class _Window extends StatefulWidget {
  const _Window({required this.icon, required this.title, required this.body, required this.actions,
    this.heard = '', this.typed = false, this.typing = false, this.tone = GlassTone.brand});

  final IconData icon;
  final String title;
  final String heard;
  final bool typed;
  final List<Widget> body;
  final List<Widget> actions;
  final bool typing;
  final GlassTone tone;

  @override
  State<_Window> createState() => _WindowState();
}

class _WindowState extends State<_Window> {
  final _next = TextEditingController();

  @override
  void dispose() {
    _next.dispose();
    super.dispose();
  }

  void _send() {
    final text = _next.text.trim();
    if (text.isNotEmpty) Navigator.pop(context, SendRequest(text));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              IconBubble(widget.icon, size: 44, tone: widget.tone),
              const SizedBox(width: 12),
              Expanded(child: Semantics(header: true, child: Text(widget.title,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: g.ink)))),
            ]),
            if (widget.heard.isNotEmpty) Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(widget.typed ? context.strings.assistantYouAsked(widget.heard)
                  : context.strings.assistantYouSaid(widget.heard), style: TextStyle(color: g.ink2)),
            ),
            Flexible(child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.body),
            )),
            if (widget.typing) Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextField(
                controller: _next,
                textInputAction: TextInputAction.send,
                maxLength: 500,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: context.strings.assistantTypeAnother,
                  counterText: '',
                  isDense: true,
                  suffixIcon: IconButton(tooltip: context.strings.assistantSend, icon: Icon(Icons.send_rounded, color: g.brandStrong),
                      onPressed: _send),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // The main action first, one under the other, so a long label is never cut.
            for (final action in widget.actions.reversed) Padding(padding: const EdgeInsets.only(bottom: 8), child: action),
          ]),
        ),
      ),
    );
  }
}

class _InputDialog extends StatefulWidget {
  const _InputDialog({required this.examples});
  final List<String> examples;

  @override
  State<_InputDialog> createState() => _InputDialogState();
}

class _InputDialogState extends State<_InputDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final text = _text.text.trim();
    if (text.isNotEmpty) Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) => _Window(
    icon: Icons.keyboard_alt_outlined,
    title: context.strings.assistantTypeRequest,
    body: [
      TextField(
        controller: _text,
        autofocus: true,
        minLines: 1,
        maxLines: 3,
        maxLength: 500,
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => _send(),
        decoration: InputDecoration(hintText: context.strings.assistantExampleHint, counterText: ''),
      ),
      if (widget.examples.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(context.strings.assistantExamples, style: TextStyle(color: context.glass.ink2)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final example in widget.examples) _Suggestion(
            icon: Icons.send_rounded, label: example, onTap: () => Navigator.pop(context, example)),
        ]),
      ],
    ],
    actions: [
      PillButton(context.strings.cancel, height: 46, onTap: () => Navigator.pop(context)),
      PillButton(context.strings.assistantSend, icon: Icons.send_rounded, filled: true, height: 46, onTap: _send),
    ],
  );
}

class _Item extends StatelessWidget {
  const _Item({required this.item});
  final AssistantAnswerItem item;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    if (item.examples.isEmpty) {
      // A row of data, such as «10:30 · ليلى حسن» with its status.
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: g.stroke2))),
        child: Row(children: [
          Expanded(child: Text(item.title, style: TextStyle(color: g.ink))),
          if (item.detail != null) Text(item.detail!, style: TextStyle(color: g.ink2)),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(item.title, style: TextStyle(fontWeight: FontWeight.w700, color: g.ink)),
        if (item.detail != null) Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(item.detail!, style: TextStyle(color: g.ink2, height: 1.4)),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final example in item.examples) _Suggestion(
            icon: Icons.send_rounded, label: example, onTap: () => Navigator.pop(context, SendRequest(example))),
        ]),
      ]),
    );
  }
}

/// A request to run with one press: an example or another thing that was asked.
class _Suggestion extends StatelessWidget {
  const _Suggestion({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Pressable(radius: 22, onTap: onTap, child: Container(
      constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: floating(g, radius: 22),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: g.brandStrong),
        const SizedBox(width: 8),
        Flexible(child: Text(label, style: TextStyle(color: g.ink, fontSize: 15, fontWeight: FontWeight.w600))),
      ]),
    ));
  }
}

/// One answer to pick: a patient, a new patient or an action.
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({required this.leading, required this.title, required this.onTap, this.subtitle, this.phone = false});

  final Widget leading;
  final String title;
  final String? subtitle;

  /// The subtitle is a phone number: digits keep their order inside Arabic text.
  final bool phone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Pressable(radius: 20, onTap: onTap, child: Container(
      constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: floating(g, radius: 20),
      child: Row(children: [
        leading,
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700)),
          if (subtitle != null && subtitle!.isNotEmpty) Text(subtitle!,
              textDirection: phone ? TextDirection.ltr : null, style: TextStyle(color: g.ink2, fontSize: 14)),
        ])),
      ]),
    ));
  }
}
