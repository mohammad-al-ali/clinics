package com.clinics.patients;

import java.util.ArrayList;
import java.util.EnumSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import com.clinics.shared.ApiException;
import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;
import tools.jackson.core.type.TypeReference;
import tools.jackson.databind.json.JsonMapper;

/**
 * The structured part of the medical interview (D80, docs/MEDICAL_QUESTIONS.md): the answers to the questions, the
 * state of the steps, the medicines, and the drug allergies. The catalogues here are the only place the codes are
 * defined; openapi.yaml mirrors them. Nothing here is ever defaulted to "no": a question or step the doctor did not
 * send is absent, and absent means not asked.
 */
public final class MedicalInterview {
    private MedicalInterview() {}

    public enum Answer { YES, NO, UNKNOWN }

    /** A step's state when the doctor pressed next («ASKED») or the patient did not know. Not asked is absence. */
    public enum StepState { ASKED, UNKNOWN }

    /** The steps whose own state is stored: the disease chips, the medicine list, and the allergy list. */
    public enum Step { DISEASES, MEDICINES, ALLERGIES }

    /**
     * The questions with a yes, no, or unknown answer. {@code raises} is the alert code a YES adds, or null when a
     * yes is only recorded. The three female-only questions are refused for a patient recorded as male.
     */
    public enum Question {
        UNDER_TREATMENT(MedicalCondition.UNDER_TREATMENT, true, false),
        SERIOUS_ILLNESS(MedicalCondition.SERIOUS_ILLNESS, true, false),
        SURGERIES(null, true, false),
        HOSPITALISED_5Y(null, true, false),
        BLEED_AFTER_EXTRACTION(MedicalCondition.BLEED_AFTER_EXTRACTION, false, false),
        EASY_BRUISING(MedicalCondition.EASY_BRUISING, false, false),
        PRIOR_TRANSFUSION(null, false, false),
        /** The same alert as a ticked BLEEDING_DISORDER; the two raise it once. */
        CLOTTING_DISORDER(MedicalCondition.BLEEDING_DISORDER, false, false),
        PRIOR_COMPLICATION(MedicalCondition.PRIOR_COMPLICATION, true, false),
        OCCUPATIONAL_RADIATION(null, false, false),
        CONTACT_LENSES(null, false, false),
        PREGNANCY(MedicalCondition.PREGNANCY, false, true),
        POSSIBLE_PREGNANCY(MedicalCondition.POSSIBLE_PREGNANCY, false, true),
        BREASTFEEDING(MedicalCondition.BREASTFEEDING, false, true);

        private final MedicalCondition raises;
        private final boolean detailAllowed;
        private final boolean femaleOnly;

        Question(MedicalCondition raises, boolean detailAllowed, boolean femaleOnly) {
            this.raises = raises;
            this.detailAllowed = detailAllowed;
            this.femaleOnly = femaleOnly;
        }

        public MedicalCondition raises() { return raises; }
        public boolean detailAllowed() { return detailAllowed; }
        public boolean femaleOnly() { return femaleOnly; }
    }

    /** Classes of the medicine a patient takes. A class that raises no code is only recorded. */
    public enum MedicineClass {
        ANTICOAGULANT(MedicalCondition.ANTICOAGULANT),
        ANTIPLATELET(MedicalCondition.ANTIPLATELET),
        CORTISONE(MedicalCondition.LONG_TERM_STEROIDS),
        NITROGLYCERIN(MedicalCondition.NITROGLYCERIN),
        INSULIN(MedicalCondition.INSULIN),
        HEART_DRUG(MedicalCondition.HEART_DRUG),
        SEDATIVE(MedicalCondition.SEDATIVE),
        ANTIBIOTIC(null),
        ANTIHYPERTENSIVE(null),
        HORMONAL(null),
        OTHER_DRUG(null);

        private final MedicalCondition raises;

        MedicineClass(MedicalCondition raises) {
            this.raises = raises;
        }

        public MedicalCondition raises() { return raises; }
    }

    /** Substance classes of a drug allergy; each raises the alert code of the same name. */
    public enum AllergyClass {
        ALLERGY_LOCAL_ANESTHETIC(MedicalCondition.ALLERGY_LOCAL_ANESTHETIC),
        ALLERGY_PENICILLIN(MedicalCondition.ALLERGY_PENICILLIN),
        ALLERGY_SULFA(MedicalCondition.ALLERGY_SULFA),
        ALLERGY_NSAID(MedicalCondition.ALLERGY_NSAID),
        ALLERGY_LATEX(MedicalCondition.ALLERGY_LATEX),
        ALLERGY_IODINE(MedicalCondition.ALLERGY_IODINE),
        ALLERGY_CODEINE_HYPNOTIC(MedicalCondition.ALLERGY_CODEINE_HYPNOTIC),
        ALLERGY_OTHER(MedicalCondition.ALLERGY_OTHER);

        private final MedicalCondition raises;

        AllergyClass(MedicalCondition raises) {
            this.raises = raises;
        }

        public MedicalCondition raises() { return raises; }
    }

    public enum Reaction { RASH, SWELLING, BREATHING_DIFFICULTY, ANAPHYLAXIS, OTHER }

    public enum Severity { MILD, MODERATE, SEVERE }

    /** A yes, no, or unknown, with a short detail that only a yes may carry. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record QuestionAnswer(@NotNull Answer answer, @Size(max = 300) String detail) {}

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Medicine(@NotNull @JsonProperty("class") MedicineClass kind, @Size(max = 80) String name,
                           @Size(max = 40) String dose, @Size(max = 40) String frequency) {}

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Allergy(@NotNull @JsonProperty("class") AllergyClass kind, Reaction reaction, Severity severity,
                          @Size(max = 200) String note) {}

    public static final int MAX_MEDICINES = 30;
    public static final int MAX_ALLERGIES = 20;

    /**
     * What a history holds beyond the ticked conditions. Maps are keyed by code in catalogue order. A history saved
     * before the interview existed has none of it, and reads as all four empty, which means «not asked».
     */
    public record Data(Map<String, QuestionAnswer> answers, Map<String, StepState> steps, List<Medicine> medicines,
                       List<Allergy> allergies) {
        public static final Data NONE = new Data(Map.of(), Map.of(), List.of(), List.of());

        /**
         * Checks what a request sent. An unknown code, a detail on a question that takes none or on an answer other
         * than yes, a list over its limit, or a question for the other sex is a 400, never ignored.
         */
        public static Data checked(Map<String, QuestionAnswer> answers, Map<String, StepState> steps,
                                   List<Medicine> medicines, List<Allergy> allergies, Sex sex) {
            var checkedAnswers = new LinkedHashMap<String, QuestionAnswer>();
            var sent = new LinkedHashMap<Question, QuestionAnswer>();
            if (answers != null) {
                for (var entry : answers.entrySet()) {
                    Question question = find(Question.class, entry.getKey(), "question");
                    QuestionAnswer value = entry.getValue();
                    if (value == null || value.answer() == null) {
                        throw ApiException.invalid("Question " + entry.getKey() + " needs an answer.");
                    }
                    String detail = text(value.detail());
                    if (detail != null && (!question.detailAllowed() || value.answer() != Answer.YES)) {
                        throw ApiException.invalid("Question " + entry.getKey() + " takes no detail with this answer.");
                    }
                    if (question.femaleOnly() && sex == Sex.MALE) {
                        throw ApiException.invalid("Question " + entry.getKey() + " is only asked of a female patient.");
                    }
                    sent.put(question, new QuestionAnswer(value.answer(), detail));
                }
                for (Question question : Question.values()) {
                    if (sent.containsKey(question)) checkedAnswers.put(question.name(), sent.get(question));
                }
            }
            var checkedSteps = new LinkedHashMap<String, StepState>();
            if (steps != null) {
                var byStep = new LinkedHashMap<Step, StepState>();
                for (var entry : steps.entrySet()) {
                    Step step = find(Step.class, entry.getKey(), "step");
                    if (entry.getValue() == null) throw ApiException.invalid("Step " + entry.getKey() + " needs a state.");
                    byStep.put(step, entry.getValue());
                }
                for (Step step : Step.values()) {
                    if (byStep.containsKey(step)) checkedSteps.put(step.name(), byStep.get(step));
                }
            }
            var checkedMedicines = new ArrayList<Medicine>();
            if (medicines != null) {
                if (medicines.size() > MAX_MEDICINES) throw ApiException.invalid("At most " + MAX_MEDICINES + " medicines.");
                for (Medicine medicine : medicines) {
                    if (medicine == null || medicine.kind() == null) throw ApiException.invalid("A medicine needs a class.");
                    checkedMedicines.add(new Medicine(medicine.kind(), text(medicine.name()), text(medicine.dose()),
                            text(medicine.frequency())));
                }
            }
            var checkedAllergies = new ArrayList<Allergy>();
            if (allergies != null) {
                if (allergies.size() > MAX_ALLERGIES) throw ApiException.invalid("At most " + MAX_ALLERGIES + " allergies.");
                for (Allergy allergy : allergies) {
                    if (allergy == null || allergy.kind() == null) throw ApiException.invalid("An allergy needs a class.");
                    checkedAllergies.add(new Allergy(allergy.kind(), allergy.reaction(), allergy.severity(),
                            text(allergy.note())));
                }
            }
            return new Data(checkedAnswers, checkedSteps, checkedMedicines, checkedAllergies);
        }

        /**
         * The alert codes the interview raises: a yes on a question, each medicine class, each allergy class, and
         * {@link MedicalCondition#ALLERGY_SEVERE} for an allergy with anaphylaxis or a severe reaction.
         * No, unknown, and not asked raise nothing.
         */
        public Set<MedicalCondition> raised() {
            var codes = EnumSet.noneOf(MedicalCondition.class);
            answers.forEach((code, value) -> {
                MedicalCondition raises = Question.valueOf(code).raises();
                if (value.answer() == Answer.YES && raises != null) codes.add(raises);
            });
            for (Medicine medicine : medicines) {
                if (medicine.kind().raises() != null) codes.add(medicine.kind().raises());
            }
            for (Allergy allergy : allergies) {
                codes.add(allergy.kind().raises());
                if (allergy.reaction() == Reaction.ANAPHYLAXIS || allergy.severity() == Severity.SEVERE) {
                    codes.add(MedicalCondition.ALLERGY_SEVERE);
                }
            }
            return codes;
        }
    }

    private static final JsonMapper JSON = JsonMapper.builder().build();

    /** The column value: null when there is nothing to store, so that "not recorded" stays distinct from "no". */
    static String store(Object value) {
        boolean empty = value instanceof Map<?, ?> map ? map.isEmpty() : value instanceof List<?> list && list.isEmpty();
        return empty ? null : JSON.writeValueAsString(value);
    }

    /** The diseases added by name (D99), as {@link #store} wrote them. */
    public static List<String> names(String stored) {
        return stored == null ? List.of() : JSON.readValue(stored, new TypeReference<List<String>>() {});
    }

    /** Reads what {@link #store} wrote; a missing column reads as nothing recorded. Keys come back in catalogue order. */
    public static Data read(String answers, String steps, String medicines, String allergies) {
        Map<String, QuestionAnswer> storedAnswers = answers == null ? Map.of()
                : JSON.readValue(answers, new TypeReference<Map<String, QuestionAnswer>>() {});
        Map<String, StepState> storedSteps = steps == null ? Map.of()
                : JSON.readValue(steps, new TypeReference<Map<String, StepState>>() {});
        var orderedAnswers = new LinkedHashMap<String, QuestionAnswer>();
        for (Question question : Question.values()) {
            if (storedAnswers.containsKey(question.name())) orderedAnswers.put(question.name(), storedAnswers.get(question.name()));
        }
        var orderedSteps = new LinkedHashMap<String, StepState>();
        for (Step step : Step.values()) {
            if (storedSteps.containsKey(step.name())) orderedSteps.put(step.name(), storedSteps.get(step.name()));
        }
        return new Data(orderedAnswers, orderedSteps,
                medicines == null ? List.of() : JSON.readValue(medicines, new TypeReference<List<Medicine>>() {}),
                allergies == null ? List.of() : JSON.readValue(allergies, new TypeReference<List<Allergy>>() {}));
    }

    private static <E extends Enum<E>> E find(Class<E> type, String code, String what) {
        for (E value : type.getEnumConstants()) {
            if (value.name().equals(code)) return value;
        }
        throw ApiException.invalid("Unknown " + what + " code.");
    }

    private static String text(String value) {
        return value == null || value.isBlank() ? null : value.strip();
    }
}
