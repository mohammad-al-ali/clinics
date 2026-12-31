import 'dart:async';
import 'legal.dart' show LegalDocuments;
import 'clinic_lists.dart';
export 'clinic_lists.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

import 'api.dart' show ApiFailure, apiMessage;
import 'codes.dart';
import 'diagnosis.dart';
import 'expenses.dart';
import 'letterhead.dart';
import 'l10n/app_strings.dart';
import 'money.dart';
import 'prescriptions.dart';
import 'price_list.dart';

class Patient {
  const Patient(this.id, this.name, this.phone, {this.version = 0, this.sex, this.birthDate,
    this.birthDateEstimated = false, this.address, this.occupation, this.referralSource, this.notes,
    this.alerts = const [], this.medicalHistoryRecorded = false});

  final String id;
  final String name;

  /// Empty for a patient booked without one (D73).
  final String phone;
  final int version;
  final Sex? sex;
  final DateTime? birthDate;

  /// The doctor entered an age, so the date is approximate.
  final bool birthDateEstimated;
  final String? address;
  final String? occupation;
  final ReferralSource? referralSource;
  final String? notes;

  /// Red then amber conditions from the medical history (D25).
  final List<MedicalCondition> alerts;
  final bool medicalHistoryRecorded;

  /// Sex or birth date is missing, as after a quick booking (D24).
  bool get profileIncomplete => sex == null || birthDate == null;

  /// Whole years on [today], or null without a birth date.
  int? ageOn(DateTime today) {
    final birth = birthDate;
    if (birth == null) return null;
    var years = today.year - birth.year;
    if (today.month < birth.month || (today.month == birth.month && today.day < birth.day)) years--;
    return years < 0 ? 0 : years;
  }

  /// «35 سنة · أنثى», or «35 سنة تقريبًا» for an estimated age; empty when both are unknown.
  String summary(DateTime today) {
    final age = ageOn(today);
    return [
      if (age != null) birthDateEstimated ? appStrings.patientSummaryAgeAbout(age) : appStrings.patientSummaryAge(age),
      if (sex != null) sex!.label,
    ].join(' · ');
  }

  factory Patient.fromJson(Map input) => Patient(
      input['id'] as String, input['name'] as String, input['phone'] as String? ?? '',
      version: input['version'] as int,
      sex: Sex.parse(input['sex']),
      birthDate: input['birthDate'] is String ? DateTime.parse(input['birthDate'] as String) : null,
      birthDateEstimated: input['birthDateEstimated'] == true,
      address: input['address'] as String?,
      occupation: input['occupation'] as String?,
      referralSource: ReferralSource.parse(input['referralSource']),
      notes: input['notes'] as String?,
      alerts: MedicalCondition.alertsOf(MedicalCondition.parseAll(input['alerts'])),
      medicalHistoryRecorded: input['medicalHistoryRecorded'] == true);

  Patient withMedical(List<MedicalCondition> alerts, {required bool recorded}) => Patient(id, name, phone,
      version: version, sex: sex, birthDate: birthDate, birthDateEstimated: birthDateEstimated, address: address,
      occupation: occupation, referralSource: referralSource, notes: notes, alerts: alerts,
      medicalHistoryRecorded: recorded);
}

/// The optional medical history (D25). Version 0 until the first save.
class MedicalHistory {
  const MedicalHistory({required this.recorded, this.conditions = const [], this.medications, this.details,
    this.reviewedAt, this.version = 0, this.otherConditions = const [], this.allergies = const []});

  factory MedicalHistory.fromJson(Map input) => MedicalHistory(
    recorded: input['recorded'] == true,
    conditions: MedicalCondition.parseAll(input['conditions']),
    medications: input['medications'] as String?,
    details: input['details'] as String?,
    reviewedAt: input['reviewedAt'] is String ? DateTime.parse(input['reviewedAt'] as String) : null,
    version: input['version'] as int? ?? 0,
    otherConditions: [for (final name in input['otherConditions'] as List? ?? const []) name as String],
    allergies: [for (final entry in input['allergies'] as List? ?? const []) Map<String, dynamic>.from(entry as Map)],
  );

  static const none = MedicalHistory(recorded: false);

  final bool recorded;

  /// Empty after a save means «لا توجد حالات معروفة».
  final List<MedicalCondition> conditions;
  final String? medications;
  final String? details;
  final DateTime? reviewedAt;
  final int version;

  /// Diseases added by name (D99).
  final List<String> otherConditions;

  /// The allergy entries as the server holds them, sent back unchanged by a save.
  final List<Map<String, dynamic>> allergies;

  static bool _named(Map<String, dynamic> entry) => entry['class'] == 'ALLERGY_OTHER' && entry['note'] is String;

  /// Allergies added by name: the ALLERGY_OTHER entries that carry one.
  List<String> get allergyNames => [for (final entry in allergies) if (_named(entry)) entry['note'] as String];

  /// The entries to save when the named allergies are [names]: the rest stay, and a kept name keeps its details.
  List<Map<String, dynamic>> allergiesNamed(Iterable<String> names) => [
    for (final entry in allergies) if (!_named(entry)) entry,
    for (final name in names)
      allergies.firstWhere((entry) => _named(entry) && entry['note'] == name,
          orElse: () => {'class': 'ALLERGY_OTHER', 'note': name}),
  ];

  List<MedicalCondition> get alerts => MedicalCondition.alertsOf(conditions);
}

/// Compares names as the server does: hamza forms, ة/ه, ى/ي, diacritics, and spaces are folded.
String foldName(String value) => value.trim()
    // i18n-ignore-start: Arabic letter folding for name matching
    .replaceAll(RegExp('[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp('[ىئ]'), 'ي')
    .replaceAll('ؤ', 'و')
    // i18n-ignore-end
    .replaceAll(RegExp(r'\s+'), ' ')
    .toLowerCase();

/// What the full patient form saves (D24). Name, phone, sex, and birth date are required.
class PatientDetails {
  const PatientDetails({required this.name, this.phone = '', required this.sex, this.birthDate,
    this.birthDateEstimated = false, this.address, this.occupation, this.referralSource, this.notes});

  final String name;
  final String phone;
  final Sex sex;
  final DateTime? birthDate;
  final bool birthDateEstimated;
  final String? address;
  final String? occupation;
  final ReferralSource? referralSource;
  final String? notes;

  static String? _optional(String? value) => value == null || value.trim().isEmpty ? null : value.trim();

  Map<String, Object> toJson() => {
    'name': name.trim(),
    'phone': phone.trim(),
    'sex': sex.wire,
    if (birthDate case final date?) 'birthDate': '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    'birthDateEstimated': birthDate != null && birthDateEstimated,
    if (_optional(address) != null) 'address': _optional(address)!,
    if (_optional(occupation) != null) 'occupation': _optional(occupation)!,
    if (referralSource != null) 'referralSource': referralSource!.wire,
    if (_optional(notes) != null) 'notes': _optional(notes)!,
  };

  Patient applyTo(String id, {int version = 0}) => Patient(id, name.trim(), phone.trim(), version: version,
      sex: sex, birthDate: birthDate == null ? null : DateTime(birthDate!.year, birthDate!.month, birthDate!.day),
      birthDateEstimated: birthDateEstimated, address: _optional(address), occupation: _optional(occupation),
      referralSource: referralSource, notes: _optional(notes));
}

class Arrival {
  const Arrival(this.patient, this.at, {this.id = '', this.status = ArrivalStatus.booked, this.version = 0,
    this.reason, this.note, this.statusNote, this.visitRecorded = false, List<MedicalCondition>? alerts,
    bool? profileIncomplete}) : _alerts = alerts, _incomplete = profileIncomplete;

  /// [local] turns the server's instant into clinic-local time.
  factory Arrival.fromJson(Map item, DateTime Function(DateTime instant) local) => Arrival(
    Patient(item['patientId'] as String, item['patientName'] as String, item['patientPhone'] as String? ?? ''),
    local(DateTime.parse(item['arrivalAt'] as String)),
    id: item['id'] as String,
    status: ArrivalStatus.parse(item['status']) ?? ArrivalStatus.booked,
    version: item['version'] as int,
    reason: AppointmentReason.textOf(item['reason']),
    note: item['note'] as String?,
    statusNote: item['statusNote'] as String?,
    visitRecorded: item['visitRecorded'] == true,
    alerts: MedicalCondition.alertsOf(MedicalCondition.parseAll(item['patientAlerts'])),
    profileIncomplete: item['patientProfileIncomplete'] == true,
  );

  final Patient patient;
  final DateTime at;
  final String id;
  final ArrivalStatus status;
  final int version;

  /// Why the patient is coming, as it was typed or chosen (D69).
  final String? reason;
  final String? note;

  /// The optional reason given when the arrival was cancelled.
  final String? statusNote;

  /// Day list only: the patient already has a visit recorded that day.
  final bool visitRecorded;
  final List<MedicalCondition>? _alerts;
  final bool? _incomplete;

  /// The day list carries these without the full patient record.
  List<MedicalCondition> get alerts => _alerts ?? patient.alerts;
  bool get profileIncomplete => _incomplete ?? patient.profileIncomplete;

  /// The same arrival after a change. A new [status] replaces [statusNote], as on the server.
  Arrival copyWith({Patient? patient, DateTime? at, ArrivalStatus? status, int? version, String? statusNote,
      bool? visitRecorded}) =>
      Arrival(patient ?? this.patient, at ?? this.at, id: id, status: status ?? this.status,
          version: version ?? this.version, reason: reason, note: note,
          statusNote: status == null ? this.statusNote : statusNote,
          visitRecorded: visitRecorded ?? this.visitRecorded, alerts: _alerts, profileIncomplete: _incomplete);
}

/// Clinic activity over inclusive clinic-local days (at most 93).
class ClinicActivity {
  const ClinicActivity({required this.from, required this.to, this.booked = 0, this.arrived = 0, this.cancelled = 0,
    this.noShow = 0, this.visits = 0, this.newPatients = 0, this.collected = const {}});

  factory ClinicActivity.fromJson(Map json) {
    final counts = json['appointments'] as Map;
    return ClinicActivity(
      from: DateTime.parse(json['from'] as String), to: DateTime.parse(json['to'] as String),
      booked: counts['booked'] as int, arrived: counts['arrived'] as int, cancelled: counts['cancelled'] as int,
      noShow: counts['noShow'] as int, visits: json['completedVisits'] as int, newPatients: json['newPatients'] as int,
      collected: {
        for (final row in json['collected'] as List? ?? const [])
          if (Currency.parse((row as Map)['currency']) case final currency?) currency: row['amount'] as String,
      },
    );
  }

  final DateTime from;
  final DateTime to;
  final int booked;
  final int arrived;
  final int cancelled;
  final int noShow;
  final int visits;
  final int newPatients;

  /// Payments received, net of reversals, per currency. No conversion.
  final Map<Currency, String> collected;

  int get appointments => booked + arrived + cancelled + noShow;
}

/// A file attached to a patient: a PDF, JPEG, or PNG of at most 5 MiB.
class Attachment {
  const Attachment({required this.id, required this.filename, required this.mediaType, required this.sizeBytes,
    required this.createdAt});

  factory Attachment.fromJson(Map json, DateTime Function(DateTime instant) local) => Attachment(
    id: json['id'] as String,
    filename: json['filename'] as String,
    mediaType: json['mediaType'] as String,
    sizeBytes: json['sizeBytes'] as int,
    createdAt: local(DateTime.parse(json['createdAt'] as String)),
  );

  final String id;
  final String filename;
  final String mediaType;
  final int sizeBytes;
  final DateTime createdAt;

  bool get isImage => mediaType.startsWith('image/');
}

const maxAttachmentBytes = 5 * 1024 * 1024;

/// The media type from the file's first bytes, as the server decides it (the name and the type the
/// device reports are not trusted), or null for anything but PDF, JPEG, and PNG.
String? attachmentType(Uint8List bytes) {
  bool starts(List<int> signature) =>
      bytes.length >= signature.length && [for (var i = 0; i < signature.length; i++) bytes[i] == signature[i]].every((same) => same);
  if (starts([0x25, 0x50, 0x44, 0x46])) return 'application/pdf';
  if (starts([0xff, 0xd8, 0xff])) return 'image/jpeg';
  if (starts([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) return 'image/png';
  return null;
}

/// The message to show before uploading, or null when the file may be sent.
String? attachmentProblem(Uint8List bytes) {
  if (bytes.isEmpty) return appStrings.attachmentCheckEmpty;
  if (bytes.length > maxAttachmentBytes) return appStrings.attachmentCheckTooLarge;
  if (attachmentType(bytes) == null) return appStrings.attachmentCheckType;
  return null;
}

/// An amount in one currency, as text (D28).
class Money {
  const Money(this.amount, this.currency);
  final String amount;
  final Currency currency;

  Map<String, Object> toJson() => {'amount': amount, 'currency': currency.wire};
}

/// Where a treatment of the plan stands. A finished or cancelled one is closed and leaves the open list.
enum PlanStatus {
  proposed('PROPOSED'),
  accepted('ACCEPTED'),
  inProgress('IN_PROGRESS'),
  done('DONE'),
  declined('DECLINED');

  const PlanStatus(this.wire);
  final String wire;
  String get label => switch (this) {
    proposed => appStrings.planStatusProposed,
    accepted => appStrings.planStatusAccepted,
    inProgress => appStrings.planStatusInProgress,
    done => appStrings.planStatusDone,
    declined => appStrings.planStatusDeclined,
  };

  bool get open => this != done && this != declined;

  static PlanStatus parse(Object? wire) =>
      values.firstWhere((status) => status.wire == wire, orElse: () => proposed);
}

/// One treatment of a patient's plan (D97): what is done, the agreed cost, and how many sessions («مراجعات») it is
/// expected to take. The sessions done and the amounts are worked out by the server from the visits recorded as
/// sessions of it; the money fields are null for an account that may not read money.
class PlanItem {
  const PlanItem({required this.id, required this.description, this.tooth, this.procedure,
    this.status = PlanStatus.accepted, this.estimate, this.note, this.sortOrder = 0, this.visitId, this.version = 0,
    this.plannedVisits = 1, this.visitsDone = 0, this.charged, this.nextShare});

  factory PlanItem.fromJson(Map<dynamic, dynamic> item) {
    Money? money(Object? value) => value is Map
        ? Money(value['amount'] as String, Currency.parse(value['currency']) ?? Currency.syp) : null;
    return PlanItem(id: item['id'] as String, description: item['description'] as String,
        tooth: item['tooth'] as String?, procedure: item['procedure'] as String?,
        status: PlanStatus.parse(item['status']), estimate: money(item['estimate']), note: item['note'] as String?,
        sortOrder: item['sortOrder'] as int? ?? 0, visitId: item['visitId'] as String?,
        version: item['version'] as int? ?? 0, plannedVisits: item['plannedVisits'] as int? ?? 1,
        visitsDone: item['visitsDone'] as int? ?? 0, charged: money(item['charged']),
        nextShare: money(item['nextShare']));
  }

  final String id;
  final String description;
  final String? tooth;

  /// The procedure's code as the server has it, kept so a save does not clear it.
  final String? procedure;
  final PlanStatus status;

  /// The agreed cost of the whole treatment.
  final Money? estimate;
  final String? note;
  final int sortOrder;
  final String? visitId;

  /// 0 for an item the server does not have yet, then the version last read.
  final int version;
  final int plannedVisits;
  final int visitsDone;

  /// What the sessions so far charged.
  final Money? charged;

  /// What the next session would charge to spread the rest evenly; null when nothing is left.
  final Money? nextShare;

  /// The cost not charged yet, in cents; 0 without a cost.
  int get restCents {
    if (estimate == null) return 0;
    final rest = toCents(estimate!.amount) - toCents(charged?.amount ?? '0.00');
    return rest > 0 ? rest : 0;
  }

  PlanItem copyWith({String? description, String? tooth, PlanStatus? status, Money? estimate, bool clearEstimate = false,
      int? plannedVisits}) => PlanItem(id: id, description: description ?? this.description,
      tooth: tooth ?? this.tooth, procedure: procedure, status: status ?? this.status,
      estimate: clearEstimate ? null : estimate ?? this.estimate, note: note, sortOrder: sortOrder, visitId: visitId,
      version: version, plannedVisits: plannedVisits ?? this.plannedVisits, visitsDone: visitsDone, charged: charged,
      nextShare: nextShare);

  /// The whole item, which a save replaces.
  Map<String, Object?> toJson() => {
    if (tooth != null) 'tooth': tooth,
    if (procedure != null) 'procedure': procedure,
    'description': description,
    'status': status.wire,
    if (estimate != null) 'estimate': estimate!.toJson(),
    if (note != null) 'note': note,
    'sortOrder': sortOrder,
    if (visitId != null) 'visitId': visitId,
    'version': version,
    'plannedVisits': plannedVisits,
  };
}

/// One line of a patient's account. Entries are append-only: a mistake is corrected by a reversal.
class LedgerEntry {
  const LedgerEntry({required this.id, required bool isPayment, LedgerKind? kind, required this.amount,
    required this.currency, required this.date, this.method, this.visitId, this.reversesId, this.reversed = false,
    this.note}) : kind = kind ?? (isPayment ? LedgerKind.payment : LedgerKind.charge);

  factory LedgerEntry.fromJson(Map json) => LedgerEntry(
    id: json['id'] as String,
    isPayment: json['kind'] == 'PAYMENT',
    kind: LedgerKind.parse(json['kind']),
    amount: json['amount'] as String,
    currency: Currency.parse(json['currency']) ?? Currency.syp,
    date: DateTime.parse(json['date'] as String),
    method: PaymentMethod.parse(json['method']),
    visitId: json['visitId'] as String?,
    reversesId: json['reversesId'] as String?,
    reversed: json['reversed'] == true,
    note: json['note'] as String?,
  );

  final String id;
  final LedgerKind kind;

  /// Money the patient paid.
  bool get isPayment => kind == LedgerKind.payment;
  final String amount;
  final Currency currency;
  final DateTime date;
  final PaymentMethod? method;
  final String? visitId;

  /// Set on a reversing entry.
  final String? reversesId;

  /// A later entry reverses this one.
  final bool reversed;
  final String? note;

  bool get isReversal => reversesId != null;

  /// What it does to the balance: a charge and a refund add, a payment subtracts, and a reversal
  /// does the opposite of the entry it reverses.
  int get effectCents => (kind.lowers ? -1 : 1) * (isReversal ? -1 : 1) * toCents(amount);

  String get title => isReversal ? appStrings.ledgerKindReversalOf(kind.label) : kind.label;

  LedgerEntry markReversed() => LedgerEntry(id: id, isPayment: isPayment, kind: kind, amount: amount,
      currency: currency, date: date, method: method, visitId: visitId, reversesId: reversesId, reversed: true,
      note: note);
}

/// The kinds of account entry. A refund is money handed back (D95): it needs a written reason.
enum LedgerKind {
  charge('CHARGE', lowers: false),
  payment('PAYMENT', lowers: true),
  refund('REFUND', lowers: false);

  const LedgerKind(this.wire, {required this.lowers});
  final String wire;
  String get label => switch (this) {
    charge => appStrings.ledgerKindCharge,
    payment => appStrings.payment,
    refund => appStrings.ledgerKindRefund,
  };

  /// It lowers what the patient owes.
  final bool lowers;

  /// A kind this version does not know is read as a charge, as before.
  static LedgerKind parse(Object? wire) =>
      values.firstWhere((kind) => kind.wire == wire, orElse: () => LedgerKind.charge);
}

/// One patient's balance in one currency, in the list of who owes whom. The amount is signed: positive owes.
class PatientBalance {
  const PatientBalance({required this.patientId, required this.name, this.phone, required this.currency,
    required this.amount, required this.lastEntry});

  factory PatientBalance.fromJson(Map json) => PatientBalance(
    patientId: json['patientId'] as String,
    name: json['name'] as String,
    phone: json['phone'] as String?,
    currency: Currency.parse(json['currency']) ?? Currency.syp,
    amount: json['amount'] as String,
    lastEntry: DateTime.parse(json['lastEntry'] as String),
  );

  final String patientId;
  final String name;
  final String? phone;
  final Currency currency;
  final String amount;
  final DateTime lastEntry;
}

/// The totals of one side per currency, and the patients behind them, largest first.
class Outstanding {
  const Outstanding({required this.totals, required this.patients});
  final Map<Currency, String> totals;
  final List<PatientBalance> patients;
}

/// One performed procedure: what was done and, optionally, the FDI tooth.
class VisitItem {
  const VisitItem(this.description, [this.toothCode]);

  final String description;
  final String? toothCode;

  /// «حشوة · 46», or the description alone.
  String get text => toothCode == null ? description : '$description · $toothCode';

  Map<String, Object> toJson() => {'description': description.trim(), if (toothCode != null) 'toothCode': toothCode!};
}

/// A completed visit (docs/DENTAL_RECORDS.md). Append-only: there is no edit or delete.
class DentalVisit {
  const DentalVisit({required this.id, required this.occurredAt, this.notes, this.procedures = const []});

  /// [local] turns the server's instant into clinic-local time.
  factory DentalVisit.fromJson(Map json, DateTime Function(DateTime instant) local) => DentalVisit(
    id: json['id'] as String,
    occurredAt: local(DateTime.parse(json['occurredAt'] as String)),
    notes: json['notes'] as String?,
    procedures: [
      for (final item in json['procedures'] as List? ?? const [])
        VisitItem((item as Map)['description'] as String, item['toothCode'] as String?),
    ],
  );

  final String id;
  final DateTime occurredAt;
  final String? notes;
  final List<VisitItem> procedures;
}

/// What was found on one examined tooth (C1). A tooth that was never examined has no [Tooth] at all, and is
/// never the same as a [ToothState.sound] one.
class Tooth {
  const Tooth({required this.code, required this.state, this.surfaces = const [], this.note,
    required this.needsTreatment, required this.updatedAt, required this.version});

  /// A tooth of the server's answer, or null when its state or code is one this client does not know.
  /// [local] turns the server's instant into clinic-local time.
  static Tooth? tryParse(Map json, DateTime Function(DateTime instant) local) {
    final state = ToothState.parse(json['state']);
    final code = json['tooth'];
    if (state == null || code is! String || Fdi.parse(code) != code) return null;
    return Tooth(
      code: code, state: state, surfaces: ToothSurface.parseAll(json['surfaces']), note: json['note'] as String?,
      needsTreatment: json['needsTreatment'] as bool? ?? state.needsTreatment,
      updatedAt: local(DateTime.parse(json['updatedAt'] as String)), version: json['version'] as int);
  }

  final String code;
  final ToothState state;
  final List<ToothSurface> surfaces;
  final String? note;
  final bool needsTreatment;
  final DateTime updatedAt;

  /// 1 or more; the next save sends this version.
  final int version;
}

/// The examined teeth of one patient, by FDI code.
class ToothChart {
  ToothChart(Iterable<Tooth> teeth) : _byCode = {for (final tooth in teeth) tooth.code: tooth};

  factory ToothChart.fromJson(Map json, DateTime Function(DateTime instant) local) => ToothChart([
    for (final row in json['teeth'] as List? ?? const []) ?Tooth.tryParse(row as Map, local),
  ]);

  static final empty = ToothChart(const []);

  final Map<String, Tooth> _byCode;

  /// Null for a tooth that was never examined.
  Tooth? operator [](String code) => _byCode[code];
  List<Tooth> get teeth => _byCode.values.toList()..sort((a, b) => a.code.compareTo(b.code));
  bool get isEmpty => _byCode.isEmpty;

  /// The same chart with [tooth] replaced.
  ToothChart replacing(Tooth tooth) => ToothChart([...teeth.where((item) => item.code != tooth.code), tooth]);
}

/// One change of a tooth, as the history lists it, newest first.
class ToothChange {
  const ToothChange({required this.version, required this.state, this.surfaces = const [], this.note,
    required this.savedAt, required this.savedBy});

  /// Null when the state is one this client does not know.
  static ToothChange? tryParse(Map json, DateTime Function(DateTime instant) local) {
    final state = ToothState.parse(json['state']);
    if (state == null) return null;
    return ToothChange(version: json['version'] as int, state: state, surfaces: ToothSurface.parseAll(json['surfaces']),
        note: json['note'] as String?, savedAt: local(DateTime.parse(json['savedAt'] as String)),
        savedBy: json['savedBy'] as String? ?? '');
  }

  final int version;
  final ToothState state;
  final List<ToothSurface> surfaces;
  final String? note;
  final DateTime savedAt;
  final String savedBy;
}

/// The permission keys a doctor may grant, in the server's catalogue order. STAFF_MANAGE is the
/// doctor's own and never granted.
const grantablePermissions = [
  'PATIENTS_READ', 'PATIENTS_WRITE', 'APPOINTMENTS_READ', 'APPOINTMENTS_WRITE', 'MEDICAL_READ', 'MEDICAL_WRITE',
  'VISITS_READ', 'VISITS_WRITE', 'FILES_READ', 'FILES_WRITE', 'FINANCE_READ', 'FINANCE_WRITE', 'FINANCE_REFUND',
  'EXPENSES_READ', 'EXPENSES_WRITE', 'STATISTICS_READ',
  'ASSISTANT_USE',
];

/// [keys] in catalogue order, any key the client does not know last.
List<String> orderedPermissions(Iterable<String> keys) {
  final set = keys.toSet();
  return [
    for (final key in grantablePermissions) if (set.contains(key)) key,
    for (final key in set) if (!grantablePermissions.contains(key)) key,
  ];
}

/// A member of the clinic: its doctor or someone the doctor added (D55, D60).
class StaffMember {
  const StaffMember({required this.id, required this.name, this.phone, this.email, this.jobTitle, this.active = true,
    required this.permissions, this.isClinicDoctor = false});

  factory StaffMember.fromJson(Map json) => StaffMember(
    id: json['id'] as String,
    name: json['name'] as String,
    phone: json['phone'] as String?,
    email: json['email'] as String?,
    jobTitle: json['jobTitle'] as String?,
    active: json['status'] != 'DISABLED',
    permissions: {for (final key in json['permissions'] as List? ?? const []) key as String},
    isClinicDoctor: json['isClinicDoctor'] == true,
  );

  final String id;
  final String name;

  /// The sign-in phone as +9639XXXXXXXX; null for a doctor who registered by email only.
  final String? phone;
  final String? email;
  final String? jobTitle;
  final bool active;
  final Set<String> permissions;

  /// The clinic's doctor, who is not changed through the staff screen.
  final bool isClinicDoctor;

  bool get hasFinance => permissions.contains('FINANCE_READ') || permissions.contains('FINANCE_WRITE');

  StaffMember copyWith({String? name, String? jobTitle, bool clearJobTitle = false, bool? active,
      Set<String>? permissions}) => StaffMember(id: id, name: name ?? this.name, phone: phone, email: email,
      jobTitle: clearJobTitle ? null : jobTitle ?? this.jobTitle, active: active ?? this.active,
      permissions: permissions ?? this.permissions, isClinicDoctor: isClinicDoctor);
}

/// A ready set of permissions from the server (D60): a starting point, not stored with the member.
class PermissionTemplate {
  const PermissionTemplate({required this.id, required this.label, required this.description,
    required this.permissions});

  factory PermissionTemplate.fromJson(Map json) => PermissionTemplate(
    id: json['id'] as String,
    label: json['label'] as String,
    description: json['description'] as String,
    permissions: {for (final key in json['permissions'] as List) key as String},
  );

  final String id;
  final String label;
  final String description;
  final Set<String> permissions;
}

/// The template whose keys are exactly [keys], or null for a custom choice.
PermissionTemplate? templateOf(Set<String> keys, List<PermissionTemplate> templates) {
  for (final template in templates) {
    if (template.permissions.length == keys.length && template.permissions.containsAll(keys)) return template;
  }
  return null;
}

/// A mobile number in its international form, or null. Syrian and Iraqi numbers follow the server's rule
/// (D60, D101); another country's number needs its code and is only checked for its length here, the server
/// decides whether it is a real mobile number.
String? normalizePhone(String input) {
  var s = input.trim();
  const arabic = '٠١٢٣٤٥٦٧٨٩', persian = '۰۱۲۳۴۵۶۷۸۹'; // i18n-ignore: digit normalization
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
  }
  s = s.replaceAll(RegExp(r'[\s\-().]'), '');
  final syrian = RegExp(r'^(?:\+963|00963|963(?=\d{9}$)|0)?(9\d{8})$').firstMatch(s);
  if (syrian != null) return '+963${syrian[1]}';
  final iraqi = RegExp(r'^(?:\+964|00964|964(?=\d{10}$)|0)?(7[3-9]\d{8})$').firstMatch(s);
  if (iraqi != null) return '+964${iraqi[1]}';
  final other = RegExp(r'^(?:\+|00)([1-9]\d{6,14})$').firstMatch(s);
  if (other == null || other[1]!.startsWith('963') || other[1]!.startsWith('964')) return null;
  return '+${other[1]}';
}

/// Why a PIN is refused, or null when it is acceptable or still empty. The server's rules (D60, D61):
/// exactly eight digits, not one digit repeated, not a plain run, not the end of the phone number.
String? pinProblem(String pin, String? phone) {
  if (pin.isEmpty) return null;
  if (!RegExp(r'^\d{8}$').hasMatch(pin)) return appStrings.pinCheckLength;
  final digits = pin.codeUnits.map((c) => c - 48).toList();
  final steps = {for (var i = 1; i < 8; i++) digits[i] - digits[i - 1]};
  if (steps.length == 1 && (steps.first == 0 || steps.first == 1 || steps.first == -1)) {
    return appStrings.pinCheckEasy;
  }
  if (phone != null && phone.endsWith(pin)) return appStrings.pinCheckPhone;
  return null;
}

/// Who is signed in, for the header and «حسابي».
class Account {
  const Account({required this.name, required this.clinicName, this.phone, this.jobTitle, this.isClinicDoctor = false});

  final String name;
  final String clinicName;
  final String? phone;
  final String? jobTitle;
  final bool isClinicDoctor;
}

abstract interface class ClinicStore {
  /// The signed-in account, as it was at sign-in.
  Account get me;

  /// Changes the caller's own name, and for the clinic's doctor the clinic's name; null leaves one as it is.
  FutureOr<void> updateAccount({String? name, String? clinicName});

  /// The caller's own picture once [loadPhoto] has read it; null shows the initials.
  ValueListenable<Uint8List?> get photo;
  FutureOr<void> loadPhoto();

  /// Replaces the caller's picture (JPEG, PNG, or WebP, at most 1 MiB); null removes it.
  FutureOr<void> setPhoto(Uint8List? bytes);

  /// Replaces the caller's own PIN after checking [current]; the account's other sessions end.
  FutureOr<void> changeOwnPin(String current, String pin);

  /// Whether the signed-in account holds [permission]. Only hides what the account cannot use; the
  /// server decides on every request (D61).
  bool can(String permission);

  /// The clinic's members, the doctor first, disabled members included. Needs STAFF_MANAGE.
  FutureOr<List<StaffMember>> staff();

  /// The ready sets of permissions, in the server's order.
  FutureOr<List<PermissionTemplate>> staffTemplates();

  /// Adds a member who signs in with [phone] and [pin]. With a [template], its keys and label apply;
  /// otherwise [permissions] do, with no job title.
  FutureOr<StaffMember> addStaff({required String name, required String phone, required String pin,
      String? template, Set<String> permissions = const {}});

  /// Changes only what is given. A blank [jobTitle] clears it; [active] false disables the member.
  FutureOr<StaffMember> changeStaff(String id, {String? name, String? jobTitle, Set<String>? permissions,
      bool? active});

  /// Replaces the member's PIN; her open sessions end.
  FutureOr<void> setStaffPin(String id, String pin);

  FutureOr<List<Arrival>> today(DateTime day);
  FutureOr<List<Patient>> search(String query, {int page = 0});
  FutureOr<Patient> getPatient(String id);
  FutureOr<Patient> updatePatient(Patient patient, PatientDetails details);
  FutureOr<Patient> createPatient(PatientDetails details);

  /// For [patient], or for a new one by [name] with an optional [phone] (D73).
  FutureOr<Arrival> book(DateTime at, {Patient? patient, String? name, String? phone, String? reason,
      String? note});

  /// The visit reasons this clinic has used, most used first (D70).
  FutureOr<List<String>> appointmentReasons();

  /// Changing back to BOOKED undoes a change (D27). [statusNote] is kept only for a cancellation.
  FutureOr<Arrival> changeStatus(Arrival arrival, ArrivalStatus status, {String? statusNote});

  /// Moves a BOOKED arrival to the instant [at].
  FutureOr<Arrival> reschedule(Arrival arrival, DateTime at);
  FutureOr<Arrival> getAppointment(String id);

  /// [upcoming]: from now, soonest first. Otherwise earlier ones, latest first. At most 50.
  FutureOr<List<Arrival>> patientAppointments(String patientId, {required bool upcoming});
  FutureOr<MedicalHistory> medicalHistory(String patientId);

  /// Latest first, 20 per [page].
  FutureOr<List<DentalVisit>> visits(String patientId, {int page = 0});

  /// Saves a completed visit. Never retried automatically: another call records another visit.
  /// A [fee] adds a charge to the account in the same save.
  FutureOr<DentalVisit> recordVisit(String patientId, {required DateTime occurredAt,
      List<VisitItem> procedures = const [], String? notes, Money? fee, String? planItemId});

  /// Counts over [from]..[to], inclusive clinic-local days, at most 93.
  FutureOr<ClinicActivity> activity(DateTime from, DateTime to);

  /// Newest first, 20 per [page]. The file bytes are not included.
  FutureOr<List<Attachment>> attachments(String patientId, {int page = 0});

  /// Checks the type and size first; the server checks again. One file per call.
  FutureOr<Attachment> uploadAttachment(String patientId, {required String filename, required Uint8List bytes});
  FutureOr<Uint8List> downloadAttachment(String patientId, Attachment attachment);

  /// Owed minus paid for each currency, as the server's amount text. Positive: the patient owes.
  FutureOr<Map<Currency, String>> balances(String patientId);

  /// The patient's treatment plan in order (D97). Needs VISITS_READ; the amounts come only with FINANCE_READ.
  FutureOr<List<PlanItem>> treatmentPlan(String patientId);

  /// Creates the item (version 0) or replaces it. Needs VISITS_WRITE; the cost needs FINANCE_WRITE.
  FutureOr<PlanItem> savePlanItem(String patientId, PlanItem item);

  /// Newest first, reversals included.
  FutureOr<List<LedgerEntry>> ledger(String patientId, {int page = 0});

  /// Retrying the same payment returns the same entry; entries are never edited or deleted.
  FutureOr<LedgerEntry> recordPayment(String patientId, {required String amount, required Currency currency,
      PaymentMethod method = PaymentMethod.cash, DateTime? date, String? note});
  FutureOr<LedgerEntry> addCharge(String patientId, {required String amount, required Currency currency,
      DateTime? date, String? note});
  FutureOr<LedgerEntry> reverseEntry(String patientId, String entryId, {String? reason});

  /// Money handed back to the patient in cash (D95). The reason is required.
  FutureOr<LedgerEntry> refundPatient(String patientId, {required String amount, required Currency currency,
      DateTime? date, required String reason});

  /// Who owes the clinic, or with [credit] whom the clinic owes, largest first.
  FutureOr<Outstanding> outstanding({bool credit = false});

  /// What was spent over inclusive clinic-local days (at most 366), with the income and the net for someone who may
  /// see them. Needs EXPENSES_READ.
  FutureOr<ExpenseSummary> expenseSummary(DateTime from, DateTime to);

  /// The expenses of the same days, the latest day first, cancelled ones included; [listPage] per page.
  FutureOr<List<Expense>> expenses(DateTime from, DateTime to, {int page = 0});

  /// The payments and refunds behind the income. Needs FINANCE_READ and PATIENTS_READ.
  FutureOr<List<ReceivedPayment>> receivedPayments(DateTime from, DateTime to, {int page = 0});

  /// How many rows a full page of the two lists above holds.
  static const listPage = 50;

  /// Records an expense, or with [corrects] cancels that one and records this in its place. Needs EXPENSES_WRITE, and
  /// a correction EXPENSES_READ too.
  FutureOr<Expense> recordExpense({required String amount, required Currency currency, required String category,
      required DateTime date, String? note, String? corrects});

  /// Cancels an expense: it stays in the list and stops counting. Repeating it changes nothing.
  FutureOr<Expense> cancelExpense(String id);

  /// The clinic's categories in the order they are offered.
  FutureOr<List<ExpenseCategory>> expenseCategories();

  /// Both return the list as it is afterwards. Adding a removed name brings it back.
  FutureOr<List<ExpenseCategory>> addExpenseCategory(String name);
  FutureOr<List<ExpenseCategory>> removeExpenseCategory(String name);

  /// What the clinic asks for each procedure (D109). Needs FINANCE_READ or FINANCE_WRITE.
  FutureOr<PriceList> priceList();

  /// Replaces the whole list, FINANCE_WRITE. A list that changed since it was read is a STALE_VERSION failure.
  FutureOr<PriceList> savePriceList(PriceList list);

  /// The clinic's letterhead (D112). Every member may read it.
  FutureOr<Letterhead> letterhead();

  /// Replaces its fields, for the clinic's doctor; the logo stays. One that changed since it was read is a STALE_VERSION
  /// failure.
  FutureOr<Letterhead> saveLetterhead(Letterhead letterhead);

  /// The picture of [Letterhead.logoId].
  FutureOr<Uint8List?> clinicLogo(Letterhead letterhead);

  /// Replaces the logo (JPEG, PNG, or WebP, at most 1 MiB), for the clinic's doctor; null removes it.
  FutureOr<Letterhead> setClinicLogo(Uint8List? bytes);

  /// An empty [conditions] list means the doctor confirmed no known conditions.
  FutureOr<MedicalHistory> saveMedicalHistory(String patientId, {required List<MedicalCondition> conditions,
      String? medications, String? details, required int version, List<String> otherConditions = const [],
      List<Map<String, dynamic>> allergies = const []});

  /// The current terms of use and privacy policy (D103).
  Future<LegalDocuments> legalDocuments();

  /// How the clinic's pick list differs from the built-in one (D99, D110).
  FutureOr<ClinicList> clinicList(ListKind kind);

  /// Adds a name to a pick list; one already there changes nothing, and a removed one comes back. Returns the list.
  FutureOr<ClinicList> addToClinicList(ListKind kind, String name);

  /// Takes a name, added or built-in, out of the choices. What was recorded with it keeps it. Returns the list.
  FutureOr<ClinicList> removeFromClinicList(ListKind kind, String name);

  /// The examined teeth. A tooth that is not in the answer was never examined, which is not the same as sound.
  /// Needs VISITS_READ.
  FutureOr<ToothChart> toothChart(String patientId);

  /// Records the state of one tooth (FDI code). [version] is 0 for a tooth with no entry, then the version last
  /// read; another one is a STALE_VERSION failure. Surfaces are refused for a missing tooth and an implant.
  /// Sending the same request again after it was saved returns the stored tooth. Needs VISITS_WRITE.
  FutureOr<Tooth> saveTooth(String patientId, String tooth, {required ToothState state,
      List<ToothSurface> surfaces = const [], String? note, required int version});

  /// Every change of one tooth, newest first, with who made it. Empty for a tooth never examined.
  FutureOr<List<ToothChange>> toothHistory(String patientId, String tooth);

  /// Every template the clinic can use, every version, with `latest` marking the newest of each code (C2).
  /// Needs VISITS_READ.
  FutureOr<List<DiagnosisTemplate>> diagnosisTemplates();

  /// The patient's diagnosis forms, drafts and completed ones, most recently saved first, without answers.
  FutureOr<List<DiagnosisFormSummary>> diagnosisForms(String patientId);

  /// One form with its answers.
  FutureOr<DiagnosisForm> diagnosisForm(String patientId, String formId);

  /// Creates or updates a form. [formId] is chosen by the device and kept across retries, so sending the same request
  /// again after a lost answer is safe. [version] is 0 for a new form, then the version last read; another one is a
  /// STALE_VERSION failure. A completed form refuses a draft save (FORM_COMPLETED); completing again corrects it.
  /// Required fields are enforced only with [complete]. Never changes the tooth chart. Needs VISITS_WRITE.
  FutureOr<DiagnosisForm> saveDiagnosisForm(String patientId, String formId, {required String templateId,
      required Map<String, Object?> answers, String? visitId, required int version, bool complete = false});

  /// The patient's prescriptions, issued and cancelled, highest number first, 20 per [page]. Each carries its lines and
  /// [Prescription.warningCount]; a read never carries the warnings themselves (C4). Needs PRESCRIPTIONS_READ.
  FutureOr<List<Prescription>> prescriptions(String patientId, {int page = 0});

  /// One prescription with its lines. Needs PRESCRIPTIONS_READ.
  FutureOr<Prescription> prescription(String patientId, String prescriptionId);

  /// Issues a prescription of 1 to 20 [lines]. [id] is the Idempotency-Key and becomes the prescription's id: the
  /// caller chooses it once per form and sends the same one on every retry. The same request again returns the stored
  /// prescription, so a lost answer cannot make two; another request with that id is an IDEMPOTENCY_CONFLICT. The
  /// answer carries the allergy warnings of that moment; a warning never blocks. The issue time is the server's.
  /// Needs PRESCRIPTIONS_WRITE.
  FutureOr<Prescription> issuePrescription(String patientId, String id, {required List<PrescriptionLine> lines,
      String? note, String? visitId});

  /// What issuing [lines] would warn about, saving nothing. Only the medicine names are read. The warning's line is an
  /// index into [lines]. A text match against the recorded allergies, not a drug-class check: an empty answer proves
  /// nothing. Needs PRESCRIPTIONS_WRITE.
  FutureOr<List<PrescriptionWarning>> checkPrescription(String patientId, List<PrescriptionLine> lines);

  /// Cancels an issued prescription for a required [reason] (1 to 500 characters). It cannot be undone, and cancelling
  /// one that is already cancelled returns it unchanged. Needs PRESCRIPTIONS_WRITE.
  FutureOr<Prescription> cancelPrescription(String patientId, String prescriptionId, {required String reason});

  /// The medicine names this clinic has prescribed before (not cancelled ones), the most used first; with [query],
  /// those that contain it. No bundled list: a clinic that prescribed nothing gets none. Needs PRESCRIPTIONS_WRITE.
  FutureOr<List<String>> medicineSuggestions({String query = '', int limit = 20});
}

class DemoClinicStore implements ClinicStore {
  DemoClinicStore(DateTime day) : _now = day {
    _arrivals.addAll([
      Arrival(_patients[0], DateTime(day.year, day.month, day.day, 9, 30), id: 'a1',
          reason: AppointmentReason.cleaning.label),
      Arrival(_patients[2], DateTime(day.year, day.month, day.day, 11), id: 'a2'),
    ]);
    _seedChart();
    _seedForms();
    _seedPrescriptions();
  }

  /// The demo's clock: arrivals on later days cannot be marked arrived or missed yet.
  final DateTime _now;

  /// The demo's clock, so screens that need today agree with its arrivals.
  DateTime get now => _now;
  int _arrivalIds = 2;

  @override
  Account get me => Account(name: _myName ?? _staff.first.name, phone: _staff.first.phone, isClinicDoctor: true,
      clinicName: _clinicName);
  String? _myName;
  String _clinicName = 'عيادة الأسنان التجريبية'; // i18n-ignore: demo record

  @override
  void updateAccount({String? name, String? clinicName}) {
    if (name != null) _myName = name.trim();
    if (clinicName != null) _clinicName = clinicName.trim();
  }

  @override
  final ValueNotifier<Uint8List?> photo = ValueNotifier(null);

  @override
  void loadPhoto() {}

  @override
  void setPhoto(Uint8List? bytes) => photo.value = bytes;

  /// The demo has no sign-in, so it only checks the new PIN.
  @override
  void changeOwnPin(String current, String pin) {
    if (current.isEmpty) _refuse('INVALID_CURRENT_PASSWORD');
    if (pin.length != 8 || pinProblem(pin, me.phone) != null) _refuse('WEAK_PASSWORD');
  }

  /// The demo signs in as the clinic's doctor, who holds every permission.
  @override
  bool can(String permission) => true;

  // The server's templates, written out so the demo runs alone.
  // i18n-ignore-start: the server's templates, demo data
  static const _templates = [
    PermissionTemplate(id: 'SECRETARY', label: 'سكرتيرة', description: 'تدير المرضى والمواعيد، وتقرأ السجل. بلا مال',
        permissions: {'PATIENTS_READ', 'PATIENTS_WRITE', 'APPOINTMENTS_READ', 'APPOINTMENTS_WRITE', 'MEDICAL_READ',
          'VISITS_READ', 'FILES_READ', 'STATISTICS_READ', 'ASSISTANT_USE'}),
    PermissionTemplate(id: 'NURSE', label: 'ممرضة', description: 'تسجل المراجعات والسجل الطبي والملفات. بلا مال',
        permissions: {'PATIENTS_READ', 'APPOINTMENTS_READ', 'MEDICAL_READ', 'MEDICAL_WRITE', 'VISITS_READ',
          'VISITS_WRITE', 'FILES_READ', 'FILES_WRITE', 'ASSISTANT_USE'}),
    PermissionTemplate(id: 'ACCOUNTANT', label: 'محاسب', description: 'يدير المال والإحصاءات. لا يرى السجل الطبي',
        permissions: {'PATIENTS_READ', 'APPOINTMENTS_READ', 'FINANCE_READ', 'FINANCE_WRITE', 'STATISTICS_READ'}),
  // i18n-ignore-end
  ];

  // Fictional. The doctor first, as on the server; one member is disabled.
  // i18n-ignore-start: fictional demo records
  final _staff = <StaffMember>[
    const StaffMember(id: 's0', name: 'د. سامر الخطيب', phone: '+963944000100', isClinicDoctor: true,
        permissions: {...grantablePermissions, 'STAFF_MANAGE'}),
    StaffMember(id: 's1', name: 'رنا يوسف', phone: '+963944000101', jobTitle: _templates[0].label,
        permissions: _templates[0].permissions),
    StaffMember(id: 's2', name: 'ليلى حسن', phone: '+963955000102', jobTitle: _templates[1].label, active: false,
        permissions: _templates[1].permissions),
  // i18n-ignore-end
  ];
  int _staffIds = 2;

  /// No PIN is kept: the demo has no sign-in.
  @override
  List<StaffMember> staff() => List.of(_staff);

  @override
  List<PermissionTemplate> staffTemplates() => _templates;

  static Never _refuse(String code) => throw ApiFailure(code, apiMessage(code)!);

  /// The server's checks for a name and a set of keys.
  static void _checkStaff(String? name, Set<String>? permissions) {
    if (name != null && (name.trim().isEmpty || name.trim().length > 80)) _refuse('VALIDATION_FAILED');
    if (permissions == null) return;
    if (permissions.contains('STAFF_MANAGE')) _refuse('PERMISSION_NOT_GRANTABLE');
    if (!permissions.every(grantablePermissions.contains)) _refuse('UNKNOWN_PERMISSION');
  }

  int _member(String id) {
    final index = _staff.indexWhere((member) => member.id == id);
    if (index < 0) _refuse('HTTP_404');
    if (_staff[index].isClinicDoctor) _refuse('CLINIC_DOCTOR_PROTECTED');
    return index;
  }

  @override
  StaffMember addStaff({required String name, required String phone, required String pin, String? template,
      Set<String> permissions = const {}}) {
    final chosen = template == null ? null : _templates.where((item) => item.id == template).firstOrNull;
    if (template != null && chosen == null) _refuse('UNKNOWN_TEMPLATE');
    _checkStaff(name, chosen?.permissions ?? permissions);
    final normal = normalizePhone(phone);
    if (normal == null) _refuse('INVALID_PHONE');
    if (pin.length != 8 || pinProblem(pin, normal) != null) _refuse('WEAK_PASSWORD');
    if (_staff.any((member) => member.phone == normal)) _refuse('PHONE_TAKEN');
    final member = StaffMember(id: 's${++_staffIds}', name: name.trim(), phone: normal, jobTitle: chosen?.label,
        permissions: {...chosen?.permissions ?? permissions});
    _staff.add(member);
    return member;
  }

  @override
  StaffMember changeStaff(String id, {String? name, String? jobTitle, Set<String>? permissions, bool? active}) {
    final index = _member(id);
    _checkStaff(name, permissions);
    final title = jobTitle?.trim();
    return _staff[index] = _staff[index].copyWith(name: name?.trim(), jobTitle: title,
        clearJobTitle: title != null && title.isEmpty, active: active,
        permissions: permissions == null ? null : {...permissions});
  }

  @override
  void setStaffPin(String id, String pin) {
    final index = _member(id);
    if (pin.length != 8 || pinProblem(pin, _staff[index].phone) != null) _refuse('WEAK_PASSWORD');
  }

  // Fictional. One record is incomplete, as after a quick booking.
  // i18n-ignore-start: fictional demo records
  final _patients = <Patient>[
    Patient('1', 'نور سالم', '000-000-0101', sex: Sex.female, birthDate: DateTime(1992, 4, 12),
        address: 'المزة', occupation: 'مهندسة', referralSource: ReferralSource.familyFriend),
    Patient('2', 'نور سالم', '000-000-0202', sex: Sex.male, birthDate: DateTime(1987, 1, 1), birthDateEstimated: true),
    const Patient('3', 'عمر عادل', '000-000-0303'),
  // i18n-ignore-end
  ];
  final _arrivals = <Arrival>[];
  final _histories = <String, MedicalHistory>{
    '1': MedicalHistory(recorded: true, conditions: const [MedicalCondition.allergyPenicillin, MedicalCondition.asthma],
        reviewedAt: DateTime(2026, 9, 1), version: 1),
  };

  Patient _withMedical(Patient patient) {
    final history = _histories[patient.id] ?? MedicalHistory.none;
    return patient.withMedical(history.alerts, recorded: history.recorded);
  }

  @override
  MedicalHistory medicalHistory(String patientId) => _histories[patientId] ?? MedicalHistory.none;

  @override
  MedicalHistory saveMedicalHistory(String patientId, {required List<MedicalCondition> conditions,
      String? medications, String? details, required int version, List<String> otherConditions = const [],
      List<Map<String, dynamic>> allergies = const []}) {
    if (medicalHistory(patientId).version != version) throw StateError('Reload the medical history before saving.');
    String? optional(String? value) => value == null || value.trim().isEmpty ? null : value.trim();
    return _histories[patientId] = MedicalHistory(recorded: true,
        conditions: MedicalCondition.values.where(conditions.toSet().contains).toList(),
        medications: optional(medications), details: optional(details), reviewedAt: DateTime.now(),
        version: version + 1, otherConditions: List.of(otherConditions), allergies: List.of(allergies));
  }

  final _lists = <ListKind, ClinicList>{};

  @override
  Future<LegalDocuments> legalDocuments() async => LegalDocuments.none;

  @override
  ClinicList clinicList(ListKind kind) => _lists[kind] ?? const ClinicList();

  @override
  ClinicList addToClinicList(ListKind kind, String name) => _put(kind, name, hidden: false);

  @override
  ClinicList removeFromClinicList(ListKind kind, String name) => _put(kind, name, hidden: true);

  ClinicList _put(ListKind kind, String name, {required bool hidden}) {
    final cleaned = name.trim(), key = foldName(name);
    final list = clinicList(kind);
    if (cleaned.isEmpty || (hidden ? list.hidden : list.added).any((each) => foldName(each) == key)) return list;
    List<String> without(List<String> names) => [for (final each in names) if (foldName(each) != key) each];
    return _lists[kind] = ClinicList(
        added: [...without(list.added), if (!hidden) cleaned], hidden: [...without(list.hidden), if (hidden) cleaned]);
  }

  // The tooth chart (C1): the current entry of each examined tooth, and its changes, newest first.
  final _teeth = <String, Map<String, Tooth>>{};
  final _toothChanges = <String, Map<String, List<ToothChange>>>{};

  /// Fictional findings for the first demo patient, from two earlier examinations.
  // i18n-ignore-start: fictional demo records
  void _seedChart() {
    const doctor = 'د. سامر الخطيب';
    final spring = _now.subtract(const Duration(days: 240));
    final autumn = _now.subtract(const Duration(days: 60));
    void record(String code, ToothState state, DateTime at, {List<ToothSurface> surfaces = const [], String? note,
        String by = doctor}) => _record('1', code, state, surfaces, note, at, by);
    record('18', ToothState.missing, spring);
    record('16', ToothState.filled, spring, surfaces: const [ToothSurface.occlusal]);
    record('26', ToothState.crown, spring);
    record('11', ToothState.sound, spring, by: 'ليلى حسن');
    record('36', ToothState.sound, spring);
    record('38', ToothState.impacted, spring);
    record('46', ToothState.rootCanal, _now.subtract(const Duration(days: 120)), note: 'بانتظار التاج');
    record('36', ToothState.caries, autumn, surfaces: const [ToothSurface.occlusal, ToothSurface.distal], note: 'عميق');
    record('47', ToothState.caries, autumn, surfaces: const [ToothSurface.mesial]);
    record('38', ToothState.extractionNeeded, autumn);
    record('25', ToothState.implant, autumn);
  // i18n-ignore-end
  }

  Tooth _record(String patientId, String code, ToothState state, List<ToothSurface> surfaces, String? note,
      DateTime at, String by) {
    final version = (_teeth[patientId]?[code]?.version ?? 0) + 1;
    final marked = ToothSurface.values.where(surfaces.toSet().contains).toList();
    final tooth = Tooth(code: code, state: state, surfaces: marked, note: note, needsTreatment: state.needsTreatment,
        updatedAt: at, version: version);
    (_teeth[patientId] ??= {})[code] = tooth;
    ((_toothChanges[patientId] ??= {})[code] ??= []).insert(0, ToothChange(version: version, state: state,
        surfaces: marked, note: note, savedAt: at, savedBy: by));
    return tooth;
  }

  void _knownPatient(String patientId) {
    if (!_patients.any((patient) => patient.id == patientId)) _refuse('HTTP_404');
  }

  @override
  ToothChart toothChart(String patientId) {
    _knownPatient(patientId);
    return ToothChart((_teeth[patientId] ?? const {}).values);
  }

  /// The server's rules: a known tooth, at most 300 characters of note, no surfaces for a missing tooth or an
  /// implant, and the version last read (0 for a tooth with no entry). A repeat of the request that produced the
  /// stored tooth returns it.
  @override
  Tooth saveTooth(String patientId, String tooth, {required ToothState state, List<ToothSurface> surfaces = const [],
      String? note, required int version}) {
    _knownPatient(patientId);
    final cleanNote = _clean(note);
    if (Fdi.parse(tooth) != tooth || (cleanNote?.length ?? 0) > 300 || (!state.allowsSurfaces && surfaces.isNotEmpty)) {
      _refuse('VALIDATION_FAILED');
    }
    final current = _teeth[patientId]?[tooth];
    final stored = current?.version ?? 0;
    final marked = ToothSurface.values.where(surfaces.toSet().contains).toList();
    if (current != null && version == stored - 1 && current.state == state && current.note == cleanNote &&
        current.surfaces.join() == marked.join()) {
      return current;
    }
    if (version != stored) _refuse('STALE_VERSION');
    return _record(patientId, tooth, state, surfaces, cleanNote, _now, me.name);
  }

  @override
  List<ToothChange> toothHistory(String patientId, String tooth) {
    _knownPatient(patientId);
    if (Fdi.parse(tooth) != tooth) _refuse('VALIDATION_FAILED');
    return List.of(_toothChanges[patientId]?[tooth] ?? const []);
  }

  // Diagnosis forms (C2): by patient, then by form id.
  final _diagnosisForms = <String, Map<String, DiagnosisForm>>{};

  /// Fictional forms for the first demo patient: a completed one from two months ago, and a draft with tooth findings.
  void _seedForms() {
    DiagnosisForm form(String id, Map<String, Object?> answers, DateTime at, {bool completed = false}) => DiagnosisForm(
        id: id, patientId: '1', templateId: dentalTemplateId, templateCode: 'DENTAL', templateVersion: 1,
        answers: answers, completedAt: completed ? at : null, version: completed ? 2 : 1, createdAt: at, updatedAt: at);
    final earlier = _now.subtract(const Duration(days: 60));
    final recent = _now.subtract(const Duration(days: 2));
    _diagnosisForms['1'] = {
      // i18n-ignore-start: fictional demo records
      'f1': form('f1', {
        'chiefComplaint': 'ألم في الأسفل عند الأكل',
        'duration': 'WEEKS', 'pain': 'MODERATE', 'painKind': ['ON_COLD', 'ON_BITING'],
        'oralHygiene': 'FAIR', 'gums': 'GINGIVITIS', 'mobility': 'NONE',
        'teethFindings': [
          {'tooth': '36', 'finding': 'CARIES_DEEP', 'note': 'قرب اللب'},
          {'tooth': '47', 'finding': 'CARIES_MODERATE'},
        ],
        'radiographKinds': ['PERIAPICAL'], 'plan': 'علاج عصب للسن 36 ثم تركيب تاج.',
      }, earlier, completed: true),
      'f2': form('f2', {
        'chiefComplaint': 'حساسية عند البارد في الأعلى',
        'duration': 'DAYS', 'pain': 'MILD', 'painKind': ['ON_COLD'],
        'teethFindings': [
          {'tooth': '36', 'finding': 'CARIES_DEEP'},
          {'tooth': '12', 'finding': 'CARIES_SUPERFICIAL', 'note': 'سطح إنسي'},
          {'tooth': '16', 'finding': 'FRACTURE'},
        ],
      }, recent),
      // i18n-ignore-end
    };
  }

  @override
  List<DiagnosisTemplate> diagnosisTemplates() => [dentalTemplate];

  @override
  List<DiagnosisFormSummary> diagnosisForms(String patientId) {
    _knownPatient(patientId);
    final forms = (_diagnosisForms[patientId] ?? const {}).values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return [for (final form in forms) form.summary];
  }

  @override
  DiagnosisForm diagnosisForm(String patientId, String formId) {
    _knownPatient(patientId);
    return _diagnosisForms[patientId]?[formId] ?? _refuse('HTTP_404');
  }

  /// The server's rules, simplified: a known template that a form keeps, answers that fit it, the version last read
  /// (0 for a new form), a completed form that refuses a draft, and a repeat of the request that produced the stored
  /// form, which returns it. Another patient's form id is an IDEMPOTENCY_CONFLICT.
  @override
  DiagnosisForm saveDiagnosisForm(String patientId, String formId, {required String templateId,
      required Map<String, Object?> answers, String? visitId, required int version, bool complete = false}) {
    _knownPatient(patientId);
    final template = diagnosisTemplates().where((item) => item.id == templateId).firstOrNull;
    if (template == null) _refuse('HTTP_404');
    final stored = _diagnosisForms[patientId]?[formId];
    if (stored == null && _diagnosisForms.values.any((forms) => forms.containsKey(formId))) {
      _refuse('IDEMPOTENCY_CONFLICT');
    }
    if (stored != null && stored.templateId != templateId) _refuse('VALIDATION_FAILED');
    final kept = <String, Object?>{
      for (final entry in answers.entries)
        if (isAnswered(entry.value)) entry.key: entry.value is String ? (entry.value! as String).trim() : entry.value,
    };
    if (answersProblem(template, kept, complete: complete) != null) _refuse('VALIDATION_FAILED');
    final storedVersion = stored?.version ?? 0;
    if (stored != null && version == storedVersion - 1 && stored.completed == complete &&
        jsonEncode(_sorted(stored.answers)) == jsonEncode(_sorted(kept))) {
      return stored;
    }
    if (version != storedVersion) _refuse('STALE_VERSION');
    if (stored != null && stored.completed && !complete) _refuse('FORM_COMPLETED');
    final saved = DiagnosisForm(id: formId, patientId: patientId, visitId: visitId ?? stored?.visitId,
        templateId: templateId, templateCode: template.code, templateVersion: template.version, answers: kept,
        completedAt: complete ? stored?.completedAt ?? _now : null, version: storedVersion + 1,
        createdAt: stored?.createdAt ?? _now, updatedAt: _now);
    (_diagnosisForms[patientId] ??= {})[formId] = saved;
    return saved;
  }

  static Map<String, Object?> _sorted(Map<String, Object?> answers) =>
      {for (final key in answers.keys.toList()..sort()) key: answers[key]};

  // Prescriptions (C4): by patient, highest number first. The clinic numbers them 1, 2, 3 ... across its patients.
  final _prescriptions = <String, List<Prescription>>{};

  static final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  /// Fictional prescriptions for the first demo patient: an old one, a cancelled one, and a recent one that was issued
  /// after an allergy warning (the patient's history records a penicillin allergy).
  void _seedPrescriptions() {
    Prescription seed(int number, int daysAgo, List<PrescriptionLine> lines,
        {String? note, int warnings = 0, String? cancelReason}) {
      final at = _now.subtract(Duration(days: daysAgo));
      final issued = Prescription(id: '00000000-0000-4000-8000-${'$number'.padLeft(12, '0')}', patientId: '1',
          number: number, status: PrescriptionStatus.issued, issuedAt: at, issuedBy: _staff.first.id, note: note,
          warningCount: warnings, lines: lines);
      return cancelReason == null ? issued
          : issued.cancelledWith(reason: cancelReason, at: at.add(const Duration(hours: 3)), by: _staff.first.id);
    }
    // i18n-ignore-start: fictional demo records
    _prescriptions['1'] = [
      seed(3, 3, const [
        PrescriptionLine(medicine: 'Penicillin V 500', dose: 'حبة', frequency: 'كل ٦ ساعات', duration: '٥ أيام',
            note: 'بعد الأكل'),
        PrescriptionLine(medicine: 'Ibuprofen 400 mg', frequency: 'عند الألم'),
      ], note: 'مراجعة بعد خمسة أيام', warnings: 1),
      seed(2, 40, const [
        PrescriptionLine(medicine: 'Amoxicillin 500 mg', dose: 'كبسولة', frequency: 'كل ٨ ساعات', duration: '٥ أيام'),
      ], cancelReason: 'كُتب الدواء لمريض آخر'),
      seed(1, 90, const [
        PrescriptionLine(medicine: 'Ibuprofen 400 mg', frequency: 'عند الألم', duration: 'ثلاثة أيام'),
        PrescriptionLine(medicine: 'Chlorhexidine 0.2%', dose: 'مضمضة', frequency: 'مرتين يوميًا', note: 'دقيقة واحدة'),
        PrescriptionLine(medicine: 'Paracetamol 500 mg', frequency: 'عند الحاجة'),
    // i18n-ignore-end
      ]),
    ];
  }

  /// The allergies the demo knows of a patient: the allergy classes ticked in the history, with no note.
  List<PrescriptionAllergy> _allergies(String patientId) => [
    for (final condition in (_histories[patientId] ?? MedicalHistory.none).conditions)
      if (allergyClassCodes.contains(condition.wire)) PrescriptionAllergy(code: condition.wire),
  ];

  @override
  List<Prescription> prescriptions(String patientId, {int page = 0}) {
    _knownPatient(patientId);
    final all = [...?_prescriptions[patientId]]..sort((a, b) => b.number.compareTo(a.number));
    return all.skip(page * 20).take(20).toList();
  }

  @override
  Prescription prescription(String patientId, String prescriptionId) {
    _knownPatient(patientId);
    return [...?_prescriptions[patientId]].where((item) => item.id == prescriptionId).firstOrNull ?? _refuse('HTTP_404');
  }

  /// The server's rules: a UUID key, 1 to 20 lines that fit, a visit of the same patient, the next number of the clinic,
  /// and a repeat of the request that produced the stored prescription returns it. Another request with the key, or a
  /// key used for another patient, is an IDEMPOTENCY_CONFLICT. The warnings are matched at that moment, as by the
  /// server's text match.
  @override
  Prescription issuePrescription(String patientId, String id, {required List<PrescriptionLine> lines, String? note,
      String? visitId}) {
    _knownPatient(patientId);
    if (!_uuid.hasMatch(id) || !prescriptionFits(lines, note)) _refuse('VALIDATION_FAILED');
    final cleaned = [for (final line in lines) line.cleaned];
    final cleanNote = _clean(note);
    final warnings = matchAllergies(cleaned, _allergies(patientId));
    for (final entry in _prescriptions.entries) {
      for (final stored in entry.value) {
        if (stored.id != id) continue;
        final same = entry.key == patientId && stored.visitId == visitId && stored.note == cleanNote &&
            jsonEncode([for (final line in stored.lines) line.toJson()]) ==
                jsonEncode([for (final line in cleaned) line.toJson()]);
        if (!same) _refuse('IDEMPOTENCY_CONFLICT');
        return stored.withWarnings(warnings);
      }
    }
    if (visitId != null && !(_visits[patientId] ?? const []).any((visit) => visit.id == visitId)) _refuse('HTTP_404');
    var number = 0;
    for (final list in _prescriptions.values) {
      for (final item in list) {
        if (item.number > number) number = item.number;
      }
    }
    final issued = Prescription(id: id, patientId: patientId, visitId: visitId, number: number + 1,
        status: PrescriptionStatus.issued, issuedAt: _now, issuedBy: _staff.first.id, note: cleanNote,
        warningCount: warnings.length, lines: cleaned);
    (_prescriptions[patientId] ??= []).insert(0, issued);
    return issued.withWarnings(warnings);
  }

  @override
  List<PrescriptionWarning> checkPrescription(String patientId, List<PrescriptionLine> lines) {
    _knownPatient(patientId);
    if (!prescriptionFits(lines, null)) _refuse('VALIDATION_FAILED');
    return matchAllergies(lines, _allergies(patientId));
  }

  @override
  Prescription cancelPrescription(String patientId, String prescriptionId, {required String reason}) {
    final stored = prescription(patientId, prescriptionId);
    final text = reason.trim();
    if (text.isEmpty || text.length > maxCancelReasonLength) _refuse('VALIDATION_FAILED');
    if (stored.cancelled) return stored;
    final cancelled = stored.cancelledWith(reason: text, at: _now, by: _staff.first.id);
    final list = _prescriptions[patientId]!;
    list[list.indexWhere((item) => item.id == prescriptionId)] = cancelled;
    return cancelled;
  }

  @override
  List<String> medicineSuggestions({String query = '', int limit = 20}) {
    final issued = [
      for (final list in _prescriptions.values) for (final item in list) if (!item.cancelled) item,
    ]..sort((a, b) => a.issuedAt.compareTo(b.issuedAt));
    final names = <String, String>{};
    final uses = <String, int>{};
    final latest = <String, DateTime>{};
    for (final item in issued) {
      for (final line in item.lines) {
        final key = foldMedicine(line.medicine);
        names.putIfAbsent(key, () => line.medicine);
        uses[key] = (uses[key] ?? 0) + 1;
        latest[key] = item.issuedAt;
      }
    }
    final typed = foldMedicine(query);
    int rank(String key) => key.startsWith(typed) || key.split(' ').any((word) => word.startsWith(typed)) ? 0 : 1;
    final keys = [for (final key in names.keys) if (key.contains(typed)) key]
      ..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        if (byRank != 0) return byRank;
        final byUse = uses[b]!.compareTo(uses[a]!);
        return byUse != 0 ? byUse : latest[b]!.compareTo(latest[a]!);
      });
    return [for (final key in keys.take(limit < 1 ? 1 : limit > 50 ? 50 : limit)) names[key]!];
  }

  @override
  List<Arrival> today(DateTime day) => _arrivals
      .where((arrival) =>
          arrival.at.year == day.year &&
          arrival.at.month == day.month &&
          arrival.at.day == day.day)
      .map(_shown)
      .toList()
    ..sort((a, b) => a.at.compareTo(b.at));

  /// As the server returns it: with the patient's current alerts and whether a visit was recorded
  /// that day.
  Arrival _shown(Arrival arrival) => arrival.copyWith(patient: _withMedical(arrival.patient),
      visitRecorded: (_visits[arrival.patient.id] ?? const []).any((visit) =>
          visit.occurredAt.year == arrival.at.year && visit.occurredAt.month == arrival.at.month &&
          visit.occurredAt.day == arrival.at.day));

  final _visits = <String, List<DentalVisit>>{};
  int _visitIds = 0;

  @override
  List<DentalVisit> visits(String patientId, {int page = 0}) =>
      (_visits[patientId] ?? const []).skip(page * 20).take(20).toList();

  /// The server's rules: notes or a procedure, and a time that is not in the future.
  /// The demo counts what it holds: arrivals by status on those days, visits, payments, and patients added
  /// during the session (counted as today's).
  @override
  ClinicActivity activity(DateTime from, DateTime to) {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day).add(const Duration(days: 1));
    bool within(DateTime at) => !at.isBefore(start) && at.isBefore(end);
    int arrivals(ArrivalStatus status) => _arrivals.where((a) => a.status == status && within(a.at)).length;
    final collected = {for (final currency in Currency.values) currency: 0};
    for (final entries in _ledgers.values) {
      for (final entry in entries) {
        // Money that changed hands: payments in, refunds out.
        if ((entry.isPayment || entry.kind == LedgerKind.refund) && within(entry.date)) {
          collected[entry.currency] = collected[entry.currency]! +
              (entry.isPayment ? 1 : -1) * (entry.isReversal ? -1 : 1) * toCents(entry.amount);
        }
      }
    }
    return ClinicActivity(from: start, to: DateTime(to.year, to.month, to.day),
        booked: arrivals(ArrivalStatus.booked), arrived: arrivals(ArrivalStatus.arrived),
        cancelled: arrivals(ArrivalStatus.cancelled), noShow: arrivals(ArrivalStatus.noShow),
        visits: _visits.values.expand((list) => list).where((visit) => within(visit.occurredAt)).length,
        newPatients: within(_now) ? _patients.length - 3 : 0,
        collected: {for (final entry in collected.entries) entry.key: fromCents(entry.value)});
  }

  final _attachments = <String, List<(Attachment, Uint8List)>>{};
  int _attachmentIds = 0;

  @override
  List<Attachment> attachments(String patientId, {int page = 0}) =>
      [for (final (meta, _) in (_attachments[patientId] ?? const []).reversed.skip(page * 20).take(20)) meta];

  @override
  Attachment uploadAttachment(String patientId, {required String filename, required Uint8List bytes}) {
    if (attachmentProblem(bytes) != null) throw ApiFailure('VALIDATION_FAILED', apiMessage('VALIDATION_FAILED')!);
    final meta = Attachment(id: 'f${++_attachmentIds}', filename: filename, mediaType: attachmentType(bytes)!,
        sizeBytes: bytes.length, createdAt: DateTime.now());
    (_attachments[patientId] ??= []).add((meta, bytes));
    return meta;
  }

  @override
  Uint8List downloadAttachment(String patientId, Attachment attachment) {
    for (final (meta, bytes) in _attachments[patientId] ?? const <(Attachment, Uint8List)>[]) {
      if (meta.id == attachment.id) return bytes;
    }
    throw ApiFailure('HTTP_404', apiMessage('HTTP_404')!);
  }

  final _ledgers = <String, List<LedgerEntry>>{};
  int _ledgerIds = 0;

  @override
  Map<Currency, String> balances(String patientId) => {
    for (final currency in Currency.values) currency: fromCents((_ledgers[patientId] ?? const [])
        .where((entry) => entry.currency == currency).fold(0, (sum, entry) => sum + entry.effectCents)),
  };

  @override
  List<LedgerEntry> ledger(String patientId, {int page = 0}) =>
      (_ledgers[patientId] ?? const []).reversed.skip(page * 20).take(20).toList();

  LedgerEntry _addEntry(String patientId, LedgerEntry Function(String id) build) {
    final entry = build('l${++_ledgerIds}');
    (_ledgers[patientId] ??= []).add(entry);
    return entry;
  }

  /// The server's rules: a positive amount with two decimals and a date that is not in the future.
  String _checkMoney(String amount, DateTime? date) {
    if (parseAmount(amount) != amount || (date != null && date.isAfter(DateTime.now()))) {
      throw ApiFailure('VALIDATION_FAILED', apiMessage('VALIDATION_FAILED')!);
    }
    return amount;
  }

  @override
  LedgerEntry recordPayment(String patientId, {required String amount, required Currency currency,
      PaymentMethod method = PaymentMethod.cash, DateTime? date, String? note}) {
    _checkMoney(amount, date);
    return _addEntry(patientId, (id) => LedgerEntry(id: id, isPayment: true, amount: amount, currency: currency,
        date: date ?? _now, method: method, note: _clean(note)));
  }

  @override
  LedgerEntry addCharge(String patientId, {required String amount, required Currency currency, DateTime? date,
      String? note}) {
    _checkMoney(amount, date);
    return _addEntry(patientId, (id) => LedgerEntry(id: id, isPayment: false, amount: amount, currency: currency,
        date: date ?? _now, note: _clean(note)));
  }

  @override
  LedgerEntry reverseEntry(String patientId, String entryId, {String? reason}) {
    final entries = _ledgers[patientId] ?? [];
    final index = entries.indexWhere((entry) => entry.id == entryId);
    if (index < 0) throw ApiFailure('HTTP_404', apiMessage('HTTP_404')!);
    final original = entries[index];
    if (original.isReversal) throw ApiFailure('VALIDATION_FAILED', apiMessage('VALIDATION_FAILED')!);
    if (original.reversed) throw ApiFailure('ALREADY_REVERSED', apiMessage('ALREADY_REVERSED')!);
    entries[index] = original.markReversed();
    return _addEntry(patientId, (id) => LedgerEntry(id: id, isPayment: original.isPayment, kind: original.kind,
        amount: original.amount, currency: original.currency, date: _now, method: original.method,
        reversesId: original.id, note: _clean(reason)));
  }

  @override
  LedgerEntry refundPatient(String patientId, {required String amount, required Currency currency,
      DateTime? date, required String reason}) {
    _checkMoney(amount, date);
    if (_clean(reason) == null) {
      throw ApiFailure('VALIDATION_FAILED', apiMessage('VALIDATION_FAILED')!);
    }
    return _addEntry(patientId, (id) => LedgerEntry(id: id, isPayment: false, kind: LedgerKind.refund,
        amount: amount, currency: currency, date: date ?? _now, method: PaymentMethod.cash,
        note: _clean(reason)));
  }

  @override
  Outstanding outstanding({bool credit = false}) {
    final totals = {for (final currency in Currency.values) currency: 0};
    final rows = <PatientBalance>[];
    for (final patient in _patients) {
      final entries = _ledgers[patient.id] ?? const <LedgerEntry>[];
      for (final currency in Currency.values) {
        final mine = entries.where((entry) => entry.currency == currency).toList();
        final cents = mine.fold(0, (sum, entry) => sum + entry.effectCents);
        if (credit ? cents >= 0 : cents <= 0) continue;
        totals[currency] = totals[currency]! + cents;
        rows.add(PatientBalance(patientId: patient.id, name: patient.name, phone: patient.phone, currency: currency,
            amount: fromCents(cents), lastEntry: mine.map((entry) => entry.date).reduce((a, b) => a.isAfter(b) ? a : b)));
      }
    }
    rows.sort((a, b) => toCents(b.amount).abs().compareTo(toCents(a.amount).abs()));
    return Outstanding(totals: {for (final entry in totals.entries) entry.key: fromCents(entry.value)}, patients: rows);
  }

  final _expenses = <Expense>[];
  final _ownCategories = <String>[];
  final _removedCategories = <String>{};

  static bool _within(DateTime date, DateTime from, DateTime to) {
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(from) && !day.isAfter(to);
  }

  @override
  ExpenseSummary expenseSummary(DateTime from, DateTime to) {
    final counted = _expenses.where((each) => !each.cancelled && _within(each.date, from, to)).toList();
    Map<Currency, String> spent(Iterable<Expense> rows) => {
      for (final currency in Currency.values) currency: fromCents(rows.where((each) => each.currency == currency)
          .fold(0, (sum, each) => sum + toCents(each.amount))),
    };
    final expenses = spent(counted);
    final income = activity(from, to).collected;
    final seesIncome = can('FINANCE_READ');
    return ExpenseSummary(
      expenses: expenses,
      categories: [for (final name in {for (final each in counted) each.category}.toList()..sort())
        (name: name, totals: spent(counted.where((each) => each.category == name)))],
      income: seesIncome ? {for (final currency in Currency.values) currency: income[currency] ?? '0.00'} : null,
      net: seesIncome ? {for (final currency in Currency.values)
        currency: fromCents(toCents(income[currency] ?? '0.00') - toCents(expenses[currency]!))} : null,
    );
  }

  @override
  List<Expense> expenses(DateTime from, DateTime to, {int page = 0}) =>
      (_expenses.reversed.where((each) => _within(each.date, from, to)).toList()
        ..sort((a, b) => b.date.compareTo(a.date)))
          .skip(page * ClinicStore.listPage).take(ClinicStore.listPage).toList();

  @override
  List<ReceivedPayment> receivedPayments(DateTime from, DateTime to, {int page = 0}) => ([
    for (final patient in _patients)
      for (final entry in (_ledgers[patient.id] ?? const <LedgerEntry>[]).reversed)
        if (entry.kind != LedgerKind.charge && _within(entry.date, from, to))
          ReceivedPayment(id: entry.id, patientId: patient.id, patientName: patient.name,
              refund: entry.kind == LedgerKind.refund, amount: entry.amount, currency: entry.currency, date: entry.date,
              method: entry.method, reversal: entry.isReversal, reversed: entry.reversed),
  ]..sort((a, b) => b.date.compareTo(a.date)))
      .skip(page * ClinicStore.listPage).take(ClinicStore.listPage).toList();

  @override
  Expense recordExpense({required String amount, required Currency currency, required String category,
      required DateTime date, String? note, String? corrects}) {
    _checkMoney(amount, date);
    final known = [...builtInExpenseCategories, ..._ownCategories, otherExpenseCategory]
        .where((name) => foldName(name) == foldName(category));
    if (known.isEmpty) _refuse('VALIDATION_FAILED');
    if (corrects != null) {
      final index = _expenses.indexWhere((each) => each.id == corrects);
      if (index < 0) _refuse('HTTP_404');
      if (_expenses[index].cancelled) _refuse('ALREADY_CANCELLED');
      _expenses[index] = _expenses[index].cancel();
    }
    final saved = Expense(id: 'e${_expenses.length + 1}', amount: amount, currency: currency, category: known.first,
        date: date, note: _clean(note), correctsId: corrects, recordedBy: me.name, createdAt: _now);
    _expenses.add(saved);
    return saved;
  }

  @override
  Expense cancelExpense(String id) {
    final index = _expenses.indexWhere((each) => each.id == id);
    if (index < 0) _refuse('HTTP_404');
    return _expenses[index] = _expenses[index].cancel();
  }

  @override
  List<ExpenseCategory> expenseCategories() => [
    for (final name in [...builtInExpenseCategories, ..._ownCategories])
      if (!_removedCategories.contains(foldName(name))) ExpenseCategory(name),
    const ExpenseCategory(otherExpenseCategory, removable: false),
  ];

  @override
  List<ExpenseCategory> addExpenseCategory(String name) {
    final cleaned = _clean(name);
    if (cleaned == null) _refuse('VALIDATION_FAILED');
    final key = foldName(cleaned);
    _removedCategories.remove(key);
    if (![...builtInExpenseCategories, ..._ownCategories, otherExpenseCategory].any((each) => foldName(each) == key)) {
      _ownCategories.add(cleaned);
    }
    return expenseCategories();
  }

  @override
  List<ExpenseCategory> removeExpenseCategory(String name) {
    if (foldName(name) == foldName(otherExpenseCategory)) _refuse('VALIDATION_FAILED');
    _removedCategories.add(foldName(name));
    return expenseCategories();
  }

  var _prices = const PriceList();

  @override
  PriceList priceList() => _prices;

  @override
  PriceList savePriceList(PriceList list) {
    if (list.version != _prices.version) _refuse('STALE_VERSION');
    return _prices = PriceList(currency: list.currency, items: List.unmodifiable(list.items), version: list.version + 1);
  }

  var _letterhead = const Letterhead();
  Uint8List? _logo;

  @override
  Letterhead letterhead() => _letterhead;

  @override
  Letterhead saveLetterhead(Letterhead letterhead) {
    if (letterhead.version != _letterhead.version) _refuse('STALE_VERSION');
    return _letterhead = letterhead.withLogo(_letterhead.logoId, version: letterhead.version + 1);
  }

  @override
  Uint8List? clinicLogo(Letterhead letterhead) => _logo;

  @override
  Letterhead setClinicLogo(Uint8List? bytes) {
    _logo = bytes;
    return _letterhead = _letterhead.withLogo(bytes == null ? null : 'logo-${identityHashCode(bytes)}');
  }

  static String? _clean(String? text) => text == null || text.trim().isEmpty ? null : text.trim();

  final _plans = <String, List<PlanItem>>{};
  int _planIds = 0;

  /// The id for a new plan item.
  String newPlanItemId() => 'plan${++_planIds}';

  @override
  List<PlanItem> treatmentPlan(String patientId) => List.unmodifiable(_plans[patientId] ?? const <PlanItem>[]);

  @override
  PlanItem savePlanItem(String patientId, PlanItem item) {
    final items = _plans[patientId] ??= [];
    final index = items.indexWhere((stored) => stored.id == item.id);
    if (index >= 0 && items[index].version != item.version) _refuse('STALE_VERSION');
    final saved = _priced(PlanItem(id: item.id, description: item.description.trim(), tooth: item.tooth,
        procedure: item.procedure, status: item.status, estimate: item.estimate, note: item.note,
        sortOrder: item.sortOrder, visitId: item.visitId, version: item.version + 1,
        plannedVisits: item.plannedVisits, visitsDone: index >= 0 ? items[index].visitsDone : 0,
        charged: index >= 0 ? items[index].charged : null));
    if (index >= 0) { items[index] = saved; } else { items.add(saved); }
    return saved;
  }

  /// The item with its next share, worked out as the server does.
  PlanItem _priced(PlanItem item) {
    final estimate = item.estimate;
    if (estimate == null) return item;
    final charged = toCents(item.charged?.amount ?? '0.00');
    final rest = toCents(estimate.amount) - charged;
    final left = (item.plannedVisits - item.visitsDone).clamp(1, 50);
    final unit = estimate.currency == Currency.syp ? 100 : 1;
    var share = rest <= 0 ? 0 : (rest / left / unit).round() * unit;
    if (share <= 0 || share > rest) share = rest;
    return PlanItem(id: item.id, description: item.description, tooth: item.tooth, procedure: item.procedure,
        status: item.status, estimate: estimate, note: item.note, sortOrder: item.sortOrder, visitId: item.visitId,
        version: item.version, plannedVisits: item.plannedVisits, visitsDone: item.visitsDone,
        charged: Money(fromCents(charged), estimate.currency),
        nextShare: rest <= 0 ? null : Money(fromCents(share), estimate.currency));
  }

  @override
  DentalVisit recordVisit(String patientId, {required DateTime occurredAt, List<VisitItem> procedures = const [],
      String? notes, Money? fee, String? planItemId}) {
    if (planItemId != null) {
      final items = _plans[patientId] ?? [];
      final index = items.indexWhere((stored) => stored.id == planItemId);
      if (index < 0) _refuse('HTTP_404');
      final item = items[index];
      final same = fee != null && fee.currency == item.estimate?.currency;
      items[index] = _priced(PlanItem(id: item.id, description: item.description, tooth: item.tooth,
          procedure: item.procedure, status: item.status, estimate: item.estimate, note: item.note,
          sortOrder: item.sortOrder, visitId: item.visitId, version: item.version,
          plannedVisits: item.plannedVisits, visitsDone: item.visitsDone + 1,
          charged: item.estimate == null ? null : Money(fromCents(toCents(item.charged?.amount ?? '0.00')
              + (same ? toCents(fee.amount) : 0)), item.estimate!.currency)));
    }
    final cleanNotes = notes?.trim();
    final items = [for (final item in procedures) if (item.description.trim().isNotEmpty) item];
    if ((cleanNotes == null || cleanNotes.isEmpty) && items.isEmpty) {
      throw ApiFailure('VALIDATION_FAILED', apiMessage('VALIDATION_FAILED')!);
    }
    if (occurredAt.isAfter(DateTime.now())) throw ApiFailure('VALIDATION_FAILED', apiMessage('VALIDATION_FAILED')!);
    final visit = DentalVisit(id: 'v${++_visitIds}', occurredAt: occurredAt,
        notes: cleanNotes == null || cleanNotes.isEmpty ? null : cleanNotes,
        procedures: [for (final item in items) VisitItem(item.description.trim(), item.toothCode)]);
    if (fee != null) _checkMoney(fee.amount, null);
    // As the server does (D100): a procedure that says what the tooth is afterwards is put on the chart.
    for (final item in visit.procedures) {
      // i18n-ignore-start: stored procedure names mapped to tooth states
      final state = const {'حشوة': ToothState.filled, 'علاج عصب': ToothState.rootCanal, 'خلع': ToothState.missing,
        'تاج': ToothState.crown, 'جسر': ToothState.bridge}[item.description];
      // i18n-ignore-end
      final code = item.toothCode;
      if (state != null && code != null && _teeth[patientId]?[code]?.state != state) {
        _record(patientId, code, state, const [], _teeth[patientId]?[code]?.note, occurredAt, 'د. سامر الخطيب'); // i18n-ignore: demo record
      }
    }
    (_visits[patientId] ??= []).add(visit);
    _visits[patientId]!.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    if (fee != null) {
      _addEntry(patientId, (id) => LedgerEntry(id: id, isPayment: false, amount: fee.amount, currency: fee.currency,
          date: occurredAt, visitId: visit.id));
    }
    return visit;
  }

  Arrival _current(Arrival arrival) {
    final index = _arrivals.indexWhere((item) => item.id == arrival.id);
    if (index < 0) throw ApiFailure('HTTP_404', apiMessage('HTTP_404')!);
    final current = _arrivals[index];
    if (current.version != arrival.version) throw ApiFailure('STALE_VERSION', apiMessage('STALE_VERSION')!);
    return current;
  }

  Arrival _save(Arrival arrival) {
    _arrivals[_arrivals.indexWhere((item) => item.id == arrival.id)] = arrival;
    return _shown(arrival);
  }

  /// The server's rules (D27), so the demo behaves the same.
  @override
  Arrival changeStatus(Arrival arrival, ArrivalStatus status, {String? statusNote}) {
    final current = _current(arrival);
    final at = current.at;
    final dayHasCome = !DateTime(at.year, at.month, at.day).isAfter(DateTime(_now.year, _now.month, _now.day));
    if (!current.status.canBecome(status, dayHasCome: dayHasCome)) {
      throw ApiFailure('INVALID_STATUS_TRANSITION', apiMessage('INVALID_STATUS_TRANSITION')!);
    }
    final note = statusNote?.trim();
    return _save(current.copyWith(status: status, version: current.version + 1,
        statusNote: status == ArrivalStatus.cancelled && note != null && note.isNotEmpty ? note : null));
  }

  @override
  Arrival reschedule(Arrival arrival, DateTime at) {
    final current = _current(arrival);
    if (current.status != ArrivalStatus.booked) {
      throw ApiFailure('INVALID_STATUS_TRANSITION', apiMessage('INVALID_STATUS_TRANSITION')!);
    }
    return _save(current.copyWith(at: at, version: current.version + 1));
  }

  @override
  Arrival getAppointment(String id) {
    final index = _arrivals.indexWhere((item) => item.id == id);
    if (index < 0) throw ApiFailure('HTTP_404', apiMessage('HTTP_404')!);
    return _shown(_arrivals[index]);
  }

  @override
  List<Arrival> patientAppointments(String patientId, {required bool upcoming}) => (_arrivals
      .where((arrival) => arrival.patient.id == patientId && arrival.at.isBefore(_now) != upcoming)
      .map(_shown)
      .toList()
    ..sort((a, b) => upcoming ? a.at.compareTo(b.at) : b.at.compareTo(a.at)))
      .take(50).toList();

  /// Newest first, as on the server.
  @override
  List<Patient> search(String query, {int page = 0}) {
    final term = query.trim();
    final digits = _digits(term);
    return _patients.reversed.map(_withMedical).where((patient) {
      return patient.name.contains(term) ||
          (digits.isNotEmpty &&
              RegExp(r'^[\d٠-٩۰-۹\s()+-]+$').hasMatch(term) && // i18n-ignore: digits typed in a phone search
              _digits(patient.phone).contains(digits));
    }).skip(page * 20).take(20).toList();
  }

  @override
  Patient getPatient(String id) => _withMedical(_patients.firstWhere((patient) => patient.id == id));

  @override
  Patient updatePatient(Patient patient, PatientDetails details) {
    _check(details);
    final updated = details.applyTo(patient.id, version: patient.version + 1);
    _patients[_patients.indexWhere((item) => item.id == patient.id)] = updated;
    for (int index = 0; index < _arrivals.length; index++) {
      if (_arrivals[index].patient.id == patient.id) {
        _arrivals[index] = _arrivals[index].copyWith(patient: updated);
      }
    }
    return updated;
  }

  @override
  Patient createPatient(PatientDetails details) {
    _check(details);
    final patient = details.applyTo('${_patients.length + 1}');
    _patients.add(patient);
    return patient;
  }

  /// The server's rules, so the demo behaves the same.
  void _check(PatientDetails details) {
    if (details.name.trim().isEmpty) throw ArgumentError('A name is required.');
    final birth = details.birthDate;
    if (birth != null && (birth.year < 1900 || birth.isAfter(DateTime.now()))) {
      throw ArgumentError('Enter a birth date between 1900 and today.');
    }
  }

  String _digits(String text) {
    final result = StringBuffer();
    for (final code in text.codeUnits) {
      if (code >= 48 && code <= 57) result.writeCharCode(code);
      if (code >= 0x660 && code <= 0x669) result.write(code - 0x660);
      if (code >= 0x6f0 && code <= 0x6f9) result.write(code - 0x6f0);
    }
    return result.toString();
  }

  @override
  List<String> appointmentReasons() {
    final uses = <String, int>{};
    for (final arrival in _arrivals) {
      if (arrival.reason case final reason?) uses[reason] = (uses[reason] ?? 0) + 1;
    }
    return uses.keys.toList()..sort((a, b) => uses[b]!.compareTo(uses[a]!));
  }

  @override
  Arrival book(DateTime at, {Patient? patient, String? name, String? phone, String? reason,
      String? note}) {
    final cleanName = name?.trim() ?? '';
    final cleanPhone = phone?.trim() ?? '';
    if (patient == null && cleanName.isEmpty) throw ArgumentError('A name is required.');
    final selected = patient ??
        Patient('${_patients.length + 1}', cleanName, cleanPhone);
    final cleanNote = note?.trim();
    final arrival = Arrival(selected, at, id: 'a${++_arrivalIds}', reason: _clean(reason),
        note: cleanNote == null || cleanNote.isEmpty ? null : cleanNote);
    if (patient == null) _patients.add(selected);
    _arrivals.add(arrival);
    return arrival;
  }
}
