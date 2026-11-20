import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../assistant/assistant_controller.dart';
import '../assistant/assistant_models.dart';
import '../assistant/draft_fields.dart';
import '../clinic.dart';
import '../main.dart' show clinicDataRevision;
import '../theme.dart';
import '../ui.dart';
import 'profile.dart';

/// Name and phone fields shared by the patient forms, with assistant suggestions marked.
class PatientFields extends StatelessWidget {
  const PatientFields({super.key, required this.name, required this.phone, required this.suggestions,
    required this.enabled, required this.onEdited});

  final TextEditingController name;
  final TextEditingController phone;
  final SuggestedFields suggestions;
  final bool enabled;
  final ValueChanged<AssistantField> onEdited;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    TextFormField(controller: name, enabled: enabled, maxLength: 160,
      decoration: InputDecoration(labelText: 'اسم المريض', counterText: '',
        prefixIcon: const Icon(Icons.person_outline), helperText: suggestions.hint(AssistantField.name)),
      textInputAction: TextInputAction.next,
      onChanged: (_) => onEdited(AssistantField.name),
      validator: (value) => value!.trim().isEmpty ? 'أدخل اسم المريض.' : null),
    const SizedBox(height: 12),
    TextFormField(controller: phone, enabled: enabled, maxLength: 40,
      textDirection: TextDirection.ltr, keyboardType: TextInputType.phone,
      decoration: InputDecoration(labelText: 'رقم الهاتف', counterText: '',
        prefixIcon: const Icon(Icons.phone_outlined), helperText: suggestions.hint(AssistantField.phone)),
      onChanged: (_) => onEdited(AssistantField.phone),
      validator: (value) => value!.trim().isEmpty ? 'أدخل رقم الهاتف.' : null),
  ]);
}

/// Shared by the edit and create forms: fills untouched fields and confirms the rest.
mixin _PatientDraftForm<T extends StatefulWidget> on State<T> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final suggestions = SuggestedFields();

  List<FieldChange> fillFrom(AssistantDraft draft) => [
    offerText(suggestions, draft, AssistantField.name, 'الاسم', name),
    offerText(suggestions, draft, AssistantField.phone, 'الهاتف', phone),
  ].whereType<FieldChange>().toList();

  Future<void> applyDraft(AssistantDraft draft) async {
    final changes = fillFrom(draft);
    setState(() {});
    if (changes.isNotEmpty && await confirmChanges(context, changes) && mounted) setState(() {});
  }

  Set<AssistantField> filledFields() => {
    if (name.text.trim().isNotEmpty) AssistantField.name,
    if (phone.text.trim().isNotEmpty) AssistantField.phone,
  };

  void edited(AssistantField field) => setState(() => suggestions.edited(field));

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }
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

class _PatientEditState extends State<PatientEdit> with _PatientDraftForm {
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    name.text = widget.patient.name;
    phone.text = widget.patient.phone;
    suggestions.start(AssistantField.name, widget.patient.name);
    suggestions.start(AssistantField.phone, widget.patient.phone);
    final draft = widget.draft;
    if (draft != null) fillFrom(draft);
  }

  @override
  Widget build(BuildContext context) => AssistantScope(
    screen: AssistantScreen.patientEdit,
    patientId: widget.patient.id,
    filledFields: filledFields,
    onDraft: applyDraft,
    child: Scaffold(
      appBar: AppBar(title: const Text('تعديل بيانات المريض')),
      body: Form(key: form, child: ReadingColumn(children: [
        PatientFields(name: name, phone: phone, suggestions: suggestions, enabled: !busy, onEdited: edited),
        const SizedBox(height: 20),
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12),
          child: Notice(error!, error: true)),
        FilledButton(onPressed: busy ? null : () async {
          if (!form.currentState!.validate()) return;
          setState(() { busy = true; error = null; });
          try {
            await widget.store.updatePatient(widget.patient, name.text, phone.text);
            clinicDataRevision.value++;
            if (context.mounted) Navigator.pop(context);
          } on Exception catch (failure) {
            if (mounted) setState(() { busy = false; error = failure.toString(); });
          }
        }, child: const Text('حفظ التعديل')),
      ])),
    ),
  );
}

/// Adds a patient without booking. The manual path for the create_patient action.
class PatientCreatePage extends StatefulWidget {
  const PatientCreatePage({super.key, required this.store, this.draft});
  final ClinicStore store;
  final AssistantDraft? draft;

  @override
  State<PatientCreatePage> createState() => _PatientCreatePageState();
}

class _PatientCreatePageState extends State<PatientCreatePage> with _PatientDraftForm {
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    if (draft != null) fillFrom(draft);
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() { busy = true; error = null; });
    try {
      final patient = await widget.store.createPatient(name.text, phone.text);
      clinicDataRevision.value++;
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      unawaited(Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => PatientPage(patient: patient, store: widget.store))));
      messenger.showSnackBar(const SnackBar(content: Text('تمت إضافة المريض')));
    } on ApiFailure catch (failure) {
      if (mounted) setState(() {
        busy = false;
        // There is no retry key for patients; a blind retry could add a duplicate.
        error = failure.uncertain ? 'تعذّر التأكد من الحفظ. ابحث عن المريض قبل المحاولة مجددًا.' : failure.message;
      });
    } on Exception {
      if (mounted) setState(() { busy = false; error = 'تعذّر حفظ المريض. حاول مرة أخرى.'; });
    }
  }

  @override
  Widget build(BuildContext context) => AssistantScope(
    screen: AssistantScreen.patientCreate,
    filledFields: filledFields,
    onDraft: applyDraft,
    child: Scaffold(
      appBar: AppBar(title: const Text('مريض جديد')),
      body: Form(key: form, child: ReadingColumn(children: [
        PatientFields(name: name, phone: phone, suggestions: suggestions, enabled: !busy, onEdited: edited),
        const SizedBox(height: 20),
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12),
          child: Notice(error!, error: true)),
        FilledButton(onPressed: busy ? null : save, child: Text(busy ? 'جارٍ الحفظ' : 'حفظ المريض')),
      ])),
    ),
  );
}
