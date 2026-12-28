/// Coded values with their labels. Wire names mirror backend/openapi.yaml; a test compares them.
library;

import 'l10n/app_strings.dart';

enum Sex {
  male('MALE'),
  female('FEMALE');

  const Sex(this.wire);
  final String wire;

  String get label => switch (this) {
    male => appStrings.sexMale,
    female => appStrings.sexFemale,
  };

  static Sex? parse(Object? value) {
    for (final sex in values) {
      if (sex.wire == value) return sex;
    }
    return null;
  }
}

enum ReferralSource {
  familyFriend('FAMILY_FRIEND'),
  existingPatient('EXISTING_PATIENT'),
  doctor('DOCTOR'),
  socialMedia('SOCIAL_MEDIA'),
  internet('INTERNET'),
  clinicSign('CLINIC_SIGN'),
  other('OTHER');

  const ReferralSource(this.wire);
  final String wire;

  String get label => switch (this) {
    familyFriend => appStrings.referralFamilyFriend,
    existingPatient => appStrings.referralExistingPatient,
    doctor => appStrings.referralDoctor,
    socialMedia => appStrings.referralSocialMedia,
    internet => appStrings.referralInternet,
    clinicSign => appStrings.referralClinicSign,
    other => appStrings.codeOther,
  };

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
  heart,
  endocrine,
  chest,
  kidneyLiver,
  nerves,
  treatments,
  infections,
  allergies,
  pregnancy,
  other,

  /// Codes that only an answer, a medicine, or an allergy raises (D80). They are never ticked, so the checklist
  /// leaves this group out.
  derived;

  String get label => switch (this) {
    heart => appStrings.medGroupHeart,
    endocrine => appStrings.medGroupEndocrine,
    chest => appStrings.medGroupChest,
    kidneyLiver => appStrings.medGroupKidneyLiver,
    nerves => appStrings.medGroupNerves,
    treatments => appStrings.medGroupTreatments,
    infections => appStrings.medGroupInfections,
    allergies => appStrings.medGroupAllergies,
    pregnancy => appStrings.medGroupPregnancy,
    other => appStrings.codeOther,
    derived => '',
  };
}

/// The medical-history checklist. Levels are a proposal for the dentists to review; a test
/// compares codes and levels with openapi.yaml.
enum MedicalCondition {
  hypertension('HYPERTENSION', MedicalGroup.heart, AlertLevel.caution),
  heartDisease('HEART_DISEASE', MedicalGroup.heart, AlertLevel.high),
  valveOrEndocarditis('VALVE_OR_ENDOCARDITIS', MedicalGroup.heart, AlertLevel.high),
  congenitalHeart('CONGENITAL_HEART', MedicalGroup.heart, AlertLevel.caution),
  pacemakerArrhythmia('PACEMAKER_ARRHYTHMIA', MedicalGroup.heart, AlertLevel.caution),
  stroke('STROKE', MedicalGroup.heart, AlertLevel.caution),
  anticoagulant('ANTICOAGULANT', MedicalGroup.heart, AlertLevel.high),
  antiplatelet('ANTIPLATELET', MedicalGroup.heart, AlertLevel.caution),
  bleedingDisorder('BLEEDING_DISORDER', MedicalGroup.heart, AlertLevel.high),
  anemia('ANEMIA', MedicalGroup.heart, AlertLevel.caution),
  diabetes('DIABETES', MedicalGroup.endocrine, AlertLevel.caution),
  thyroid('THYROID', MedicalGroup.endocrine, AlertLevel.record),
  longTermSteroids('LONG_TERM_STEROIDS', MedicalGroup.endocrine, AlertLevel.caution),
  asthma('ASTHMA', MedicalGroup.chest, AlertLevel.caution),
  chronicLung('CHRONIC_LUNG', MedicalGroup.chest, AlertLevel.record),
  tuberculosis('TUBERCULOSIS', MedicalGroup.chest, AlertLevel.caution),
  kidneyDisease('KIDNEY_DISEASE', MedicalGroup.kidneyLiver, AlertLevel.caution),
  liverDisease('LIVER_DISEASE', MedicalGroup.kidneyLiver, AlertLevel.caution),
  epilepsy('EPILEPSY', MedicalGroup.nerves, AlertLevel.caution),
  psychiatric('PSYCHIATRIC', MedicalGroup.nerves, AlertLevel.record),
  antiresorptive('ANTIRESORPTIVE', MedicalGroup.treatments, AlertLevel.high),
  headNeckRadiotherapy('HEAD_NECK_RADIOTHERAPY', MedicalGroup.treatments, AlertLevel.high),
  chemotherapy('CHEMOTHERAPY', MedicalGroup.treatments, AlertLevel.high),
  immunosuppression('IMMUNOSUPPRESSION', MedicalGroup.treatments, AlertLevel.caution),
  jointReplacement('JOINT_REPLACEMENT', MedicalGroup.treatments, AlertLevel.record),
  hepatitis('HEPATITIS', MedicalGroup.infections, AlertLevel.caution),
  hiv('HIV', MedicalGroup.infections, AlertLevel.caution),
  allergyPenicillin('ALLERGY_PENICILLIN', MedicalGroup.allergies, AlertLevel.high),
  allergyLocalAnesthetic('ALLERGY_LOCAL_ANESTHETIC', MedicalGroup.allergies, AlertLevel.high),
  allergyNsaid('ALLERGY_NSAID', MedicalGroup.allergies, AlertLevel.high),
  allergyLatex('ALLERGY_LATEX', MedicalGroup.allergies, AlertLevel.high),
  allergyOther('ALLERGY_OTHER', MedicalGroup.allergies, AlertLevel.caution),
  pregnancy('PREGNANCY', MedicalGroup.pregnancy, AlertLevel.caution),
  breastfeeding('BREASTFEEDING', MedicalGroup.pregnancy, AlertLevel.record),
  smoking('SMOKING', MedicalGroup.other, AlertLevel.record),
  priorComplication('PRIOR_COMPLICATION', MedicalGroup.other, AlertLevel.caution),

  // Added by the interview rework (D80). The diseases show as chips in their group; a test compares the order,
  // the levels, and the sensitive and derived-only codes with openapi.yaml.
  rheumaticFever('RHEUMATIC_FEVER', MedicalGroup.heart, AlertLevel.caution),
  chestPainDyspnea('CHEST_PAIN_DYSPNEA', MedicalGroup.heart, AlertLevel.caution),
  ankleSwelling('ANKLE_SWELLING', MedicalGroup.heart, AlertLevel.caution),
  hayFever('HAY_FEVER', MedicalGroup.chest, AlertLevel.record),
  chronicCough('CHRONIC_COUGH', MedicalGroup.chest, AlertLevel.caution),
  pepticUlcer('PEPTIC_ULCER', MedicalGroup.other, AlertLevel.caution),
  arthritis('ARTHRITIS', MedicalGroup.other, AlertLevel.record),
  skinDisease('SKIN_DISEASE', MedicalGroup.other, AlertLevel.record),
  tumourHistory('TUMOUR_HISTORY', MedicalGroup.treatments, AlertLevel.caution),
  syphilis('SYPHILIS', MedicalGroup.infections, AlertLevel.caution),
  bleedAfterExtraction('BLEED_AFTER_EXTRACTION', MedicalGroup.derived, AlertLevel.high),
  easyBruising('EASY_BRUISING', MedicalGroup.derived, AlertLevel.caution),
  nitroglycerin('NITROGLYCERIN', MedicalGroup.derived, AlertLevel.high),
  insulin('INSULIN', MedicalGroup.derived, AlertLevel.caution),
  heartDrug('HEART_DRUG', MedicalGroup.derived, AlertLevel.caution),
  sedative('SEDATIVE', MedicalGroup.derived, AlertLevel.caution),
  allergySulfa('ALLERGY_SULFA', MedicalGroup.derived, AlertLevel.high),
  allergyIodine('ALLERGY_IODINE', MedicalGroup.derived, AlertLevel.caution),
  allergyCodeineHypnotic('ALLERGY_CODEINE_HYPNOTIC', MedicalGroup.derived, AlertLevel.caution),
  allergySevere('ALLERGY_SEVERE', MedicalGroup.derived, AlertLevel.high),
  underTreatment('UNDER_TREATMENT', MedicalGroup.derived, AlertLevel.caution),
  seriousIllness('SERIOUS_ILLNESS', MedicalGroup.derived, AlertLevel.caution),
  possiblePregnancy('POSSIBLE_PREGNANCY', MedicalGroup.derived, AlertLevel.caution),
  reviewWithDoctor('REVIEW_WITH_DOCTOR', MedicalGroup.derived, AlertLevel.caution);

  const MedicalCondition(this.wire, this.group, this.level);
  final String wire;
  final MedicalGroup group;
  final AlertLevel level;

  String get label => switch (this) {
    hypertension => appStrings.condHypertension,
    heartDisease => appStrings.condHeartDisease,
    valveOrEndocarditis => appStrings.condValveOrEndocarditis,
    congenitalHeart => appStrings.condCongenitalHeart,
    pacemakerArrhythmia => appStrings.condPacemakerArrhythmia,
    stroke => appStrings.condStroke,
    anticoagulant => appStrings.condAnticoagulant,
    antiplatelet => appStrings.condAntiplatelet,
    bleedingDisorder => appStrings.condBleedingDisorder,
    anemia => appStrings.condAnemia,
    diabetes => appStrings.condDiabetes,
    thyroid => appStrings.condThyroid,
    longTermSteroids => appStrings.condLongTermSteroids,
    asthma => appStrings.condAsthma,
    chronicLung => appStrings.condChronicLung,
    tuberculosis => appStrings.condTuberculosis,
    kidneyDisease => appStrings.condKidneyDisease,
    liverDisease => appStrings.condLiverDisease,
    epilepsy => appStrings.condEpilepsy,
    psychiatric => appStrings.condPsychiatric,
    antiresorptive => appStrings.condAntiresorptive,
    headNeckRadiotherapy => appStrings.condHeadNeckRadiotherapy,
    chemotherapy => appStrings.condChemotherapy,
    immunosuppression => appStrings.condImmunosuppression,
    jointReplacement => appStrings.condJointReplacement,
    hepatitis => appStrings.condHepatitis,
    hiv => appStrings.condHiv,
    allergyPenicillin => appStrings.condAllergyPenicillin,
    allergyLocalAnesthetic => appStrings.condAllergyLocalAnesthetic,
    allergyNsaid => appStrings.condAllergyNsaid,
    allergyLatex => appStrings.condAllergyLatex,
    allergyOther => appStrings.condAllergyOther,
    pregnancy => appStrings.condPregnancy,
    breastfeeding => appStrings.condBreastfeeding,
    smoking => appStrings.condSmoking,
    priorComplication => appStrings.condPriorComplication,
    rheumaticFever => appStrings.condRheumaticFever,
    chestPainDyspnea => appStrings.condChestPainDyspnea,
    ankleSwelling => appStrings.condAnkleSwelling,
    hayFever => appStrings.condHayFever,
    chronicCough => appStrings.condChronicCough,
    pepticUlcer => appStrings.condPepticUlcer,
    arthritis => appStrings.condArthritis,
    skinDisease => appStrings.condSkinDisease,
    tumourHistory => appStrings.condTumourHistory,
    syphilis => appStrings.condSyphilis,
    bleedAfterExtraction => appStrings.condBleedAfterExtraction,
    easyBruising => appStrings.condEasyBruising,
    nitroglycerin => appStrings.condNitroglycerin,
    insulin => appStrings.condInsulin,
    heartDrug => appStrings.condHeartDrug,
    sedative => appStrings.condSedative,
    allergySulfa => appStrings.condAllergySulfa,
    allergyIodine => appStrings.condAllergyIodine,
    allergyCodeineHypnotic => appStrings.condAllergyCodeineHypnotic,
    allergySevere => appStrings.condAllergySevere,
    underTreatment => appStrings.condUnderTreatment,
    seriousIllness => appStrings.condSeriousIllness,
    possiblePregnancy => appStrings.condPossiblePregnancy,
    reviewWithDoctor => appStrings.condReviewWithDoctor,
  };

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
  booked('BOOKED'),
  arrived('ARRIVED'),
  cancelled('CANCELLED'),
  noShow('NO_SHOW');

  const ArrivalStatus(this.wire);
  final String wire;

  String get label => switch (this) {
    booked => appStrings.arrivalStatusBooked,
    arrived => appStrings.arrivalStatusArrived,
    cancelled => appStrings.arrivalStatusCancelled,
    noShow => appStrings.arrivalStatusNoShow,
  };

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
  checkup('CHECKUP'),
  cleaning('CLEANING'),
  filling('FILLING'),
  extraction('EXTRACTION'),
  rootCanal('ROOT_CANAL'),
  prosthodontics('PROSTHODONTICS'),
  orthodontics('ORTHODONTICS'),
  emergency('EMERGENCY'),
  followUp('FOLLOW_UP'),
  other('OTHER');

  const AppointmentReason(this.wire);
  final String wire;

  String get label => switch (this) {
    checkup => appStrings.treatCheckup,
    cleaning => appStrings.treatCleaning,
    filling => appStrings.treatFilling,
    extraction => appStrings.treatExtraction,
    rootCanal => appStrings.treatRootCanal,
    prosthodontics => appStrings.reasonProsthodontics,
    orthodontics => appStrings.treatOrthodontics,
    emergency => appStrings.reasonEmergency,
    followUp => appStrings.reasonFollowUp,
    other => appStrings.codeOther,
  };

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
    appStrings.reasonWhitening, appStrings.reasonImplant,
  ];
}

/// Common procedures the visit form offers as one-tap choices (D29). The visit stores the
/// label as its description; the assistant fills the form with the codes.
enum VisitProcedure {
  checkup('CHECKUP'),
  cleaning('CLEANING'),
  filling('FILLING'),
  rootCanal('ROOT_CANAL'),
  extraction('EXTRACTION'),
  crown('CROWN'),
  bridge('BRIDGE'),
  denture('DENTURE'),
  orthodontics('ORTHODONTICS'),
  xray('XRAY'),
  consultation('CONSULTATION');

  const VisitProcedure(this.wire);
  final String wire;

  String get label => switch (this) {
    checkup => appStrings.treatCheckup,
    cleaning => appStrings.treatCleaning,
    filling => appStrings.treatFilling,
    rootCanal => appStrings.treatRootCanal,
    extraction => appStrings.treatExtraction,
    crown => appStrings.treatCrown,
    bridge => appStrings.treatBridge,
    denture => appStrings.procDenture,
    orthodontics => appStrings.treatOrthodontics,
    xray => appStrings.procXray,
    consultation => appStrings.procConsultation,
  };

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
    final digits = value.trim().replaceAllMapped(RegExp('[٠-٩]'), // i18n-ignore: digit normalization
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
    1 => appStrings.quadrantUpperRight,
    2 => appStrings.quadrantUpperLeft,
    3 => appStrings.quadrantLowerLeft,
    _ => appStrings.quadrantLowerRight,
  };
}

/// What the examination found on one tooth (D83, C1). The states are a proposal for the two dentists to
/// review; a test compares codes and the needs-treatment flags with openapi.yaml.
enum ToothState {
  sound('SOUND'),
  caries('CARIES', needsTreatment: true),
  filled('FILLED'),
  rootCanal('ROOT_CANAL'),
  crown('CROWN'),
  bridge('BRIDGE'),
  implant('IMPLANT'),
  missing('MISSING'),
  extractionNeeded('EXTRACTION_NEEDED', needsTreatment: true),
  fractured('FRACTURED', needsTreatment: true),
  impacted('IMPACTED');

  const ToothState(this.wire, {this.needsTreatment = false});
  final String wire;

  /// For one tooth, and in the chips.
  String get label => switch (this) {
    sound => appStrings.toothStateSound,
    caries => appStrings.toothStateCaries,
    filled => appStrings.toothStateFilled,
    rootCanal => appStrings.toothStateRootCanal,
    crown => appStrings.treatCrown,
    bridge => appStrings.treatBridge,
    implant => appStrings.toothStateImplant,
    missing => appStrings.toothStateMissing,
    extractionNeeded => appStrings.toothStateExtractionNeeded,
    fractured => appStrings.toothStateFractured,
    impacted => appStrings.toothStateImpacted,
  };

  /// After a count of two or more in the summary: «٣ نخور», «٢ محشو».
  String get plural => switch (this) {
    sound => appStrings.toothPluralSound,
    caries => appStrings.toothPluralCaries,
    filled => appStrings.toothPluralFilled,
    rootCanal => appStrings.toothPluralRootCanal,
    crown => appStrings.toothPluralCrown,
    bridge => appStrings.toothPluralBridge,
    implant => appStrings.toothPluralImplant,
    missing => appStrings.toothPluralMissing,
    extractionNeeded => appStrings.toothPluralExtractionNeeded,
    fractured => appStrings.toothPluralFractured,
    impacted => appStrings.toothPluralImpacted,
  };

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
  mesial('MESIAL', 'M'),
  distal('DISTAL', 'D'),
  occlusal('OCCLUSAL', 'O'),
  buccal('BUCCAL', 'B'),
  lingual('LINGUAL', 'L');

  const ToothSurface(this.wire, this.letter);
  final String wire;
  final String letter;

  String get label => switch (this) {
    mesial => appStrings.surfaceMesial,
    distal => appStrings.surfaceDistal,
    occlusal => appStrings.surfaceOcclusal,
    buccal => appStrings.surfaceBuccal,
    lingual => appStrings.surfaceLingual,
  };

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
  syp('SYP'),
  usd('USD');

  const Currency(this.wire);
  final String wire;

  String get symbol => switch (this) {
    syp => appStrings.currencySypSymbol,
    usd => r'$',
  };

  String get label => switch (this) {
    syp => appStrings.currencySypName,
    usd => appStrings.currencyUsdName,
  };

  static Currency? parse(Object? value) {
    for (final currency in values) {
      if (currency.wire == value) return currency;
    }
    return null;
  }
}

enum PaymentMethod {
  cash('CASH'),
  card('CARD'),
  transfer('TRANSFER'),
  wallet('WALLET'),
  other('OTHER');

  const PaymentMethod(this.wire);
  final String wire;

  String get label => switch (this) {
    cash => appStrings.payMethodCash,
    card => appStrings.payMethodCard,
    transfer => appStrings.payMethodTransfer,
    wallet => appStrings.payMethodWallet,
    other => appStrings.codeOther,
  };

  static PaymentMethod? parse(Object? value) {
    for (final method in values) {
      if (method.wire == value) return method;
    }
    return null;
  }
}
