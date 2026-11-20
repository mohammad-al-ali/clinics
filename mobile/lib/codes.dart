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
  other('أخرى');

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
  liverDisease('LIVER_DISEASE', 'مرض كبدي', MedicalGroup.kidneyLiver, AlertLevel.caution),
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
  priorComplication('PRIOR_COMPLICATION', 'مضاعفات سابقة مع التخدير أو القلع', MedicalGroup.other, AlertLevel.caution);

  const MedicalCondition(this.wire, this.label, this.group, this.level);
  final String wire;
  final String label;
  final MedicalGroup group;
  final AlertLevel level;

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

/// Why the patient is coming (D27). Optional.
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
}
