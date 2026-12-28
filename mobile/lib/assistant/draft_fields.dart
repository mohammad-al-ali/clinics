import 'package:material_ui/material_ui.dart';

import '../kit.dart' show StringsContext;
import '../l10n/app_strings.dart';
import '../theme.dart';
import 'assistant_models.dart';

/// The small line under a field the assistant filled, such as «مقترح من المساعد».
class SuggestionHint extends StatelessWidget {
  const SuggestionHint(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(top: 4, start: 4),
    child: Text(text, style: TextStyle(color: context.glass.brandStrong, fontSize: 13.5)),
  );
}

/// Tracks which form values came from the assistant, so the doctor can see them and so
/// a later voice request never silently replaces something the doctor typed.
class SuggestedFields {
  final Map<AssistantField, String> _lastSet = {};
  final Set<AssistantField> _suggested = {};
  final Set<AssistantField> _assumed = {};

  /// Records the value the form started with (empty for new forms).
  void start(AssistantField field, String value) => _lastSet[field] = value;

  /// True when the doctor has not changed the field since it was opened or last filled.
  bool untouched(AssistantField field, String current) => current == (_lastSet[field] ?? '');

  void filled(AssistantField field, String value, {bool assumed = false}) {
    _lastSet[field] = value;
    _suggested.add(field);
    if (assumed) {
      _assumed.add(field);
    } else {
      _assumed.remove(field);
    }
  }

  /// The doctor edited the field; it is no longer a suggestion.
  void edited(AssistantField field) {
    _suggested.remove(field);
    _assumed.remove(field);
  }

  String? hint(AssistantField field) => _assumed.contains(field)
      ? appStrings.assistantAssumedHint
      : _suggested.contains(field) ? appStrings.assistantSuggestedHint : null;
}

/// One proposed replacement of a value the doctor typed.
class FieldChange {
  const FieldChange(this.label, this.current, this.proposed, this.apply);
  final String label;
  final String current;
  final String proposed;
  final VoidCallback apply;
}

/// Applies changes only after the doctor confirms. Returns true when applied.
Future<bool> confirmChanges(BuildContext context, List<FieldChange> changes) async {
  if (changes.isEmpty) return false;
  final replace = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(dialog.strings.assistantReplaceTitle),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(dialog.strings.assistantReplaceIntro),
        const SizedBox(height: 8),
        for (final change in changes) Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(dialog.strings.assistantChangeLine(change.label, change.current, change.proposed)),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.strings.assistantKeepMine)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.assistantReplace)),
      ],
    ),
  );
  if (replace != true) return false;
  for (final change in changes) {
    change.apply();
  }
  return true;
}

/// Fills [controller] from the draft when the doctor has not edited it. Otherwise returns a
/// change that needs confirmation, or null when there is nothing to change.
FieldChange? offerText(SuggestedFields suggestions, AssistantDraft draft, AssistantField field, String label,
    TextEditingController controller) {
  final proposed = draft.fields[field];
  if (proposed == null || proposed == controller.text) return null;
  void apply() {
    controller.text = proposed;
    suggestions.filled(field, proposed, assumed: draft.assumed.contains(field));
  }
  if (suggestions.untouched(field, controller.text)) {
    apply();
    return null;
  }
  return FieldChange(label, controller.text, proposed, apply);
}
