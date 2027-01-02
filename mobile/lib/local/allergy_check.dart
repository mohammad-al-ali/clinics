// The server's allergy check (AllergyCheck.java), so a phone warns the same way without a connection. It is a text
// match, not a drug-class check. A change to one side is a change to both, and their tests use the same cases.
import '../clinic.dart' show foldName;

const _shortest = 3;

/// The substance an allergy class is named after, in the spellings a doctor may type.
const _ownNames = {
  // i18n-ignore-start: matched against what the doctor types
  'ALLERGY_PENICILLIN': ['penicillin', 'بنسلين', 'بنسيلين'],
  'ALLERGY_SULFA': ['sulfa', 'سلفا'],
  'ALLERGY_IODINE': ['iodine', 'يود'],
  'ALLERGY_LATEX': ['latex', 'لاتكس'],
  'ALLERGY_CODEINE_HYPNOTIC': ['codeine', 'كوديين'],
  // i18n-ignore-end
};

const _classes = ['ALLERGY_LOCAL_ANESTHETIC', 'ALLERGY_PENICILLIN', 'ALLERGY_SULFA', 'ALLERGY_NSAID', 'ALLERGY_LATEX',
  'ALLERGY_IODINE', 'ALLERGY_CODEINE_HYPNOTIC', 'ALLERGY_OTHER'];

/// Folded words separated by single spaces, with every digit written 0 to 9.
String _words(String value) => foldName(value)
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim()
    .replaceAllMapped(RegExp('[\u0660-\u0669\u06F0-\u06F9]'), (digit) {
      final code = digit[0]!.codeUnitAt(0);
      return '${code - (code >= 0x06F0 ? 0x06F0 : 0x0660)}';
    });

Set<String> _terms(Map<dynamic, dynamic> allergy) {
  final note = allergy['note'] as String?;
  return {
    // i18n-ignore-start: separators a doctor types
    for (final text in [
      ...?_ownNames[allergy['class']],
      if (note != null) ...[note, ...note.split(RegExp('[,،;؛/+\\n]'))],
    // i18n-ignore-end
    ])
      if (_words(text) case final term when term.length >= _shortest) term,
  };
}

/// The warnings of [medicines] against a medical history of the copy, shaped like the server's.
List<Map<String, Object?>> allergyWarnings(List<String> medicines, Map<String, dynamic>? history) {
  if (history == null) return const [];
  final allergies = [for (final each in history['allergies'] as List? ?? const []) each as Map];
  // An allergy ticked on the checklist, with no entry of that class in the list.
  for (final code in history['conditions'] as List? ?? const []) {
    if (_classes.contains(code) && !allergies.any((known) => known['class'] == code)) allergies.add({'class': code});
  }
  final terms = [for (final allergy in allergies) _terms(allergy)];
  return [
    for (final (line, medicine) in medicines.indexed)
      for (final (index, allergy) in allergies.indexed)
        if (_words(medicine) case final name
            when name.length >= _shortest && terms[index].any((term) => name.contains(term) || term.contains(name)))
          {'line': line, 'allergy': allergy},
  ];
}
