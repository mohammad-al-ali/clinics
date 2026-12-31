import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../clinic.dart';
import '../floating.dart';
import '../kit.dart';
import '../notices.dart';
import '../theme.dart';
import '../ui.dart';
import 'document.dart';
import 'pdf.dart';
import 'sender.dart';

enum SendFormat { message, pdf }

/// The form chosen last, offered first next time. Kept for the session only.
SendFormat lastSendFormat = SendFormat.message;

/// Shows [document] as the patient will get it and hands it to WhatsApp (D111): a sheet on phones, a dialog on wide
/// windows.
Future<void> openSendSheet(BuildContext context, ClinicStore store, Patient patient, FutureOr<PatientDocument> document) {
  final sheet = SendSheet(store: store, patient: patient, document: document);
  if (windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact) {
    return showDialog<void>(context: context, builder: (_) => Dialog(clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480, maxHeight: 760), child: sheet)));
  }
  return showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true,
      useSafeArea: true, builder: (_) => sheet);
}

class SendSheet extends StatefulWidget {
  const SendSheet({super.key, required this.store, required this.patient, required this.document});

  final ClinicStore store;
  final Patient patient;
  final FutureOr<PatientDocument> document;

  @override
  State<SendSheet> createState() => _SendSheetState();
}

class _SendSheetState extends State<SendSheet> {
  PatientDocument? document;
  DocumentPdf? pdf;
  SendFormat format = lastSendFormat;
  bool failed = false;
  bool drawing = false;
  bool pdfFailed = false;
  bool sending = false;

  late final String? number = patientNumber(widget.store, widget.patient);

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  @override
  void dispose() {
    pdf?.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final loaded = await widget.document;
      if (!mounted) return;
      setState(() => document = loaded);
      if (format == SendFormat.pdf) unawaited(draw());
    } on Exception {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> draw() async {
    final document = this.document;
    if (document == null || pdf != null || drawing) return;
    setState(() { drawing = true; pdfFailed = false; });
    try {
      // The paper is white in the dark theme too, so the colour stays dark enough to read.
      final brand = HSLColor.fromColor(context.glass.brandStrong);
      final drawn = await renderPdf(document, brand.withLightness(brand.lightness.clamp(0.0, 0.38)).toColor());
      if (!mounted) return drawn.dispose();
      setState(() { pdf = drawn; drawing = false; });
    } on Exception {
      if (mounted) setState(() { drawing = false; pdfFailed = true; });
    }
  }

  void choose(SendFormat value) {
    setState(() => format = lastSendFormat = value);
    if (value == SendFormat.pdf) unawaited(draw());
  }

  Future<void> send() async {
    final document = this.document!;
    final strings = context.strings;
    final messenger = Notices.of(context);
    setState(() => sending = true);
    final handed = format == SendFormat.message ? await documentSender.text(document.text, number)
        : await documentSender.pdf(pdf!.bytes, document.filename, number);
    if (!mounted) return;
    setState(() => sending = false);
    final note = switch (handed) {
      Handed.passed => null,
      Handed.pasteIt => strings.sendPasteIt,
      Handed.attachIt => strings.sendAttachIt,
      Handed.failed => strings.sendFailed,
    };
    if (note != null) messenger.showSnackBar(SnackBar(content: Text(note)));
    if (handed == Handed.passed) await Navigator.maybePop(context);
  }

  Future<void> second() async {
    final strings = context.strings;
    final messenger = Notices.of(context);
    if (format == SendFormat.message) {
      await Clipboard.setData(ClipboardData(text: document!.text));
      messenger.showSnackBar(SnackBar(content: Text(strings.sendCopied)));
    } else if (!await documentSender.open(pdf!.bytes, document!.filename)) {
      messenger.showSnackBar(SnackBar(content: Text(strings.sendOpenFailed)));
    }
  }

  Widget preview(PatientDocument document) {
    final g = context.glass;
    if (format == SendFormat.message) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Color.alphaBlend(g.tone(GlassTone.ok).background, g.surface),
            borderRadius: BorderRadius.circular(18)),
        // The stars are how WhatsApp is told to make a word bold; it does not show them.
        child: Text(document.text.replaceAll('*', ''), key: const ValueKey('send-preview'),
            style: TextStyle(color: g.ink, fontSize: 14.5, height: 1.5)),
      );
    }
    final pdf = this.pdf;
    if (pdf == null) {
      return SizedBox(height: 260, child: Center(child: pdfFailed
          ? Text(context.strings.sendPdfFailed, textAlign: TextAlign.center, style: TextStyle(color: g.danger))
          : const CircularProgressIndicator()));
    }
    return Column(children: [
      for (final page in pdf.pages) Padding(padding: const EdgeInsets.only(bottom: 10), child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(border: Border.all(color: g.stroke)),
        child: Semantics(image: true, label: document.title, child: RawImage(image: page, filterQuality: ui.FilterQuality.medium)),
      )),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final document = this.document;
    if (document == null) {
      return SafeArea(top: false, child: Padding(padding: const EdgeInsets.all(24), child: failed
          ? StateCard(icon: Icons.error_outline_rounded, title: strings.loadFailed, tone: GlassTone.danger,
              action: strings.close, onAction: () => Navigator.maybePop(context))
          : const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))));
    }
    final ready = !sending && (format == SendFormat.message || pdf != null);
    final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
    return SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: EdgeInsetsDirectional.fromSTEB(20, wide ? 18 : 0, 8, 0), child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Text(document.sendTitle,
              style: TextStyle(color: g.ink, fontSize: 20, fontWeight: FontWeight.w700))),
          // The number is shown before anything is sent, so a wrong one is seen.
          Text(number == null ? strings.sendNoNumber(widget.patient.name)
              : strings.sendTo(widget.patient.name, '\u2066+$number\u2069'),
              style: TextStyle(color: g.ink2, fontSize: 14.5, height: 1.4)),
        ])),
        IconButton(tooltip: strings.close, icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.maybePop(context)),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 12), child: Row(children: [
        Expanded(child: ChoicePill(label: strings.sendAsMessage, height: 46, selected: format == SendFormat.message,
            onTap: sending ? null : () => choose(SendFormat.message))),
        const SizedBox(width: 10),
        Expanded(child: ChoicePill(label: strings.sendAsPdf, height: 46, selected: format == SendFormat.pdf,
            onTap: sending ? null : () => choose(SendFormat.pdf))),
      ])),
      Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: preview(document))),
      Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PillButton(strings.sendWhatsApp, icon: Icons.send_rounded, filled: true, onTap: ready ? send : null),
          TextButton.icon(onPressed: ready ? second : null,
              icon: Icon(format == SendFormat.message ? Icons.copy_rounded : Icons.print_rounded, size: 20),
              label: Text(format == SendFormat.message ? strings.sendCopy : strings.sendOpen)),
        ])),
    ]));
  }
}
