/// Coded values with their Arabic labels. Wire names mirror backend/openapi.yaml; a test compares them.
library;

enum Sex {
  male('MALE', 'ذكر'),
  female('FEMALE', 'أنثى');

  const Sex(this.wire, this.label);
  final String wire;
  final String label;

  static Sex? parse(Object? value) {
    for (final sex in values) {
      if (sex.wire == value) return sex;
    }
    return null;
  }
}

enum ReferralSource {
  familyFriend('FAMILY_FRIEND', 'صديق أو قريب'),
  existingPatient('EXISTING_PATIENT', 'مريض لدينا'),
  doctor('DOCTOR', 'إحالة طبيب'),
  socialMedia('SOCIAL_MEDIA', 'وسائل التواصل'),
  internet('INTERNET', 'بحث أو خرائط'),
  clinicSign('CLINIC_SIGN', 'لافتة العيادة'),
  other('OTHER', 'أخرى');

  const ReferralSource(this.wire, this.label);
  final String wire;
  final String label;

  static ReferralSource? parse(Object? value) {
    for (final source in values) {
      if (source.wire == value) return source;
    }
    return null;
  }
}

/// Alert level of a medical condition (D25): red, amber, or recorded without an alert.
enum AlertLevel { high, caution, record }

enum MedicalGroup {
  heart('القلب والدم'),
  endocrine('الغدد'),
  chest('الصدر'),
  kidneyLiver('الكلى والكبد'),
  nerves('الأعصاب والنفس'),
  treatments('علاجات خاصة'),
  infections('العدوى'),
  allergies('الحساسية'),
  pregnancy('الحمل والإرضاع'),
  other('أخرى'),

  /// Codes that only an answer, a medicine, or an allergy raises (D80). They are never ticked, so the checklist
  /// leaves this group out.
  derived('');

  const MedicalGroup(this.label);
  final String label;
}

/// The medical-history checklist. Levels are a proposal for the dentists to review; a test
/// compares codes and levels with openapi.yaml.
enum MedicalCondition {
  hypertension('HYPERTENSION', 'ارتفاع الضغط', MedicalGroup.heart, AlertLevel.caution),
  heartDisease('HEART_DISEASE', 'مرض قلبي', MedicalGroup.heart, AlertLevel.high),
  valveOrEndocarditis('VALVE_OR_ENDOCARDITIS', 'صمام صناعي أو التهاب شغاف سابق', MedicalGroup.heart, AlertLevel.high),
  congenitalHeart('CONGENITAL_HEART', 'عيب قلبي خلقي', MedicalGroup.heart, AlertLevel.caution),
  pacemakerArrhythmia('PACEMAKER_ARRHYTHMIA', 'ناظم قلب أو اضطراب نظم', MedicalGroup.heart, AlertLevel.caution),
  stroke('STROKE', 'سكتة دماغية سابقة', MedicalGroup.heart, AlertLevel.caution),
  anticoagulant('ANTICOAGULANT', 'مميعات دم', MedicalGroup.heart, AlertLevel.high),
  antiplatelet('ANTIPLATELET', 'أسبرين أو مضاد صفيحات', MedicalGroup.heart, AlertLevel.caution),
  bleedingDisorder('BLEEDING_DISORDER', 'اضطراب نزف', MedicalGroup.heart, AlertLevel.high),
  anemia('ANEMIA', 'فقر دم أو تلاسيميا', MedicalGroup.heart, AlertLevel.caution),
  diabetes('DIABETES', 'سكري', MedicalGroup.endocrine, AlertLevel.caution),
  thyroid('THYROID', 'أمراض الغدة الدرقية', MedicalGroup.endocrine, AlertLevel.record),
  longTermSteroids('LONG_TERM_STEROIDS', 'كورتيزون لمدة طويلة', MedicalGroup.endocrine, AlertLevel.caution),
  asthma('ASTHMA', 'ربو', MedicalGroup.chest, AlertLevel.caution),
  chronicLung('CHRONIC_LUNG', 'مرض رئوي مزمن', MedicalGroup.chest, AlertLevel.record),
  tuberculosis('TUBERCULOSIS', 'سل', MedicalGroup.chest, AlertLevel.caution),
  kidneyDisease('KIDNEY_DISEASE', 'قصور كلوي أو غسيل', MedicalGroup.kidneyLiver, AlertLevel.caution),
  liverDisease('LIVER_DISEASE', 'مرض كبدي أو يرقان', MedicalGroup.kidneyLiver, AlertLevel.caution),
  epilepsy('EPILEPSY', 'صرع', MedicalGroup.nerves, AlertLevel.caution),
  psychiatric('PSYCHIATRIC', 'أدوية نفسية', MedicalGroup.nerves, AlertLevel.record),
  antiresorptive('ANTIRESORPTIVE', 'أدوية هشاشة العظام', MedicalGroup.treatments, AlertLevel.high),
  headNeckRadiotherapy('HEAD_NECK_RADIOTHERAPY', 'أشعة على الرأس أو العنق', MedicalGroup.treatments, AlertLevel.high),
  chemotherapy('CHEMOTHERAPY', 'علاج كيميائي حالي', MedicalGroup.treatments, AlertLevel.high),
  immunosuppression('IMMUNOSUPPRESSION', 'ضعف مناعة أو زرع عضو', MedicalGroup.treatments, AlertLevel.caution),
  jointReplacement('JOINT_REPLACEMENT', 'مفصل صناعي', MedicalGroup.treatments, AlertLevel.record),
  hepatitis('HEPATITIS', 'التهاب كبد B أو C', MedicalGroup.infections, AlertLevel.caution),
  hiv('HIV', 'نقص المناعة المكتسب', MedicalGroup.infections, AlertLevel.caution),
  allergyPenicillin('ALLERGY_PENICILLIN', 'حساسية البنسلين', MedicalGroup.allergies, AlertLevel.high),
  allergyLocalAnesthetic('ALLERGY_LOCAL_ANESTHETIC', 'حساسية المخدر الموضعي', MedicalGroup.allergies, AlertLevel.high),
  allergyNsaid('ALLERGY_NSAID', 'حساسية المسكنات', MedicalGroup.allergies, AlertLevel.high),
  allergyLatex('ALLERGY_LATEX', 'حساسية اللاتكس', MedicalGroup.allergies, AlertLevel.high),
  allergyOther('ALLERGY_OTHER', 'حساسية أخرى', MedicalGroup.allergies, AlertLevel.caution),
  pregnancy('PREGNANCY', 'حمل', MedicalGroup.pregnancy, AlertLevel.caution),
  breastfeeding('BREASTFEEDING', 'إرضاع', MedicalGroup.pregnancy, AlertLevel.record),
  smoking('SMOKING', 'تدخين', MedicalGroup.other, AlertLevel.record),
  priorComplication('PRIOR_COMPLICATION', 'مضاعفات سابقة مع التخدير أو القلع', MedicalGroup.other, AlertLevel.caution),

  // Added by the interview rework (D80). The diseases show as chips in their group; a test compares the order,
  // the levels, and the sensitive and derived-only codes with openapi.yaml.
  rheumaticFever('RHEUMATIC_FEVER', 'حمى روماتيزمية', MedicalGroup.heart, AlertLevel.caution),
  chestPainDyspnea('CHEST_PAIN_DYSPNEA', 'ألم صدر أو ضيق نفس', MedicalGroup.heart, AlertLevel.caution),
  ankleSwelling('ANKLE_SWELLING', 'تورم الكاحلين', MedicalGroup.heart, AlertLevel.caution),
  hayFever('HAY_FEVER', 'حمى القش', MedicalGroup.chest, AlertLevel.record),
  chronicCough('CHRONIC_COUGH', 'سعال مزمن أو نفث دم', MedicalGroup.chest, AlertLevel.caution),
  pepticUlcer('PEPTIC_ULCER', 'قرحة معدية', MedicalGroup.other, AlertLevel.caution),
  arthritis('ARTHRITIS', 'التهاب مفاصل', MedicalGroup.other, AlertLevel.record),
  skinDisease('SKIN_DISEASE', 'أمراض جلدية', MedicalGroup.other, AlertLevel.record),
  tumourHistory('TUMOUR_HISTORY', 'ورم أو سرطان سابق', MedicalGroup.treatments, AlertLevel.caution),
  syphilis('SYPHILIS', 'الزهري', MedicalGroup.infections, AlertLevel.caution),
  bleedAfterExtraction('BLEED_AFTER_EXTRACTION', 'نزف غير طبيعي بعد قلع أو جراحة', MedicalGroup.derived, AlertLevel.high),
  easyBruising('EASY_BRUISING', 'كدمات بسهولة', MedicalGroup.derived, AlertLevel.caution),
  nitroglycerin('NITROGLYCERIN', 'نتروغليسرين', MedicalGroup.derived, AlertLevel.high),
  insulin('INSULIN', 'إنسولين', MedicalGroup.derived, AlertLevel.caution),
  heartDrug('HEART_DRUG', 'أدوية القلب', MedicalGroup.derived, AlertLevel.caution),
  sedative('SEDATIVE', 'مهدئات', MedicalGroup.derived, AlertLevel.caution),
  allergySulfa('ALLERGY_SULFA', 'حساسية السلفا', MedicalGroup.derived, AlertLevel.high),
  allergyIodine('ALLERGY_IODINE', 'حساسية اليود', MedicalGroup.derived, AlertLevel.caution),
  allergyCodeineHypnotic('ALLERGY_CODEINE_HYPNOTIC', 'حساسية الكوديين أو المنومات', MedicalGroup.derived, AlertLevel.caution),
  allergySevere('ALLERGY_SEVERE', 'حساسية دوائية شديدة', MedicalGroup.derived, AlertLevel.high),
  underTreatment('UNDER_TREATMENT', 'يتلقى علاجًا طبيًا حاليًا', MedicalGroup.derived, AlertLevel.caution),
  seriousIllness('SERIOUS_ILLNESS', 'مرض خطير سابق', MedicalGroup.derived, AlertLevel.caution),
  possiblePregnancy('POSSIBLE_PREGNANCY', 'احتمال حمل', MedicalGroup.derived, AlertLevel.caution),
  reviewWithDoctor('REVIEW_WITH_DOCTOR', 'يتطلب مراجعة الطبيب', MedicalGroup.derived, AlertLevel.caution);

  const MedicalCondition(this.wire, this.label, this.group, this.level);
  final String wire;
  final String label;
  final MedicalGroup group;
  final AlertLevel level;

  /// Only an answer, a medicine, or an allergy raises it; the doctor never ticks it.
  bool get derivedOnly => group == MedicalGroup.derived;

  /// Shown by name only to the clinic's doctor; everyone else sees [reviewWithDoctor] instead.
  bool get sensitive => this == hiv || this == syphilis || this == hepatitis;

  static MedicalCondition? parse(Object? value) {
    for (final condition in values) {
      if (condition.wire == value) return condition;
    }
    return null;
  }

  /// Known codes from a JSON list or a comma-separated string, in checklist order.
  static List<MedicalCondition> parseAll(Object? values) {
    final codes = values is List ? values : values is String ? values.split(',') : const [];
    final found = {for (final code in codes) ?parse(code is String ? code.trim() : code)};
    return MedicalCondition.values.where(found.contains).toList();
  }

  /// HIGH, then CAUTION, in checklist order; RECORD conditions raise no alert.
  static List<MedicalCondition> alertsOf(Iterable<MedicalCondition> conditions) => [
    ...conditions.where((condition) => condition.level == AlertLevel.high),
    ...conditions.where((condition) => condition.level == AlertLevel.caution),
  ];
}

/// An arrival's status (D27). Changing back to [booked] undoes a change.
enum ArrivalStatus {
  booked('BOOKED', 'محجوز'),
  arrived('ARRIVED', 'وصل'),
  cancelled('CANCELLED', 'ملغى'),
  noShow('NO_SHOW', 'لم يحضر');

  const ArrivalStatus(this.wire, this.label);
  final String wire;
  final String label;

  static ArrivalStatus? parse(Object? value) {
    for (final status in values) {
      if (status.wire == value) return status;
    }
    return null;
  }

  /// The changes the server allows (D27). ARRIVED and NO_SHOW need the arrival's clinic-local
  /// day to have come.
  bool canBecome(ArrivalStatus target, {required bool dayHasCome}) {
    final allowed = switch (this) {
      booked => target != booked,
      noShow => target == arrived || target == booked,
      arrived || cancelled => target == booked,
    };
    return allowed && (dayHasCome || (target != arrived && target != noShow));
  }
}

/// The common visit reasons: the first suggestions of the booking form, and the codes the assistant
/// answers with. An appointment itself holds free text (D69).
enum AppointmentReason {
  checkup('CHECKUP', 'فحص'),
  cleaning('CLEANING', 'تنظيف'),
  filling('FILLING', 'حشوة'),
  extraction('EXTRACTION', 'خلع'),
  rootCanal('ROOT_CANAL', 'علاج عصب'),
  prosthodontics('PROSTHODONTICS', 'تركيبات'),
  orthodontics('ORTHODONTICS', 'تقويم'),
  emergency('EMERGENCY', 'ألم طارئ'),
  followUp('FOLLOW_UP', 'متابعة'),
  other('OTHER', 'أخرى');

  const AppointmentReason(this.wire, this.label);
  final String wire;
  final String label;

  static AppointmentReason? parse(Object? value) {
    for (final reason in values) {
      if (reason.wire == value) return reason;
    }
    return null;
  }

  /// The text of a reason: a code becomes its name, anything else stays as written.
  static String? textOf(Object? value) => value is! String || value.trim().isEmpty ? null
      : parse(value)?.label ?? value.trim();

  /// What a clinic that has booked nothing yet is offered.
  static List<String> get suggestions => [
    for (final reason in values) if (reason != other) reason.label,
    'تبييض', 'زراعة',
  ];
}

/// Common procedures the visit form offers as one-tap choices (D29). The visit stores the Arabic
/// label as its description; the assistant fills the form with the codes.
enum VisitProcedure {
  checkup('CHECKUP', 'فحص'),
  cleaning('CLEANING', 'تنظيف'),
  filling('FILLING', 'حشوة'),
  rootCanal('ROOT_CANAL', 'علاج عصب'),
  extraction('EXTRACTION', 'خلع'),
  crown('CROWN', 'تاج'),
  bridge('BRIDGE', 'جسر'),
  denture('DENTURE', 'طقم'),
  orthodontics('ORTHODONTICS', 'تقويم'),
  xray('XRAY', 'أشعة'),
  consultation('CONSULTATION', 'استشارة');

  const VisitProcedure(this.wire, this.label);
  final String wire;
  final String label;

  static VisitProcedure? parse(Object? value) {
    for (final procedure in values) {
      if (procedure.wire == value) return procedure;
    }
    return null;
  }
}

/// Two-digit FDI tooth numbers (docs/DENTAL_RECORDS.md): permanent 11–48, primary 51–85.
abstract final class Fdi {
  static final _code = RegExp(r'^([1-4][1-8]|[5-8][1-5])$');

  /// Western or Arabic-Indic digits, as typed or said.
  static String? parse(String value) {
    final digits = value.trim().replaceAllMapped(RegExp('[٠-٩]'),
        (match) => '${match[0]!.codeUnitAt(0) - 0x660}');
    return _code.hasMatch(digits) ? digits : null;
  }

  static bool isPrimary(String code) => code.compareTo('5') >= 0;

  /// The quadrant (1 to 8) a code belongs to.
  static int quadrantOf(String code) => int.parse(code[0]);

  /// On the patient's right side: the quadrants whose midline is at the right end of the chart.
  static bool isPatientRight(int quadrant) => const {1, 4, 5, 8}.contains(quadrant);

  /// The quadrants as the dentist faces the patient: the patient's upper right (1, or 5 for
  /// primary teeth) is at the top left. The chart never mirrors with RTL text.
  static List<List<int>> chart({required bool primary}) =>
      primary ? const [[5, 6], [8, 7]] : const [[1, 2], [4, 3]];

  /// The quadrant's teeth from left to right on the chart: the patient's right side (quadrants 1,
  /// 4, 5, 8) runs from the back teeth to the midline, the left side from the midline outward.
  static List<String> teeth(int quadrant) {
    final count = quadrant >= 5 ? 5 : 8;
    final positions = [for (var position = 1; position <= count; position++) position];
    final ordered = const {1, 4, 5, 8}.contains(quadrant) ? positions.reversed : positions;
    return [for (final position in ordered) '$quadrant$position'];
  }

  /// «أعلى يمين المريض» and the like, for a quadrant number.
  static String quadrantLabel(int quadrant) => switch (quadrant % 4) {
    1 => 'أعلى يمين المريض',
    2 => 'أعلى يسار المريض',
    3 => 'أسفل يسار المريض',
    _ => 'أسفل يمين المريض',
  };
}

/// What the examination found on one tooth (D83, C1). The states are a proposal for the two dentists to
/// review; a test compares codes and the needs-treatment flags with openapi.yaml.
enum ToothState {
  sound('SOUND', 'سليم', 'سليم'),
  caries('CARIES', 'نخر', 'نخور', needsTreatment: true),
  filled('FILLED', 'محشو', 'محشو'),
  rootCanal('ROOT_CANAL', 'معالجة جذور', 'معالجة جذور'),
  crown('CROWN', 'تاج', 'تيجان'),
  bridge('BRIDGE', 'جسر', 'جسور'),
  implant('IMPLANT', 'زرعة', 'زرعات'),
  missing('MISSING', 'مفقود', 'مفقود'),
  extractionNeeded('EXTRACTION_NEEDED', 'يحتاج قلع', 'يحتاج قلع', needsTreatment: true),
  fractured('FRACTURED', 'مكسور', 'مكسور', needsTreatment: true),
  impacted('IMPACTED', 'مطمور', 'مطمور');

  const ToothState(this.wire, this.label, this.plural, {this.needsTreatment = false});
  final String wire;

  /// For one tooth, and in the chips.
  final String label;

  /// After a count of two or more in the summary: «٣ نخور», «٢ محشو».
  final String plural;

  /// The chart highlights these as work still to do.
  final bool needsTreatment;

  /// The server refuses surfaces for a missing tooth and for an implant.
  bool get allowsSurfaces => this != missing && this != implant;

  static ToothState? parse(Object? value) {
    for (final state in values) {
      if (state.wire == value) return state;
    }
    return null;
  }
}

/// The five faces of a tooth. For a front tooth [occlusal] is the incisal edge, [buccal] the labial face,
/// and [lingual] the palatal face. The Arabic terms are a proposal for the dentists to review.
enum ToothSurface {
  mesial('MESIAL', 'M', 'إنسي'),
  distal('DISTAL', 'D', 'وحشي'),
  occlusal('OCCLUSAL', 'O', 'إطباقي أو قاطع'),
  buccal('BUCCAL', 'B', 'دهليزي أو شفوي'),
  lingual('LINGUAL', 'L', 'لساني أو حنكي');

  const ToothSurface(this.wire, this.letter, this.label);
  final String wire;
  final String letter;
  final String label;

  static ToothSurface? parse(Object? value) {
    for (final surface in values) {
      if (surface.wire == value) return surface;
    }
    return null;
  }

  /// Known surfaces from a JSON list, in the order of the enum.
  static List<ToothSurface> parseAll(Object? values) {
    final found = {for (final value in values is List ? values : const []) ?parse(value)};
    return ToothSurface.values.where(found.contains).toList();
  }
}

/// Syrian pound or US dollar (D28). Each has its own balance; the app never converts.
enum Currency {
  syp('SYP', 'ل.س', 'ليرة سورية'),
  usd('USD', r'$', 'دولار');

  const Currency(this.wire, this.symbol, this.label);
  final String wire;
  final String symbol;
  final String label;

  static Currency? parse(Object? value) {
    for (final currency in values) {
      if (currency.wire == value) return currency;
    }
    return null;
  }
}

enum PaymentMethod {
  cash('CASH', 'نقدًا'),
  card('CARD', 'بطاقة'),
  transfer('TRANSFER', 'حوالة'),
  wallet('WALLET', 'محفظة إلكترونية'),
  other('OTHER', 'أخرى');

  const PaymentMethod(this.wire, this.label);
  final String wire;
  final String label;

  static PaymentMethod? parse(Object? value) {
    for (final method in values) {
      if (method.wire == value) return method;
    }
    return null;
  }
}
