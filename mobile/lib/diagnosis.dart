import 'codes.dart';

// Diagnosis forms (C2, D87): the template a doctor fills in, and the forms of a patient. The shapes follow
// `backend/openapi.yaml` (DiagnosisTemplate, DiagnosisForm); nothing here depends on the order of a JSON object's keys.

/// How a field is answered: choice is one option value, multi_choice a list of them, number a number, text a string,
/// date `YYYY-MM-DD`, tooth an FDI code, and tooth_findings a list of {tooth, finding, note} rows.
enum FieldType {
  choice('choice'),
  multiChoice('multi_choice'),
  number('number'),
  text('text'),
  date('date'),
  tooth('tooth'),
  toothFindings('tooth_findings');

  const FieldType(this.wire);
  final String wire;

  static FieldType? parse(Object? value) {
    for (final type in values) {
      if (type.wire == value) return type;
    }
    return null;
  }
}

/// One answer to choose. For a finding of a tooth, [suggestsState] is the tooth state the app offers for that tooth
/// once the form is completed; the doctor confirms it, and nothing changes the chart without that (D87).
class DiagnosisOption {
  const DiagnosisOption({required this.value, required this.label, this.suggestsState});

  /// Null for an option this client cannot read.
  static DiagnosisOption? tryParse(Object? json) {
    if (json is! Map) return null;
    final value = json['value'], label = json['label'];
    if (value is! String || label is! String) return null;
    return DiagnosisOption(value: value, label: label, suggestsState: ToothState.parse(json['suggestsState']));
  }

  final String value;
  final String label;
  final ToothState? suggestsState;
}

class DiagnosisField {
  const DiagnosisField({required this.id, required this.type, required this.label, this.required = false,
    this.options = const [], this.min = -1000000000, this.max = 1000000000, this.maxLength = 1000, this.maxRows = 64,
    this.noteMaxLength = 300});

  /// Null for a field of a type this client does not know, so a newer template still opens.
  static DiagnosisField? tryParse(Object? json) {
    if (json is! Map) return null;
    final type = FieldType.parse(json['type']), id = json['id'], label = json['label'];
    if (type == null || id is! String || label is! String) return null;
    final options = json['options'];
    return DiagnosisField(
      id: id, type: type, label: label, required: json['required'] == true,
      options: options is List ? [for (final option in options) ?DiagnosisOption.tryParse(option)] : const [],
      min: json['min'] is num ? json['min'] as num : -1000000000,
      max: json['max'] is num ? json['max'] as num : 1000000000,
      maxLength: json['maxLength'] is num ? (json['maxLength'] as num).toInt() : 1000,
      maxRows: json['maxRows'] is num ? (json['maxRows'] as num).toInt() : 64,
      noteMaxLength: json['noteMaxLength'] is num ? (json['noteMaxLength'] as num).toInt() : 300,
    );
  }

  final String id;
  final FieldType type;
  final String label;

  /// Enforced when the form is completed, not while it is a draft.
  final bool required;

  /// The choices of a choice or multi_choice field, or the findings of a tooth_findings field.
  final List<DiagnosisOption> options;
  final num min, max;
  final int maxLength;
  final int maxRows;
  final int noteMaxLength;

  DiagnosisOption? option(String value) {
    for (final option in options) {
      if (option.value == value) return option;
    }
    return null;
  }
}

class DiagnosisSection {
  const DiagnosisSection({required this.id, required this.title, required this.fields});

  static DiagnosisSection? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], title = json['title'], fields = json['fields'];
    if (id is! String || title is! String || fields is! List) return null;
    return DiagnosisSection(id: id, title: title, fields: [for (final field in fields) ?DiagnosisField.tryParse(field)]);
  }

  final String id;
  final String title;
  final List<DiagnosisField> fields;
}

/// A form's questions, as the server stores them. A form keeps the template version it was started with.
class DiagnosisTemplate {
  const DiagnosisTemplate({required this.id, required this.code, required this.version, required this.name,
    this.builtIn = false, this.latest = true, this.reviewed = false, required this.sections});

  /// Null for a template that is not readable.
  static DiagnosisTemplate? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], code = json['code'], version = json['version'], name = json['name'];
    final definition = json['definition'];
    if (id is! String || code is! String || version is! num || name is! String || definition is! Map) return null;
    final sections = definition['sections'];
    return DiagnosisTemplate(
      id: id, code: code, version: version.toInt(), name: name, builtIn: json['builtIn'] == true,
      latest: json['latest'] != false, reviewed: definition['reviewed'] == true,
      sections: sections is List ? [for (final section in sections) ?DiagnosisSection.tryParse(section)] : const [],
    );
  }

  final String id;
  final String code;
  final int version;
  final String name;
  final bool builtIn;

  /// The highest version of its code that the clinic can use. A new form starts from this one.
  final bool latest;

  /// False while the wording is a draft the dentists have not reviewed.
  final bool reviewed;
  final List<DiagnosisSection> sections;

  List<DiagnosisField> get fields => [for (final section in sections) ...section.fields];

  DiagnosisField? field(String id) {
    for (final field in fields) {
      if (field.id == id) return field;
    }
    return null;
  }
}

/// One row of a tooth_findings answer: the finding (an option value) for one tooth, with an optional note.
class DiagnosisFinding {
  const DiagnosisFinding({required this.tooth, required this.finding, this.note});

  static DiagnosisFinding? tryParse(Object? json) {
    if (json is! Map) return null;
    final tooth = json['tooth'], finding = json['finding'], note = json['note'];
    if (tooth is! String || finding is! String) return null;
    return DiagnosisFinding(tooth: tooth, finding: finding, note: note is String ? note : null);
  }

  final String tooth;
  final String finding;
  final String? note;

  Map<String, Object> toJson() => {
    'tooth': tooth, 'finding': finding, if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
  };
}

/// The rows of a tooth_findings answer; anything that is not a row is left out.
List<DiagnosisFinding> findingsOf(Object? value) =>
    value is List ? [for (final row in value) ?DiagnosisFinding.tryParse(row)] : const [];

/// How many findings an answers object holds: the rows of every list of {tooth, finding} rows.
int countFindings(Map<String, Object?> answers) => [
  for (final value in answers.values) if (value is List) ...findingsOf(value),
].length;

/// Whether an answer counts as given: an empty text or list is as good as none.
bool isAnswered(Object? value) => switch (value) {
  null => false,
  String text => text.trim().isNotEmpty,
  List list => list.isNotEmpty,
  _ => true,
};

/// A form in the patient's list: no answers, so the number of findings is known only when the store can count them.
class DiagnosisFormSummary {
  const DiagnosisFormSummary({required this.id, this.visitId, required this.templateId, required this.templateCode,
    required this.templateVersion, this.completedAt, required this.version, required this.createdAt,
    required this.updatedAt, this.findingsCount});

  /// [local] turns the server's instant into clinic-local time.
  factory DiagnosisFormSummary.fromJson(Map json, DateTime Function(DateTime instant) local) => DiagnosisFormSummary(
    id: json['id'] as String,
    visitId: json['visitId'] as String?,
    templateId: json['templateId'] as String,
    templateCode: json['templateCode'] as String,
    templateVersion: (json['templateVersion'] as num).toInt(),
    completedAt: json['completedAt'] == null ? null : local(DateTime.parse(json['completedAt'] as String)),
    version: (json['version'] as num).toInt(),
    createdAt: local(DateTime.parse(json['createdAt'] as String)),
    updatedAt: local(DateTime.parse(json['updatedAt'] as String)),
  );

  final String id;
  final String? visitId;
  final String templateId;
  final String templateCode;
  final int templateVersion;

  /// Null while the form is a draft.
  final DateTime? completedAt;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Null when the list does not say.
  final int? findingsCount;

  bool get completed => completedAt != null;
}

/// One form with its answers, keyed by field id. A field that was not answered is absent.
class DiagnosisForm {
  const DiagnosisForm({required this.id, required this.patientId, this.visitId, required this.templateId,
    required this.templateCode, required this.templateVersion, required this.answers, this.completedAt,
    required this.version, required this.createdAt, required this.updatedAt});

  factory DiagnosisForm.fromJson(Map json, DateTime Function(DateTime instant) local) {
    final answers = json['answers'];
    return DiagnosisForm(
      id: json['id'] as String,
      patientId: json['patientId'] as String,
      visitId: json['visitId'] as String?,
      templateId: json['templateId'] as String,
      templateCode: json['templateCode'] as String,
      templateVersion: (json['templateVersion'] as num).toInt(),
      answers: answers is Map ? {for (final entry in answers.entries) entry.key as String: entry.value} : const {},
      completedAt: json['completedAt'] == null ? null : local(DateTime.parse(json['completedAt'] as String)),
      version: (json['version'] as num).toInt(),
      createdAt: local(DateTime.parse(json['createdAt'] as String)),
      updatedAt: local(DateTime.parse(json['updatedAt'] as String)),
    );
  }

  final String id;
  final String patientId;
  final String? visitId;
  final String templateId;
  final String templateCode;
  final int templateVersion;
  final Map<String, Object?> answers;
  final DateTime? completedAt;

  /// 1 or more; the next save sends this version.
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get completed => completedAt != null;

  DiagnosisFormSummary get summary => DiagnosisFormSummary(id: id, visitId: visitId, templateId: templateId,
      templateCode: templateCode, templateVersion: templateVersion, completedAt: completedAt, version: version,
      createdAt: createdAt, updatedAt: updatedAt, findingsCount: countFindings(answers));
}

/// What the server checks of an answers object, in a simplified form for the demo store: only the template's own
/// fields, values of the right type and among the options, text and notes within their limits, a number inside its
/// range, no tooth and finding listed twice, and the required fields only when [complete]. Returns the id of the
/// first field that fails, or null when the answers are fine.
String? answersProblem(DiagnosisTemplate template, Map<String, Object?> answers, {required bool complete}) {
  for (final key in answers.keys) {
    if (template.field(key) == null) return key;
  }
  for (final field in template.fields) {
    final value = answers[field.id];
    if (!isAnswered(value)) {
      if (complete && field.required) return field.id;
      continue;
    }
    final ok = switch (field.type) {
      FieldType.choice => value is String && field.option(value) != null,
      FieldType.multiChoice => value is List &&
          value.every((item) => item is String && field.option(item) != null) && value.toSet().length == value.length,
      FieldType.number => value is num && value >= field.min && value <= field.max,
      FieldType.text => value is String && value.trim().length <= field.maxLength,
      FieldType.date => value is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) &&
          DateTime.tryParse(value) != null,
      FieldType.tooth => value is String && Fdi.parse(value) == value,
      FieldType.toothFindings => _findingsFine(field, value),
    };
    if (!ok) return field.id;
  }
  return null;
}

bool _findingsFine(DiagnosisField field, Object? value) {
  if (value is! List || value.length > field.maxRows) return false;
  final rows = findingsOf(value);
  if (rows.length != value.length) return false;
  final seen = <String>{};
  for (final row in rows) {
    final note = row.note?.trim() ?? '';
    if (Fdi.parse(row.tooth) != row.tooth || field.option(row.finding) == null || note.length > field.noteMaxLength ||
        !seen.add('${row.tooth} ${row.finding}')) {
      return false;
    }
  }
  return true;
}

/// The built-in dental set as the server seeds it (migration V28, code DENTAL, version 1), so the demo shows the
/// real sections and wording. The wording is a draft for the two dentists to review (`reviewed` is false).
const dentalTemplateId = '8b0f6c3e-5a1d-4e7b-9c24-d1a9e0000001';

// i18n-ignore-start: demo copy of the server's template
const _dentalDefinition = <String, Object?>{
  'reviewed': false,
  'sections': [
    {'id': 'complaint', 'title': 'الشكوى الرئيسية', 'fields': [
      {'id': 'chiefComplaint', 'type': 'text', 'label': 'الشكوى بكلام المريض', 'required': true, 'maxLength': 500},
      {'id': 'duration', 'type': 'choice', 'label': 'منذ متى؟', 'options': [
        {'value': 'TODAY', 'label': 'اليوم'},
        {'value': 'DAYS', 'label': 'أيام'},
        {'value': 'WEEKS', 'label': 'أسابيع'},
        {'value': 'MONTHS', 'label': 'أشهر'},
        {'value': 'OVER_YEAR', 'label': 'أكثر من سنة'}]},
      {'id': 'pain', 'type': 'choice', 'label': 'شدة الألم', 'options': [
        {'value': 'NONE', 'label': 'لا يوجد'},
        {'value': 'MILD', 'label': 'خفيف'},
        {'value': 'MODERATE', 'label': 'متوسط'},
        {'value': 'SEVERE', 'label': 'شديد'}]},
      {'id': 'painKind', 'type': 'multi_choice', 'label': 'نوع الألم', 'options': [
        {'value': 'ON_COLD', 'label': 'عند البارد'},
        {'value': 'ON_HEAT', 'label': 'عند الساخن'},
        {'value': 'ON_BITING', 'label': 'عند العض'},
        {'value': 'SPONTANEOUS', 'label': 'عفوي'},
        {'value': 'AT_NIGHT', 'label': 'ليلًا'}]},
    ]},
    {'id': 'examination', 'title': 'الفحص السريري', 'fields': [
      {'id': 'extraOral', 'type': 'text', 'label': 'الفحص خارج الفم', 'maxLength': 500},
      {'id': 'softTissue', 'type': 'text', 'label': 'الأنسجة الرخوة', 'maxLength': 500},
      {'id': 'oralHygiene', 'type': 'choice', 'label': 'نظافة الفم', 'options': [
        {'value': 'GOOD', 'label': 'جيدة'},
        {'value': 'FAIR', 'label': 'متوسطة'},
        {'value': 'POOR', 'label': 'سيئة'}]},
      {'id': 'gums', 'type': 'choice', 'label': 'اللثة', 'options': [
        {'value': 'HEALTHY', 'label': 'سليمة'},
        {'value': 'GINGIVITIS', 'label': 'التهاب لثة'},
        {'value': 'PERIODONTITIS', 'label': 'التهاب نسج داعمة'}]},
      {'id': 'mobility', 'type': 'choice', 'label': 'حركة الأسنان', 'options': [
        {'value': 'NONE', 'label': 'لا توجد'},
        {'value': 'MILD', 'label': 'خفيفة'},
        {'value': 'MODERATE', 'label': 'متوسطة'},
        {'value': 'SEVERE', 'label': 'شديدة'}]},
      {'id': 'bite', 'type': 'text', 'label': 'الإطباق', 'maxLength': 300},
    ]},
    {'id': 'teeth', 'title': 'تشخيص الأسنان', 'fields': [
      {'id': 'teethFindings', 'type': 'tooth_findings', 'label': 'تشخيص كل سن', 'maxRows': 64, 'noteMaxLength': 300,
        'options': [
          {'value': 'CARIES_SUPERFICIAL', 'label': 'نخر سطحي', 'suggestsState': 'CARIES'},
          {'value': 'CARIES_MODERATE', 'label': 'نخر متوسط', 'suggestsState': 'CARIES'},
          {'value': 'CARIES_DEEP', 'label': 'نخر عميق', 'suggestsState': 'CARIES'},
          {'value': 'PULPITIS_REVERSIBLE', 'label': 'التهاب لب عكوس', 'suggestsState': 'CARIES'},
          {'value': 'PULPITIS_IRREVERSIBLE', 'label': 'التهاب لب غير عكوس', 'suggestsState': 'CARIES'},
          {'value': 'PULP_NECROSIS', 'label': 'نخر لب', 'suggestsState': 'CARIES'},
          {'value': 'APICAL_PERIODONTITIS', 'label': 'التهاب حول الذروة'},
          {'value': 'FRACTURE', 'label': 'كسر', 'suggestsState': 'FRACTURED'},
          {'value': 'NEEDS_EXTRACTION', 'label': 'يحتاج قلع', 'suggestsState': 'EXTRACTION_NEEDED'},
          {'value': 'IMPACTED', 'label': 'سن مطمور', 'suggestsState': 'IMPACTED'}]},
    ]},
    {'id': 'radiographic', 'title': 'الفحص الشعاعي', 'fields': [
      {'id': 'radiographKinds', 'type': 'multi_choice', 'label': 'نوع الصورة', 'options': [
        {'value': 'PERIAPICAL', 'label': 'ذروية'},
        {'value': 'BITEWING', 'label': 'جناحية'},
        {'value': 'PANORAMIC', 'label': 'بانورامية'}]},
      {'id': 'radiographFindings', 'type': 'text', 'label': 'الموجودات الشعاعية', 'maxLength': 1000},
    ]},
    {'id': 'plan', 'title': 'الخطة', 'fields': [
      {'id': 'plan', 'type': 'text', 'label': 'الخطة المقترحة', 'maxLength': 2000},
    ]},
  ],
};

/// The demo store's copy of the built-in dental set.
final dentalTemplate = DiagnosisTemplate.tryParse({
  'id': dentalTemplateId, 'code': 'DENTAL', 'version': 1, 'name': 'التشخيص السني', 'builtIn': true, 'latest': true,
  'definition': _dentalDefinition,
})!;
// i18n-ignore-end
