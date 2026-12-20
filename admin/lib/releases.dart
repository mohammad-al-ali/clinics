import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'guarded.dart';
import 'l10n/strings.dart';
import 'models.dart';
import 'pickers.dart';
import 'policy.dart';
import 'widgets.dart';

String releaseStatusLabel(Strings t, String status) => switch (status) {
  'STAGED' => t.relStaged,
  'PUBLISHED' => t.relPublished,
  'PAUSED' => t.relPaused,
  'REVOKED' => t.relRevoked,
  _ => status,
};

GlassTone releaseStatusTone(String status) => switch (status) {
  'PUBLISHED' => GlassTone.ok,
  'PAUSED' => GlassTone.warn,
  'REVOKED' => GlassTone.danger,
  _ => GlassTone.neutral,
};

/// The builds of the doctors' app: what each is, how many clinics run it, and a way to register the next.
class ReleasesPage extends StatelessWidget {
  const ReleasesPage({super.key, required this.api});
  final AdminApi api;

  @override
  Widget build(BuildContext context) => Loaded<ReleaseListing>(
    load: api.releases,
    builder: (context, listing, reload) {
      final t = context.t;
      final g = context.glass;
      Future<void> open(Widget page) async {
        await Navigator.of(context).push(GlassPageRoute<void>(builder: (_) => page));
        await reload();
      }
      return ListView(padding: const EdgeInsets.all(16), children: [
        Text(t.releasesAbout, style: TextStyle(color: g.ink2, height: 1.6)),
        const SizedBox(height: 10),
        Panel(child: Column(children: [
          Fact(t.releaseClinicsTotal, '${listing.totalClinics}', latin: true),
          Fact(t.releaseClinicsUnknown, '${listing.unknownClinics}', latin: true),
          if (listing.unknownClinics > 0) Padding(padding: const EdgeInsets.only(top: 4),
              child: Text(t.releaseClinicsUnknownHint, style: TextStyle(color: g.ink2, fontSize: 13.5, height: 1.5))),
        ])),
        FilledButton.icon(key: const ValueKey('new-release'), onPressed: () => open(ReleaseForm(api: api)),
            icon: const Icon(Icons.add_rounded), label: Text(t.registerRelease)),
        const SizedBox(height: 8),
        OutlinedButton.icon(key: const ValueKey('open-policy'), onPressed: () => open(PolicyPage(api: api)),
            icon: const Icon(Icons.tune_rounded), label: Text(t.policyEntry)),
        const SizedBox(height: 12),
        if (listing.releases.isEmpty) Padding(padding: const EdgeInsets.all(24),
            child: Text(t.noReleases, textAlign: TextAlign.center)),
        for (final release in listing.releases) ReleaseCard(release, onTap: () => open(ReleasePage(api: api, build: release.build))),
      ]);
    },
  );
}

class ReleaseCard extends StatelessWidget {
  const ReleaseCard(this.release, {super.key, required this.onTap});
  final Release release;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    final line = TextStyle(color: g.ink2, fontSize: 14.5, height: 1.5);
    return Panel(onTap: onTap, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(release.versionName, textDirection: TextDirection.ltr, textAlign: TextAlign.start,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
        Text(t.buildNumber(release.build), style: TextStyle(color: g.ink2, fontWeight: FontWeight.w600)),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        GlassTag(releaseStatusLabel(t, release.status), tone: releaseStatusTone(release.status)),
        GlassTag(release.mandatory ? t.reqMandatory : t.reqOptional,
            tone: release.mandatory ? GlassTone.warn : GlassTone.neutral),
        if (release.mandatoryNow) GlassTag(t.mandatoryNowTag, tone: GlassTone.danger),
      ]),
      const SizedBox(height: 8),
      if (release.mandatory && release.mandatoryFrom != null)
        Text(t.fromDateLine(dateTimeText(t, release.mandatoryFrom!)), style: line),
      Text(t.rolloutLine(release.rolloutPercent), style: line),
      Text(t.adoptionLine(release.clinics), style: line),
    ]));
  }
}

/// Registers a build as STAGED. The file itself is uploaded elsewhere (a fixed download link); this records its address,
/// its fingerprint, and what is new, so the app can check what it downloaded.
class ReleaseForm extends StatefulWidget {
  const ReleaseForm({super.key, required this.api});
  final AdminApi api;

  @override
  State<ReleaseForm> createState() => _ReleaseFormState();
}

class _ReleaseFormState extends State<ReleaseForm> {
  final form = GlobalKey<FormState>();
  final buildNo = TextEditingController();
  final name = TextEditingController();
  final url = TextEditingController();
  final sha = TextEditingController();
  final size = TextEditingController();
  final notes = TextEditingController();
  bool busy = false;
  String? problem;

  @override
  void dispose() {
    for (final controller in [buildNo, name, url, sha, size, notes]) {
      controller.dispose();
    }
    super.dispose();
  }

  static bool _httpsUrl(String text) {
    if (text.isEmpty || text.length > 500 || !text.codeUnits.every((unit) => unit > 32 && unit < 127)) return false;
    final uri = Uri.tryParse(text);
    return uri != null && uri.scheme.toLowerCase() == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty;
  }

  Future<void> _save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() { busy = true; problem = null; });
    try {
      await widget.api.registerRelease(NewRelease(build: int.parse(buildNo.text.trim()), versionName: name.text,
          apkUrl: url.text, sha256: sha.text, sizeBytes: int.parse(size.text.trim()), notesAr: notes.text));
      if (mounted) Navigator.of(context).pop(true);
    } on AdminFailure catch (failure) {
      if (mounted) setState(() { busy = false; problem = failure.message; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: AppBar(title: Text(t.newRelease)),
      body: SafeArea(child: Form(key: form, child: ListView(padding: const EdgeInsets.all(16), children: [
        Text(t.newReleaseHint, style: TextStyle(color: context.glass.ink2, height: 1.6)),
        const SizedBox(height: 14),
        Field(id: 'release-build', label: t.buildField, controller: buildNo, number: true, enabled: !busy, hint: '60',
            validator: (value) {
              final number = int.tryParse(value!.trim());
              return number == null || number < 1 || number > 2147483647 ? t.buildInvalid : null;
            }),
        Field(id: 'release-name', label: t.versionNameField, controller: name, latin: true, maxLength: 40, enabled: !busy,
            hint: '1.4.0', validator: (value) => RegExp(r'^[A-Za-z0-9][A-Za-z0-9._+-]{0,39}$').hasMatch(value!.trim())
                ? null : t.versionNameInvalid),
        Field(id: 'release-url', label: t.apkUrlField, controller: url, latin: true, maxLength: 500, enabled: !busy,
            hint: 'https://…', validator: (value) => _httpsUrl(value!.trim()) ? null : t.apkUrlInvalid),
        Field(id: 'release-sha', label: t.shaField, controller: sha, latin: true, maxLength: 64, enabled: !busy,
            validator: (value) => RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(value!.trim()) ? null : t.shaInvalid),
        Field(id: 'release-size', label: t.sizeField, controller: size, number: true, enabled: !busy,
            validator: (value) {
              final bytes = int.tryParse(value!.trim());
              return bytes == null || bytes < 1 || bytes > 2147483648 ? t.sizeInvalid : null;
            }),
        Field(id: 'release-notes', label: t.notesField, controller: notes, maxLength: 1000, maxLines: 4, enabled: !busy,
            validator: (value) => value!.trim().isEmpty || value.trim().length > 1000 ? t.notesInvalid : null),
        if (problem case final text?) Problem(text),
        FilledButton(key: const ValueKey('save-release'), onPressed: busy ? null : _save,
            child: Text(busy ? t.wait : t.registerRelease)),
      ]))),
    );
  }
}

/// One build, and what can be done to it in its present state.
class ReleasePage extends StatefulWidget {
  const ReleasePage({super.key, required this.api, required this.build});
  final AdminApi api;
  final int build;

  @override
  State<ReleasePage> createState() => _ReleasePageState();
}

class _ReleasePageState extends State<ReleasePage> {
  final loaded = GlobalKey<LoadedState<ReleaseListing>>();
  bool busy = false;

  /// Runs one change. The action returns false when the owner cancelled. A stale or wrong-state refusal reloads the
  /// build, so the owner sees what it is now before trying again.
  Future<void> _run(Future<bool> Function() action, {String? done}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (await action()) {
        await loaded.currentState?.reload();
        if (mounted && done != null) showDone(context, done);
      }
    } on AdminFailure catch (failure) {
      if (failure.code == 'STALE_VERSION' || failure.code == 'INVALID_RELEASE_STATE') await loaded.currentState?.reload();
      if (mounted) showProblem(context, failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _simple({required String title, required String hint, required String action,
    required Future<Object?> Function() send}) async {
    final answer = await confirmChange(context, title: title, effect: hint, action: action);
    if (answer == null) return false;
    await send();
    return true;
  }

  Future<void> _publish(Release release) {
    final t = context.t;
    return _run(() => _simple(title: t.publishQuestion, hint: t.publishHint, action: t.publish,
        send: () => widget.api.publish(release.build, version: release.version)), done: t.publishDone);
  }

  Future<void> _pause(Release release) {
    final t = context.t;
    return _run(() => _simple(title: t.pauseQuestion, hint: t.pauseHint, action: t.pause,
        send: () => widget.api.pause(release.build, version: release.version)), done: t.pauseDone);
  }

  Future<void> _resume(Release release) {
    final t = context.t;
    if (!release.mandatory) {
      return _run(() => _simple(title: t.resumeQuestion, hint: t.resumeHint, action: t.resumeRelease,
          send: () => widget.api.resume(release.build, version: release.version)), done: t.resumeDone);
    }
    return _run(() async => await runGuarded(context, widget.api, title: t.resumeQuestion, effect: t.resumeMandatoryEffect,
        action: t.resumeRelease, needsCode: true,
        preview: () async => (await widget.api.resume(release.build, version: release.version, dryRun: true)).impact,
        send: () => widget.api.resume(release.build, version: release.version)) != null, done: t.resumeDone);
  }

  Future<void> _revoke(Release release) async {
    final t = context.t;
    final reason = await askText(context, title: t.revokeReleaseQuestion, hint: t.revokeReleaseHint,
        action: t.revokeReleaseButton, label: t.reasonRequired, maxLength: 200);
    if (reason == null || !mounted) return;
    if (reason.trim().isEmpty) return showDone(context, t.reasonRequiredHint);
    await _run(() async => await runGuarded(context, widget.api, title: t.revokeReleaseQuestion, effect: t.revokeReleaseEffect,
        action: t.revokeReleaseButton, needsCode: true,
        preview: () async => (await widget.api.revoke(release.build, reason, version: release.version, dryRun: true)).impact,
        send: () => widget.api.revoke(release.build, reason, version: release.version)) != null, done: t.releaseRevoked);
  }

  Future<void> _requirement(Release release) async {
    final result = await Navigator.of(context).push(GlassPageRoute<Object>(
        builder: (_) => RequirementPage(api: widget.api, release: release)));
    await loaded.currentState?.reload();
    // The page went back because the release had changed meanwhile: say so.
    if (result is AdminFailure && mounted) showProblem(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    return Scaffold(
      appBar: AppBar(title: Text(t.release)),
      body: SafeArea(child: Loaded<ReleaseListing>(
        key: loaded,
        load: widget.api.releases,
        builder: (context, listing, reload) {
          final release = listing.releases.where((item) => item.build == widget.build).firstOrNull;
          if (release == null) return ListView(padding: const EdgeInsets.all(24), children: [Text(t.releaseGone, textAlign: TextAlign.center)]);
          final live = release.status != 'REVOKED';
          return ListView(padding: const EdgeInsets.all(16), children: [
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(release.versionName, textDirection: TextDirection.ltr, textAlign: TextAlign.start,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
                GlassTag(releaseStatusLabel(t, release.status), tone: releaseStatusTone(release.status)),
              ]),
              const SizedBox(height: 8),
              Fact(t.buildLabel, '${release.build}', latin: true),
              Fact(t.requirementLabel, release.mandatory ? t.reqMandatory : t.reqOptional),
              if (release.mandatory) Fact(t.mandatoryFromLabel,
                  release.mandatoryFrom == null ? t.mandatoryAtOnce : dateTimeText(t, release.mandatoryFrom!)),
              if (release.mandatoryNow) Padding(padding: const EdgeInsets.only(top: 4), child: GlassTag(t.mandatoryNowTag, tone: GlassTone.danger)),
              Fact(t.rolloutLabel, '${release.rolloutPercent}%', latin: true),
              Fact(t.adoptionLabel, '${release.clinics}', latin: true),
              Fact(t.sizeLabel, t.sizeMb((release.sizeBytes / 1048576).toStringAsFixed(1)), latin: true),
              if (release.publishedAt case final at?) Fact(t.publishedOn, dateTimeText(t, at)),
              if (release.revokeReason case final reason?) Fact(t.revokeReasonLabel, reason),
            ])),
            if (release.notesAr case final notes? when notes.isNotEmpty) Panel(title: t.notesLabel, child: Text(notes, style: const TextStyle(height: 1.6))),
            Panel(title: t.sha256Label, child: Copyable(release.sha256)),
            Panel(title: t.apkUrlLabel, child: Copyable(release.apkUrl)),
            if (live) ...[
              if (release.status == 'STAGED') FilledButton.icon(key: const ValueKey('publish-release'),
                  onPressed: busy ? null : () => _publish(release), icon: const Icon(Icons.rocket_launch_rounded), label: Text(t.publish)),
              if (release.status == 'PUBLISHED') OutlinedButton.icon(key: const ValueKey('pause-release'),
                  onPressed: busy ? null : () => _pause(release), icon: const Icon(Icons.pause_rounded), label: Text(t.pause)),
              if (release.status == 'PAUSED') FilledButton.icon(key: const ValueKey('resume-release'),
                  onPressed: busy ? null : () => _resume(release), icon: const Icon(Icons.play_arrow_rounded), label: Text(t.resumeRelease)),
              const SizedBox(height: 8),
              OutlinedButton.icon(key: const ValueKey('set-requirement'), onPressed: busy ? null : () => _requirement(release),
                  icon: const Icon(Icons.system_update_rounded), label: Text(t.requirementButton)),
              TextButton(key: const ValueKey('revoke-release'), onPressed: busy ? null : () => _revoke(release),
                  style: TextButton.styleFrom(foregroundColor: g.danger), child: Text(t.revokeReleaseButton)),
            ],
          ]);
        },
      )),
    );
  }
}

/// Optional or mandatory, from when, and the share of installs offered the release. A change that makes a release
/// mandatory, or lifts one, is counted by the server first and then asks for a fresh code.
/// Pops with true when saved, or with the [AdminFailure] when the release had changed meanwhile.
class RequirementPage extends StatefulWidget {
  const RequirementPage({super.key, required this.api, required this.release});
  final AdminApi api;
  final Release release;

  @override
  State<RequirementPage> createState() => _RequirementPageState();
}

class _RequirementPageState extends State<RequirementPage> {
  final form = GlobalKey<FormState>();
  late final rollout = TextEditingController(text: '${widget.release.rolloutPercent}');
  late String requirement = widget.release.requirement;
  late bool scheduled = widget.release.mandatory && widget.release.mandatoryFrom != null;
  late DateTime? from = widget.release.mandatoryFrom;
  bool busy = false;
  String? problem;

  @override
  void dispose() {
    rollout.dispose();
    super.dispose();
  }

  bool get _mandatory => requirement == 'MANDATORY';

  DateTime _suggested() {
    final next = DateTime.now().add(const Duration(hours: 1));
    return DateTime(next.year, next.month, next.day, next.hour);
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final chosen = await askForDateTime(context, initial: from ?? _suggested(), first: now,
        last: DateTime(now.year + 2, now.month, now.day));
    if (chosen != null && mounted) setState(() { from = chosen; problem = null; });
  }

  Future<void> _save() async {
    final t = context.t;
    if (busy || !form.currentState!.validate()) return;
    if (_mandatory && scheduled && from == null) return setState(() => problem = t.pickDateTime);
    final release = widget.release;
    final percent = int.parse(rollout.text.trim());
    final start = _mandatory && scheduled ? from : null;
    final guarded = release.mandatory || _mandatory;
    setState(() { busy = true; problem = null; });
    try {
      Future<ReleaseResult> call({required bool dryRun}) => widget.api.setRequirement(release.build, requirement,
          version: release.version, mandatoryFrom: start, rolloutPercent: percent, dryRun: dryRun);
      if (guarded) {
        final effect = _mandatory
            ? [t.mandatoryEffect, if (start != null) t.mandatoryScheduledEffect(dateTimeText(t, start))].join('\n\n')
            : t.optionalEffect;
        final done = await runGuarded(context, widget.api, title: _mandatory ? t.makeMandatoryQuestion : t.makeOptionalQuestion, effect: effect,
            action: t.confirmChange, needsCode: true, preview: () async => (await call(dryRun: true)).impact,
            send: () => call(dryRun: false));
        if (done == null) return setState(() => busy = false);
      } else {
        await call(dryRun: false);
      }
      if (mounted) Navigator.of(context).pop(true);
    } on AdminFailure catch (failure) {
      if (!mounted) return;
      if (failure.code == 'STALE_VERSION' || failure.code == 'INVALID_RELEASE_STATE') {
        Navigator.of(context).pop(failure);
      } else {
        setState(() { busy = false; problem = failure.message; });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    final canBeMandatory = widget.release.status == 'PUBLISHED';
    return Scaffold(
      appBar: AppBar(title: Text(t.requirementTitle)),
      body: SafeArea(child: Form(key: form, child: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${widget.release.versionName} · ${t.buildNumber(widget.release.build)}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(t.requirementAbout, style: TextStyle(color: g.ink2, height: 1.6)),
        const SizedBox(height: 14),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: 'OPTIONAL', label: Text(t.reqOptional, key: const ValueKey('req-optional'))),
            ButtonSegment(value: 'MANDATORY', label: Text(t.reqMandatory, key: const ValueKey('req-mandatory')), enabled: canBeMandatory || _mandatory),
          ],
          selected: {requirement},
          onSelectionChanged: busy ? null : (choice) => setState(() { requirement = choice.first; problem = null; }),
        ),
        if (!canBeMandatory) Padding(padding: const EdgeInsets.only(top: 6),
            child: Text(t.mandatoryNeedsPublished, style: TextStyle(color: g.ink2, fontSize: 13.5))),
        if (_mandatory) ...[
          const SizedBox(height: 14),
          Text(t.mandatoryWhen, style: TextStyle(color: g.ink2, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: false, label: Text(t.mandatoryAtOnce, key: const ValueKey('when-now'))),
              ButtonSegment(value: true, label: Text(t.mandatoryAtTime, key: const ValueKey('when-time'))),
            ],
            selected: {scheduled},
            onSelectionChanged: busy ? null : (choice) => setState(() => scheduled = choice.first),
          ),
          if (scheduled) Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton.icon(
              key: const ValueKey('pick-from'), onPressed: busy ? null : _pick, icon: const Icon(Icons.event_rounded),
              label: Text(from == null ? t.pickDateTime : dateTimeText(t, from!)))),
        ],
        const SizedBox(height: 18),
        Field(id: 'release-rollout', label: t.rolloutField, controller: rollout, number: true, maxLength: 3, enabled: !busy,
            helper: t.rolloutHelper, validator: (value) {
              final percent = int.tryParse(value!.trim());
              return percent == null || percent < 0 || percent > 100 ? t.rolloutInvalid : null;
            }),
        Wrap(spacing: 8, children: [
          for (final percent in const [10, 25, 50, 100]) ActionChip(key: ValueKey('rollout-$percent'),
              label: Text('$percent%'), onPressed: busy ? null : () => setState(() => rollout.text = '$percent')),
        ]),
        const SizedBox(height: 14),
        if (problem case final text?) Problem(text),
        FilledButton(key: const ValueKey('save-requirement'), onPressed: busy ? null : _save, child: Text(busy ? t.wait : t.save)),
      ]))),
    );
  }
}
