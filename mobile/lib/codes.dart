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
