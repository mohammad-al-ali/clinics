import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'booking.dart' show firstTime;
import 'clinic.dart';
import 'codes.dart';
import 'floating.dart';
import 'kit.dart';
import 'main.dart' show clinicDataRevision, clinicNow;
import 'money.dart';
import 'notices.dart';
import 'patients/prescription_form.dart';
import 'pickers.dart';
import 'send/document.dart';
import 'send/send_sheet.dart';
import 'theme.dart';
import 'ui.dart';

/// [day] moved [months] ahead, or to the last day of a shorter month.
DateTime monthsAhead(DateTime day, int months) {
  final last = DateTime(day.year, day.month + months + 1, 0);
  return day.day > last.day ? last : DateTime(day.year, day.month + months, day.day);
}

/// Shown once a visit is saved (D111): the next appointment in two taps, and what the patient may leave with. The visit
/// is already saved, so closing it loses nothing. [session] is the treatment as it was before this visit.
Future<void> openAfterVisit(BuildContext context, ClinicStore store, Patient patient,
    {PlanItem? session, LedgerEntry? payment}) {
  final sheet = AfterVisitSheet(store: store, patient: patient, session: session, payment: payment);
  if (windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact) {
    return showDialog<void>(context: context, builder: (_) => Dialog(clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: sheet)));
  }
  return showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true,
      useSafeArea: true, builder: (_) => sheet);
}

class AfterVisitSheet extends StatefulWidget {
  const AfterVisitSheet({super.key, required this.store, required this.patient, this.session, this.payment});

  final ClinicStore store;
  final Patient patient;
  final PlanItem? session;
  final LedgerEntry? payment;

  @override
  State<AfterVisitSheet> createState() => _AfterVisitSheetState();
}

class _AfterVisitSheetState extends State<AfterVisitSheet> {
  late final DateTime now = clinicNow(widget.store);
  late final DateTime today = DateUtils.dateOnly(now);

  /// Patients tend to come back at the hour they came: now, on the half hour, inside usual working hours.
  late TimeOfDay time = now.hour >= 8 && now.hour < 21
      ? TimeOfDay(hour: now.hour, minute: now.minute < 30 ? 0 : 30) : firstTime(today.add(const Duration(days: 1)), now);
  late final reason = TextEditingController(text: _more ? widget.session!.description : AppointmentReason.followUp.label);

  DateTime? day;

  /// The patient's next appointment that is already booked.
  Arrival? booked;
  bool another = false;

  /// How many appointments the chosen day has; null while it is not known.
  int? onDay;
  bool saving = false;
  bool uncertain = false;
  String? error;

  bool get _more => widget.session != null && widget.session!.visitsDone + 1 < widget.session!.plannedVisits;
  bool get _books => widget.store.can('APPOINTMENTS_WRITE');

  @override
  void initState() {
    super.initState();
    if (_books && widget.store.can('APPOINTMENTS_READ')) unawaited(loadBooked());
  }

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> loadBooked() async {
    try {
      final upcoming = await widget.store.patientAppointments(widget.patient.id, upcoming: true);
      final next = upcoming.where((arrival) => arrival.status == ArrivalStatus.booked
          && !DateUtils.isSameDay(arrival.at, today)).firstOrNull;
      // A day chosen meanwhile stays on the screen.
      if (mounted) setState(() { booked = next; another = day != null; });
    } on Exception {
      // Booking works without knowing.
    }
  }

  Future<void> choose(DateTime value) async {
    setState(() { day = value; onDay = null; error = null; });
    if (!widget.store.can('APPOINTMENTS_READ')) return;
    try {
      final arrivals = await widget.store.today(value);
      if (mounted && day == value) {
        setState(() => onDay = arrivals.where((arrival) => arrival.status == ArrivalStatus.booked).length);
      }
    } on Exception {
      // The count is a help only.
    }
  }

  Future<void> book() async {
    final day = this.day;
    if (saving || day == null) return;
    final store = widget.store;
    final strings = context.strings;
    final messenger = Notices.of(context);
    final when = '${fullDate(day)} · ${clockText(context, time)}';
    final DateTime at;
    try {
      at = store is ApiClinicStore ? store.arrival(day, time.hour, time.minute)
          : DateTime(day.year, day.month, day.day, time.hour, time.minute);
    } on ApiFailure catch (failure) {
      setState(() => error = failure.message);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() { saving = true; error = null; });
    try {
      await store.book(at, patient: widget.patient, reason: reason.text);
      if (store is ApiClinicStore) store.bookingAccepted();
      clinicDataRevision.value++;
      messenger.showSnackBar(SnackBar(content: Text(strings.nextVisitBooked(when))));
      if (mounted) Navigator.pop(context);
    } on Exception catch (failure) {
      if (!mounted) return;
      setState(() {
        saving = false;
        // The same appointment is sent again with the same key, so it cannot be booked twice.
        uncertain = failure is ApiFailure && failure.uncertain;
        error = failure is ApiFailure ? failure.message : strings.bookingFailed;
      });
    }
  }

  List<Widget> booking() {
    final g = context.glass;
    final strings = context.strings;
    final booked = this.booked;
    final heading = Padding(padding: const EdgeInsets.only(top: 18, bottom: 10), child: Semantics(header: true,
        child: Text(strings.nextVisitTitle, style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700))));
    if (booked != null && !another) {
      return [
        heading,
        Notice(strings.nextVisitAlready([fullDate(booked.at), displayTime(context, booked.at),
          if (booked.reason != null) booked.reason!].join(' · '))),
        Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(
            onPressed: () => setState(() => another = true),
            icon: const Icon(Icons.add_rounded, size: 20), label: Text(strings.nextVisitAnother))),
        const SizedBox(height: 4),
        PillButton(strings.nextVisitDone, filled: true, icon: Icons.check_rounded, onTap: () => Navigator.maybePop(context)),
      ];
    }
    final day = this.day;
    final onDay = this.onDay;
    final soon = [
      (strings.nextVisitWeek, DateTime(today.year, today.month, today.day + 7)),
      (strings.nextVisitMonth, monthsAhead(today, 1)),
    ];
    return [
      const SizedBox(height: 18),
      // The same fields as booking from the diary; only the days offered differ.
      DayField(label: strings.nextVisitTitle, day: day, today: today, enabled: !saving && !uncertain, onChanged: choose,
        choices: soon,
        // The weekday is seen before booking, so a day the clinic is closed is noticed. A date from the calendar is
        // already on its button.
        below: day == null ? null : Padding(padding: const EdgeInsetsDirectional.only(top: 8, start: 4), child: Text(
            [if (soon.any((choice) => choice.$2 == day)) fullDate(day), if (onDay != null) strings.nextVisitDayCount(onDay)]
                .join(' · '),
            style: TextStyle(color: g.ink2, fontSize: 14.5)))),
      // Nothing more to fill until a day is chosen.
      if (day != null) ...[
        const SizedBox(height: 16),
        FieldBlock(label: strings.arrivalTime, child: TimeWheel(value: time, enabled: !saving && !uncertain,
            onChanged: (picked) => setState(() { time = picked; error = null; }))),
        const SizedBox(height: 16),
        FieldBlock(label: strings.visitReason, child: TextField(key: const ValueKey('next-visit-reason'), controller: reason,
            enabled: !saving && !uncertain, maxLength: 80, decoration: const InputDecoration(counterText: ''))),
      ],
      if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(error!, error: true)),
      const SizedBox(height: 14),
      PillButton(saving ? strings.saving : uncertain ? strings.retrySameBooking
          : day == null ? strings.nextVisitChoose : strings.bookAppointment, filled: true,
          icon: saving ? null : Icons.event_available_rounded, onTap: saving || day == null ? null : book),
      TextButton(onPressed: saving ? null : () => Navigator.maybePop(context), child: Text(strings.nextVisitNone)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final store = widget.store;
    final payment = widget.payment;
    final session = widget.session;
    final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
    final below = [
      widget.patient.name,
      if (payment != null) strings.afterVisitPaid(formatMoney(payment.amount, payment.currency)),
      if (session != null) strings.afterVisitSession(session.description, session.visitsDone + 1,
          session.plannedVisits > session.visitsDone ? session.plannedVisits : session.visitsDone + 1),
    ].join(' · ');
    final actions = [
      if (payment != null) PillButton(strings.sendReceipt, icon: Icons.receipt_long_rounded, height: 48,
          onTap: () => openSendSheet(context, store, widget.patient, loadReceipt(store, widget.patient, payment))),
      if (store.can('PRESCRIPTIONS_WRITE')) PillButton(strings.afterVisitPrescribe, icon: Icons.medication_rounded, height: 48,
          onTap: () => openPrescriptionForm(context, store, widget.patient)),
    ];
    return SafeArea(top: false, child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, wide ? 20 : 0, 20, 12 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const IconBubble(Icons.check_rounded, tone: GlassTone.ok, size: 44),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, liveRegion: true, child: Text(strings.visitSaved,
                style: TextStyle(color: g.ink, fontSize: 20, fontWeight: FontWeight.w700))),
            Text(below, style: TextStyle(color: g.ink2, fontSize: 14.5, height: 1.4)),
          ])),
        ]),
        if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Row(children: [
          for (final (index, action) in actions.indexed) ...[
            if (index > 0) const SizedBox(width: 10),
            Expanded(child: action),
          ],
        ])),
        if (_books) ...booking() else ...[
          const SizedBox(height: 14),
          PillButton(strings.nextVisitDone, filled: true, icon: Icons.check_rounded, onTap: () => Navigator.maybePop(context)),
        ],
      ]),
    ));
  }
}
