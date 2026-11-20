/// Assistant API types. The wire names mirror backend/openapi.yaml.
library;

enum AssistantScreen {
  today('TODAY'),
  patientSearch('PATIENT_SEARCH'),
  patientRecord('PATIENT_RECORD'),
  patientCreate('PATIENT_CREATE'),
  patientEdit('PATIENT_EDIT'),
  bookingCreate('BOOKING_CREATE');

  const AssistantScreen(this.wire);
  final String wire;

  static AssistantScreen? parse(Object? value) {
    for (final screen in values) {
      if (screen.wire == value) return screen;
    }
    return null;
  }
}

enum AssistantField {
  date('DATE', 'date'),
  time('TIME', 'time'),
  query('QUERY', 'query'),
  name('NAME', 'name'),
  phone('PHONE', 'phone');

  const AssistantField(this.wire, this.key);
  final String wire;

  /// Key in the draft's `fields` object.
  final String key;

  static AssistantField? parse(Object? value) {
    for (final field in values) {
      if (field.wire == value) return field;
    }
    return null;
  }
}

enum AssistantStatus { draft, needsClarification, unsupported }

String isoDate(DateTime day) => '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

/// What the doctor is looking at when the press starts. Never holds field values.
class AssistantContext {
  const AssistantContext(this.screen, {this.filledFields = const {}, this.patientId, this.viewedDate});

  final AssistantScreen screen;
  final Set<AssistantField> filledFields;
  final String? patientId;
  final DateTime? viewedDate;

  Map<String, Object> toJson() => {
    'screen': screen.wire,
    if (filledFields.isNotEmpty) 'filledFields': [for (final field in filledFields) field.wire],
    if (patientId != null) 'patientId': patientId!,
    if (viewedDate != null) 'viewedDate': isoDate(viewedDate!),
  };
}

class AssistantDraft {
  const AssistantDraft({required this.target, this.patientId, this.patientMatch, this.fields = const {},
    this.missing = const {}, this.assumed = const {}});

  factory AssistantDraft.fromJson(Map json) {
    final values = json['fields'] is Map ? json['fields'] as Map : const {};
    return AssistantDraft(
      target: AssistantScreen.parse(json['target']) ?? AssistantScreen.today,
      patientId: json['patientId'] as String?,
      patientMatch: json['patientMatch'] as String?,
      fields: {
        for (final field in AssistantField.values)
          if (values[field.key] is String) field: values[field.key] as String,
      },
      missing: _fieldSet(json['missingFields']),
      assumed: _fieldSet(json['assumedFields']),
    );
  }

  final AssistantScreen target;
  final String? patientId;

  /// EXISTING, NEW, or null when the request named no patient.
  final String? patientMatch;
  final Map<AssistantField, String> fields;
  final Set<AssistantField> missing;
  final Set<AssistantField> assumed;

  bool get newPatient => patientMatch == 'NEW';

  DateTime? get date {
    final value = fields[AssistantField.date];
    return value == null ? null : DateTime.tryParse(value);
  }

  /// Clinic-local arrival time as (hour, minute).
  ({int hour, int minute})? get time {
    final parts = fields[AssistantField.time]?.split(':');
    if (parts == null || parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null || hour > 23 || minute > 59) return null;
    return (hour: hour, minute: minute);
  }

  AssistantDraft withExistingPatient(String id) => AssistantDraft(target: target, patientId: id,
    patientMatch: 'EXISTING', missing: missing.difference({AssistantField.name, AssistantField.phone}),
    assumed: assumed, fields: {
      for (final entry in fields.entries)
        if (entry.key != AssistantField.name && entry.key != AssistantField.phone) entry.key: entry.value,
    });

  AssistantDraft asNewPatient() => AssistantDraft(target: target, patientMatch: 'NEW', fields: fields,
    missing: {...missing, if (fields[AssistantField.phone] == null) AssistantField.phone}, assumed: assumed);

  static Set<AssistantField> _fieldSet(Object? values) => {
    if (values is List)
      for (final value in values)
        if (AssistantField.parse(value) != null) AssistantField.parse(value)!,
  };
}

class AssistantChoice {
  const AssistantChoice({required this.kind, this.patientId, this.name, this.phone, this.action, this.label});

  factory AssistantChoice.fromJson(Map json) => AssistantChoice(
    kind: json['kind'] as String? ?? '', patientId: json['patientId'] as String?,
    name: json['name'] as String?, phone: json['phone'] as String?,
    action: json['action'] as String?, label: json['label'] as String?);

  /// PATIENT, NEW_PATIENT, or ACTION.
  final String kind;
  final String? patientId;
  final String? name;
  final String? phone;
  final String? action;
  final String? label;
}

class AssistantResult {
  const AssistantResult({required this.requestId, required this.status, this.heard = '', this.reason,
    this.draft, this.choices = const []});

  factory AssistantResult.fromJson(Map json) => AssistantResult(
    requestId: json['requestId'] as String? ?? '',
    status: switch (json['status']) {
      'DRAFT' => AssistantStatus.draft,
      'NEEDS_CLARIFICATION' => AssistantStatus.needsClarification,
      _ => AssistantStatus.unsupported,
    },
    heard: json['heard'] as String? ?? '',
    reason: json['reason'] as String?,
    draft: json['draft'] is Map ? AssistantDraft.fromJson(json['draft'] as Map) : null,
    choices: [
      if (json['choices'] is List)
        for (final choice in json['choices'] as List)
          if (choice is Map) AssistantChoice.fromJson(choice),
    ],
  );

  final String requestId;
  final AssistantStatus status;
  final String heard;
  final String? reason;
  final AssistantDraft? draft;
  final List<AssistantChoice> choices;
}

class AssistantCapabilities {
  const AssistantCapabilities({required this.enabled, required this.audioInput});

  factory AssistantCapabilities.fromJson(Map json) => AssistantCapabilities(
    enabled: json['enabled'] == true, audioInput: json['audioInput'] == true);

  static const off = AssistantCapabilities(enabled: false, audioInput: false);

  final bool enabled;
  final bool audioInput;
}
