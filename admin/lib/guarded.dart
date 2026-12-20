import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'models.dart';
import 'widgets.dart';

/// A step that can lock doctors out gets its effect stated plainly, the server's count of clinics it reaches, and, when
/// it is guarded, a fresh authenticator code. Returns the code ('' when none is needed), or null when cancelled.
Future<String?> confirmChange(BuildContext context, {required String title, required String effect, required String action,
  Impact? impact, bool needsCode = false}) => showDialog<String>(context: context, builder: (_) => _ConfirmChange(
    title: title, effect: effect, action: action, impact: impact, needsCode: needsCode));

/// The shape of every guarded move (docs/PLATFORM_READINESS.md, section 10): the server counts the clinics it would reach
/// (a dry run, which writes nothing), the owner reads that with the effect and types a fresh code, the code is proven,
/// and only then is the real call sent. Null when the owner cancelled. A failure is an [AdminFailure] for the caller.
Future<T?> runGuarded<T>(BuildContext context, AdminApi api, {required String title, required String effect,
  required String action, required Future<Impact> Function() preview, required bool needsCode,
  required Future<T> Function() send}) async {
  final impact = await preview();
  if (!context.mounted) return null;
  final code = await confirmChange(context, title: title, effect: effect, action: action, impact: impact,
      needsCode: needsCode);
  if (code == null) return null;
  if (needsCode) await api.stepUp(code);
  return send();
}

class _ConfirmChange extends StatefulWidget {
  const _ConfirmChange({required this.title, required this.effect, required this.action, required this.impact,
    required this.needsCode});
  final String title, effect, action;
  final Impact? impact;
  final bool needsCode;

  @override
  State<_ConfirmChange> createState() => _ConfirmChangeState();
}

class _ConfirmChangeState extends State<_ConfirmChange> {
  final form = GlobalKey<FormState>();
  final code = TextEditingController();

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(width: 360, child: Form(key: form, child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.effect, style: const TextStyle(height: 1.6)),
          if (widget.impact case final impact?) Padding(padding: const EdgeInsets.only(top: 12), child: Problem(
              t.impactLine(impact.affectedClinics, impact.unknownClinics), error: impact.affectedClinics == 0)),
          if (widget.impact != null) Text(t.impactHint, style: TextStyle(color: g.ink2, fontSize: 13.5, height: 1.5)),
          if (widget.needsCode) ...[
            const SizedBox(height: 12),
            Text(t.confirmCodeHint, style: TextStyle(color: g.ink2, height: 1.5)),
            const SizedBox(height: 10),
            Field(id: 'confirm-code', label: t.authCode, controller: code, latin: true, maxLength: 20,
                validator: (value) => value!.trim().isEmpty ? t.required : null),
          ],
        ])))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        FilledButton(key: const ValueKey('confirm-go'), onPressed: () {
          if (form.currentState!.validate()) Navigator.pop(context, code.text.trim());
        }, child: Text(widget.action)),
      ],
    );
  }
}
