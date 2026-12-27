import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'guarded.dart';
import 'legal_drafts.dart';
import 'models.dart';
import 'widgets.dart';

/// The server's limit on a document's text.
const legalLimit = 60000;

/// The terms of use and the privacy policy (D103): the owner writes each one and publishes it as a new version, which
/// every user is then asked to accept at the next sign-in. A document that was never published starts from a draft.
class LegalPage extends StatefulWidget {
  const LegalPage({super.key, required this.api});
  final AdminApi api;

  @override
  State<LegalPage> createState() => _LegalPageState();
}

class _LegalPageState extends State<LegalPage> {
  static const kinds = ['terms', 'privacy'];
  final loader = GlobalKey<LoadedState<LegalDocuments>>();
  final editors = {for (final kind in kinds) kind: TextEditingController()};
  final published = <String, LegalDocument?>{};
  String kind = 'terms';
  bool filled = false;
  bool busy = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    for (final editor in editors.values) {
      editor.addListener(_edited);
    }
  }

  @override
  void dispose() {
    for (final editor in editors.values) {
      editor.dispose();
    }
    super.dispose();
  }

  void _edited() {
    if (mounted) setState(() {});
  }

  /// What the editor starts from: the published text, or the draft when nothing was published.
  String _base(String kind) => (published[kind]?.body ?? (kind == 'terms' ? termsDraft : privacyDraft)).trim();

  String _text(String kind) => editors[kind]!.text.trim();

  bool _dirty(String kind) => filled && _text(kind) != _base(kind);

  /// Takes what the server holds now. An editor the owner has changed keeps his text.
  Future<LegalDocuments> _load() async {
    final documents = await widget.api.legal();
    if (!mounted) return documents;
    for (final kind in kinds) {
      final keep = _dirty(kind);
      published[kind] = documents.of(kind);
      if (!keep) editors[kind]!.text = _base(kind);
    }
    setState(() => filled = true);
    return documents;
  }

  Future<void> _publish() async {
    if (busy) return;
    final t = context.t;
    final wanted = kind;
    final text = _text(wanted);
    final title = t.legalPublishQuestion(wanted == 'terms' ? t.legalTerms : t.legalPrivacy);
    final go = await confirmChange(context, title: title, effect: t.legalPublishEffect, action: t.legalPublish);
    if (go == null || !mounted) return;
    setState(() { busy = true; problem = null; });
    try {
      LegalDocument document;
      try {
        document = await widget.api.publishLegal(wanted, text);
      } on AdminFailure catch (failure) {
        // The server may guard publishing with a fresh authenticator code: ask for it, prove it, and send again.
        if (failure.code != 'STEP_UP_REQUIRED' || !mounted) rethrow;
        final code = await confirmChange(context, title: title, effect: t.legalPublishEffect, action: t.legalPublish,
            needsCode: true);
        if (code == null) {
          if (mounted) setState(() => busy = false);
          return;
        }
        await widget.api.stepUp(code);
        document = await widget.api.publishLegal(wanted, text);
      }
      if (!mounted) return;
      setState(() { busy = false; published[wanted] = document; });
      showDone(context, t.legalPublished(document.version));
      await loader.currentState?.reload();
    } on AdminFailure catch (failure) {
      if (!mounted) return;
      final unchanged = failure.code == 'DATA_CONFLICT';
      setState(() { busy = false; problem = unchanged ? t.legalUnchanged : failure.message; });
      // The same text is already the current version (published from elsewhere): show that version.
      if (unchanged) await loader.currentState?.reload();
    }
  }

  Future<void> _leave() async {
    final t = context.t;
    final leave = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(t.legalLeaveQuestion),
      content: Text(t.legalLeaveHint),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(t.cancel)),
        FilledButton(key: const ValueKey('legal-leave'), onPressed: () => Navigator.pop(dialog, true),
            child: Text(t.legalLeave)),
      ],
    ));
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return PopScope<void>(
      canPop: !busy && !kinds.any(_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(t.legal)),
        body: SafeArea(child: Loaded<LegalDocuments>(
          key: loader,
          load: _load,
          builder: (context, _, _) => _editor(context),
        )),
      ),
    );
  }

  Widget _editor(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    final current = published[kind];
    final text = _text(kind);
    final tooLong = text.length > legalLimit;
    final canPublish = !busy && text.isNotEmpty && !tooLong && text != current?.body.trim();
    return ListView(padding: const EdgeInsets.all(16), children: [
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: 'terms', label: Text(t.legalTerms)),
          ButtonSegment(value: 'privacy', label: Text(t.legalPrivacy)),
        ],
        selected: {kind},
        onSelectionChanged: busy ? null : (choice) => setState(() { kind = choice.first; problem = null; }),
      ),
      const SizedBox(height: 14),
      Text(current == null ? t.legalNeverPublished : t.legalVersionLine(current.version, day(current.publishedAt.toLocal())),
          key: ValueKey('legal-$kind-state'), style: TextStyle(color: g.ink, fontSize: 15.5, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      if (current == null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Container(
        key: ValueKey('legal-$kind-draft-note'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: g.warnSoft, borderRadius: BorderRadius.circular(14)),
        child: Text(t.legalDraftNote, style: TextStyle(color: g.warn, fontWeight: FontWeight.w600, height: 1.6)),
      )),
      TextField(
        key: ValueKey('legal-$kind-body'), controller: editors[kind], enabled: !busy,
        minLines: 12, maxLines: 18, keyboardType: TextInputType.multiline, textInputAction: TextInputAction.newline,
        textAlign: TextAlign.start, style: const TextStyle(height: 1.7),
        decoration: InputDecoration(labelText: t.legalBody, alignLabelWithHint: true),
      ),
      Padding(padding: const EdgeInsets.only(top: 6, bottom: 12), child: Row(children: [
        Expanded(child: tooLong
            ? Text(t.legalTooLong, style: TextStyle(color: g.danger, fontSize: 13.5, fontWeight: FontWeight.w600))
            : const SizedBox.shrink()),
        Text(t.legalCount(text.length, legalLimit), key: ValueKey('legal-$kind-count'), textDirection: TextDirection.ltr,
            style: TextStyle(color: tooLong ? g.danger : g.ink2, fontSize: 13.5)),
      ])),
      if (problem case final message?) Problem(message),
      FilledButton(key: ValueKey('publish-$kind'), onPressed: canPublish ? _publish : null,
          child: Text(busy ? t.wait : t.legalPublish)),
    ]);
  }
}
