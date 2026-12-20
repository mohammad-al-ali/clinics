import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'guarded.dart';
import 'models.dart';
import 'pickers.dart';
import 'widgets.dart';

/// The two switches that reach every doctor at once: the minimum build, and a maintenance window.
class PolicyPage extends StatefulWidget {
  const PolicyPage({super.key, required this.api});
  final AdminApi api;

  @override
  State<PolicyPage> createState() => _PolicyPageState();
}

class _PolicyPageState extends State<PolicyPage> {
  final loaded = GlobalKey<LoadedState<AppPolicy>>();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.t.policyTitle)),
    body: SafeArea(child: Loaded<AppPolicy>(
      key: loaded,
      load: widget.api.policy,
      // A new version of the policy makes a fresh form, so a save or a stale refusal shows what the server holds.
      builder: (context, policy, reload) => _PolicyForm(key: ValueKey(policy.version), api: widget.api, policy: policy,
          reload: reload),
    )),
  );
}

class _PolicyForm extends StatefulWidget {
  const _PolicyForm({super.key, required this.api, required this.policy, required this.reload});
  final AdminApi api;
  final AppPolicy policy;
  final Future<void> Function() reload;

  @override
  State<_PolicyForm> createState() => _PolicyFormState();
}

class _PolicyFormState extends State<_PolicyForm> {
  final form = GlobalKey<FormState>();
  late final minBuild = TextEditingController(text: '${widget.policy.minBuild}');
  late final message = TextEditingController(text: widget.policy.maintenanceActive ? widget.policy.maintenanceMessage : null);
  late bool maintenance = widget.policy.maintenanceActive;
  late DateTime? until = widget.policy.maintenanceActive ? widget.policy.maintenanceUntil : null;
  bool busy = false;
  String? problem;

  @override
  void dispose() {
    minBuild.dispose();
    message.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final chosen = await askForDateTime(context, initial: until ?? DateTime(now.year, now.month, now.day, now.hour + 1),
        first: now, last: now.add(const Duration(days: 7)));
    if (chosen != null && mounted) setState(() { until = chosen; problem = null; });
  }

  /// One guarded write of the whole policy: counted, confirmed with a code, then sent. [windowOff] clears the window.
  Future<void> _apply({required int build, required String? text, required DateTime? end, required String effect}) async {
    final t = context.t;
    final current = widget.policy;
    setState(() { busy = true; problem = null; });
    try {
      Future<PolicyResult> call({required bool dryRun}) => widget.api.setPolicy(minBuild: build, version: current.version,
          maintenanceMessage: text, maintenanceUntil: end, dryRun: dryRun);
      final result = await runGuarded(context, widget.api, title: t.policyTitle, effect: effect, action: t.confirmChange,
          needsCode: true, preview: () async => (await call(dryRun: true)).impact, send: () => call(dryRun: false));
      if (result == null) {
        if (mounted) setState(() => busy = false);
        return;
      }
      await widget.reload();
      if (mounted) showDone(context, end == null && current.maintenanceActive ? t.maintenanceEnded : t.policySaved);
    } on AdminFailure catch (failure) {
      if (!mounted) return;
      setState(() => busy = false);
      // Someone else changed it, or this screen was out of date: show what the server holds, then say why.
      if (failure.code == 'STALE_VERSION') await widget.reload();
      if (mounted) showProblem(context, failure);
    }
  }

  Future<void> _save() async {
    final t = context.t;
    if (busy) return;
    final valid = form.currentState!.validate();
    final current = widget.policy;
    final end = maintenance ? until : null;
    // The end must be ahead and within a week; one that was already saved is left as it is.
    String? timeProblem;
    if (maintenance) {
      final now = DateTime.now();
      if (end == null || (end != current.maintenanceUntil && (!end.isAfter(now) || end.isAfter(now.add(const Duration(days: 7)))))) {
        timeProblem = t.maintenanceTimeInvalid;
      }
    }
    setState(() => problem = timeProblem);
    if (!valid || timeProblem != null) return;
    final build = int.parse(minBuild.text.trim());
    final text = maintenance ? message.text.trim() : null;
    final same = build == current.minBuild &&
        (maintenance ? end == current.maintenanceUntil && text == current.maintenanceMessage : !current.maintenanceActive);
    if (same) return showDone(context, t.policyNoChange);
    await _apply(build: build, text: text, end: end, effect: [
      if (build > current.minBuild) t.minBuildRaiseEffect(build),
      if (build < current.minBuild) t.minBuildLowerEffect,
      if (end != null) t.maintenanceStartEffect(dateTimeText(t, end)),
      if (end == null && current.maintenanceActive) t.maintenanceEndEffect,
    ].join('\n\n'));
  }

  Future<void> _end() => _apply(build: widget.policy.minBuild, text: null, end: null, effect: context.t.maintenanceEndEffect);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    final current = widget.policy;
    return Form(key: form, child: ListView(padding: const EdgeInsets.all(16), children: [
      Panel(title: t.minBuildField, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t.minBuildAbout, style: TextStyle(color: g.ink2, height: 1.6)),
        const SizedBox(height: 12),
        Field(id: 'policy-min-build', label: t.minBuildField, controller: minBuild, number: true, enabled: !busy,
            validator: (value) {
              final number = int.tryParse(value!.trim());
              return number == null || number < 0 || number > 2147483647 ? t.minBuildInvalid : null;
            }),
      ])),
      Panel(title: t.maintenanceOn, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t.maintenanceAbout, style: TextStyle(color: g.ink2, height: 1.6)),
        const SizedBox(height: 10),
        if (current.maintenanceActive && current.maintenanceUntil != null) ...[
          Problem(t.maintenanceRunning(dateTimeText(t, current.maintenanceUntil!))),
          OutlinedButton.icon(key: const ValueKey('end-maintenance'), onPressed: busy ? null : _end,
              icon: const Icon(Icons.stop_circle_rounded), label: Text(t.endMaintenance)),
          const SizedBox(height: 10),
        ] else Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(t.maintenanceNone, style: TextStyle(color: g.ink2))),
        SwitchListTile(key: const ValueKey('maintenance-switch'), contentPadding: EdgeInsets.zero, title: Text(t.maintenanceOn),
            value: maintenance, onChanged: busy ? null : (value) => setState(() { maintenance = value; problem = null; })),
        if (maintenance) ...[
          Field(id: 'policy-message', label: t.maintenanceMessageField, controller: message, maxLength: 300, maxLines: 3,
              enabled: !busy, validator: (value) => value!.trim().isEmpty ? t.maintenanceMessageInvalid : null),
          Text(t.maintenanceUntilLabel, style: TextStyle(color: g.ink2, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          OutlinedButton.icon(key: const ValueKey('pick-until'), onPressed: busy ? null : _pick, icon: const Icon(Icons.event_rounded),
              label: Text(until == null ? t.pickDateTime : dateTimeText(t, until!))),
        ],
      ])),
      if (problem case final text?) Problem(text),
      FilledButton(key: const ValueKey('save-policy'), onPressed: busy ? null : _save, child: Text(busy ? t.wait : t.save)),
    ]));
  }
}
