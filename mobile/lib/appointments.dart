import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_models.dart';
import 'assistant/draft_fields.dart';
import 'clinic.dart';
import 'codes.dart';
import 'floating.dart';
import 'kit.dart';
import 'l10n/app_strings.dart';
import 'main.dart' show clinicDataRevision, clinicNow;
import 'pickers.dart';
import 'theme.dart';
import 'ui.dart';
import 'notices.dart';

/// The arrival's clinic-local day is today or earlier, so it can be marked arrived or missed (D27).
bool arrivalDayHasCome(DateTime at, DateTime today) => !DateUtils.dateOnly(at).isAfter(DateUtils.dateOnly(today));

/// What the doctor can do with an arrival, from its card button or its menu.
enum ArrivalAction {
  arrived(Icons.how_to_reg_rounded),
  lateArrival(Icons.how_to_reg_rounded),
  noShow(Icons.person_off_rounded),
  reschedule(Icons.schedule_rounded),
  cancel(Icons.event_busy_rounded),
  restore(Icons.undo_rounded);

  const ArrivalAction(this.icon);
  final IconData icon;

  String get label => switch (this) {
    arrived => appStrings.apptActionArrived,
    lateArrival => appStrings.apptActionLateArrival,
    noShow => appStrings.apptActionNoShow,
    reschedule => appStrings.apptActionReschedule,
    cancel => appStrings.apptActionCancel,
    restore => appStrings.apptActionRestore,
  };
}

/// The menu actions for [arrival], following the server's rules. The day list shows «وصل» as a
/// button, so [withArrived] adds it to the menu only where there is no button.
List<ArrivalAction> arrivalActions(Arrival arrival, {required bool dayHasCome, bool withArrived = false}) =>
    switch (arrival.status) {
      ArrivalStatus.booked => [
        if (withArrived && dayHasCome) ArrivalAction.arrived,
        ArrivalAction.reschedule,
        if (dayHasCome) ArrivalAction.noShow,
        ArrivalAction.cancel,
      ],
      ArrivalStatus.noShow => [ArrivalAction.lateArrival, ArrivalAction.restore],
      ArrivalStatus.arrived || ArrivalStatus.cancelled => [ArrivalAction.restore],
    };

/// The arrival time in a pill: the time, with morning or evening under it so the name keeps its width.
class TimePill extends StatelessWidget {
  const TimePill(this.at, {super.key, this.muted = false});
  final DateTime at;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final time = TimeOfDay.fromDateTime(at);
    final color = muted ? g.ink2 : g.brandStrong;
    return Semantics(label: clockText(context, time), excludeSemantics: true, child: Container(
      constraints: const BoxConstraints(minWidth: 64),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: muted ? g.glassSunken : g.brandSoft, borderRadius: BorderRadius.circular(18)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(clockDigits(time), textDirection: TextDirection.ltr, style: TextStyle(color: color, height: 1.25,
            fontWeight: FontWeight.w700, fontSize: 17, fontFeatures: const [FontFeature.tabularFigures()])),
        Text(dayPart(context, time), style: TextStyle(color: color, height: 1.25, fontSize: 12,
            fontWeight: FontWeight.w500)),
      ]),
    ));
  }
}

/// The arrival's status as an icon and a word, never color alone.
class ArrivalStatusTag extends StatelessWidget {
  const ArrivalStatusTag(this.status, {super.key, this.visitRecorded = false});
  final ArrivalStatus status;
  final bool visitRecorded;

  @override
  Widget build(BuildContext context) => switch (status) {
    ArrivalStatus.booked => Tag(status.label, icon: Icons.schedule_rounded, tone: GlassTone.brand),
    ArrivalStatus.arrived => visitRecorded
        ? Tag(context.strings.apptVisitDone, icon: Icons.task_alt_rounded, tone: GlassTone.ok)
        : Tag(status.label, icon: Icons.how_to_reg_rounded, tone: GlassTone.ok),
    ArrivalStatus.noShow => Tag(status.label, icon: Icons.person_off_rounded, tone: GlassTone.warn),
    ArrivalStatus.cancelled => Tag(status.label, icon: Icons.event_busy_rounded),
  };
}

class ReasonTag extends StatelessWidget {
  const ReasonTag(this.reason, {super.key});
  final String reason;

  @override
  Widget build(BuildContext context) => Tag(reason, icon: Icons.medical_services_rounded);
}

class ArrivalMenu extends StatelessWidget {
  const ArrivalMenu({super.key, required this.actions, required this.onSelected});
  final List<ArrivalAction> actions;
  final ValueChanged<ArrivalAction> onSelected;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return PopupMenuButton<ArrivalAction>(
      tooltip: context.strings.apptActionsTooltip,
      // A soft round button on the floating card.
      style: IconButton.styleFrom(backgroundColor: g.background, minimumSize: const Size(44, 44)),
      icon: Icon(Icons.more_horiz_rounded, color: g.ink2),
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final action in actions) PopupMenuItem(value: action, child: Row(children: [
          Icon(action.icon, size: 20, color: action == ArrivalAction.cancel ? g.danger : g.ink2),
          const SizedBox(width: 12),
          Flexible(child: Text(action.label,
              style: TextStyle(color: action == ArrivalAction.cancel ? g.danger : g.ink))),
        ])),
      ],
    );
  }
}

/// Runs [action]: a status change, or the cancel and reschedule windows. Lists refresh through
/// clinicDataRevision.
Future<void> runArrivalAction(BuildContext context, ClinicStore store, Arrival arrival, ArrivalAction action) async {
  switch (action) {
    case ArrivalAction.arrived || ArrivalAction.lateArrival:
      await changeArrivalStatus(context, store, arrival, ArrivalStatus.arrived);
    case ArrivalAction.noShow:
      await changeArrivalStatus(context, store, arrival, ArrivalStatus.noShow);
    case ArrivalAction.restore:
      await changeArrivalStatus(context, store, arrival, ArrivalStatus.booked);
    case ArrivalAction.reschedule:
      await showReschedule(context, store, arrival);
    case ArrivalAction.cancel:
      final choice = await showDialog<_CancelChoice>(context: context,
          builder: (_) => _CancelDialog(arrival: arrival));
      if (!context.mounted) return;
      switch (choice) {
        case _Cancel(:final reason):
          await changeArrivalStatus(context, store, arrival, ArrivalStatus.cancelled, statusNote: reason);
        case _RescheduleInstead():
          await showReschedule(context, store, arrival);
        case null:
          break;
      }
  }
}

/// Saves a status change. When the arrival was BOOKED, «تراجع» stays for six seconds, because
/// the large «وصل» button is easy to press by mistake (D27).
Future<Arrival?> changeArrivalStatus(BuildContext context, ClinicStore store, Arrival arrival, ArrivalStatus status,
    {String? statusNote}) async {
  final messenger = Notices.of(context);
  final strings = context.strings;
  final name = arrival.patient.name;
  try {
    final changed = await store.changeStatus(arrival, status, statusNote: statusNote);
    clinicDataRevision.value++;
    messenger
      ..showSnackBar(SnackBar(
        content: Text(switch (status) {
          ArrivalStatus.arrived => strings.apptArrivedNotice(name),
          ArrivalStatus.noShow => strings.apptNoShowNotice(name),
          ArrivalStatus.cancelled => strings.apptCancelledNotice(name),
          ArrivalStatus.booked => strings.apptRebookedNotice(name),
        }),
        duration: noticeActionTime,
        // A snack bar with an action stays by default.
        persist: false,
        action: arrival.status == ArrivalStatus.booked
            ? SnackBarAction(label: strings.apptUndo, onPressed: () => unawaited(_undo(messenger, store, changed)))
            : null,
      ));
    return changed;
  } on Exception catch (failure) {
    // Show the current state, which someone may have changed meanwhile.
    clinicDataRevision.value++;
    messenger
      ..showSnackBar(SnackBar(content: Text(failure is ApiFailure ? failure.message
          : strings.apptStatusChangeFailed)));
    return null;
  }
}

Future<void> _undo(Notices messenger, ClinicStore store, Arrival changed) async {
  try {
    await store.changeStatus(changed, ArrivalStatus.booked);
    messenger.showSnackBar(SnackBar(content: Text(appStrings.apptUndone)));
  } on Exception catch (failure) {
    messenger.showSnackBar(SnackBar(content: Text(failure is ApiFailure ? failure.message
        : appStrings.apptUndoFailed)));
  }
  clinicDataRevision.value++;
}

/// The corners of the windows here, in line with the floating cards and sheets.
const _windowShape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(32)));

/// A window's two buttons as pills: going back, then the main one, twice as wide.
Widget _pills(Widget back, Widget main) => Row(children: [
  Expanded(child: back),
  const SizedBox(width: 10),
  Expanded(flex: 2, child: main),
]);

sealed class _CancelChoice {
  const _CancelChoice();
}

final class _Cancel extends _CancelChoice {
  const _Cancel(this.reason);
  final String? reason;
}

final class _RescheduleInstead extends _CancelChoice {
  const _RescheduleInstead();
}

/// Asks before cancelling, takes an optional reason, and offers to change the time instead.
class _CancelDialog extends StatefulWidget {
  const _CancelDialog({required this.arrival});
  final Arrival arrival;

  @override
  State<_CancelDialog> createState() => _CancelDialogState();
}

class _CancelDialogState extends State<_CancelDialog> {
  final reason = TextEditingController();

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final at = widget.arrival.at;
    return AlertDialog(
      shape: _windowShape,
      title: Text(context.strings.apptCancelTitle(widget.arrival.patient.name)),
      content: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${fullDate(at)} · ${displayTime(context, at)}', style: TextStyle(color: g.ink2)),
          const SizedBox(height: 16),
          TextField(controller: reason, maxLength: 120,
              decoration: InputDecoration(labelText: context.strings.apptCancelReasonOptional)),
          Text(context.strings.apptCancelRescheduleHint,
              style: TextStyle(color: g.ink2, fontSize: 13)),
          Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(
            icon: const Icon(Icons.schedule_rounded),
            label: Text(context.strings.apptRescheduleInstead),
            onPressed: () => Navigator.pop(context, const _RescheduleInstead()),
          )),
        ],
      )),
      actions: [_pills(
        PillButton(context.strings.back, height: 50, onTap: () => Navigator.pop(context)),
        PillButton(context.strings.apptActionCancel, filled: true, fill: g.danger, height: 50,
            onTap: () => Navigator.pop(context, _Cancel(reason.text.trim().isEmpty ? null : reason.text.trim()))),
      )],
    );
  }
}

/// Opens the window that moves a BOOKED arrival. A [draft] from the assistant prefills it; the
/// doctor still saves. Returns the moved arrival.
Future<Arrival?> showReschedule(BuildContext context, ClinicStore store, Arrival arrival,
    {AssistantDraft? draft}) async {
  final moved = await showDialog<Arrival>(context: context, barrierDismissible: false,
      builder: (_) => RescheduleDialog(store: store, arrival: arrival, draft: draft));
  if (moved == null) return null;
  // Before the mounted check: the menu that opened this window may be gone, and the lists must still reload.
  clinicDataRevision.value++;
  if (!context.mounted) return moved;
  Notices.of(context)
    ..showSnackBar(SnackBar(content: Text(
        context.strings.apptMovedNotice(arrival.patient.name, fullDate(moved.at), displayTime(context, moved.at)))));
  return moved;
}

class RescheduleDialog extends StatefulWidget {
  const RescheduleDialog({super.key, required this.store, required this.arrival, this.draft});

  final ClinicStore store;
  final Arrival arrival;
  final AssistantDraft? draft;

  @override
  State<RescheduleDialog> createState() => _RescheduleDialogState();
}

class _RescheduleDialogState extends State<RescheduleDialog> {
  final suggestions = SuggestedFields();
  late DateTime day = DateUtils.dateOnly(widget.arrival.at);
  late TimeOfDay time = TimeOfDay.fromDateTime(widget.arrival.at);

  /// The assistant heard a day but no time, so the current time stays.
  bool timeKept = false;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    if (draft == null) return;
    final date = draft.date;
    if (date != null) {
      day = DateUtils.dateOnly(date);
      suggestions.filled(AssistantField.date, isoDate(date));
    }
    final said = draft.time;
    if (said != null) {
      time = TimeOfDay(hour: said.hour, minute: said.minute);
      suggestions.filled(AssistantField.time, '${said.hour}:${said.minute}',
          assumed: draft.assumed.contains(AssistantField.time));
    } else {
      timeKept = true;
    }
  }

  bool get changed => !DateUtils.isSameDay(day, widget.arrival.at) || time != TimeOfDay.fromDateTime(widget.arrival.at);

  Future<void> save() async {
    final store = widget.store;
    final DateTime at;
    try {
      at = store is ApiClinicStore ? store.arrival(day, time.hour, time.minute)
          : DateTime(day.year, day.month, day.day, time.hour, time.minute);
    } on ApiFailure catch (failure) {
      setState(() => error = failure.message);
      return;
    }
    setState(() { saving = true; error = null; });
    try {
      final moved = await store.reschedule(widget.arrival, at);
      if (mounted) Navigator.pop(context, moved);
    } on Exception catch (failure) {
      if (mounted) {
        setState(() {
          saving = false;
          error = failure is ApiFailure ? failure.message : appStrings.apptRescheduleFailed;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final current = widget.arrival.at;
    final strings = context.strings;
    return AlertDialog(
      shape: _windowShape,
      title: Text(strings.apptRescheduleTitle),
      insetPadding: const EdgeInsets.all(16),
      content: SizedBox(width: 400, child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.arrival.patient.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          Text(strings.apptCurrentTime(fullDate(current), displayTime(context, current)),
              style: TextStyle(color: g.ink2, fontSize: 13)),
          const SizedBox(height: 16),
          DayField(label: strings.day, day: day, today: clinicNow(widget.store), enabled: !saving,
            onChanged: (picked) => setState(() {
              day = picked;
              suggestions.edited(AssistantField.date);
              error = null;
            }),
          ),
          if (suggestions.hint(AssistantField.date) case final hint?) SuggestionHint(hint),
          const SizedBox(height: 16),
          FieldBlock(label: strings.arrivalTime, child: TimeWheel(value: time, enabled: !saving,
            onChanged: (picked) => setState(() {
              time = picked;
              timeKept = false;
              suggestions.edited(AssistantField.time);
              error = null;
            }),
          )),
          if (timeKept) SuggestionHint(strings.apptTimeKeptHint)
          else if (suggestions.hint(AssistantField.time) case final hint?) SuggestionHint(hint),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(error!, error: true)),
        ],
      ))),
      actions: [_pills(
        PillButton(strings.back, height: 50, onTap: saving ? null : () => Navigator.pop(context)),
        PillButton(saving ? strings.saving : strings.apptSaveNewTime, filled: true, height: 50,
            onTap: saving || !changed ? null : save),
      )],
    );
  }
}

typedef _StatusPick = ({Arrival arrival, ArrivalStatus status, String? note});

/// APPOINTMENT_STATUS: shows the change the assistant prepared, over the current screen.
/// Nothing is saved until the doctor presses its button (D30). [onClosed] runs when the window
/// closes, so the assistant's note about it can go.
Future<void> openStatusDraft(BuildContext context, ClinicStore store, AssistantDraft draft,
    {VoidCallback? onClosed}) async {
  final today = clinicNow(store);
  final own = [
    for (final arrival in await store.today(draft.date ?? today))
      if (arrival.patient.id == draft.patientId) arrival,
  ];
  if (own.isEmpty) throw ApiFailure('NOT_FOUND', appStrings.apptNoneForDay);
  if (!context.mounted) return;
  unawaited(() async {
    final pick = await showModalBottomSheet<_StatusPick>(context: context, showDragHandle: true,
        isScrollControlled: true, backgroundColor: context.glass.background,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
        builder: (_) => _StatusSheet(arrivals: own, today: today,
            proposed: ArrivalStatus.parse(draft.fields[AssistantField.status])));
    onClosed?.call();
    if (pick == null || !context.mounted) return;
    await changeArrivalStatus(context, store, pick.arrival, pick.status, statusNote: pick.note);
  }());
}

/// APPOINTMENT_RESCHEDULE: the reschedule window for the arrival the draft names, or for the
/// patient's next booked one after a patient choice. The doctor saves (D30).
Future<void> openRescheduleDraft(BuildContext context, ClinicStore store, AssistantDraft draft,
    {VoidCallback? onClosed}) async {
  final id = draft.appointmentId;
  final patientId = draft.patientId;
  Arrival? arrival;
  if (id != null) {
    arrival = await store.getAppointment(id);
  } else if (patientId != null) {
    for (final item in await store.patientAppointments(patientId, upcoming: true)) {
      if (item.status == ArrivalStatus.booked) {
        arrival = item;
        break;
      }
    }
  }
  if (arrival == null || arrival.status != ArrivalStatus.booked) {
    throw ApiFailure('NOT_FOUND', appStrings.apptNoBookedToReschedule);
  }
  if (!context.mounted) return;
  final found = arrival;
  unawaited(showReschedule(context, store, found, draft: draft).whenComplete(() => onClosed?.call()));
}

class _StatusSheet extends StatefulWidget {
  const _StatusSheet({required this.arrivals, required this.today, this.proposed});

  final List<Arrival> arrivals;
  final DateTime today;

  /// Null when the request did not say which status; then each allowed one is offered.
  final ArrivalStatus? proposed;

  @override
  State<_StatusSheet> createState() => _StatusSheetState();
}

class _StatusSheetState extends State<_StatusSheet> {
  final reason = TextEditingController();

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  List<ArrivalStatus> get options => widget.proposed == null
      ? const [ArrivalStatus.arrived, ArrivalStatus.noShow, ArrivalStatus.cancelled]
      : [widget.proposed!];

  List<ArrivalStatus> allowed(Arrival arrival) => [
    for (final status in options)
      if (arrival.status.canBecome(status, dayHasCome: arrivalDayHasCome(arrival.at, widget.today))) status,
  ];

  String why(Arrival arrival) {
    final status = options.first;
    if (options.length == 1 && arrival.status == status) return context.strings.apptAlreadyStatus(status.label);
    if (!arrivalDayHasCome(arrival.at, widget.today) && arrival.status == ArrivalStatus.booked) {
      return context.strings.apptDayNotCome;
    }
    return context.strings.apptChangeNotAllowed(arrival.status.label);
  }

  void pick(Arrival arrival, ArrivalStatus status) {
    final note = reason.text.trim();
    Navigator.pop<_StatusPick>(context, (arrival: arrival, status: status,
        note: status == ArrivalStatus.cancelled && note.isNotEmpty ? note : null));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final cancelling = widget.arrivals.any((arrival) => allowed(arrival).contains(ArrivalStatus.cancelled));
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.strings.apptStatusSheetTitle, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(context.strings.apptStatusSheetHint,
              style: TextStyle(color: g.ink2, fontSize: 13)),
          for (final arrival in widget.arrivals) ...[
            const SizedBox(height: 16),
            Row(children: [
              TimePill(arrival.at),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(arrival.patient.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text(fullDate(arrival.at), style: TextStyle(color: g.ink2, fontSize: 13)),
              ])),
              ArrivalStatusTag(arrival.status, visitRecorded: arrival.visitRecorded),
            ]),
            if (allowed(arrival) case final choices when choices.isNotEmpty)
              for (final (index, status) in choices.indexed) Padding(
                padding: const EdgeInsets.only(top: 8),
                child: index == 0
                    ? PillButton(context.strings.apptConfirmAction(_verb(status)), filled: true, height: 50, onTap: () => pick(arrival, status))
                    : PillButton(_verb(status), height: 50, onTap: () => pick(arrival, status)),
              )
            else Padding(padding: const EdgeInsets.only(top: 8), child: Notice(why(arrival))),
          ],
          if (cancelling) ...[
            const SizedBox(height: 12),
            TextField(controller: reason, maxLength: 120,
                decoration: InputDecoration(labelText: context.strings.apptCancelReasonOptional)),
          ],
          const SizedBox(height: 12),
          PillButton(context.strings.close, height: 50, onTap: () => Navigator.pop(context)),
        ],
      )),
    );
  }
}

String _verb(ArrivalStatus status) => switch (status) {
  ArrivalStatus.arrived => appStrings.apptActionArrived,
  ArrivalStatus.noShow => appStrings.apptActionNoShow,
  ArrivalStatus.cancelled => appStrings.apptActionCancel,
  ArrivalStatus.booked => appStrings.apptActionRestore,
};

/// The record's appointments: upcoming soonest first, then the latest past ones.
class PatientAppointments extends StatefulWidget {
  const PatientAppointments({super.key, required this.appointments, required this.store, required this.today,
    required this.onRetry});

  final Future<(List<Arrival>, List<Arrival>)> appointments;
  final ClinicStore store;
  final DateTime today;
  final VoidCallback onRetry;

  @override
  State<PatientAppointments> createState() => _PatientAppointmentsState();
}

class _PatientAppointmentsState extends State<PatientAppointments> {
  static const _pastShown = 3;
  bool allPast = false;

  Widget row(Arrival arrival) {
    final g = context.glass;
    final actions = arrivalActions(arrival, dayHasCome: arrivalDayHasCome(arrival.at, widget.today),
        withArrived: true);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Container(width: 40, height: 40,
          decoration: BoxDecoration(color: IconTint.sky.color.withValues(alpha: g.isDark ? 0.22 : 0.14),
              shape: BoxShape.circle),
          child: Icon(Icons.event_rounded, color: IconTint.sky.color, size: 20)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(fullDate(arrival.at), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(displayTime(context, arrival.at), style: TextStyle(color: g.ink2, fontSize: 13)),
            if (arrival.reason != null) ReasonTag(arrival.reason!),
            if (arrival.status != ArrivalStatus.booked) ArrivalStatusTag(arrival.status),
          ]),
          if (arrival.note != null) Text(arrival.note!, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: g.ink2, fontSize: 13)),
        ])),
        ArrivalMenu(actions: actions,
            onSelected: (action) => runArrivalAction(context, widget.store, arrival, action)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: floating(context.glass),
    // With the 2 px border of the floating look, the same insets as the surface it replaced.
    padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 6, 10),
    child: FutureBuilder<(List<Arrival>, List<Arrival>)>(future: widget.appointments, builder: (context, snapshot) {
      final strings = context.strings;
      final title = Text(strings.tabAppointments, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800));
      if (snapshot.connectionState != ConnectionState.done) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          title,
          const Padding(padding: EdgeInsets.all(12), child: Center(child: SizedBox(width: 24, height: 24,
              child: CircularProgressIndicator(strokeWidth: 2)))),
        ]);
      }
      if (snapshot.hasError) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          title,
          const SizedBox(height: 8),
          Text(strings.loadFailed),
          TextButton(onPressed: widget.onRetry, child: Text(strings.retry)),
        ]);
      }
      // A cancelled appointment is not one the patient is coming to, so it is listed with the earlier ones.
      final (ahead, earlier) = snapshot.data!;
      final upcoming = [for (final arrival in ahead) if (arrival.status != ArrivalStatus.cancelled) arrival];
      final past = [for (final arrival in ahead.reversed) if (arrival.status == ArrivalStatus.cancelled) arrival,
          ...earlier];
      final shownPast = allPast ? past : past.take(_pastShown).toList();
      final g = context.glass;
      final label = TextStyle(color: g.ink2, fontSize: 13, fontWeight: FontWeight.w700);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        title,
        if (upcoming.isEmpty && past.isEmpty) Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(strings.apptNoneYet, style: TextStyle(color: g.ink2)),
        ),
        if (upcoming.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(strings.apptUpcoming, style: label)),
          for (final arrival in upcoming) row(arrival),
        ],
        if (past.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(strings.apptPast, style: label)),
          for (final arrival in shownPast) row(arrival),
          if (shownPast.length < past.length) Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(onPressed: () => setState(() => allPast = true),
                child: Text(strings.apptShowAllPast(past.length))),
          ),
        ],
      ]);
    }),
  );
}
