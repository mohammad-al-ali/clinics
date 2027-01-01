// The cases of AllergyCheckTest.java.
import 'package:clinics_mobile/local/allergy_check.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _allergy(String kind, [String? note]) => {'class': kind, 'note': ?note};

List<Object?> _lines(List<String> medicines, List<Map<String, Object?>> allergies) =>
    [for (final warning in allergyWarnings(medicines, {'allergies': allergies})) warning['line']];

void main() {
  test('the note and the substance of the class match in either direction, whatever the case or digits', () {
    final note = _allergy('ALLERGY_OTHER', 'Ibuprofen، أُموكسيسيلين ٥٠٠');
    expect(_lines(['IBUPROFEN 400 mg', 'اموكسيسيلين 500', 'ibu', 'Paracetamol'], [note]), [0, 1, 2]);
    expect(_lines(['Penicillin V', 'بنسيلين'], [_allergy('ALLERGY_PENICILLIN')]), [0, 1]);
  });

  test('nothing matches through a class', () {
    expect(_lines(['Amoxicillin 500', 'Augmentin', 'Naproxen', 'Aspirin'],
        [_allergy('ALLERGY_PENICILLIN'), _allergy('ALLERGY_NSAID')]), isEmpty);
  });

  test('short terms and names never match', () {
    expect(_lines(['ib', 'ac', ''], [_allergy('ALLERGY_OTHER', 'ibuprofen, ace')]), isEmpty);
    expect(_lines(['Paracetamol'], [_allergy('ALLERGY_OTHER', '  ')]), isEmpty);
    expect(_lines(['Latex'], [_allergy('ALLERGY_LOCAL_ANESTHETIC')]), isEmpty);
  });

  test('an allergy ticked on the checklist counts', () {
    expect(allergyWarnings(['penicillin'], {'conditions': ['ALLERGY_PENICILLIN']}), hasLength(1));
    expect(allergyWarnings(['penicillin'], null), isEmpty);
  });
}
