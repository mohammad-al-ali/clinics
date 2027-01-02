package com.clinics.prescriptions;

import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import com.clinics.patients.MedicalInterview.Allergy;
import com.clinics.patients.MedicalInterview.AllergyClass;
import com.clinics.shared.ArabicText;

/**
 * The allergy warning of a prescription: a plain text match between each medicine name and what the patient's medical
 * history says about an allergy. It is NOT a drug-class check. «Amoxicillin» is not found for a penicillin allergy
 * unless a note says so, and a prescription with no warning proves nothing. A class dictionary (which medicines belong to
 * which family) is medical content that needs the dentists' review and is deliberately not built. The server gives no
 * dosing advice and never blocks an issue because of a warning; the doctor decides.
 *
 * <p>A clinic may link medicines to an allergy itself (D117); those names are compared the same way. The app never links
 * one on its own.
 *
 * <p>What is compared, after folding both sides (case, diacritics, hamza and alef forms, punctuation, Arabic-Indic
 * digits): the medicine name against the words of the allergy's free note (the whole note and each part between commas,
 * slashes, semicolons, and plus signs), and against the substance the allergy class itself names (penicillin, sulfa,
 * iodine, latex, codeine; the other classes name none). A medicine matches when its name contains such a term or such a
 * term contains the whole name. A term or a name shorter than {@value #MIN_LENGTH} letters never matches, so «ace»
 * does not match half the pharmacy. Only allergies are read here, never another condition, so a warning can never name
 * a sensitive condition (D80).
 */
final class AllergyCheck {
    static final int MIN_LENGTH = 3;

    /** The substance an allergy class is named after, in the spellings a doctor may type. No other mapping exists. */
    private static final Map<AllergyClass, List<String>> OWN_NAMES = Map.of(
            AllergyClass.ALLERGY_PENICILLIN, List.of("penicillin", "بنسلين", "بنسيلين"),
            AllergyClass.ALLERGY_SULFA, List.of("sulfa", "سلفا"),
            AllergyClass.ALLERGY_IODINE, List.of("iodine", "يود"),
            AllergyClass.ALLERGY_LATEX, List.of("latex", "لاتكس"),
            AllergyClass.ALLERGY_CODEINE_HYPNOTIC, List.of("codeine", "كوديين"));

    private AllergyCheck() {}

    /** The medicine at {@code line} (a zero-based index into the request's lines) matches {@code allergy}. */
    record Match(int line, Allergy allergy) {}

    /** Every (line, allergy) pair that matches, in line order and then in the order of {@code allergies}. */
    static List<Match> match(List<String> medicines, List<Allergy> allergies, Map<String, List<String>> linked) {
        var found = new ArrayList<Match>();
        var termsOfAllergy = allergies.stream().map(allergy -> terms(allergy, linked)).toList();
        for (int line = 0; line < medicines.size(); line++) {
            String name = normalise(medicines.get(line));
            for (int index = 0; index < allergies.size(); index++) {
                if (matches(name, termsOfAllergy.get(index))) found.add(new Match(line, allergies.get(index)));
            }
        }
        return found;
    }

    private static boolean matches(String name, Set<String> terms) {
        if (name.length() < MIN_LENGTH) return false;
        for (String term : terms) {
            if (name.contains(term) || term.contains(name)) return true;
        }
        return false;
    }

    private static Set<String> terms(Allergy allergy, Map<String, List<String>> linked) {
        var terms = new LinkedHashSet<String>();
        for (String own : OWN_NAMES.getOrDefault(allergy.kind(), List.of())) add(terms, own);
        if (allergy.note() != null) {
            add(terms, allergy.note());
            for (String part : allergy.note().split("[,،;؛/+\\n]")) add(terms, part);
        }
        // What the clinic's doctor linked: to the class, or for one added by name to that name (D117).
        String named = allergy.kind() == AllergyClass.ALLERGY_OTHER ? allergy.note() : allergy.kind().name();
        if (named != null) {
            for (String medicine : linked.getOrDefault(ArabicText.foldName(named), List.of())) add(terms, medicine);
        }
        return terms;
    }

    private static void add(Set<String> terms, String text) {
        String term = normalise(text);
        if (term.length() >= MIN_LENGTH) terms.add(term);
    }

    /** Folded words separated by single spaces, with every digit written 0 to 9. Also used by the suggestions. */
    static String normalise(String value) {
        String folded = ArabicText.foldWords(value);
        var text = new StringBuilder(folded.length());
        for (int index = 0; index < folded.length(); index++) {
            char letter = folded.charAt(index);
            text.append(Character.isDigit(letter) ? (char) ('0' + Character.digit(letter, 10)) : letter);
        }
        return text.toString();
    }
}
