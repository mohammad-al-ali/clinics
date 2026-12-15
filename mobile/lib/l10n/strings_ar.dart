// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'strings.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class StringsAr extends Strings {
  StringsAr([String locale = 'ar']) : super(locale);

  @override
  String get appName => 'دفتر العيادة';

  @override
  String get demoClinic => 'عيادة الأسنان التجريبية';

  @override
  String get tabHome => 'الرئيسية';

  @override
  String get tabAppointments => 'المواعيد';

  @override
  String get tabPatients => 'المرضى';

  @override
  String get tabMore => 'المزيد';

  @override
  String get newAppointment => 'موعد جديد';

  @override
  String get newPatient => 'مريض جديد';

  @override
  String get payment => 'دفعة';

  @override
  String get visit => 'زيارة';

  @override
  String get goodMorning => 'صباح الخير';

  @override
  String get goodEvening => 'مساء الخير';

  @override
  String get searchPatient => 'بحث عن مريض';

  @override
  String get back => 'رجوع';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get cancel => 'إلغاء';

  @override
  String get save => 'حفظ';

  @override
  String get todayAppointments => 'مواعيد اليوم';

  @override
  String get waiting => 'بالانتظار';

  @override
  String get arrivedCount => 'وصلوا';

  @override
  String get collectedToday => 'مقبوض اليوم';

  @override
  String thousand(String amount) {
    return '$amount ألف';
  }

  @override
  String million(String amount) {
    return '$amount مليون';
  }

  @override
  String get nextPatient => 'المريض التالي';

  @override
  String get patientArrived => 'وصل المريض';

  @override
  String get callPatient => 'اتصال بالمريض';

  @override
  String get showAll => 'عرض الكل';

  @override
  String get noAppointmentsToday => 'لا مواعيد اليوم';

  @override
  String get noAppointmentsTodayHint => 'أضف موعدًا وسيظهر هنا.';

  @override
  String get allSeenToday => 'لا أحد بالانتظار الآن';

  @override
  String get allSeenTodayHint => 'كل مواعيد اليوم لها حالة.';

  @override
  String get loadFailed => 'تعذّر تحميل المواعيد.';

  @override
  String get cannotOpenApp => 'تعذّر فتح التطبيق على هذا الجهاز.';

  @override
  String get myAccount => 'حسابي';

  @override
  String get clinicDoctor => 'طبيب العيادة';

  @override
  String get staffMember => 'موظف';

  @override
  String get appColor => 'لون التطبيق';

  @override
  String get colorWheelHint =>
      'اسحب على العجلة لاختيار أي لون. يضبط التطبيق الدرجات ليبقى النص واضحًا.';

  @override
  String get colorWheel => 'عجلة الألوان';

  @override
  String get colorBlue => 'أزرق ملكي';

  @override
  String get colorViolet => 'بنفسجي';

  @override
  String get colorPink => 'وردي';

  @override
  String get colorRed => 'أحمر';

  @override
  String get colorOrange => 'برتقالي';

  @override
  String get colorGreen => 'أخضر';

  @override
  String get colorTeal => 'فيروزي';

  @override
  String get colorSky => 'سماوي';

  @override
  String get appearance => 'المظهر';

  @override
  String get themeAuto => 'تلقائي';

  @override
  String get themeLight => 'فاتح';

  @override
  String get themeDark => 'داكن';

  @override
  String get language => 'اللغة';

  @override
  String get languageName => 'العربية';

  @override
  String get changePin => 'تغيير رمز الدخول';

  @override
  String get currentPin => 'الرمز الحالي';

  @override
  String get newPin => 'الرمز الجديد';

  @override
  String get pinHint => '8 أرقام';

  @override
  String get showPin => 'إظهار الرمز';

  @override
  String get hidePin => 'إخفاء الرمز';

  @override
  String get pinChanged =>
      'تغيّر رمز الدخول. ستحتاج الأجهزة الأخرى إلى الدخول من جديد.';

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String get signOutQuestion => 'تسجيل الخروج؟';

  @override
  String get signOutHint => 'ستحتاج إلى رقم هاتفك ورمز الدخول للدخول مرة أخرى.';

  @override
  String get leave => 'خروج';

  @override
  String get changePhoto => 'تغيير الصورة';

  @override
  String get takePhoto => 'التقاط صورة';

  @override
  String get choosePhoto => 'اختيار من المعرض';

  @override
  String get removePhoto => 'حذف الصورة';

  @override
  String get photoSaved => 'حُفظت الصورة';

  @override
  String get photoRemoved => 'حُذفت الصورة';

  @override
  String get photoFailed => 'تعذّر فتح الصورة. حاول بصورة أخرى.';
}
