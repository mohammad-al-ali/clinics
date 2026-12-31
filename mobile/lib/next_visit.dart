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

  Future<void> otherDay() async {
    final picked = await askForDay(context, initial: day ?? today.add(const Duration(days: 1)), today: today, first: today);
    if (picked != null && mounted) await choose(DateUtils.dateOnly(picked));
  }

  Future<void> otherTime() async {
    final picked = await askForTime(context, initial: time);
    if (picked != null && mounted) setState(() { time = picked; error = null; });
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

  Widget dayChoice(String label, DateTime value) {
    final g = context.glass;
    final selected = day == value;
    return Pressable(radius: 18, selected: selected, onTap: saving || uncertain ? null : () => choose(value), child: Container(
      constraints: const BoxConstraints(minHeight: 60), alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: floating(g, radius: 18, selected: selected, color: selected ? g.brandSoft : null),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(label, textAlign: TextAlign.center, style: TextStyle(color: selected ? g.brandStrong : g.ink, fontSize: 15.5,
            fontWeight: FontWeight.w700, height: 1.3)),
        // The weekday first: a day the clinic is closed is seen before it is chosen.
        Text(fullDate(value).replaceFirst('/${value.year}', ''), textAlign: TextAlign.center,
            style: TextStyle(color: selected ? g.brandStrong : g.ink2, fontSize: 13, height: 1.3)),
      ]),
    ));
  }

  Widget line(IconData icon, String text, VoidCallback onTap, String label) {
    final g = context.glass;
    return Semantics(button: true, label: label, child: Pressable(radius: 24, onTap: saving || uncertain ? null : onTap,
      child: Container(height: 48, padding: const EdgeInsets.symmetric(horizontal: 12), decoration: floating(g, radius: 24),
        child: Row(children: [
          Icon(icon, size: 19, color: g.brandStrong),
          const SizedBox(width: 8),
          Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: g.ink, fontSize: 14.5, fontWeight: FontWeight.w700))),
        ]),
      )));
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
    DateTime after(int days) => DateTime(today.year, today.month, today.day + days);
    final offered = [
      (strings.nextVisitDays, after(3)),
      (strings.nextVisitWeek, after(7)),
      (strings.nextVisitTwoWeeks, after(14)),
      (strings.nextVisitMonth, monthsAhead(today, 1)),
      (strings.nextVisitHalfYear, monthsAhead(today, 6)),
    ];
    final day = this.day;
    final own = day != null && !offered.any((choice) => choice.$2 == day);
    final onDay = this.onDay;
    final choices = [
      for (final (label, value) in offered) dayChoice(label, value),
      Pressable(radius: 18, selected: own, onTap: saving || uncertain ? null : otherDay, child: Container(
        constraints: const BoxConstraints(minHeight: 60), alignment: Alignment.center, padding: const EdgeInsets.all(6),
        decoration: floating(g, radius: 18, selected: own, color: own ? g.brandSoft : null),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.calendar_month_rounded, size: 22, color: g.brandStrong),
          Text(strings.nextVisitOtherDay, style: TextStyle(color: own ? g.brandStrong : g.ink, fontSize: 14,
              fontWeight: FontWeight.w700, height: 1.3)),
        ]),
      )),
    ];
    return [
      heading,
      for (var row = 0; row < choices.length; row += 3) Padding(padding: const EdgeInsets.only(bottom: 8),
        child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = row; i < row + 3; i++) ...[
            if (i > row) const SizedBox(width: 8),
            Expanded(child: choices[i]),
          ],
        ]))),
      // Nothing more to fill until a day is chosen.
      if (day != null) ...[
        const SizedBox(height: 4),
        Row(children: [
          Expanded(flex: 3, child: line(Icons.event_rounded, fullDate(day), otherDay, strings.nextVisitOtherDay)),
          const SizedBox(width: 8),
          Expanded(flex: 2, child: line(Icons.schedule_rounded, clockText(context, time), otherTime, strings.arrivalTime)),
        ]),
        if (onDay != null) Padding(padding: const EdgeInsetsDirectional.only(top: 8, start: 4), child: Text(
            strings.nextVisitDayCount(onDay), style: TextStyle(color: g.ink2, fontSize: 14))),
        const SizedBox(height: 12),
        TextField(key: const ValueKey('next-visit-reason'), controller: reason, enabled: !saving && !uncertain, maxLength: 80,
            decoration: InputDecoration(labelText: strings.visitReason, counterText: '')),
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
