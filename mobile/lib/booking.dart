import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'assistant/draft_fields.dart';
import 'clinic.dart';
import 'codes.dart';
import 'main.dart' show clinicDataRevision;
import 'patients/medical.dart';
import 'patients/patient_form.dart';
import 'patients/search.dart';
import 'theme.dart';
import 'ui.dart';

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
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680), child: page),
          ))
      : await open<Arrival>(context, page);
  if (saved == null || !context.mounted) return saved;
  if (store is ApiClinicStore) store.bookingAccepted();
  clinicDataRevision.value++;
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حجز الموعد')));
  return saved;
}

String _clock(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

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
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  final note = TextEditingController();
  final suggestions = SuggestedFields();

  /// Optional, like the note (D27).
  AppointmentReason? reason;
  bool reasonEdited = false;
  late DateTime day = widget.day;
  bool dayEdited = false;
  bool timeEdited = false;
  late bool isNew;
  bool reviewing = false;
  bool saving = false;
  bool uncertain = false;
  Patient? selected;
  TimeOfDay? time;
  String? error;

  bool get locked => saving || uncertain;

  @override
  void initState() {
    super.initState();
    selected = widget.initialPatient;
    isNew = selected == null;
    final draft = widget.draft;
    // A fresh form has nothing the doctor typed, so nothing needs confirming.
    if (draft != null) _fill(draft, selected);
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    note.dispose();
    super.dispose();
  }

  Set<AssistantField> filledFields() => {
    AssistantField.date,
    if (time != null) AssistantField.time,
    if (isNew && name.text.trim().isNotEmpty) AssistantField.name,
    if (isNew && phone.text.trim().isNotEmpty) AssistantField.phone,
    if (!isNew && selected != null) AssistantField.name,
    if (reason != null) AssistantField.reason,
    if (note.text.trim().isNotEmpty) AssistantField.note,
  };

  /// Fills what the doctor has not set and returns changes to what they did set.
  List<FieldChange> _fill(AssistantDraft draft, Patient? patient) {
    final changes = <FieldChange>[];
    final spokenName = draft.fields[AssistantField.name];
    final spokenPhone = draft.fields[AssistantField.phone];
    if (patient != null) {
      void choose() {
        isNew = false;
        selected = patient;
        suggestions.filled(AssistantField.name, patient.name);
      }
      final blank = isNew && name.text.trim().isEmpty && phone.text.trim().isEmpty;
      if (blank || (!isNew && (selected == null || selected!.id == patient.id))) {
        choose();
      } else {
        changes.add(FieldChange('المريض', isNew ? name.text : selected!.name,
            '${patient.name} — ${patient.phone}', choose));
      }
    } else if (spokenName != null || spokenPhone != null) {
      if (!isNew && selected != null) {
        changes.add(FieldChange('المريض', selected!.name, 'مريض جديد ${spokenName ?? ''}'.trim(), () {
          isNew = true;
          selected = null;
          for (final (field, controller) in [(AssistantField.name, name), (AssistantField.phone, phone)]) {
            final value = draft.fields[field];
            if (value != null) {
              controller.text = value;
              suggestions.filled(field, value);
            }
          }
        }));
      } else {
        isNew = true;
        changes.addAll([
          offerText(suggestions, draft, AssistantField.name, 'الاسم', name),
          offerText(suggestions, draft, AssistantField.phone, 'الهاتف', phone),
        ].whereType<FieldChange>());
      }
    }
    final date = draft.date;
    if (date != null && !DateUtils.isSameDay(date, day)) {
      void move() {
        day = DateTime(date.year, date.month, date.day);
        dayEdited = false;
        suggestions.filled(AssistantField.date, isoDate(date));
      }
      if (!dayEdited) {
        move();
      } else {
        changes.add(FieldChange('اليوم', isoDate(day), isoDate(date), move));
      }
    }
    final spoken = draft.time;
    if (spoken != null) {
      final proposed = TimeOfDay(hour: spoken.hour, minute: spoken.minute);
      void set() {
        time = proposed;
        timeEdited = false;
        suggestions.filled(AssistantField.time, _clock(proposed), assumed: draft.assumed.contains(AssistantField.time));
      }
      if (time == null || !timeEdited) {
        set();
      } else if (proposed != time) {
        changes.add(FieldChange('وقت الوصول', _clock(time!), _clock(proposed), set));
      }
    }
    final spokenReason = AppointmentReason.parse(draft.fields[AssistantField.reason]);
    if (spokenReason != null && spokenReason != reason) {
      void choose() {
        reason = spokenReason;
        reasonEdited = false;
        suggestions.filled(AssistantField.reason, spokenReason.wire);
      }
      if (reason == null || !reasonEdited) {
        choose();
      } else {
        changes.add(FieldChange('سبب الزيارة', reason!.label, spokenReason.label, choose));
      }
    }
    if (offerText(suggestions, draft, AssistantField.note, 'ملاحظة الموعد', note) case final change?) {
      changes.add(change);
    }
    return changes;
  }

  Future<void> applyDraft(AssistantDraft draft) async {
    if (locked || reviewing) return;
    Patient? patient;
    final id = draft.patientId;
    if (id != null) {
      try {
        patient = await widget.store.getPatient(id);
      } on Exception {
        if (mounted) setState(() => error = 'تعذّر تحميل المريض المقترح.');
        return;
      }
    }
    if (!mounted) return;
    final changes = _fill(draft, patient);
    setState(() => error = null);
    if (changes.isNotEmpty && await confirmChanges(context, changes) && mounted) setState(() {});
  }

  Future<void> review() async {
    if (reviewing || saving || !form.currentState!.validate()) return;
    final chosen = selected;
    final arrival = time;
    if ((!isNew && chosen == null) || arrival == null) {
      setState(() => error = !isNew && chosen == null
        ? 'اختر مريضًا للموعد.' : 'حدد وقت الوصول.');
      return;
    }
    DateTime at;
    try {
      at = widget.store is ApiClinicStore
          ? (widget.store as ApiClinicStore).arrival(day, arrival.hour, arrival.minute)
          : DateTime(day.year, day.month, day.day, arrival.hour, arrival.minute);
    } on ApiFailure catch (failure) {
      setState(() => error = failure.message);
      return;
    }
    final newPatient = isNew;
    final patientName = newPatient ? name.text.trim() : chosen!.name;
    final patientPhone = newPatient ? phone.text.trim() : chosen!.phone;
    setState(() => reviewing = true);
    FocusScope.of(context).unfocus();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('مراجعة الموعد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(patientName),
            Text(patientPhone, textDirection: TextDirection.ltr),
            Text(fullDate(day)),
            Text('وقت الوصول: ${MaterialLocalizations.of(dialog).formatTimeOfDay(arrival, alwaysUse24HourFormat: true)}'),
            if (reason != null) Text('السبب: ${reason!.label}'),
            if (note.text.trim().isNotEmpty) Text('ملاحظة: ${note.text.trim()}'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('تعديل')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('حفظ الموعد')),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => reviewing = false);
    if (confirm != true) return;
    setState(() { saving = true; error = null; });
    try {
      final saved = await widget.store.book(at, patient: newPatient ? null : chosen,
        name: patientName, phone: patientPhone, reason: reason, note: note.text);
      if (mounted) Navigator.pop(this.context, saved);
    } on Exception catch (failure) {
      if (mounted) setState(() {
        saving = false;
        uncertain = failure is ApiFailure && failure.uncertain;
        error = failure is ApiFailure ? failure.message : 'تعذر حفظ الموعد. حاول مرة أخرى.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = MaterialLocalizations.of(context);
    return AssistantScope(
      screen: AssistantScreen.bookingCreate,
      viewedDate: day,
      filledFields: filledFields,
      onDraft: applyDraft,
      // Keep the microphone above the review bar on phones.
      micClearance: widget.inDialog ? 0 : 84,
      child: Scaffold(
        appBar: AppBar(title: const Text('موعد جديد'),
          leading: widget.inDialog ? const CloseButton() : null),
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Center(heightFactor: 1, child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8),
                  child: Notice(error!, error: true)),
                FilledButton(
                  onPressed: saving || reviewing ? null : review,
                  child: Text(saving ? 'جارٍ الحفظ' : uncertain ? 'إعادة محاولة الحجز نفسه' : 'مراجعة الموعد'),
                ),
              ],
            ),
          )),
        ),
        body: Form(
          key: form,
          child: ReadingColumn(children: [
            const Text('بيانات المريض', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              ChoiceChip(label: const Text('مريض جديد'), selected: isNew,
                onSelected: locked ? null : (_) => setState(() { isNew = true; error = null; })),
              ChoiceChip(label: const Text('مريض موجود'), selected: !isNew,
                onSelected: locked ? null : (_) => setState(() { isNew = false; error = null; })),
            ]),
            const SizedBox(height: 12),
            if (isNew) ...[
              PatientFields(name: name, phone: phone, suggestions: suggestions, enabled: !locked,
                onEdited: (field) => setState(() => suggestions.edited(field))),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('يكفي الاسم والهاتف للحجز السريع، ويمكن إكمال بقية البيانات لاحقًا من ملف المريض.',
                    style: TextStyle(color: context.glass.ink2, fontSize: 13)),
              ),
            ] else ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.search),
                label: Text(selected?.name ?? 'ابحث واختر مريضًا'),
                onPressed: locked ? null : () async {
                  final patient = await open<Patient>(context, PatientSearch(store: widget.store, pick: true));
                  if (mounted && patient != null) {
                    setState(() { selected = patient; error = null; suggestions.edited(AssistantField.name); });
                  }
                },
              ),
              if (selected != null)
                Align(alignment: AlignmentDirectional.centerStart,
                  child: Text(selected!.phone, textDirection: TextDirection.ltr)),
              // The patient's alerts, seen before the appointment is set.
              if (selected != null && selected!.alerts.isNotEmpty) Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Align(alignment: AlignmentDirectional.centerStart, child: AlertChips(selected!.alerts)),
              ),
              if (suggestions.hint(AssistantField.name) case final hint?) SuggestionHint(hint),
            ],
            const SizedBox(height: 24),
            const Text('وقت الوصول', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today_outlined, size: 18),
              label: Text(fullDate(day)),
              onPressed: locked ? null : () async {
                final picked = await showDatePicker(context: context, initialDate: day,
                  firstDate: DateTime(2020), lastDate: DateTime(2100));
                if (mounted && picked != null) {
                  setState(() { day = picked; dayEdited = true; suggestions.edited(AssistantField.date); error = null; });
                }
              },
            ),
            if (suggestions.hint(AssistantField.date) case final hint?) SuggestionHint(hint),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.schedule),
              label: Text(time == null ? 'حدد وقت الوصول' : labels.formatTimeOfDay(time!, alwaysUse24HourFormat: true)),
              onPressed: locked ? null : () async {
                final value = await showTimePicker(
                  context: context,
                  initialTime: time ?? TimeOfDay.fromDateTime(day),
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
                    child: child!,
                  ),
                );
                if (mounted && value != null) {
                  setState(() { time = value; timeEdited = true; suggestions.edited(AssistantField.time); error = null; });
                }
              },
            ),
            if (suggestions.hint(AssistantField.time) case final hint?) SuggestionHint(hint),
            const SizedBox(height: 24),
            const Text('سبب الزيارة (اختياري)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final value in AppointmentReason.values) ChoiceChip(
                label: Text(value.label),
                selected: reason == value,
                onSelected: locked ? null : (on) => setState(() {
                  reason = on ? value : null;
                  reasonEdited = true;
                  suggestions.edited(AssistantField.reason);
                }),
              ),
            ]),
            if (suggestions.hint(AssistantField.reason) case final hint?) SuggestionHint(hint),
            const SizedBox(height: 16),
            TextFormField(
              controller: note,
              enabled: !locked,
              maxLength: 200,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'ملاحظة للموعد (اختياري)'),
              onChanged: (_) => setState(() => suggestions.edited(AssistantField.note)),
            ),
            if (suggestions.hint(AssistantField.note) case final hint?) SuggestionHint(hint),
            const SizedBox(height: 18),
          ]),
        ),
      ),
    );
  }
}
