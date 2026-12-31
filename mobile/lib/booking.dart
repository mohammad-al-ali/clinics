import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'assistant/draft_fields.dart';
import 'beta.dart';
import 'clinic.dart';
import 'clinic_lists.dart';
import 'codes.dart';
import 'floating.dart';
import 'kit.dart';
import 'l10n/app_strings.dart';
import 'main.dart' show clinicDataRevision, clinicNow;
import 'patients/medical.dart';
import 'pickers.dart';
import 'theme.dart';
import 'ui.dart';
import 'notices.dart';

/// Opens the booking form: a dialog over the list on wide windows, a page on phones.
Future<Arrival?> openBooking(BuildContext context, ClinicStore store, DateTime day,
    {AssistantDraft? draft, Patient? patient}) async {
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  final page = BookingPage(store: store, day: day, inDialog: wide, draft: draft, initialPatient: patient);
  final saved = wide
      ? await showDialog<Arrival>(context: context, barrierDismissible: false,
          builder: (_) => Dialog(
            clipBehavior: Clip.antiAlias,
            insetPadding: const EdgeInsets.all(24),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560, maxHeight: 860), child: page),
          ))
      : await open<Arrival>(context, page);
  if (saved == null || !context.mounted) return saved;
  if (store is ApiClinicStore) store.bookingAccepted();
  clinicDataRevision.value++;
  Notices.of(context).showSnackBar(SnackBar(content: Text(context.strings.appointmentBooked)));
  return saved;
}

String _clock(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

/// Where the wheel starts: the next half hour when booking for today, so it is never a time that has
/// passed, otherwise ten in the morning.
TimeOfDay firstTime(DateTime day, DateTime now) {
  final next = (now.hour * 60 + now.minute + 29) ~/ 30 * 30;
  return DateUtils.isSameDay(day, now) && next >= 6 * 60 && next < 24 * 60
      ? TimeOfDay(hour: next ~/ 60, minute: next % 60) : const TimeOfDay(hour: 10, minute: 0);
}

/// A booking on one screen (D69): one field finds a patient or names a new one, then the day, the time
/// on a wheel, and the reason. The line above the button repeats what will be saved.
class BookingPage extends StatefulWidget {
  const BookingPage({super.key, required this.store, required this.day, this.inDialog = false, this.draft,
    this.initialPatient});

  final ClinicStore store;
  final DateTime day;
  final bool inDialog;

  /// Prefilled by the assistant; the doctor still reviews and saves.
  final AssistantDraft? draft;
  final Patient? initialPatient;

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final reason = TextEditingController();
  final note = TextEditingController();
  final suggestions = SuggestedFields();

  late final DateTime now = clinicNow(widget.store);

  /// A past day on the list behind is not a day to book on, so the form starts from today (D74).
  late DateTime day = DateUtils.dateOnly(widget.day.isBefore(DateUtils.dateOnly(now)) ? now : widget.day);
  late TimeOfDay time = firstTime(day, now);
  bool dayEdited = false;
  bool timeEdited = false;
  bool saving = false;
  bool uncertain = false;

  /// The existing patient chosen from the list. Null means the typed name is a new patient.
  Patient? selected;

  /// The last search found this exact name.
  bool nameExists = false;

  /// The reasons this clinic has used. The common ones follow them in the list.
  List<String> usedReasons = const [];

  /// The clinic's own changes to the reasons (D110).
  ClinicList reasonList = const ClinicList();
  String? error;

  bool get locked => saving || uncertain;
  String get typedName => name.text.trim();

  /// A number typed where the name goes, which found nobody, must not become a name.
  bool get typedPhone => selected == null && RegExp(r'^[\d\s()+-]{3,}$').hasMatch(foldArabic(name.text));

  @override
  void initState() {
    super.initState();
    if (widget.initialPatient case final patient?) _choose(patient);
    // A fresh form has nothing the doctor typed, so nothing needs confirming.
    if (widget.draft case final draft?) _fill(draft, widget.initialPatient);
    unawaited(_loadReasons());
  }

  Future<void> _loadReasons() async {
    try {
      final used = await widget.store.appointmentReasons();
      if (mounted) setState(() => usedReasons = used);
      if (!widget.store.can(ListKind.visitReason.permission)) return;
      final list = await widget.store.clinicList(ListKind.visitReason);
      if (mounted) setState(() => reasonList = list);
    } on Exception {
      // The common reasons remain, and any reason can be typed.
    }
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    reason.dispose();
    note.dispose();
    super.dispose();
  }

  List<String> get reasons =>
      reasonList.keep([...reasonList.added.reversed, ...usedReasons, ...ListKind.visitReason.builtIn]);

  bool get newReason {
    final typed = foldArabic(reason.text);
    return typed.isNotEmpty && !reasons.any((known) => foldArabic(known) == typed);
  }

  void _choose(Patient patient) {
    selected = patient;
    name.text = patient.name;
    nameExists = false;
  }

  Set<AssistantField> filledFields() => {
    AssistantField.date,
    if (timeEdited || suggestions.hint(AssistantField.time) != null) AssistantField.time,
    if (typedName.isNotEmpty) AssistantField.name,
    if (selected == null && phone.text.trim().isNotEmpty) AssistantField.phone,
    if (reason.text.trim().isNotEmpty) AssistantField.reason,
    if (note.text.trim().isNotEmpty) AssistantField.note,
  };

  /// Fills what the doctor has not set and returns changes to what they did set.
  List<FieldChange> _fill(AssistantDraft draft, Patient? patient) {
    final changes = <FieldChange>[];
    final spokenName = draft.fields[AssistantField.name];
    final spokenPhone = draft.fields[AssistantField.phone];
    if (patient != null) {
      void choose() {
        _choose(patient);
        suggestions.filled(AssistantField.name, patient.name);
      }
      if ((typedName.isEmpty && phone.text.trim().isEmpty) || selected?.id == patient.id) {
        choose();
      } else {
        changes.add(FieldChange(appStrings.patient, typedName, [patient.name, if (patient.phone.isNotEmpty) patient.phone]
            .join(' — '), choose));
      }
    } else if (spokenName != null || spokenPhone != null) {
      if (selected != null) {
        changes.add(FieldChange(appStrings.patient, selected!.name,
            appStrings.bookingNewPatientNamed(spokenName ?? '').trim(), () {
          selected = null;
          name.clear();
          for (final (field, controller) in [(AssistantField.name, name), (AssistantField.phone, phone)]) {
            final value = draft.fields[field];
            if (value != null) {
              controller.text = value;
              suggestions.filled(field, value);
            }
          }
        }));
      } else {
        changes.addAll([
          offerText(suggestions, draft, AssistantField.name, appStrings.bookingFieldName, name),
          offerText(suggestions, draft, AssistantField.phone, appStrings.bookingFieldPhone, phone),
        ].whereType<FieldChange>());
      }
    }
    final date = draft.date;
    if (date != null && !DateUtils.isSameDay(date, day)) {
      void move() {
        day = DateUtils.dateOnly(date);
        dayEdited = false;
        suggestions.filled(AssistantField.date, isoDate(date));
      }
      if (!dayEdited) {
        move();
      } else {
        changes.add(FieldChange(appStrings.day, fullDate(day), fullDate(date), move));
      }
    }
    if (draft.time case final spoken?) {
      final proposed = TimeOfDay(hour: spoken.hour, minute: spoken.minute);
      void set() {
        time = proposed;
        timeEdited = false;
        suggestions.filled(AssistantField.time, _clock(proposed), assumed: draft.assumed.contains(AssistantField.time));
      }
      if (!timeEdited) {
        set();
      } else if (proposed != time) {
        changes.add(FieldChange(appStrings.arrivalTime, clockText(context, time), clockText(context, proposed), set));
      }
    }
    final spokenReason = AppointmentReason.textOf(draft.fields[AssistantField.reason]);
    if (spokenReason != null && spokenReason != reason.text) {
      void set() {
        reason.text = spokenReason;
        suggestions.filled(AssistantField.reason, spokenReason);
      }
      if (suggestions.untouched(AssistantField.reason, reason.text)) {
        set();
      } else {
        changes.add(FieldChange(appStrings.bookingFieldReason, reason.text, spokenReason, set));
      }
    }
    if (offerText(suggestions, draft, AssistantField.note, appStrings.bookingFieldNote, note) case final change?) {
      changes.add(change);
    }
    return changes;
  }

  Future<void> applyDraft(AssistantDraft draft) async {
    if (locked) return;
    Patient? patient;
    final id = draft.patientId;
    if (id != null) {
      try {
        patient = await widget.store.getPatient(id);
      } on Exception {
        if (mounted) setState(() => error = context.strings.suggestedPatientFailed);
        return;
      }
    }
    if (!mounted) return;
    final changes = _fill(draft, patient);
    setState(() => error = null);
    if (changes.isNotEmpty && await confirmChanges(context, changes) && mounted) setState(() {});
  }

  Future<void> save() async {
    if (saving) return;
    final strings = context.strings;
    final patient = selected;
    if (patient == null && (typedName.isEmpty || typedPhone)) {
      setState(() => error = typedName.isEmpty ? strings.enterPatientName : strings.enterNameNotPhone);
      return;
    }
    final store = widget.store;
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
      final saved = await store.book(at, patient: patient, name: typedName, phone: phone.text,
          reason: reason.text, note: note.text);
      if (mounted) Navigator.pop(context, saved);
    } on Exception catch (failure) {
      if (mounted) {
        setState(() {
          saving = false;
          uncertain = failure is ApiFailure && failure.uncertain;
          error = failure is ApiFailure ? failure.message : strings.bookingFailed;
        });
      }
    }
  }

  void _edited(AssistantField field, [VoidCallback? change]) => setState(() {
    change?.call();
    suggestions.edited(field);
    error = null;
  });

  /// What the patient field will do with its text.
  Widget? _patientHint(BuildContext context) {
    final strings = context.strings;
    if (selected case final patient?) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FieldHint(strings.knownPatient(patient.phone.isEmpty ? strings.noPhone : '\u2066${patient.phone}\u2069'),
            icon: Icons.check_circle_rounded, tone: GlassTone.ok),
        // The patient's alerts, seen before the appointment is set.
        if (patient.alerts.isNotEmpty) Padding(padding: const EdgeInsetsDirectional.only(top: 8, start: 4),
            child: AlertChips(patient.alerts)),
      ]);
    }
    if (typedName.isEmpty) return null;
    if (typedPhone) return FieldHint(strings.enterNameNotPhone, tone: GlassTone.warn);
    if (nameExists) return FieldHint(strings.sameNameExists, icon: Icons.warning_rounded, tone: GlassTone.warn);
    return FieldHint(strings.newPatientHint, icon: Icons.person_add_alt_1_rounded);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    Widget suggested(AssistantField field) {
      final hint = suggestions.hint(field);
      return hint == null ? const SizedBox.shrink() : SuggestionHint(hint);
    }
    final summary = [
      if (typedName.isNotEmpty) typedName,
      fullDate(day),
      clockText(context, time),
      if (reason.text.trim().isNotEmpty) reason.text.trim(),
    ].join(' · ');
    return AssistantScope(
      screen: AssistantScreen.bookingCreate,
      viewedDate: day,
      filledFields: filledFields,
      onDraft: applyDraft,
      // Keep the microphone above the booking bar on phones.
      micClearance: widget.inDialog ? 0 : 112,
      child: Scaffold(
        backgroundColor: g.background,
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : DecoratedBox(
          decoration: BoxDecoration(color: g.surface, border: Border(top: BorderSide(color: g.stroke))),
          child: SafeArea(
            minimum: const EdgeInsets.fromLTRB(18, 10, 18, 12),
            child: Center(heightFactor: 1, child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8),
                    child: Notice(error!, error: true)),
                Row(children: [
                  Icon(Icons.event_rounded, size: 20, color: g.brandStrong),
                  const SizedBox(width: 8),
                  Expanded(child: Text(summary, key: const ValueKey('booking-summary'), maxLines: 2,
                      overflow: TextOverflow.ellipsis, style: TextStyle(color: g.ink2, fontSize: 14, height: 1.4))),
                ]),
                const SizedBox(height: 8),
                PillButton(saving ? strings.saving : uncertain ? strings.retrySameBooking : strings.bookAppointment,
                    icon: saving ? null : Icons.check_circle_rounded, filled: true, onTap: saving ? null : save),
              ]),
            )),
          ),
        ),
        body: HeaderPage(
          maxWidth: 560,
          header: HeaderBar(
            leading: HeaderButton(icon: widget.inDialog ? Icons.close_rounded : Icons.arrow_back_rounded,
                tooltip: widget.inDialog ? strings.close : strings.back, onTap: () => Navigator.maybePop(context)),
            title: strings.newAppointment,
          ),
          children: [
            SuggestField<Patient>(
              controller: name,
              label: strings.patient,
              listTitle: strings.similarPatients,
              placeholder: strings.patientPlaceholder,
              icon: Icons.person_rounded,
              enabled: !locked,
              delay: const Duration(milliseconds: 250),
              options: (typed) => typed.isEmpty ? const <Patient>[] : widget.store.search(typed),
              textOf: (patient) => patient.name,
              detailOf: (patient) => patient.phone,
              failedText: strings.patientSearchFailed,
              onFound: (found) => setState(() => nameExists = selected == null && typedName.isNotEmpty
                  && found.any((patient) => foldArabic(patient.name) == foldArabic(name.text))),
              onTyped: (_) => _edited(AssistantField.name, () { selected = null; nameExists = false; }),
              onChosen: (patient) => _edited(AssistantField.name, () => _choose(patient)),
              below: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ?_patientHint(context),
                suggested(AssistantField.name),
              ]),
            ),
            // The patient's number is always there to fill, and never required; a known patient shows theirs above.
            if (selected == null) ...[
              const SizedBox(height: 16),
              // A booking can also create a patient (D91).
              if (typedName.isNotEmpty) const BetaWarning(padding: EdgeInsets.only(bottom: 12)),
              FieldBlock(label: strings.newPatientPhone, below: suggested(AssistantField.phone),
                child: Semantics(label: strings.newPatientPhone, child: TextField(
                  key: const ValueKey('new-patient-phone'),
                  controller: phone, enabled: !locked, maxLength: 40, keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 17),
                  decoration: InputDecoration(counterText: '', hintText: strings.optionalHint, hintTextDirection: TextDirection.rtl,
                      prefixIcon: Icon(Icons.call_rounded, color: g.brandStrong)),
                  onChanged: (_) => _edited(AssistantField.phone),
                ))),
            ],
            const SizedBox(height: 18),
            DayField(label: strings.day, day: day, today: now, enabled: !locked,
              onChanged: (picked) => _edited(AssistantField.date, () {
                day = picked;
                dayEdited = true;
                if (!timeEdited && suggestions.hint(AssistantField.time) == null) time = firstTime(day, now);
              }),
              below: suggested(AssistantField.date),
            ),
            const SizedBox(height: 18),
            FieldBlock(label: strings.arrivalTime, below: suggested(AssistantField.time), child: TimeWheel(
              value: time, enabled: !locked,
              onChanged: (picked) => _edited(AssistantField.time, () { time = picked; timeEdited = true; }),
            )),
            const SizedBox(height: 18),
            SuggestField<String>(
              controller: reason,
              label: strings.visitReason,
              listTitle: strings.visitReasons,
              placeholder: strings.visitReasonPlaceholder,
              icon: Icons.medical_services_rounded,
              enabled: !locked,
              maxLength: 80,
              // A known reason shows the whole list, so another can be chosen without clearing the field.
              options: (typed) => typed.isEmpty || !newReason ? reasons
                  : [for (final known in reasons) if (foldArabic(known).contains(foldArabic(typed))) known],
              textOf: (text) => text,
              onTyped: (_) => _edited(AssistantField.reason),
              onChosen: (_) => _edited(AssistantField.reason),
              below: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (newReason) FieldHint(strings.newReasonHint, icon: Icons.edit_rounded),
                suggested(AssistantField.reason),
              ]),
            ),
            const SizedBox(height: 18),
            FieldBlock(label: strings.appointmentNote, below: suggested(AssistantField.note),
              child: Semantics(label: strings.appointmentNote, child: TextField(
                key: const ValueKey('booking-note'),
                controller: note, enabled: !locked, maxLength: 200, minLines: 1, maxLines: 3,
                style: const TextStyle(fontSize: 17),
                decoration: const InputDecoration(counterText: ''),
                onChanged: (_) => _edited(AssistantField.note),
              ))),
          ],
        ),
      ),
    );
  }
}
