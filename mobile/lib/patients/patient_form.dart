import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../assistant/assistant_controller.dart';
import '../assistant/assistant_models.dart';
import '../assistant/draft_fields.dart';
import '../beta.dart';
import '../clinic.dart';
import '../codes.dart';
import '../floating.dart';
import '../kit.dart';
import '../l10n/app_strings.dart';
import '../list_field.dart';
import '../main.dart' show clinicDataRevision, clinicNow;
import '../pickers.dart' show FieldBlock, FieldHint, MonthCalendar;
import '../syria_places.dart';
import '../theme.dart';
import '../ui.dart';
import 'medical.dart';
import 'profile.dart';
import '../notices.dart';

/// Name and phone, as booking asks for a new patient. The full form below asks for more.
class PatientFields extends StatelessWidget {
  const PatientFields({super.key, required this.name, required this.phone, required this.suggestions,
    required this.enabled, required this.onEdited, this.required = false, this.nameFocus});

  final TextEditingController name;
  final TextEditingController phone;
  final SuggestedFields suggestions;
  final bool enabled;
  final ValueChanged<AssistantField> onEdited;

  /// Marks both labels with «*».
  final bool required;

  /// Lets the form react when the doctor leaves the name field.
  final FocusNode? nameFocus;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    TextFormField(controller: name, focusNode: nameFocus, enabled: enabled, maxLength: 160,
      decoration: InputDecoration(labelText: required ? context.strings.fullNameRequired : context.strings.patientNameLabel, counterText: '',
        prefixIcon: const Icon(Icons.person_outline), helperText: suggestions.hint(AssistantField.name)),
      textInputAction: TextInputAction.next,
      onChanged: (_) => onEdited(AssistantField.name),
      validator: (value) => value!.trim().isEmpty ? context.strings.patientNameMissing : null),
    const SizedBox(height: 12),
    TextFormField(controller: phone, enabled: enabled, maxLength: 40,
      textDirection: TextDirection.ltr, keyboardType: TextInputType.phone,
      decoration: InputDecoration(labelText: context.strings.phoneLabel, counterText: '',
        prefixIcon: const Icon(Icons.phone_outlined), helperText: suggestions.hint(AssistantField.phone)),
      onChanged: (_) => onEdited(AssistantField.phone)),
  ]);
}

/// Day/month/year as typed, with any of / - . or spaces between, in either digit script.
/// YYYY-MM-DD is accepted too. Returns null for an impossible date such as 31/2.
DateTime? parseBirthDate(String text) {
  final western = text.trim().replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) { // i18n-ignore: digit parsing
    final code = match[0]!.codeUnitAt(0);
    return String.fromCharCode(0x30 + (code >= 0x6f0 ? code - 0x6f0 : code - 0x660));
  });
  final parts = western.split(RegExp(r'[/\-. ]+')).where((part) => part.isNotEmpty).toList();
  if (parts.length != 3 || parts.any((part) => int.tryParse(part) == null)) return null;
  final numbers = parts.map(int.parse).toList();
  final (day, month, year) = parts[0].length == 4
      ? (numbers[2], numbers[1], numbers[0]) : (numbers[0], numbers[1], numbers[2]);
  if (year < 1000) return null;
  final date = DateTime(year, month, day);
  return date.year == year && date.month == month && date.day == day ? date : null;
}

String formatBirthDate(DateTime date) => '${date.day}/${date.month}/${date.year}';

/// The full patient form (D24, D98), shared by creating and editing: only the name and sex are required,
/// and a new patient starts as male; the rest is optional and folded away. Assistant suggestions are marked,
/// and leaving with unsaved changes asks first.
mixin _PatientForm<T extends StatefulWidget> on State<T> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  final birth = TextEditingController();

  /// The calendar under the birth date field is showing.
  bool birthCalendar = false;
  final age = TextEditingController();
  /// The area or neighbourhood; with [governorate] it makes the stored address.
  final address = TextEditingController();
  final governorate = TextEditingController();

  /// The governorate was chosen here, or came with the patient: it is saved even without an area.
  bool governorateSet = false;
  final occupation = TextEditingController();
  final notes = TextEditingController();
  final suggestions = SuggestedFields();
  Sex? sex;
  ReferralSource? referral;
  bool ageOnly = false;
  bool busy = false;
  bool moreOpen = false;
  String? error;
  bool _dirty = false;

  /// The optional medical section, offered when adding a patient (D25).
  bool get withMedical => false;
  final medications = TextEditingController();
  Set<MedicalCondition> medicalSelected = {};
  Set<String> medicalDiseases = {}, medicalAllergies = {};
  bool medicalNoneKnown = false;
  bool medicalOpen = false;

  /// The doctor answered something in the medical section.
  bool get medicalTouched =>
      medicalNoneKnown || medicalSelected.isNotEmpty || medicalDiseases.isNotEmpty || medicalAllergies.isNotEmpty || medications.text.trim().isNotEmpty;

  ClinicStore get store;
  DateTime get today => clinicNow(store);

  void startWith(Patient? patient, {String name = '', String phone = ''}) {
    this.name.text = patient?.name ?? name;
    this.phone.text = patient?.phone ?? phone;
    // Most patients here are male (D98); an existing record keeps what it says.
    sex = patient == null ? Sex.male : patient.sex;
    final birthDate = patient?.birthDate;
    if (birthDate != null && patient!.birthDateEstimated) {
      ageOnly = true;
      age.text = '${patient.ageOn(today)}';
    } else if (birthDate != null) {
      birth.text = formatBirthDate(birthDate);
    }
    final place = splitAddress(patient?.address);
    address.text = place.area;
    governorateSet = place.governorate.isNotEmpty;
    // A new address starts in the default governorate; an older free-text one stays as it was written.
    governorate.text = governorateSet || place.area.isNotEmpty ? place.governorate : defaultGovernorate;
    occupation.text = patient?.occupation ?? '';
    referral = patient?.referralSource;
    notes.text = patient?.notes ?? '';
    moreOpen = [address, occupation, notes].any((field) => field.text.isNotEmpty) || referral != null;
    for (final (field, controller) in _texts) {
      suggestions.start(field, controller.text);
    }
    suggestions.start(AssistantField.sex, sex?.wire ?? '');
    suggestions.start(AssistantField.referralSource, referral?.wire ?? '');
  }

  List<(AssistantField, TextEditingController)> get _texts => [
    (AssistantField.name, name), (AssistantField.phone, phone), (AssistantField.birthDate, birth),
    (AssistantField.age, age), (AssistantField.address, address), (AssistantField.occupation, occupation),
    (AssistantField.notes, notes),
  ];

  /// Fills untouched fields from the draft and returns changes to confirm for the rest.
  List<FieldChange> fillFrom(AssistantDraft draft) {
    final proposedBirth = draft.fields[AssistantField.birthDate];
    final birthAsTyped = proposedBirth == null ? null : DateTime.tryParse(proposedBirth);
    final shown = birthAsTyped == null ? draft
        : _withField(draft, AssistantField.birthDate, formatBirthDate(birthAsTyped));
    if (birthAsTyped != null) ageOnly = false;
    if (draft.fields[AssistantField.age] != null && birthAsTyped == null) ageOnly = true;
    final changes = <FieldChange?>[
      offerText(suggestions, shown, AssistantField.name, appStrings.myName, name),
      offerText(suggestions, shown, AssistantField.phone, appStrings.patientFieldPhone, phone),
      offerText(suggestions, shown, AssistantField.birthDate, appStrings.birthDateLabel, birth),
      offerText(suggestions, shown, AssistantField.age, appStrings.patientFieldAge, age),
      offerText(suggestions, shown, AssistantField.address, appStrings.patientFieldArea, address),
      offerText(suggestions, shown, AssistantField.occupation, appStrings.occupationLabel, occupation),
      offerText(suggestions, shown, AssistantField.notes, appStrings.patientFieldNotes, notes),
      _offerChoice<Sex>(draft, AssistantField.sex, appStrings.patientFieldSex, Sex.parse(draft.fields[AssistantField.sex]), sex,
          (value) => sex = value, (value) => value.label, (value) => value.wire),
      _offerChoice<ReferralSource>(draft, AssistantField.referralSource, appStrings.patientFieldReferral,
          ReferralSource.parse(draft.fields[AssistantField.referralSource]), referral,
          (value) => referral = value, (value) => value.label, (value) => value.wire),
    ];
    if ([AssistantField.address, AssistantField.occupation, AssistantField.notes, AssistantField.referralSource]
        .any((field) => draft.fields[field] != null)) {
      moreOpen = true;
    }
    if (draft.fields.isNotEmpty) _dirty = true;
    return changes.whereType<FieldChange>().toList();
  }

  FieldChange? _offerChoice<V>(AssistantDraft draft, AssistantField field, String label, V? proposed, V? current,
      void Function(V value) set, String Function(V value) show, String Function(V value) wire) {
    if (proposed == null || proposed == current) return null;
    void apply() {
      set(proposed);
      suggestions.filled(field, wire(proposed), assumed: draft.assumed.contains(field));
    }
    if (current == null || suggestions.untouched(field, wire(current))) {
      apply();
      return null;
    }
    return FieldChange(label, show(current), show(proposed), () => setState(apply));
  }

  static AssistantDraft _withField(AssistantDraft draft, AssistantField field, String value) => AssistantDraft(
      target: draft.target, patientId: draft.patientId, patientMatch: draft.patientMatch,
      fields: {...draft.fields, field: value}, missing: draft.missing, assumed: draft.assumed);

  Future<void> applyDraft(AssistantDraft draft) async {
    final changes = fillFrom(draft);
    setState(() {});
    if (changes.isNotEmpty && await confirmChanges(context, changes) && mounted) setState(() {});
  }

  Set<AssistantField> filledFields() => {
    for (final (field, controller) in _texts)
      if (controller.text.trim().isNotEmpty) field,
    if (sex != null) AssistantField.sex,
    if (referral != null) AssistantField.referralSource,
  };

  void edited(AssistantField field) => setState(() {
    _dirty = true;
    suggestions.edited(field);
  });

  /// The checked values, or null after showing what is missing.
  PatientDetails? details() {
    if (!form.currentState!.validate()) return null;
    final now = today;
    final DateTime? birthDate;
    if (ageOnly) {
      final years = int.tryParse(age.text.trim());
      birthDate = years == null ? null : DateTime(now.year - years, now.month, now.day);
    } else {
      birthDate = parseBirthDate(birth.text);
    }
    return PatientDetails(name: name.text, phone: phone.text, sex: sex!, birthDate: birthDate,
        birthDateEstimated: ageOnly, occupation: occupation.text,
        address: address.text.trim().isEmpty && !governorateSet ? '' : joinAddress(governorate.text, address.text),
        referralSource: referral, notes: notes.text);
  }

  /// After a save: a new area or job joins the clinic's lists, so it is offered next time.
  void rememberLists() {
    unawaited(ListField.remember(store, ListKind.area, address.text,
        builtIn: syrianPlaces[governorate.text.trim()] ?? const []));
    unawaited(ListField.remember(store, ListKind.occupation, occupation.text, builtIn: commonOccupations));
  }

  /// Leaves without the confirmation, after a save.
  Future<void> leave([Object? result]) async {
    setState(() => _dirty = false);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop(result);
  }

  Future<void> _confirmLeave() async {
    final discard = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(dialog.strings.discardChanges),
      content: Text(dialog.strings.notSavedYet),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.strings.keepEditing)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.discard)),
      ],
    ));
    if (discard == true && mounted) await leave();
  }

  String? _ageHint() {
    final date = parseBirthDate(birth.text);
    if (date == null || date.isAfter(today)) return null;
    final years = Patient('', '', '', birthDate: date).ageOn(today);
    return context.strings.patientAgeYears(years!);
  }

  /// One group of the form on its own card.
  Widget _card(Widget child, {EdgeInsets padding = const EdgeInsets.all(16)}) =>
      Container(decoration: floating(context.glass), padding: padding, child: child);

  /// A folded group: its title and one line say what is inside.
  Widget _folded({required Key key, required bool open, required ValueChanged<bool> onChanged,
      required String title, required String subtitle, required List<Widget> children}) => _card(Theme(
    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
    child: ExpansionTile(
      key: key,
      initiallyExpanded: open,
      onExpansionChanged: onChanged,
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: const Border(), collapsedShape: const Border(),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle),
      children: children,
    ),
  ), padding: EdgeInsets.zero);

  Widget fields({Widget? afterName, FocusNode? nameFocus}) {
    final strings = context.strings;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _card(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Section(strings.basicData),
        PatientFields(name: name, phone: phone, suggestions: suggestions, enabled: !busy, onEdited: edited,
            required: true, nameFocus: nameFocus),
        ?afterName,
        const SizedBox(height: 14),
        FormField<Sex>(
          validator: (_) => sex == null ? strings.chooseSex : null,
          builder: (field) => FieldBlock(
            label: strings.sexRequired,
            below: field.errorText != null || suggestions.hint(AssistantField.sex) != null
                ? FieldHint(field.errorText ?? suggestions.hint(AssistantField.sex)!,
                    icon: field.errorText != null ? Icons.error_rounded : Icons.info_rounded,
                    tone: field.errorText != null ? GlassTone.danger : GlassTone.brand) : null,
            child: Row(children: [
              for (final (index, value) in Sex.values.indexed) Expanded(child: Padding(
                padding: EdgeInsetsDirectional.only(start: index == 0 ? 0 : 10),
                child: ChoicePill(label: value.label, selected: sex == value, onTap: busy ? null : () {
                  setState(() => sex = value);
                  field.didChange(sex);
                  edited(AssistantField.sex);
                }),
              )),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        // A tap opens the calendar, as when booking; a keyboard can still type the date.
        if (!ageOnly) TextFormField(
          key: const ValueKey('birth-date'),
          controller: birth, enabled: !busy, keyboardType: TextInputType.none, textDirection: TextDirection.ltr,
          onTap: () => setState(() => birthCalendar = true),
          decoration: InputDecoration(labelText: strings.birthDateLabel, hintText: strings.birthDateHint,
              prefixIcon: const Icon(Icons.cake_outlined),
              suffixIcon: IconButton(
                icon: Icon(birthCalendar ? Icons.expand_less_rounded : Icons.calendar_month_rounded),
                tooltip: strings.birthDateCalendar,
                onPressed: busy ? null : () => setState(() => birthCalendar = !birthCalendar)),
              helperText: suggestions.hint(AssistantField.birthDate) ?? _ageHint()),
          onChanged: (_) => edited(AssistantField.birthDate),
          validator: (value) {
            if (value == null || value.trim().isEmpty) return null;
            final date = parseBirthDate(value);
            if (date == null) return strings.birthDateFormat;
            if (date.year < 1900 || date.isAfter(today)) return strings.birthDateRange;
            return null;
          },
        ) else TextFormField(
          key: const ValueKey('age'),
          controller: age, enabled: !busy, keyboardType: TextInputType.number, textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: strings.ageLabel, prefixIcon: const Icon(Icons.cake_outlined),
              helperText: suggestions.hint(AssistantField.age) ?? strings.ageHelper),
          onChanged: (_) => edited(AssistantField.age),
          validator: (value) {
            if (value == null || value.trim().isEmpty) return null;
            final years = int.tryParse(value.trim());
            return years == null || years < 0 || years > 120 ? strings.enterAge : null;
          },
        ),
        if (!ageOnly && birthCalendar && !busy) Padding(padding: const EdgeInsets.only(top: 8),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: MonthCalendar(
            selected: parseBirthDate(birth.text) ?? DateTime(today.year - 30, today.month),
            today: today, first: DateTime(1900), last: today, startWithYears: parseBirthDate(birth.text) == null,
            onChosen: (day) {
              setState(() {
                birth.text = formatBirthDate(day);
                birthCalendar = false;
              });
              edited(AssistantField.birthDate);
            })))),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: busy ? null : () => setState(() {
              ageOnly = !ageOnly;
              _dirty = true;
            }),
            child: Text(ageOnly ? strings.knowBirthDate : strings.knowAgeOnly),
          ),
        ),
      ])),
      const SizedBox(height: 12),
      _folded(
        key: ValueKey('more-$moreOpen'), open: moreOpen, onChanged: (open) => moreOpen = open,
        title: strings.moreData, subtitle: strings.moreDataHint,
        children: [
          ListField(key: const ValueKey('patient-governorate'), store: store, controller: governorate,
            label: strings.governorateLabel, listTitle: strings.governorateList, builtIn: syrianGovernorates,
            icon: Icons.map_outlined, enabled: !busy, maxLength: 30,
            onChanged: () => setState(() { governorateSet = true; _dirty = true; })),
          const SizedBox(height: 14),
          ListField(key: const ValueKey('patient-area'), store: store, controller: address, kind: ListKind.area,
            label: strings.areaLabel, listTitle: strings.areaList, placeholder: strings.listPlaceholder,
            builtIn: syrianPlaces[governorate.text.trim()] ?? const [],
            icon: Icons.place_outlined, enabled: !busy, maxLength: 80,
            onChanged: () => edited(AssistantField.address),
            below: suggestions.hint(AssistantField.address) == null ? null
                : FieldHint(suggestions.hint(AssistantField.address)!)),
          const SizedBox(height: 14),
          ListField(key: const ValueKey('patient-occupation'), store: store, controller: occupation,
            kind: ListKind.occupation, label: strings.occupationLabel, listTitle: strings.occupationList,
            placeholder: strings.listPlaceholder, builtIn: commonOccupations,
            icon: Icons.work_outline, enabled: !busy, maxLength: 80,
            onChanged: () => edited(AssistantField.occupation),
            below: suggestions.hint(AssistantField.occupation) == null ? null
                : FieldHint(suggestions.hint(AssistantField.occupation)!)),
          const SizedBox(height: 14),
          DropdownButtonFormField<ReferralSource?>(
            initialValue: referral,
            isExpanded: true,
            key: ValueKey(referral),
            decoration: InputDecoration(labelText: strings.referralQuestion,
                prefixIcon: const Icon(Icons.campaign_outlined),
                helperText: suggestions.hint(AssistantField.referralSource)),
            items: [
              const DropdownMenuItem(value: null, child: Text('—')),
              for (final value in ReferralSource.values) DropdownMenuItem(value: value, child: Text(value.label)),
            ],
            onChanged: busy ? null : (value) {
              setState(() => referral = value);
              edited(AssistantField.referralSource);
            },
          ),
          const SizedBox(height: 12),
          TextFormField(controller: notes, enabled: !busy, maxLength: 1000, minLines: 2, maxLines: 5,
            decoration: InputDecoration(labelText: strings.notesLabel, prefixIcon: const Icon(Icons.notes_outlined),
                helperText: suggestions.hint(AssistantField.notes)),
            onChanged: (_) => edited(AssistantField.notes)),
        ],
      ),
      if (withMedical) ...[
        const SizedBox(height: 12),
        _folded(
          key: ValueKey('medical-$medicalOpen'), open: medicalOpen, onChanged: (open) => medicalOpen = open,
          title: strings.medicalOptional, subtitle: strings.medicalOptionalHint,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: medicalNoneKnown,
              onChanged: busy ? null : (checked) => setState(() {
                medicalNoneKnown = checked == true;
                if (medicalNoneKnown) { medicalSelected = {}; medicalDiseases = {}; medicalAllergies = {}; }
                _dirty = true;
              }),
              title: Text(strings.noKnownConditions),
            ),
            if (!medicalNoneKnown) MedicalChecklist(store: store, selected: medicalSelected, sex: sex, enabled: !busy,
                diseases: medicalDiseases, allergies: medicalAllergies,
                onNamesChanged: (d, a) => setState(() { medicalDiseases = d; medicalAllergies = a; _dirty = true; }),
                onChanged: (value) => setState(() { medicalSelected = value; _dirty = true; })),
            const SizedBox(height: 12),
            TextFormField(controller: medications, enabled: !busy, maxLength: 500,
              decoration: InputDecoration(labelText: strings.currentMedications,
                  prefixIcon: const Icon(Icons.medication_outlined)),
              onChanged: (_) => setState(() => _dirty = true)),
          ],
        ),
      ],
    ]);
  }

  Widget page({required String title, required AssistantScreen screen, String? patientId,
      required String saveLabel, required Future<void> Function() onSave, Widget? afterName, FocusNode? nameFocus}) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return AssistantScope(
      screen: screen,
      patientId: patientId,
      filledFields: filledFields,
      onDraft: applyDraft,
      micClearance: keyboard ? 0 : 76,
      child: PopScope(
        canPop: !_dirty || busy,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !busy) unawaited(_confirmLeave());
        },
        child: Scaffold(
          body: Form(
            key: form,
            autovalidateMode: AutovalidateMode.onUnfocus,
            child: HeaderPage(
              maxWidth: 660,
              header: HeaderBar(title: title, leading: HeaderButton(icon: Icons.arrow_back_rounded,
                  tooltip: context.strings.back, onTap: () => Navigator.maybePop(context))),
              children: [
                // Only where a new patient is typed (D91).
                if (screen == AssistantScreen.patientCreate)
                  const BetaWarning(padding: EdgeInsets.only(bottom: 12)),
                fields(afterName: afterName, nameFocus: nameFocus),
                if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(error!, error: true)),
                const SizedBox(height: 24),
              ],
            ),
          ),
          // The save button stays in reach; it steps aside while the keyboard is open.
          bottomNavigationBar: keyboard ? null : SaveBar(label: saveLabel, busy: busy, onSave: onSave),
        ),
      ),
    );
  }

  @override
  void dispose() {
    for (final (_, controller) in _texts) {
      controller.dispose();
    }
    medications.dispose();
    super.dispose();
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(header: true, child: Text(title,
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: context.glass.ink))),
  );
}

class PatientEdit extends StatefulWidget {
  const PatientEdit({super.key, required this.store, required this.patient, this.draft});
  final ClinicStore store;
  final Patient patient;

  /// New values suggested by the assistant; saving still needs the doctor.
  final AssistantDraft? draft;

  @override
  State<PatientEdit> createState() => _PatientEditState();
}

class _PatientEditState extends State<PatientEdit> with _PatientForm {
  @override
  ClinicStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    startWith(widget.patient);
    final draft = widget.draft;
    if (draft != null) fillFrom(draft);
  }

  Future<void> save() async {
    final checked = details();
    if (checked == null) return;
    setState(() { busy = true; error = null; });
    try {
      await store.updatePatient(widget.patient, checked);
      clinicDataRevision.value++;
      rememberLists();
      if (mounted) await leave();
    } on ApiFailure catch (failure) {
      if (mounted) setState(() { busy = false; error = failure.message; });
    } on Exception catch (failure) {
      if (mounted) setState(() { busy = false; error = failure.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) => page(title: context.strings.editPatient, screen: AssistantScreen.patientEdit,
      patientId: widget.patient.id, saveLabel: context.strings.saveEdit, onSave: save);
}

/// Adds a patient without booking. The manual path for the create_patient action.
class PatientCreatePage extends StatefulWidget {
  const PatientCreatePage({super.key, required this.store, this.draft, this.initialName = '',
    this.initialPhone = ''});
  final ClinicStore store;
  final AssistantDraft? draft;

  /// What the doctor searched for, when the search found nobody.
  final String initialName;
  final String initialPhone;

  @override
  State<PatientCreatePage> createState() => _PatientCreatePageState();
}

class _PatientCreatePageState extends State<PatientCreatePage> with _PatientForm {
  final nameFocus = FocusNode();
  Patient? similar;

  @override
  ClinicStore get store => widget.store;

  @override
  bool get withMedical => true;

  @override
  void initState() {
    super.initState();
    startWith(null, name: widget.initialName, phone: widget.initialPhone);
    final draft = widget.draft;
    if (draft != null) fillFrom(draft);
    nameFocus.addListener(() {
      if (!nameFocus.hasFocus) unawaited(checkSimilar());
    });
    if (name.text.trim().isNotEmpty) unawaited(checkSimilar());
  }

  @override
  void dispose() {
    nameFocus.dispose();
    super.dispose();
  }

  /// Warns, without blocking, when a patient with the same name already exists.
  Future<void> checkSimilar() async {
    final typed = foldName(name.text);
    if (typed.isEmpty) {
      if (similar != null) setState(() => similar = null);
      return;
    }
    try {
      final found = await store.search(name.text.trim());
      if (!mounted) return;
      setState(() => similar = found.where((patient) => foldName(patient.name) == typed).firstOrNull);
    } on Exception {
      // The warning is a convenience; saving still works without it.
    }
  }

  Future<void> save() async {
    final checked = details();
    if (checked == null) return;
    setState(() { busy = true; error = null; });
    try {
      final patient = await store.createPatient(checked);
      var note = context.strings.patientAdded;
      if (medicalTouched) {
        try {
          await store.saveMedicalHistory(patient.id, conditions: medicalNoneKnown ? const [] : medicalSelected.toList(),
              otherConditions: medicalNoneKnown ? const [] : medicalDiseases.toList(),
              allergies: MedicalHistory.none.allergiesNamed(medicalNoneKnown ? const [] : medicalAllergies),
              medications: medications.text, version: 0);
        } on Exception {
          note = context.strings.patientAddedNoMedical;
        }
      }
      clinicDataRevision.value++;
      if (!mounted) return;
      rememberLists();
      final messenger = Notices.of(context);
      // Replacing the route skips the unsaved-changes question: everything is saved.
      unawaited(Navigator.of(context).pushReplacement(
          GlassPageRoute<void>(builder: (_) => PatientPage(patient: patient, store: store))));
      messenger.showSnackBar(SnackBar(content: Text(note)));
    } on ApiFailure catch (failure) {
      if (mounted) setState(() {
        busy = false;
        // There is no retry key for patients; a blind retry could add a duplicate.
        error = failure.uncertain ? context.strings.saveUncertain : failure.message;
      });
    } on Exception {
      if (mounted) setState(() { busy = false; error = context.strings.patientSaveFailed; });
    }
  }

  @override
  Widget build(BuildContext context) => page(title: context.strings.newPatient, screen: AssistantScreen.patientCreate,
      saveLabel: context.strings.savePatient, onSave: save, nameFocus: nameFocus,
      afterName: similar == null ? null : Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Container(
          decoration: floating(context.glass, radius: 18, color: context.glass.warnSoft),
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 8),
          child: Row(children: [
            Icon(Icons.warning_amber_rounded, color: context.glass.warn),
            const SizedBox(width: 8),
            Expanded(child: Text(context.strings.similarPatient(similar!.phone),
                style: TextStyle(color: context.glass.ink))),
            TextButton(onPressed: () => open<void>(context, PatientPage(patient: similar!, store: store)),
                child: Text(context.strings.openHisFile)),
          ]),
        ),
      ));
}
