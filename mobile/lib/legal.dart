import 'package:material_ui/material_ui.dart';

import 'api.dart' show ApiFailure;
import 'clinic.dart' show ClinicStore;
import 'floating.dart';
import 'kit.dart';
import 'l10n/strings.dart';
import 'theme.dart';
import 'ui.dart' show open;

/// The two documents the owner publishes from the admin app (D103).
enum LegalKind { terms, privacy }

/// One published version of a document.
class LegalDocument {
  const LegalDocument({required this.kind, required this.version, required this.body, this.publishedAt});

  final LegalKind kind;
  final int version;
  final String body;
  final DateTime? publishedAt;

  /// Null for anything that is not a document, so an unexpected answer reads as «nothing published».
  static LegalDocument? parse(LegalKind kind, Object? json) {
    if (json is! Map) return null;
    final version = json['version'], body = json['body'];
    if (version is! int || body is! String) return null;
    return LegalDocument(kind: kind, version: version, body: body,
        publishedAt: DateTime.tryParse('${json['publishedAt']}')?.toLocal());
  }

  String title(Strings strings) => kind == LegalKind.terms ? strings.legalTerms : strings.legalPrivacy;

  /// «النسخة 3 · 2026/12/27».
  String edition(Strings strings) {
    final at = publishedAt;
    final day = at == null ? '' : ' · ${at.year}/${'${at.month}'.padLeft(2, '0')}/${'${at.day}'.padLeft(2, '0')}';
    return '${strings.legalVersion} $version$day';
  }
}

/// The current documents, or the ones an account still has to accept. Either may be missing.
class LegalDocuments {
  const LegalDocuments({this.terms, this.privacy});

  factory LegalDocuments.parse(Object? json) => json is Map
      ? LegalDocuments(terms: LegalDocument.parse(LegalKind.terms, json['terms']),
          privacy: LegalDocument.parse(LegalKind.privacy, json['privacy']))
      : none;

  static const none = LegalDocuments();

  final LegalDocument? terms;
  final LegalDocument? privacy;

  bool get isEmpty => terms == null && privacy == null;
  List<LegalDocument> get all => [?terms, ?privacy];
}

/// Opens one document to read.
Future<void> showLegalDocument(BuildContext context, LegalDocument document) =>
    open<void>(context, _LegalReader(document: document));

class _LegalReader extends StatelessWidget {
  const _LegalReader({required this.document});
  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return Scaffold(
      backgroundColor: g.background,
      body: HeaderPage(
        maxWidth: 680,
        header: HeaderBar(
          title: document.title(strings), subtitle: document.edition(strings),
          leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
              onTap: () => Navigator.maybePop(context)),
        ),
        children: [
          SelectableText(document.body.trim(), style: TextStyle(color: g.ink, fontSize: 16, height: 1.8)),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// A row that opens a document, with its version under its name.
class _LegalRow extends StatelessWidget {
  const _LegalRow({required this.document});
  final LegalDocument document;

  @override
  Widget build(BuildContext context) => SettingRow(
      icon: document.kind == LegalKind.terms ? Icons.gavel_rounded : Icons.privacy_tip_rounded,
      title: document.title(context.strings), subtitle: document.edition(context.strings),
      onTap: () => showLegalDocument(context, document));
}

/// «الشروط والخصوصية» in «المزيد»: both documents, to read at any time.
class LegalPage extends StatefulWidget {
  const LegalPage({super.key, required this.store});
  final ClinicStore store;

  @override
  State<LegalPage> createState() => _LegalPageState();
}

class _LegalPageState extends State<LegalPage> {
  late Future<LegalDocuments> documents = widget.store.legalDocuments();

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return Scaffold(
      backgroundColor: g.background,
      body: HeaderPage(
        maxWidth: 620,
        header: HeaderBar(
          title: strings.legalTitle,
          leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
              onTap: () => Navigator.maybePop(context)),
        ),
        children: [
          FutureBuilder<LegalDocuments>(future: documents, builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
            }
            final found = snapshot.data;
            if (found == null) {
              return StateCard(icon: Icons.wifi_off_rounded, tone: GlassTone.warn, title: strings.connectionFailed,
                  hint: snapshot.error is ApiFailure ? (snapshot.error! as ApiFailure).message : null,
                  action: strings.retry,
                  onAction: () => setState(() => documents = widget.store.legalDocuments()));
            }
            if (found.isEmpty) {
              return StateCard(icon: Icons.description_rounded, title: strings.legalNone);
            }
            return SettingCard(children: [for (final document in found.all) _LegalRow(document: document)]);
          }),
        ],
      ),
    );
  }
}

/// Shown after sign-in while the account has not accepted the current documents (D103): the person reads them
/// and agrees, or signs out. Nothing else of the app opens before that.
class LegalAcceptance extends StatefulWidget {
  const LegalAcceptance({super.key, required this.documents, required this.onAccept, required this.onSignOut});

  final LegalDocuments documents;

  /// Records the acceptance of exactly these versions and moves on.
  final Future<void> Function() onAccept;
  final Future<void> Function() onSignOut;

  @override
  State<LegalAcceptance> createState() => _LegalAcceptanceState();
}

class _LegalAcceptanceState extends State<LegalAcceptance> {
  bool agreed = false, busy = false;
  String? problem;

  Future<void> _accept() async {
    setState(() { busy = true; problem = null; });
    try {
      await widget.onAccept();
    } on ApiFailure catch (failure) {
      if (mounted) setState(() => problem = failure.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return Scaffold(
      backgroundColor: g.background,
      body: SafeArea(child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Icon(Icons.verified_user_rounded, size: 44, color: g.brandStrong),
            const SizedBox(height: 12),
            Text(strings.legalTitle, textAlign: TextAlign.center,
                style: TextStyle(color: g.ink, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(strings.legalGateHint, textAlign: TextAlign.center,
                style: TextStyle(color: g.ink2, fontSize: 15.5, height: 1.6)),
            const SizedBox(height: 18),
            SettingCard(children: [for (final document in widget.documents.all) _LegalRow(document: document)]),
            const SizedBox(height: 10),
            CheckboxListTile(key: const ValueKey('legal-agree'), value: agreed,
                onChanged: busy ? null : (value) => setState(() => agreed = value ?? false),
                controlAffinity: ListTileControlAffinity.leading, contentPadding: EdgeInsets.zero,
                title: Text(strings.legalGateAgree, style: TextStyle(color: g.ink, fontSize: 15.5))),
            if (problem case final text?) Padding(padding: const EdgeInsets.only(bottom: 12),
                child: Notice(text, error: true)),
            const SizedBox(height: 6),
            PillButton(busy ? strings.connecting : strings.legalAccept, key: const ValueKey('legal-accept'),
                filled: true, onTap: busy || !agreed ? null : _accept),
            const SizedBox(height: 6),
            TextButton(onPressed: busy ? null : widget.onSignOut, child: Text(strings.signOut)),
          ],
        )),
      ))),
    );
  }
}

/// The agreement line of the registration form: a checkbox and the names of the documents, each opening to read.
class LegalAgreement extends StatelessWidget {
  const LegalAgreement({super.key, required this.documents, required this.agreed, required this.onChanged});

  final LegalDocuments documents;
  final bool agreed;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final plain = TextStyle(color: g.ink, fontSize: 15, height: 1.5);
    final link = plain.copyWith(color: g.brandStrong, fontWeight: FontWeight.w700,
        decoration: TextDecoration.underline, decorationColor: g.brandStrong);
    final all = documents.all;
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Checkbox(key: const ValueKey('auth-legal'), value: agreed,
          onChanged: onChanged == null ? null : (value) => onChanged!(value ?? false)),
      Expanded(child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('${strings.legalAgreePrefix} ', style: plain),
        for (final (index, document) in all.indexed) ...[
          if (index > 0) Text(' ${strings.legalAnd}', style: plain),
          InkWell(onTap: () => showLegalDocument(context, document),
              child: Text(document.title(strings), style: link)),
        ],
      ])),
    ]);
  }
}
