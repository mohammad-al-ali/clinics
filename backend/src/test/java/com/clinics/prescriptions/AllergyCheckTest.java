package com.clinics.prescriptions;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import org.junit.jupiter.api.Test;
import com.clinics.patients.MedicalInterview.Allergy;
import com.clinics.patients.MedicalInterview.AllergyClass;

/** The allergy warning is a text match only: what it finds, what it does not, and that it has no class dictionary. */
class AllergyCheckTest {
    private static Allergy allergy(AllergyClass kind, String note) {
        return new Allergy(kind, null, null, note);
    }

    private static List<Integer> lines(List<String> medicines, Allergy... allergies) {
        return AllergyCheck.match(medicines, List.of(allergies)).stream().map(AllergyCheck.Match::line).toList();
    }

    @Test
    void theNoteAndTheSubstanceTheClassNamesAreMatchedInEitherDirectionIgnoringCaseDiacriticsAndDigitForms() {
        Allergy note = allergy(AllergyClass.ALLERGY_OTHER, "Ibuprofen، أُموكسيسيلين ٥٠٠");
        assertThat(lines(List.of("IBUPROFEN 400 mg", "اموكسيسيلين 500", "ibu", "Paracetamol"), note)).containsExactly(0, 1, 2);
        assertThat(lines(List.of("Penicillin V", "بنسيلين"), allergy(AllergyClass.ALLERGY_PENICILLIN, null)))
                .containsExactly(0, 1);
    }

    @Test
    void nothingMatchesThroughAClassSoAmoxicillinIsNotFoundForAPenicillinAllergy() {
        assertThat(lines(List.of("Amoxicillin 500", "Augmentin", "Naproxen", "Aspirin"),
                allergy(AllergyClass.ALLERGY_PENICILLIN, null), allergy(AllergyClass.ALLERGY_NSAID, null))).isEmpty();
    }

    @Test
    void shortTermsAndShortNamesNeverMatchAndAnEmptyNoteMatchesNothing() {
        assertThat(lines(List.of("ib", "ac", ""), allergy(AllergyClass.ALLERGY_OTHER, "ibuprofen, ace"))).isEmpty();
        assertThat(lines(List.of("Paracetamol"), allergy(AllergyClass.ALLERGY_OTHER, "  "))).isEmpty();
        assertThat(lines(List.of("Latex"), allergy(AllergyClass.ALLERGY_LOCAL_ANESTHETIC, null))).isEmpty();
    }

    @Test
    void oneLineCanMatchSeveralAllergiesAndEachMatchIsReportedWithItsAllergy() {
        Allergy first = allergy(AllergyClass.ALLERGY_OTHER, "ibuprofen");
        Allergy second = allergy(AllergyClass.ALLERGY_NSAID, "ibuprofen, naproxen");
        var matches = AllergyCheck.match(List.of("Paracetamol", "Ibuprofen 400"), List.of(first, second));
        assertThat(matches).extracting(AllergyCheck.Match::line).containsExactly(1, 1);
        assertThat(matches).extracting(AllergyCheck.Match::allergy).containsExactly(first, second);
    }
}
