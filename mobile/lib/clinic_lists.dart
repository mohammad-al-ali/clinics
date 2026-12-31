import 'clinic.dart' show foldName;
import 'codes.dart';
import 'l10n/app_strings.dart';
import 'syria_places.dart';

/// The pick lists a clinic manages (D99, D110); [path] is the list's name under /api/clinic-lists.
enum ListKind {
  procedure('procedures', 'VISITS_WRITE'),
  medicine('medicines', 'PRESCRIPTIONS_WRITE', 120),
  dose('doses', 'PRESCRIPTIONS_WRITE', 60),
  frequency('frequencies', 'PRESCRIPTIONS_WRITE', 60),
  duration('durations', 'PRESCRIPTIONS_WRITE', 60),
  disease('diseases', 'MEDICAL_WRITE'),
  allergy('allergies', 'MEDICAL_WRITE'),
  visitReason('visit-reasons', 'APPOINTMENTS_WRITE'),
  area('areas', 'PATIENTS_WRITE'),
  occupation('occupations', 'PATIENTS_WRITE');

  const ListKind(this.path, this.permission, [this.maxLength = 80]);
  final String path;

  /// What the server asks for, to read the list as much as to change it.
  final String permission;
  final int maxLength;

  /// The names every clinic starts with. Areas depend on the governorate, so the patient form gives them itself.
  List<String> get builtIn => switch (this) {
    procedure => [for (final each in VisitProcedure.values) each.label],
    // Names only: the dose stays the doctor's (D100).
    medicine => ['Amoxicillin 500 mg', 'Amoxicillin + Clavulanic acid 1 g', 'Metronidazole 500 mg',
      'Clindamycin 300 mg', 'Azithromycin 500 mg', 'Ibuprofen 400 mg', 'Paracetamol 500 mg', 'Diclofenac 50 mg',
      appStrings.rxMedChlorhexidine, 'Amoxicillin 250 mg',
      'Doxycycline 100 mg', 'Naproxen 500 mg', 'Mefenamic acid 500 mg', 'Paracetamol 1 g', 'Prednisolone 5 mg',
      'Tranexamic acid 500 mg', appStrings.rxMedNystatin, appStrings.rxMedMiconazole, appStrings.rxMedAcyclovir,
      appStrings.rxMedLidocaine, appStrings.rxMedBenzydamine, appStrings.rxMedFluoride],
    dose => [appStrings.rxDoseOnePill, appStrings.rxDoseOneCapsule, appStrings.rxDoseRinse],
    frequency => [appStrings.rxFreqEvery8Hours, appStrings.rxFreqEvery12Hours, appStrings.rxFreqOnceDaily,
      appStrings.rxFreqAsNeeded],
    duration => [for (final days in const [3, 5, 7]) appStrings.rxQuickDays(days)],
    disease || allergy => [for (final each in _conditions) each.label],
    visitReason => AppointmentReason.suggestions,
    area => const [],
    occupation => commonOccupations,
  };

  /// The coded conditions of the two medical lists.
  Iterable<MedicalCondition> get _conditions => MedicalCondition.values.where((each) => !each.derivedOnly
      && (each.group == MedicalGroup.allergies) == (this == allergy));

  /// A condition that raises an alert always stays: without it on the checklist nobody would ask about it (D110).
  bool isFixed(String name) => (this == disease || this == allergy)
      && _conditions.any((each) => each.level != AlertLevel.record && foldName(each.label) == foldName(name));
}

/// How one list of the clinic differs from the built-in one: the names it added, and the names it removed.
class ClinicList {
  const ClinicList({this.added = const [], this.hidden = const []});

  factory ClinicList.fromJson(Map json) => ClinicList(
      added: [for (final name in json['items'] as List) name as String],
      hidden: [for (final name in json['hidden'] as List? ?? const []) name as String]);

  final List<String> added;
  final List<String> hidden;

  bool hides(String name) => hidden.any((each) => foldName(each) == foldName(name));

  /// The names to offer out of [names], in their order: each once, without the removed ones.
  List<String> keep(Iterable<String> names) {
    final seen = {for (final name in hidden) foldName(name)};
    return [for (final name in names) if (seen.add(foldName(name))) name];
  }

  /// The built-in names, then the clinic's own.
  List<String> after(List<String> builtIn) => keep([...builtIn, ...added]);
}
