package com.clinics.patients;

import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Conditions on the medical-history checklist (D25). HIGH shows a red alert and CAUTION an amber
 * one; RECORD is kept without an alert. The levels are a proposal for the dentists to review.
 * Mirrors the enum and its x-alert-levels in openapi.yaml.
 */
public enum MedicalCondition {
    HYPERTENSION(Level.CAUTION, "ارتفاع الضغط"),
    HEART_DISEASE(Level.HIGH, "مرض قلبي"),
    VALVE_OR_ENDOCARDITIS(Level.HIGH, "صمام صناعي أو التهاب شغاف سابق"),
    CONGENITAL_HEART(Level.CAUTION, "عيب قلبي خلقي"),
    PACEMAKER_ARRHYTHMIA(Level.CAUTION, "ناظم قلب أو اضطراب نظم"),
    STROKE(Level.CAUTION, "سكتة دماغية سابقة"),
    ANTICOAGULANT(Level.HIGH, "مميعات دم"),
    ANTIPLATELET(Level.CAUTION, "أسبرين أو مضاد صفيحات"),
    BLEEDING_DISORDER(Level.HIGH, "اضطراب نزف"),
    ANEMIA(Level.CAUTION, "فقر دم أو تلاسيميا"),
    DIABETES(Level.CAUTION, "سكري"),
    THYROID(Level.RECORD, "أمراض الغدة الدرقية"),
    LONG_TERM_STEROIDS(Level.CAUTION, "كورتيزون لمدة طويلة"),
    ASTHMA(Level.CAUTION, "ربو"),
    CHRONIC_LUNG(Level.RECORD, "مرض رئوي مزمن"),
    TUBERCULOSIS(Level.CAUTION, "سل"),
    KIDNEY_DISEASE(Level.CAUTION, "قصور كلوي أو غسيل"),
    LIVER_DISEASE(Level.CAUTION, "مرض كبدي"),
    EPILEPSY(Level.CAUTION, "صرع"),
    PSYCHIATRIC(Level.RECORD, "أدوية نفسية"),
    ANTIRESORPTIVE(Level.HIGH, "أدوية هشاشة العظام"),
    HEAD_NECK_RADIOTHERAPY(Level.HIGH, "أشعة على الرأس أو العنق"),
    CHEMOTHERAPY(Level.HIGH, "علاج كيميائي حالي"),
    IMMUNOSUPPRESSION(Level.CAUTION, "ضعف مناعة أو زرع عضو"),
    JOINT_REPLACEMENT(Level.RECORD, "مفصل صناعي"),
    HEPATITIS(Level.CAUTION, "التهاب كبد B أو C"),
    HIV(Level.CAUTION, "نقص المناعة المكتسب"),
    ALLERGY_PENICILLIN(Level.HIGH, "حساسية البنسلين"),
    ALLERGY_LOCAL_ANESTHETIC(Level.HIGH, "حساسية المخدر الموضعي"),
    ALLERGY_NSAID(Level.HIGH, "حساسية المسكنات"),
    ALLERGY_LATEX(Level.HIGH, "حساسية اللاتكس"),
    ALLERGY_OTHER(Level.CAUTION, "حساسية أخرى"),
    PREGNANCY(Level.CAUTION, "حمل"),
    BREASTFEEDING(Level.RECORD, "إرضاع"),
    SMOKING(Level.RECORD, "تدخين"),
    PRIOR_COMPLICATION(Level.CAUTION, "مضاعفات سابقة مع التخدير أو القلع");

    public enum Level { HIGH, CAUTION, RECORD }

    private static final Pattern CODE = Pattern.compile("\"([A-Z_]+)\"");

    private final Level level;
    private final String label;

    MedicalCondition(Level level, String label) {
        this.level = level;
        this.label = label;
    }

    public Level level() {
        return level;
    }

    /** Arabic name, as the assistant's answers write it. */
    public String label() {
        return label;
    }

    /** HIGH then CAUTION, each in checklist order; RECORD conditions raise no alert. */
    public static List<MedicalCondition> alerts(Collection<MedicalCondition> conditions) {
        return conditions.stream().filter(condition -> condition.level != Level.RECORD).distinct()
                .sorted(Comparator.comparing((MedicalCondition condition) -> condition.level)
                        .thenComparing(Enum::ordinal)).toList();
    }

    /** Reads a stored JSON array of codes. Codes no longer known are skipped. */
    public static List<MedicalCondition> parse(String json) {
        var conditions = new ArrayList<MedicalCondition>();
        if (json == null) return conditions;
        Matcher matcher = CODE.matcher(json);
        while (matcher.find()) {
            for (MedicalCondition condition : values()) {
                if (condition.name().equals(matcher.group(1))) conditions.add(condition);
            }
        }
        return conditions;
    }

    /** The stored form: a JSON array of codes in checklist order. */
    public static String json(Collection<MedicalCondition> conditions) {
        return conditions.stream().distinct().sorted().map(condition -> '"' + condition.name() + '"')
                .reduce((first, second) -> first + "," + second).map(codes -> "[" + codes + "]").orElse("[]");
    }
}
