import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'device_keys.dart';
import 'models.dart';
import 'widgets.dart';

/// What the owner did in the confirmation window: typed a code, or proved the second factor with the fingerprint of a
/// trusted phone (then [proven] is true and nothing more is asked).
class Confirmation {
  const Confirmation(this.code, {this.proven = false});

  /// The code typed, or '' when none is needed or the fingerprint was used.
  final String code;
  final bool proven;
}

/// A step that can lock doctors out gets its effect stated plainly, the server's count of clinics it reaches, and, when
/// it is guarded, the second factor: the fingerprint when this phone is trusted (when [api] is given), else a fresh
/// authenticator code. Null when cancelled.
Future<Confirmation?> confirmChange(BuildContext context, {required String title, required String effect,
  required String action, Impact? impact, bool needsCode = false, AdminApi? api}) => showDialog<Confirmation>(
    context: context, builder: (_) => _ConfirmChange(
    title: title, effect: effect, action: action, impact: impact, needsCode: needsCode, api: api));

/// The shape of every guarded move (docs/PLATFORM_READINESS.md, section 10): the server counts the clinics it would reach
/// (a dry run, which writes nothing; [preview] is optional for a move that has no such count), the owner reads that with
/// the effect and proves the second factor, and only then is the real call sent. Null when the owner cancelled. A
/// failure is an [AdminFailure] for the caller.
Future<T?> runGuarded<T>(BuildContext context, AdminApi api, {required String title, required String effect,
  required String action, Future<Impact> Function()? preview, required bool needsCode,
  required Future<T> Function() send}) async {
  final impact = preview == null ? null : await preview();
  if (!context.mounted) return null;
  final confirmation = await confirmChange(context, title: title, effect: effect, action: action, impact: impact,
      needsCode: needsCode, api: api);
  if (confirmation == null) return null;
  if (needsCode && !confirmation.proven) await api.stepUp(confirmation.code);
  return send();
}

/// Proves the second factor now, with nothing sent after it: the fingerprint when this phone is trusted, else a code.
/// False when the owner cancelled.
Future<bool> proveSecondFactor(BuildContext context, AdminApi api, {required String title, required String effect,
  required String action}) async {
  final confirmation = await confirmChange(context, title: title, effect: effect, action: action, needsCode: true,
      api: api);
  if (confirmation == null) return false;
  if (!confirmation.proven) await api.stepUp(confirmation.code);
  return true;
}

class _ConfirmChange extends StatefulWidget {
  const _ConfirmChange({required this.title, required this.effect, required this.action, required this.impact,
    required this.needsCode, required this.api});
  final String title, effect, action;
  final Impact? impact;
  final bool needsCode;
  final AdminApi? api;

  @override
  State<_ConfirmChange> createState() => _ConfirmChangeState();
}

class _ConfirmChangeState extends State<_ConfirmChange> {
  final form = GlobalKey<FormState>();
  final code = TextEditingController();

  /// Set while this phone can prove the second factor with its fingerprint.
  TrustedPhone? phone;
  bool proving = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    final api = widget.api;
    if (widget.needsCode && api != null) {
      api.trustedForSession().then((found) {
        if (mounted && found != null) setState(() => phone = found);
      });
    }
  }

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> _fingerprint() async {
    final api = widget.api!;
    setState(() { proving = true; problem = null; });
    try {
      await api.stepUpWithDevice();
      if (mounted) Navigator.pop(context, const Confirmation('', proven: true));
    } on AdminFailure catch (failure) {
      if (!mounted) return;
      // A refusal removes the stale record, so the fingerprint is not offered again; the code is still here.
      final stillTrusted = await api.trustedForSession();
      if (!mounted) return;
      setState(() { proving = false; problem = failure.message; if (stillTrusted == null) phone = null; });
    }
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
            if (phone != null) ...[
              FilledButton.icon(key: const ValueKey('confirm-fingerprint'), onPressed: proving ? null : _fingerprint,
                  icon: const Icon(Icons.fingerprint_rounded), label: Text(proving ? t.wait : t.proveWithFingerprint)),
              const SizedBox(height: 10),
              Text(t.orTypeCode, style: TextStyle(color: g.ink2, height: 1.5)),
            ] else
              Text(t.confirmCodeHint, style: TextStyle(color: g.ink2, height: 1.5)),
            const SizedBox(height: 10),
            if (problem case final text?) Problem(text),
            Field(id: 'confirm-code', label: t.authCode, controller: code, latin: true, maxLength: 20,
                enabled: !proving, validator: (value) => value!.trim().isEmpty ? t.required : null),
          ],
        ])))),
      actions: [
        TextButton(onPressed: proving ? null : () => Navigator.pop(context), child: Text(t.cancel)),
        FilledButton(key: const ValueKey('confirm-go'), onPressed: proving ? null : () {
          if (form.currentState!.validate()) Navigator.pop(context, Confirmation(code.text.trim()));
        }, child: Text(widget.action)),
      ],
    );
  }
}
