import 'codes.dart';
import 'l10n/app_strings.dart';

// Prescriptions (C4): what a doctor writes for a patient, never edited, cancelled with a reason. The shapes follow
// `backend/openapi.yaml` (Prescription, PrescriptionLine, PrescriptionWarning); nothing here depends on the order of a
// JSON object's keys, and every field the contract marks nullable may be null or absent.

/// The limits of the contract: 1 to 20 lines, each with a medicine name of up to 120 characters and short free text.
const maxPrescriptionLines = 20;
const maxMedicineLength = 120;
const maxLineFieldLength = 60;
const maxLineNoteLength = 200;
const maxPrescriptionNoteLength = 1000;
const maxCancelReasonLength = 500;

/// Whether a prescription is in force. A cancelled one keeps its number and its lines.
enum PrescriptionStatus {
  issued('ISSUED'),
  cancelled('CANCELLED');

  const PrescriptionStatus(this.wire);
  final String wire;

  static PrescriptionStatus? parse(Object? value) {
    for (final status in values) {
      if (status.wire == value) return status;
    }
    return null;
  }
}

/// What the patient's reaction was, as the medical history records it. The words are the dentists' to review.
enum AllergyReaction {
  rash('RASH'),
  swelling('SWELLING'),
  breathing('BREATHING_DIFFICULTY'),
  anaphylaxis('ANAPHYLAXIS'),
  other('OTHER');

  const AllergyReaction(this.wire);
  final String wire;
  String get label => switch (this) {
    rash => appStrings.allergyReactionRash,
    swelling => appStrings.allergyReactionSwelling,
    breathing => appStrings.allergyReactionBreathing,
    anaphylaxis => appStrings.allergyReactionAnaphylaxis,
    other => appStrings.allergyReactionOther,
  };

  static AllergyReaction? parse(Object? value) {
    for (final reaction in values) {
      if (reaction.wire == value) return reaction;
    }
    return null;
  }
}

enum AllergySeverity {
  mild('MILD'),
  moderate('MODERATE'),
  severe('SEVERE');

  const AllergySeverity(this.wire);
  final String wire;
  String get label => switch (this) {
    mild => appStrings.allergySeverityMild,
    moderate => appStrings.allergySeverityModerate,
    severe => appStrings.allergySeveritySevere,
  };

  static AllergySeverity? parse(Object? value) {
    for (final severity in values) {
      if (severity.wire == value) return severity;
    }
    return null;
  }
}

/// The allergy classes of the medical history (AllergyClass in openapi.yaml). Each is also a [MedicalCondition].
const allergyClassCodes = {
  'ALLERGY_LOCAL_ANESTHETIC', 'ALLERGY_PENICILLIN', 'ALLERGY_SULFA', 'ALLERGY_NSAID', 'ALLERGY_LATEX', 'ALLERGY_IODINE',
  'ALLERGY_CODEINE_HYPNOTIC', 'ALLERGY_OTHER',
};

/// The allergy a medicine name matched, as the server returns it: only to a caller who may read the medical history.
class PrescriptionAllergy {
  const PrescriptionAllergy({required this.code, this.reaction, this.severity, this.note});

  /// Null for something that is not an allergy this client can read.
  static PrescriptionAllergy? tryParse(Object? json) {
    if (json is! Map) return null;
    final code = json['class'];
    if (code is! String) return null;
    final note = json['note'];
    return PrescriptionAllergy(code: code, reaction: AllergyReaction.parse(json['reaction']),
        severity: AllergySeverity.parse(json['severity']), note: note is String && note.trim().isNotEmpty ? note.trim() : null);
  }

  /// The class, as AllergyClass names it.
  final String code;
  final AllergyReaction? reaction;
  final AllergySeverity? severity;
  final String? note;

  /// «حساسية البنسلين»; a class this client does not know is still an allergy.
  String get label => MedicalCondition.parse(code)?.label ?? appStrings.allergyRecordedUnknown;

  /// «حساسية البنسلين (شديدة، طفح جلدي): ملاحظة».
  String get text {
    final details = [?severity?.label, ?reaction?.label].join(appStrings.listSeparator);
    return '$label${details.isEmpty ? '' : ' ($details)'}${note == null ? '' : ': $note'}';
  }
}

/// The medicine of line [line] (an index into the lines that were sent) matched a recorded allergy by text.
/// [allergy] is absent for a caller who may not read the medical history.
class PrescriptionWarning {
  const PrescriptionWarning({required this.line, this.allergy});

  static PrescriptionWarning? tryParse(Object? json) {
    if (json is! Map) return null;
    final line = json['line'];
    if (line is! num) return null;
    return PrescriptionWarning(line: line.toInt(), allergy: PrescriptionAllergy.tryParse(json['allergy']));
  }

  final int line;
  final PrescriptionAllergy? allergy;
}

String? _text(Object? value) => value is String && value.trim().isNotEmpty ? value.trim() : null;

/// One medicine of a prescription. Only the name is required; the rest is the doctor's own words.
class PrescriptionLine {
  const PrescriptionLine({required this.medicine, this.dose, this.frequency, this.duration, this.note});

  factory PrescriptionLine.fromJson(Map json) => PrescriptionLine(medicine: _text(json['medicine']) ?? '',
      dose: _text(json['dose']), frequency: _text(json['frequency']), duration: _text(json['duration']),
      note: _text(json['note']));

  final String medicine;
  final String? dose;
  final String? frequency;
  final String? duration;
  final String? note;

  /// The request body of a line: trimmed, and without a field that was left empty.
  Map<String, Object> toJson() => {
    'medicine': medicine.trim(),
    if (_text(dose) case final text?) 'dose': text,
    if (_text(frequency) case final text?) 'frequency': text,
    if (_text(duration) case final text?) 'duration': text,
    if (_text(note) case final text?) 'note': text,
  };

  /// The same line trimmed, with an empty field null.
  PrescriptionLine get cleaned => PrescriptionLine.fromJson(toJson());
}

// i18n-ignore-start: the letters a phone's code is written with
const _letters = ['أ', 'ب', 'ج', 'د', 'هـ', 'و', 'ز', 'ح', 'ط', 'ي', 'ك', 'ل', 'م', 'ن', 'س', 'ع', 'ف', 'ص', 'ق', 'ر'];
// i18n-ignore-end

String _phoneLetter(int code) => code >= 1 && code <= _letters.length ? _letters[code - 1] : '$code';

/// A prescription as the list and the detail return it. A read has [warningCount] only; the issue answer also carries
/// [warnings], matched against the allergies recorded at that moment.
class Prescription {
  const Prescription({required this.id, required this.patientId, this.visitId, required this.number, required this.status,
    this.phoneCode, this.phoneNumber, required this.issuedAt, required this.issuedBy, this.cancelledAt, this.cancelledBy, this.cancelReason, this.note,
    this.warningCount = 0, this.lines = const [], this.warnings = const []});

  /// [local] turns the server's instant into clinic-local time.
  factory Prescription.fromJson(Map json, DateTime Function(DateTime instant) local) {
    final cancelledAt = json['cancelledAt'];
    final lines = json['lines'];
    final warnings = json['warnings'];
    return Prescription(
      id: json['id'] as String,
      patientId: json['patientId'] as String,
      visitId: json['visitId'] as String?,
      number: (json['number'] as num).toInt(),
      phoneCode: (json['phoneCode'] as num?)?.toInt(),
      phoneNumber: (json['phoneNumber'] as num?)?.toInt(),
      status: PrescriptionStatus.parse(json['status']) ?? PrescriptionStatus.issued,
      issuedAt: local(DateTime.parse(json['issuedAt'] as String)),
      issuedBy: json['issuedBy'] as String? ?? '',
      cancelledAt: cancelledAt is String ? local(DateTime.parse(cancelledAt)) : null,
      cancelledBy: json['cancelledBy'] as String?,
      cancelReason: _text(json['cancelReason']),
      note: _text(json['note']),
      warningCount: (json['warningCount'] as num?)?.toInt() ?? 0,
      lines: lines is List ? [for (final line in lines) if (line is Map) PrescriptionLine.fromJson(line)] : const [],
      warnings: warnings is List ? [for (final warning in warnings) ?PrescriptionWarning.tryParse(warning)] : const [],
    );
  }

  final String id;
  final String patientId;
  final String? visitId;

  /// The clinic's own number, 1, 2, 3 ... with no gaps; cancelling keeps it.
  final int number;

  /// The phone that wrote it and that phone's own count; null for one written in a browser.
  final int? phoneCode;
  final int? phoneNumber;

  /// What the paper says: «ب-3» from a phone, else the clinic's number.
  String get label => phoneCode == null || phoneNumber == null ? '$number' : '${_phoneLetter(phoneCode!)}-$phoneNumber';
  final PrescriptionStatus status;
  final DateTime issuedAt;

  /// The id of the account that issued it. The data carries no name.
  final String issuedBy;
  final DateTime? cancelledAt;
  final String? cancelledBy;
  final String? cancelReason;
  final String? note;

  /// How many allergy warnings were shown when it was issued.
  final int warningCount;
  final List<PrescriptionLine> lines;
  final List<PrescriptionWarning> warnings;

  bool get cancelled => status == PrescriptionStatus.cancelled;

  Prescription withWarnings(List<PrescriptionWarning> found) => Prescription(id: id, patientId: patientId,
      visitId: visitId, number: number, status: status, issuedAt: issuedAt, issuedBy: issuedBy, cancelledAt: cancelledAt,
      cancelledBy: cancelledBy, cancelReason: cancelReason, note: note, warningCount: warningCount, lines: lines,
      warnings: found);

  Prescription cancelledWith({required String reason, required DateTime at, required String by}) => Prescription(
      id: id, patientId: patientId, visitId: visitId, number: number, status: PrescriptionStatus.cancelled,
      issuedAt: issuedAt, issuedBy: issuedBy, cancelledAt: at, cancelledBy: by, cancelReason: reason, note: note,
      warningCount: warningCount, lines: lines);
}

/// Whether a request holds what the server accepts: 1 to 20 lines, each with a medicine name and fields within their
/// limits, and a note of up to 1000 characters.
bool prescriptionFits(List<PrescriptionLine> lines, String? note) {
  if (lines.isEmpty || lines.length > maxPrescriptionLines) return false;
  if ((note?.trim().length ?? 0) > maxPrescriptionNoteLength) return false;
  for (final line in lines) {
    final medicine = line.medicine.trim();
    if (medicine.isEmpty || medicine.length > maxMedicineLength) return false;
    if ((line.dose?.trim().length ?? 0) > maxLineFieldLength ||
        (line.frequency?.trim().length ?? 0) > maxLineFieldLength ||
        (line.duration?.trim().length ?? 0) > maxLineFieldLength ||
        (line.note?.trim().length ?? 0) > maxLineNoteLength) {
      return false;
    }
  }
  return true;
}

/// A medicine name or an allergy term without the spelling differences people type: case, Arabic diacritics, hamza
/// forms, taa marbuta, final yaa, Arabic-Indic digits, and runs of spaces.
String foldMedicine(String value) => value.trim().toLowerCase()
    // i18n-ignore-start: Arabic letter and digit folding for matching
    .replaceAll(RegExp('[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAllMapped(RegExp('[٠-٩]'), (match) => '${match[0]!.codeUnitAt(0) - 0x660}')
    .replaceAllMapped(RegExp('[۰-۹]'), (match) => '${match[0]!.codeUnitAt(0) - 0x6f0}')
    // i18n-ignore-end
    .replaceAll(RegExp(r'\s+'), ' ');

/// The one substance an allergy class itself names; the others have none.
// i18n-ignore-start: keywords matched against medicine names
const _substances = <String, List<String>>{
  'ALLERGY_PENICILLIN': ['penicillin', 'بنسلين', 'بنيسلين'],
  'ALLERGY_SULFA': ['sulfa', 'سلفا'],
  'ALLERGY_IODINE': ['iodine', 'يود'],
  'ALLERGY_LATEX': ['latex', 'لاتكس'],
  'ALLERGY_CODEINE_HYPNOTIC': ['codeine', 'كوديين'],
};
// i18n-ignore-end

bool _enoughLetters(String text) => RegExp(r'\p{L}', unicode: true).allMatches(text).length >= 3;

/// A simplified copy of the server's text match, for the demo store: a medicine name matches an allergy when it contains
/// one of the allergy's terms (its note, whole and split at commas, slashes, semicolons, and plus signs, and the
/// substance its class names) or such a term contains the whole name. Names and terms of fewer than three letters never
/// match. **A missing warning proves nothing:** this is not a drug-class check.
List<PrescriptionWarning> matchAllergies(List<PrescriptionLine> lines, Iterable<PrescriptionAllergy> allergies) {
  final found = <PrescriptionWarning>[];
  for (final (index, line) in lines.indexed) {
    final name = foldMedicine(line.medicine);
    if (!_enoughLetters(name)) continue;
    for (final allergy in allergies) {
      final terms = <String>{
        if (allergy.note case final note?) ...[foldMedicine(note), ...note.split(RegExp(r'[,،;؛/+]')).map(foldMedicine)], // i18n-ignore: separators in stored notes
        for (final substance in _substances[allergy.code] ?? const <String>[]) foldMedicine(substance),
      };
      if (terms.any((term) => _enoughLetters(term) && (name.contains(term) || term.contains(name)))) {
        found.add(PrescriptionWarning(line: index, allergy: allergy));
      }
    }
  }
  return found;
}
