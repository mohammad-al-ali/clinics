import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../clinic.dart';
import '../floating.dart';
import '../kit.dart';
import '../prescriptions.dart';
import '../send/document.dart';
import '../send/send_sheet.dart';
import '../theme.dart';
import '../ui.dart';
import 'prescription_form.dart';
import 'tooth_look.dart';
import '../notices.dart';

/// The tab «الوصفات» of the patient record (C4): the patient's prescriptions, newest first, and the way to write a
/// new one for accounts that may issue them. A prototype for the owner's review (D59) on demo data.
class PrescriptionsCard extends StatefulWidget {
  const PrescriptionsCard({super.key, required this.store, required this.patient});

  final ClinicStore store;
  final Patient patient;

  @override
  State<PrescriptionsCard> createState() => _PrescriptionsCardState();
}

class _PrescriptionsCardState extends State<PrescriptionsCard> {
  static const _pageSize = 20;

  List<Prescription>? items;
  int page = 0;

  /// The last page was full, so an older one may exist.
  bool more = false;
  bool loading = true;
  bool failed = false;
  bool loadingMore = false;
  bool moreFailed = false;

  bool get canWrite => widget.store.can('PRESCRIPTIONS_WRITE');

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  @override
  void didUpdateWidget(PrescriptionsCard old) {
    super.didUpdateWidget(old);
    if (old.patient.id != widget.patient.id || old.store != widget.store) {
      items = null;
      unawaited(load());
    }
  }

  /// A [quiet] reload keeps what is shown, and keeps it when the reload fails. It starts again from the newest page.
  Future<void> load({bool quiet = false}) async {
    if (!quiet) setState(() { loading = true; failed = false; });
    try {
      final loaded = await widget.store.prescriptions(widget.patient.id);
      if (mounted) {
        setState(() {
          items = loaded;
          page = 0;
          more = loaded.length >= _pageSize;
          loading = false;
          failed = false;
          moreFailed = false;
        });
      }
    } on Exception {
      if (mounted) setState(() { loading = false; failed = items == null; });
    }
  }

  Future<void> loadMore() async {
    if (loadingMore) return;
    setState(() { loadingMore = true; moreFailed = false; });
    try {
      final next = await widget.store.prescriptions(widget.patient.id, page: page + 1);
      if (!mounted) return;
      setState(() {
        items = [...?items, ...next];
        page++;
        more = next.length >= _pageSize;
        loadingMore = false;
      });
    } on Exception {
      if (mounted) setState(() { loadingMore = false; moreFailed = true; });
    }
  }

  Future<void> startNew() async {
    await openPrescriptionForm(context, widget.store, widget.patient);
    if (mounted) await load(quiet: true);
  }

  Future<void> openOne(Prescription prescription) async {
    await openPrescriptionSheet(context, store: widget.store, patient: widget.patient, prescription: prescription,
        onChanged: () => unawaited(load(quiet: true)));
  }

  String countText(int count) {
    final strings = context.strings;
    return switch (count) {
      1 => strings.rxMedicinesOne,
      2 => strings.rxMedicinesTwo,
      <= 10 => strings.rxMedicinesFew(arabicDigits(count)),
      _ => strings.rxMedicinesMany(arabicDigits(count)),
    };
  }

  Widget card(Prescription item) {
    final g = context.glass;
    final strings = context.strings;
    final names = [for (final line in item.lines.take(3)) line.medicine];
    final rest = item.lines.length - names.length;
    return Pressable(radius: 22, onTap: () => openOne(item), child: Container(
      decoration: floating(g, radius: 22), padding: const EdgeInsets.all(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconBubble(Icons.receipt_long_rounded, tone: item.cancelled ? GlassTone.neutral : GlassTone.brand, size: 40),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(strings.rxNumber('${item.number}'),
                style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700, height: 1.4))),
            const SizedBox(width: 8),
            item.cancelled
                ? Tag(strings.rxCancelled, icon: Icons.block_rounded, tone: GlassTone.neutral)
                : Tag(strings.rxActive, icon: Icons.check_circle_rounded, tone: GlassTone.ok),
          ]),
          const SizedBox(height: 2),
          Text('${fullDate(item.issuedAt)} · ${displayTime(context, item.issuedAt)}',
              style: TextStyle(color: g.ink2, fontSize: 14, height: 1.4)),
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(
              '${names.join(strings.listSeparator)}${rest > 0 ? ' ${strings.rxMoreNames(arabicDigits(rest))}' : ''}',
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: g.ink, fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.4))),
          Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 8, runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(countText(item.lines.length), style: TextStyle(color: g.ink2, fontSize: 13.5)),
            if (item.warningCount > 0) Tag(strings.rxWarningTag, icon: Icons.warning_amber_rounded, tone: GlassTone.warn),
          ])),
        ])),
        const SizedBox(width: 4),
        Padding(padding: const EdgeInsets.only(top: 8), child: Icon(Icons.chevron_right_rounded, color: g.ink3)),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final loaded = items;
    if (loaded == null) {
      return loading
          ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          : StateCard(icon: Icons.error_outline_rounded, title: strings.rxLoadFailed, tone: GlassTone.danger,
              action: strings.retry, onAction: load);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (canWrite) ...[
        PillButton(strings.rxNew, icon: Icons.add_rounded, filled: true, height: 50, onTap: startNew),
        const SizedBox(height: 12),
      ],
      if (loaded.isEmpty) StateCard(icon: Icons.receipt_long_rounded, title: strings.rxEmptyTitle,
          hint: canWrite ? strings.rxEmptyHint : strings.rxEmptyReadOnly),
      for (final item in loaded) Padding(padding: const EdgeInsets.only(bottom: 10), child: card(item)),
      if (more) ...[
        if (moreFailed) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(strings.rxLoadMoreFailed,
            textAlign: TextAlign.center, style: TextStyle(color: context.glass.danger, fontSize: 14))),
        Align(alignment: AlignmentDirectional.centerStart, child: TextButton(
            onPressed: loadingMore ? null : loadMore, child: Text(strings.rxShowMore))),
      ],
    ]);
  }
}

/// Opens one prescription: a sheet on phones, a dialog on wide windows, as the tooth sheet does. [onChanged] runs
/// after a cancellation, so the list under it refreshes.
Future<void> openPrescriptionSheet(BuildContext context, {required ClinicStore store, required Patient patient,
    required Prescription prescription, VoidCallback? onChanged}) {
  final sheet = PrescriptionSheet(store: store, patient: patient, prescription: prescription, onChanged: onChanged);
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  if (wide) {
    return showDialog<void>(context: context, builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: sheet)));
  }
  return showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true,
      useSafeArea: true, builder: (_) => sheet);
}

class PrescriptionSheet extends StatefulWidget {
  const PrescriptionSheet({super.key, required this.store, required this.patient, required this.prescription,
    this.onChanged});

  final ClinicStore store;
  final Patient patient;
  final Prescription prescription;
  final VoidCallback? onChanged;

  @override
  State<PrescriptionSheet> createState() => _PrescriptionSheetState();
}

class _PrescriptionSheetState extends State<PrescriptionSheet> {
  late Prescription current = widget.prescription;

  /// Account id to name, only for an account that may read the staff list. The prescription carries ids and no names,
  /// so nobody else is named.
  Map<String, String> people = const {};

  bool get canWrite => widget.store.can('PRESCRIPTIONS_WRITE');

  @override
  void initState() {
    super.initState();
    unawaited(loadPeople());
  }

  Future<void> loadPeople() async {
    if (!widget.store.can('STAFF_MANAGE')) return;
    try {
      final staff = await widget.store.staff();
      if (mounted) setState(() => people = {for (final member in staff) member.id: member.name});
    } on Exception {
      // Without a name the sheet simply does not say who.
    }
  }

  void close() => Navigator.maybePop(context);

  Future<void> cancel() async {
    final strings = context.strings;
    final messenger = Notices.of(context);
    final cancelled = await showDialog<Prescription>(context: context,
        builder: (_) => _CancelDialog(store: widget.store, patient: widget.patient, prescription: current));
    if (cancelled == null) return;
    widget.onChanged?.call();
    messenger.showSnackBar(SnackBar(content: Text(strings.rxCancelDone('${cancelled.number}'))));
    if (mounted) setState(() => current = cancelled);
  }

  Widget heading(String text) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Semantics(header: true, child: Text(text,
          style: TextStyle(color: context.glass.ink, fontSize: 16, fontWeight: FontWeight.w700))));

  /// «الجرعة: كبسولة»: the label dimmed, the doctor's words in full ink.
  Widget detail(String label, String value) {
    final g = context.glass;
    return Padding(padding: const EdgeInsets.only(top: 3), child: Text.rich(TextSpan(children: [
      TextSpan(text: '$label: ', style: TextStyle(color: g.ink2, fontWeight: FontWeight.w600)),
      TextSpan(text: value, style: TextStyle(color: g.ink)),
    ]), style: const TextStyle(fontSize: 14.5, height: 1.45)));
  }

  Widget lineCard(int index, PrescriptionLine line) {
    final g = context.glass;
    final strings = context.strings;
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: Container(
      decoration: floating(g, radius: 18), padding: const EdgeInsets.all(12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 30, height: 30, alignment: Alignment.center,
            decoration: BoxDecoration(color: g.brandSoft, borderRadius: BorderRadius.circular(10)),
            child: Text(arabicDigits(index + 1), style: TextStyle(color: g.brandStrong, fontSize: 14,
                fontWeight: FontWeight.w700))),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(line.medicine, style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700, height: 1.4)),
          if (line.dose != null) detail(strings.rxDose, line.dose!),
          if (line.frequency != null) detail(strings.rxFrequency, line.frequency!),
          if (line.duration != null) detail(strings.rxDuration, line.duration!),
          if (line.note != null) detail(strings.rxLineNote, line.note!),
        ])),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final rx = current;
    final issuer = people[rx.issuedBy];
    final canceller = rx.cancelledBy == null ? null : people[rx.cancelledBy];
    final when = '${fullDate(rx.issuedAt)} · ${displayTime(context, rx.issuedAt)}';
    final cancelledAt = rx.cancelledAt;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
      child: Focus(autofocus: true, child: SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: EdgeInsetsDirectional.fromSTEB(20,
            windowClass(MediaQuery.sizeOf(context).width) == WindowClass.compact ? 4 : 18, 8, 0), child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, child: Text(strings.rxNumber('${rx.number}'),
                style: TextStyle(color: g.ink, fontSize: 21, fontWeight: FontWeight.w700))),
            const SizedBox(height: 4),
            rx.cancelled
                ? Tag(strings.rxCancelled, icon: Icons.block_rounded, tone: GlassTone.neutral)
                : Tag(strings.rxActive, icon: Icons.check_circle_rounded, tone: GlassTone.ok),
          ])),
          IconButton(tooltip: strings.close, icon: const Icon(Icons.close_rounded), onPressed: close),
        ])),
        Flexible(child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!canWrite) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(strings.rxReadOnly)),
            Padding(padding: const EdgeInsets.only(top: 12), child: Text(strings.rxIssuedAt(when),
                style: TextStyle(color: g.ink2, fontSize: 14.5, height: 1.4))),
            if (issuer != null) Text(strings.rxIssuedBy(issuer), style: TextStyle(color: g.ink2, fontSize: 14.5, height: 1.4)),
            if (rx.visitId != null) Padding(padding: const EdgeInsets.only(top: 4), child: Row(children: [
              Icon(Icons.link_rounded, size: 17, color: g.brandStrong),
              const SizedBox(width: 6),
              Text(strings.rxLinkedVisit, style: TextStyle(color: g.ink2, fontSize: 14.5)),
            ])),
            if (rx.cancelled) Padding(padding: const EdgeInsets.only(top: 12), child: Container(
              decoration: floating(g, radius: 16, color: g.glassSunken), padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (cancelledAt != null) Text(strings.rxCancelledAt('${fullDate(cancelledAt)} · ${displayTime(context, cancelledAt)}'),
                    style: TextStyle(color: g.ink, fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.4)),
                if (canceller != null) Text(strings.rxCancelledBy(canceller), style: TextStyle(color: g.ink2, fontSize: 14, height: 1.4)),
                if (rx.cancelReason != null) Padding(padding: const EdgeInsets.only(top: 4),
                    child: Text(strings.rxCancelReason(rx.cancelReason!), style: TextStyle(color: g.ink, fontSize: 14.5, height: 1.45))),
              ]),
            )),
            if (rx.warningCount > 0) Padding(padding: const EdgeInsets.only(top: 12), child: _WarnedNote(strings.rxWarnedOnIssue)),
            heading(strings.rxMedicinesTitle),
            for (final (index, line) in rx.lines.indexed) lineCard(index, line),
            if (rx.note != null) ...[
              heading(strings.rxNote),
              Text(rx.note!, style: TextStyle(color: g.ink, fontSize: 15, height: 1.5)),
            ],
          ]),
        )),
        if (!rx.cancelled) DecoratedBox(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: g.stroke))),
          child: Padding(padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: Row(children: [
                Expanded(flex: 3, child: PillButton(strings.sendPrescription, icon: Icons.send_rounded, filled: true, height: 50,
                    onTap: () => openSendSheet(context, widget.store, widget.patient,
                        prescriptionDocument(widget.store, widget.patient, rx, issuer: issuer)))),
                if (canWrite) ...[
                  const SizedBox(width: 10),
                  Expanded(flex: 2, child: PillButton(strings.rxCancelAction, height: 50, onTap: cancel)),
                ],
              ])),
        ),
      ]))),
    );
  }
}

/// The amber line of a prescription that was issued after allergy warnings. Its words are in the strings.
class _WarnedNote extends StatelessWidget {
  const _WarnedNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final tone = g.tone(GlassTone.warn);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Color.alphaBlend(tone.background, g.surface), borderRadius: BorderRadius.circular(16),
          border: Border.all(width: 1.5, color: tone.foreground.withValues(alpha: 0.5))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.warning_amber_rounded, size: 20, color: tone.foreground)),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: g.ink, fontSize: 14, height: 1.5))),
      ]),
    );
  }
}

/// Asks for the reason, says that cancelling cannot be undone, and cancels. Pops the cancelled prescription. A failure
/// stays here with the reason kept.
class _CancelDialog extends StatefulWidget {
  const _CancelDialog({required this.store, required this.patient, required this.prescription});

  final ClinicStore store;
  final Patient patient;
  final Prescription prescription;

  @override
  State<_CancelDialog> createState() => _CancelDialogState();
}

class _CancelDialogState extends State<_CancelDialog> {
  final reason = TextEditingController();
  bool saving = false;
  String? error;

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (saving) return;
    final strings = context.strings;
    final text = reason.text.trim();
    if (text.isEmpty) {
      setState(() => error = strings.rxCancelReasonRequired);
      return;
    }
    setState(() { saving = true; error = null; });
    try {
      final cancelled = await widget.store.cancelPrescription(widget.patient.id, widget.prescription.id, reason: text);
      if (mounted) Navigator.pop(context, cancelled);
    } on ApiFailure catch (failure) {
      if (mounted) setState(() { saving = false; error = failure.message; });
    } on Exception {
      if (mounted) setState(() { saving = false; error = strings.rxCancelFailed; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return AlertDialog(
      scrollable: true,
      title: Text(strings.rxCancelTitle('${widget.prescription.number}')),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(strings.rxCancelWarning, style: TextStyle(color: g.ink, fontSize: 14.5, height: 1.5)),
        const SizedBox(height: 14),
        TextField(key: const ValueKey('rx-cancel-reason'), controller: reason, enabled: !saving,
            maxLength: maxCancelReasonLength, minLines: 2, maxLines: 4,
            decoration: InputDecoration(labelText: strings.rxCancelReasonField),
            onChanged: (_) => setState(() => error = null)),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Notice(error!, error: true)),
      ]),
      actions: [
        TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: Text(strings.rxCancelBack)),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: g.danger, foregroundColor: g.onBrand),
          onPressed: saving ? null : submit,
          child: Text(saving ? strings.saving : strings.rxCancelConfirm),
        ),
      ],
    );
  }
}
