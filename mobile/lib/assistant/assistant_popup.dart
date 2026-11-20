import 'package:flutter/material.dart';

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
        for (final choice in choices) Semantics(button: true, child: ListTile(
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
            'PATIENT' when choice.phone != null => Text(choice.phone!, textDirection: TextDirection.ltr,
                textAlign: TextAlign.end),
            'NEW_PATIENT' => Text([choice.name, choice.phone].whereType<String>().join(' · ')),
            _ => null,
          },
          onTap: () => Navigator.pop(dialog, choice),
        )),
      ],
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('إلغاء'))],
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
    tone: answer.kind == 'ERROR' ? danger : primary,
    title: answer.title,
    heard: heard,
    typed: typed,
    body: [
      if (answer.text.isNotEmpty) Text(answer.text, style: const TextStyle(fontSize: 15, height: 1.6, color: ink)),
      for (final item in answer.items) _Item(item: item),
      if (followUps.isNotEmpty) Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('وطلبتَ أيضًا:', style: TextStyle(color: inkMuted)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final followUp in followUps) OutlinedButton.icon(
              onPressed: () => Navigator.pop(context, RunFollowUp(followUp)),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(followUp.label),
            ),
          ]),
        ]),
      ),
    ],
    typing: true,
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
      if (retry != null) OutlinedButton(onPressed: () => Navigator.pop(context, SendRequest(retry!)),
          child: const Text('حاول مجددًا')),
      if (answer.hasAction) FilledButton(
        onPressed: () => Navigator.pop(context, const OpenAnswerAction()),
        child: Text(answer.actionLabel!),
      ),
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
    this.heard = '', this.typed = false, this.typing = false, this.tone = primary});

  final IconData icon;
  final String title;
  final String heard;
  final bool typed;
  final List<Widget> body;
  final List<Widget> actions;
  final bool typing;
  final Color tone;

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
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            CircleAvatar(backgroundColor: widget.tone.withValues(alpha: 0.12),
                child: Icon(widget.icon, color: widget.tone)),
            const SizedBox(width: 12),
            Expanded(child: Text(widget.title,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink))),
          ]),
          if (widget.heard.isNotEmpty) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('${widget.typed ? 'طلبت' : 'سمعت'}: «${widget.heard}»',
                style: const TextStyle(color: inkMuted)),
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
                hintText: 'اكتب طلبًا آخر…',
                counterText: '',
                isDense: true,
                suffixIcon: IconButton(tooltip: 'إرسال', icon: const Icon(Icons.send_rounded, color: primary),
                    onPressed: _send),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: widget.actions),
        ]),
      ),
    ),
  );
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
    title: 'اكتب طلبك',
    body: [
      TextField(
        controller: _text,
        autofocus: true,
        minLines: 1,
        maxLines: 3,
        maxLength: 500,
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => _send(),
        decoration: const InputDecoration(hintText: 'مثل: احجز لليلى حسن بكرا الساعة عشرة', counterText: ''),
      ),
      if (widget.examples.isNotEmpty) ...[
        const SizedBox(height: 12),
        const Text('أمثلة:', style: TextStyle(color: inkMuted)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final example in widget.examples) ActionChip(
            label: Text(example),
            onPressed: () => Navigator.pop(context, example),
          ),
        ]),
      ],
    ],
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton.icon(onPressed: _send, icon: const Icon(Icons.send_rounded), label: const Text('إرسال')),
    ],
  );
}

class _Item extends StatelessWidget {
  const _Item({required this.item});
  final AssistantAnswerItem item;

  @override
  Widget build(BuildContext context) {
    if (item.examples.isEmpty) {
      // A row of data, such as «10:30 · ليلى حسن» with its status.
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: hairline))),
        child: Row(children: [
          Expanded(child: Text(item.title, style: const TextStyle(color: ink))),
          if (item.detail != null) Text(item.detail!, style: const TextStyle(color: inkMuted)),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700, color: ink)),
        if (item.detail != null) Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(item.detail!, style: const TextStyle(color: inkMuted, height: 1.4)),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final example in item.examples) ActionChip(
            avatar: const Icon(Icons.send_rounded, size: 16, color: primary),
            label: Text(example),
            onPressed: () => Navigator.pop(context, SendRequest(example)),
          ),
        ]),
      ]),
    );
  }
}
