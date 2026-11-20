import 'package:flutter/material.dart';

import '../theme.dart';
import 'assistant_models.dart';

/// What the doctor picked in the assistant window.
sealed class AssistantPick {
  const AssistantPick();
}

/// Send an example phrase as a new request.
class RunExample extends AssistantPick {
  const RunExample(this.text);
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

/// Shows an assistant answer in a simple window that stays until the doctor closes it.
Future<AssistantPick?> showAssistantAnswer(BuildContext context, {required AssistantAnswer answer,
    String heard = '', bool typed = false, List<AssistantFollowUp> followUps = const []}) =>
    showDialog<AssistantPick>(context: context, builder: (_) =>
        AssistantAnswerDialog(answer: answer, heard: heard, typed: typed, followUps: followUps));

class AssistantAnswerDialog extends StatelessWidget {
  const AssistantAnswerDialog({super.key, required this.answer, this.heard = '', this.typed = false,
    this.followUps = const []});

  final AssistantAnswer answer;
  final String heard;
  final bool typed;
  final List<AssistantFollowUp> followUps;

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
            CircleAvatar(backgroundColor: primarySoft, child: Icon(_icon(answer.kind), color: primary)),
            const SizedBox(width: 12),
            Expanded(child: Text(answer.title,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink))),
          ]),
          if (heard.isNotEmpty) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('${typed ? 'طلبت' : 'سمعت'}: «$heard»', style: const TextStyle(color: inkMuted)),
          ),
          Flexible(child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (answer.text.isNotEmpty)
                Text(answer.text, style: const TextStyle(fontSize: 15, height: 1.6, color: ink)),
              for (final item in answer.items) _Item(item: item),
            ]),
          )),
          if (followUps.isNotEmpty) Padding(
            padding: const EdgeInsets.only(top: 12),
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
          const SizedBox(height: 12),
          Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
            if (answer.hasAction) FilledButton(
              onPressed: () => Navigator.pop(context, const OpenAnswerAction()),
              child: Text(answer.actionLabel!),
            ),
          ]),
        ]),
      ),
    ),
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
    _ => Icons.help_outline_rounded,
  };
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
            onPressed: () => Navigator.pop(context, RunExample(example)),
          ),
        ]),
      ]),
    );
  }
}
