/// Assistant API types. The wire names mirror backend/openapi.yaml.
library;

import '../l10n/app_strings.dart';

enum AssistantScreen {
  today('TODAY'),
  patientSearch('PATIENT_SEARCH'),
  patientRecord('PATIENT_RECORD'),
  patientCreate('PATIENT_CREATE'),
  patientEdit('PATIENT_EDIT'),
  bookingCreate('BOOKING_CREATE'),
  more('MORE'),
  medicalHistoryEdit('MEDICAL_HISTORY_EDIT'),
  appointmentStatus('APPOINTMENT_STATUS'),
  appointmentReschedule('APPOINTMENT_RESCHEDULE'),
  visitCreate('VISIT_CREATE'),
  paymentCreate('PAYMENT_CREATE'),
  statistics('STATISTICS');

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
  phone('PHONE', 'phone'),
  sex('SEX', 'sex'),
  birthDate('BIRTH_DATE', 'birthDate'),
  age('AGE', 'age'),
  address('ADDRESS', 'address'),
  occupation('OCCUPATION', 'occupation'),
  referralSource('REFERRAL_SOURCE', 'referralSource'),
  notes('NOTES', 'notes'),
  conditions('CONDITIONS', 'conditions'),
  medications('MEDICATIONS', 'medications'),
  details('DETAILS', 'details'),
  status('STATUS', 'status'),
  reason('REASON', 'reason'),
  note('NOTE', 'note'),
  procedures('PROCEDURES', 'procedures'),
  section('SECTION', 'section'),
  amount('AMOUNT', 'amount'),
  currency('CURRENCY', 'currency'),
  method('METHOD', 'method'),
  period('PERIOD', 'period');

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

/// The part of a patient record an assistant draft can open at (D29).
enum RecordSection {
  medical('MEDICAL'),
  appointments('APPOINTMENTS'),
  visits('VISITS');

  const RecordSection(this.wire);
  final String wire;

  static RecordSection? parse(Object? value) {
    for (final section in values) {
      if (section.wire == value) return section;
    }
    return null;
  }
}

/// DRAFT opens a screen; NEEDS_CLARIFICATION asks the doctor to choose; ANSWER shows server-written text.
enum AssistantStatus { draft, needsClarification, answer }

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
    this.missing = const {}, this.assumed = const {}, this.appointmentId});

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
      appointmentId: json['appointmentId'] as String?,
    );
  }

  final AssistantScreen target;
  final String? patientId;

  /// EXISTING, NEW, or null when the request named no patient.
  final String? patientMatch;
  final Map<AssistantField, String> fields;
  final Set<AssistantField> missing;
  final Set<AssistantField> assumed;

  /// The arrival a reschedule draft is about. Null after a patient choice: the destination then
  /// takes that patient's next booked arrival.
  final String? appointmentId;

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
    assumed: assumed, appointmentId: appointmentId, fields: {
      for (final entry in fields.entries)
        if (entry.key != AssistantField.name && entry.key != AssistantField.phone) entry.key: entry.value,
    });

  AssistantDraft asNewPatient() => AssistantDraft(target: target, patientMatch: 'NEW', fields: fields,
    // A booking takes a new patient without a phone (D73); the patient form does not.
    missing: {...missing, if (target != AssistantScreen.bookingCreate && fields[AssistantField.phone] == null)
      AssistantField.phone}, assumed: assumed,
    appointmentId: appointmentId);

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

/// One line of an answer: a capability with example phrases, or a row of data.
class AssistantAnswerItem {
  const AssistantAnswerItem({required this.title, this.detail, this.examples = const []});

  factory AssistantAnswerItem.fromJson(Map json) => AssistantAnswerItem(
    title: json['title'] as String? ?? '',
    detail: json['detail'] as String?,
    examples: [
      if (json['examples'] is List)
        for (final example in json['examples'] as List)
          if (example is String && example.trim().isNotEmpty) example,
    ],
  );

  final String title;
  final String? detail;

  /// Phrases the doctor can tap to send as written.
  final List<String> examples;
}

/// Text written by the server, never by the model.
class AssistantAnswer {
  const AssistantAnswer({required this.kind, required this.title, required this.text, this.items = const [],
    this.actionLabel, this.actionDraft});

  factory AssistantAnswer.fromJson(Map json) {
    final action = json['action'] is Map ? json['action'] as Map : null;
    return AssistantAnswer(
      kind: json['kind'] as String? ?? 'NOT_UNDERSTOOD',
      title: json['title'] as String? ?? '',
      text: json['text'] as String? ?? '',
      items: _items(json['items']),
      actionLabel: action?['label'] as String?,
      actionDraft: action?['draft'] is Map ? AssistantDraft.fromJson(action!['draft'] as Map) : null,
    );
  }

  /// Shown when a result carries no usable answer.
  static AssistantAnswer get notUnderstood => AssistantAnswer(kind: 'NOT_UNDERSTOOD',
      title: appStrings.assistantNotUnderstoodTitle, text: appStrings.assistantNotUnderstoodText);

  /// HELP, DATA, GREETING, THANKS, MEDICAL_DECLINED, OUT_OF_SCOPE, NOT_UNDERSTOOD, NO_SPEECH, or PATIENT_NOT_FOUND.
  final String kind;
  final String title;
  final String text;
  final List<AssistantAnswerItem> items;

  /// Optional button that opens a screen.
  final String? actionLabel;
  final AssistantDraft? actionDraft;

  bool get hasAction => actionLabel != null && actionDraft != null;
}

/// Another request heard in the same utterance. Running it sends [heard] again with [action].
class AssistantFollowUp {
  const AssistantFollowUp({required this.action, required this.label, required this.heard});

  factory AssistantFollowUp.fromJson(Map json) => AssistantFollowUp(action: json['action'] as String? ?? '',
      label: json['label'] as String? ?? '', heard: json['heard'] as String? ?? '');

  final String action;
  final String label;
  final String heard;
}

class AssistantResult {
  const AssistantResult({required this.requestId, required this.status, this.heard = '', this.reason,
    this.draft, this.choices = const [], this.answer, this.question, this.followUps = const []});

  factory AssistantResult.fromJson(Map json) => AssistantResult(
    requestId: json['requestId'] as String? ?? '',
    status: switch (json['status']) {
      'DRAFT' => AssistantStatus.draft,
      'NEEDS_CLARIFICATION' => AssistantStatus.needsClarification,
      _ => AssistantStatus.answer,
    },
    heard: json['heard'] as String? ?? '',
    reason: json['reason'] as String?,
    draft: json['draft'] is Map ? AssistantDraft.fromJson(json['draft'] as Map) : null,
    choices: [
      if (json['choices'] is List)
        for (final choice in json['choices'] as List)
          if (choice is Map) AssistantChoice.fromJson(choice),
    ],
    answer: json['answer'] is Map ? AssistantAnswer.fromJson(json['answer'] as Map) : null,
    question: json['question'] is Map ? Map<String, Object?>.from(json['question'] as Map) : null,
    followUps: [
      if (json['followUps'] is List)
        for (final followUp in json['followUps'] as List)
          if (followUp is Map) AssistantFollowUp.fromJson(followUp),
    ],
  );

  final String requestId;
  final AssistantStatus status;
  final String heard;
  final String? reason;
  final AssistantDraft? draft;
  final List<AssistantChoice> choices;
  final AssistantAnswer? answer;

  /// A clinic-data question about one of [choices]; send it back with the picked patient.
  final Map<String, Object?>? question;
  final List<AssistantFollowUp> followUps;
}

List<AssistantAnswerItem> _items(Object? values) => [
  if (values is List)
    for (final value in values)
      if (value is Map) AssistantAnswerItem.fromJson(value),
];

class AssistantCapabilities {
  const AssistantCapabilities({required this.enabled, required this.audioInput, this.help = const []});

  factory AssistantCapabilities.fromJson(Map json) => AssistantCapabilities(
    enabled: json['enabled'] == true, audioInput: json['audioInput'] == true, help: _items(json['help']));

  static const off = AssistantCapabilities(enabled: false, audioInput: false);

  final bool enabled;
  final bool audioInput;

  /// What the assistant can do, as the server lists it.
  final List<AssistantAnswerItem> help;
}
