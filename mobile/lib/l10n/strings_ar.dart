// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'strings.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class StringsAr extends Strings {
  StringsAr([String locale = 'ar']) : super(locale);

  @override
  String get appName => 'مينا';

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
  String get quickAddMenu => 'إضافة سريعة';

  @override
  String get quickAddHint => 'اضغط مطولًا لخيارات أخرى';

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
  String get appearanceTitle => 'المظهر والألوان';

  @override
  String get appearanceHint => 'فاتح أو داكن، ولون التطبيق';

  @override
  String get gradientColors => 'ألوان متدرّجة';

  @override
  String get solidColors => 'ألوان سادة';

  @override
  String get colorEmerald => 'زمردي';

  @override
  String get colorTurquoise => 'تركوازي';

  @override
  String get colorSapphire => 'ياقوتي أزرق';

  @override
  String get colorIndigo => 'نيلي';

  @override
  String get colorPurple => 'أرجواني';

  @override
  String get colorRuby => 'ياقوتي';

  @override
  String get colorCrimson => 'قرمزي';

  @override
  String get colorAmber => 'كهرماني';

  @override
  String get myDetails => 'بياناتي';

  @override
  String get myName => 'الاسم';

  @override
  String get clinicNameLabel => 'اسم العيادة';

  @override
  String get signInPhone => 'رقم الدخول';

  @override
  String get signInPhoneHint => 'لا يتغيّر من هنا';

  @override
  String get roleLabel => 'الصفة';

  @override
  String get editDetails => 'تعديل';

  @override
  String get editMyDetails => 'تعديل بياناتي';

  @override
  String get detailsSaved => 'حُفظت البيانات.';

  @override
  String get nameRequired => 'أدخل الاسم.';

  @override
  String get securityTitle => 'الأمان';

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

  @override
  String get close => 'إغلاق';

  @override
  String get today => 'اليوم';

  @override
  String get tomorrow => 'غدًا';

  @override
  String get otherDate => 'تاريخ آخر';

  @override
  String get previousMonth => 'الشهر السابق';

  @override
  String get nextMonth => 'الشهر التالي';

  @override
  String weekdayShort(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      'd1': 'اثنين',
      'd2': 'ثلاثاء',
      'd3': 'أربعاء',
      'd4': 'خميس',
      'd5': 'جمعة',
      'd6': 'سبت',
      'other': 'أحد',
    });
    return '$_temp0';
  }

  @override
  String get hour => 'الساعة';

  @override
  String get minute => 'الدقيقة';

  @override
  String get dayPart => 'صباحًا أو مساءً';

  @override
  String get morning => 'صباحًا';

  @override
  String get evening => 'مساءً';

  @override
  String get dayPartAuto =>
      'صباحًا أو مساءً: تلقائي حسب الدوام (6 صباحًا إلى 5 مساءً).';

  @override
  String get dayPartByHand =>
      'صباحًا أو مساءً: ثابت كما هو، ولا يتبدّل مع الساعة.';

  @override
  String get hideList => 'إخفاء القائمة';

  @override
  String get patient => 'المريض';

  @override
  String get patientPlaceholder => 'اسم المريض أو رقم هاتفه';

  @override
  String get similarPatients => 'مرضى مشابهون';

  @override
  String get patientSearchFailed =>
      'تعذّر البحث في المرضى. يمكنك متابعة الكتابة.';

  @override
  String knownPatient(String phone) {
    return 'مريض سابق · $phone';
  }

  @override
  String get noPhone => 'بلا رقم هاتف';

  @override
  String get newPatientHint => 'مريض جديد: سيُحفظ بهذا الاسم';

  @override
  String get sameNameExists =>
      'يوجد مريض بهذا الاسم. اختره من القائمة إن كان هو نفسه.';

  @override
  String get newPatientPhone => 'رقم المريض';

  @override
  String get optionalHint => 'اختياري';

  @override
  String get day => 'اليوم';

  @override
  String get arrivalTime => 'وقت الوصول';

  @override
  String get visitReason => 'سبب الزيارة (اختياري)';

  @override
  String get visitReasonPlaceholder => 'اكتب أو اختر من القائمة';

  @override
  String get visitReasons => 'أسباب الزيارة';

  @override
  String get newReasonHint =>
      'سبب جديد: يُحفظ كما كتبته ويظهر في القائمة لاحقًا';

  @override
  String get appointmentNote => 'ملاحظة للموعد (اختياري)';

  @override
  String get bookAppointment => 'حجز الموعد';

  @override
  String get saving => 'جارٍ الحفظ';

  @override
  String get retrySameBooking => 'إعادة محاولة الحجز نفسه';

  @override
  String get enterPatientName => 'اكتب اسم المريض أولًا.';

  @override
  String get enterNameNotPhone =>
      'لا يوجد مريض بهذا الرقم. اكتب اسم المريض الجديد هنا ورقمه في حقل الهاتف.';

  @override
  String get bookingFailed => 'تعذّر حفظ الموعد. حاول مرة أخرى.';

  @override
  String get suggestedPatientFailed => 'تعذّر تحميل المريض المقترح.';

  @override
  String get appointmentBooked => 'تم حجز الموعد';

  @override
  String get appTagline => 'إدارة عيادة الأسنان بسهولة';

  @override
  String get connecting => 'جارٍ الاتصال';

  @override
  String get connectionFailed => 'تعذّر الاتصال';

  @override
  String get sessionExpired => 'انتهت الجلسة. سجّل الدخول من جديد.';

  @override
  String get signIn => 'تسجيل الدخول';

  @override
  String get enter => 'دخول';

  @override
  String get dialCode => 'الرمز';

  @override
  String get phoneNumber => 'رقم الهاتف';

  @override
  String get phoneNumberInvalid => 'رقم جوال غير صحيح';

  @override
  String get emailAddress => 'البريد الإلكتروني';

  @override
  String get useEmail => 'التسجيل بالبريد الإلكتروني';

  @override
  String get usePhone => 'التسجيل برقم الهاتف';

  @override
  String get pinConfirm => 'تأكيد رمز الدخول';

  @override
  String get pinMismatch => 'الرمزان غير متطابقين';

  @override
  String get legalTitle => 'الشروط والخصوصية';

  @override
  String get legalTerms => 'شروط الاستخدام';

  @override
  String get legalPrivacy => 'سياسة الخصوصية';

  @override
  String get legalVersion => 'النسخة';

  @override
  String get legalNone => 'لم تُنشر الشروط وسياسة الخصوصية بعد.';

  @override
  String get legalAgreePrefix => 'أوافق على';

  @override
  String get legalAnd => 'و';

  @override
  String get legalMustAgree => 'وافق على الشروط وسياسة الخصوصية للمتابعة.';

  @override
  String get legalGateHint =>
      'لمتابعة استخدام التطبيق، اقرأ ما يلي ووافق عليه.';

  @override
  String get legalGateAgree => 'قرأتُ ما سبق وأوافق عليه';

  @override
  String get legalAccept => 'موافقة ومتابعة';

  @override
  String get suggestPin => 'اقترح رمزًا';

  @override
  String get suggestedPin => 'رمز دخول مقترح';

  @override
  String get copyPin => 'نسخ';

  @override
  String get pinCopied => 'نُسخ';

  @override
  String get anotherPin => 'رمز آخر';

  @override
  String get usePin => 'اعتماد الرمز';

  @override
  String get pinCopyHint =>
      'انسخ الرمز أو دوّنه قبل اعتماده، فستحتاجه في كل دخول.';

  @override
  String get chooseCountry => 'رمز الدولة';

  @override
  String get searchCountry => 'ابحث باسم الدولة أو رمزها';

  @override
  String get noCountryFound => 'لا توجد دولة بهذا الاسم أو الرمز';

  @override
  String get phoneOrEmail => 'رقم الهاتف أو البريد';

  @override
  String get phoneOrEmailInvalid =>
      'أدخل رقم موبايل سوري أو بريدًا إلكترونيًا.';

  @override
  String get pin => 'رمز الدخول';

  @override
  String get pinRequired => 'أدخل رمز الدخول.';

  @override
  String get pinRules => 'ثمانية أرقام، غير متكررة ولا متتابعة.';

  @override
  String get forgotPin => 'نسيت رمز الدخول؟';

  @override
  String get forgotPinHelp =>
      'إن كنت موظفًا في عيادة، فاطلب من طبيبها رمزًا جديدًا. يضعه لك من شاشة الموظفين.\n\nوإن كنت طبيب العيادة، فلا يمكن استرجاع الرمز من التطبيق بعد. تواصل مع من جهّز لك التطبيق.';

  @override
  String get understood => 'حسنًا';

  @override
  String get createAccount => 'إنشاء حساب';

  @override
  String get createDoctorAccount => 'إنشاء حساب طبيب';

  @override
  String get createTheAccount => 'إنشاء الحساب';

  @override
  String get haveAccount => 'لدي حساب';

  @override
  String get accountCreated => 'تم إنشاء الحساب. اكتب رمزك للدخول.';

  @override
  String get yourName => 'اسمك';

  @override
  String get yourNameRequired => 'أدخل اسمك.';

  @override
  String get clinicName => 'اسم العيادة';

  @override
  String get clinicNameRequired => 'أدخل اسم العيادة.';

  @override
  String get clinicCountry => 'بلد العيادة';

  @override
  String get syria => 'سوريا';

  @override
  String get iraq => 'العراق';

  @override
  String get patientFile => 'ملف المريض';

  @override
  String get editPatient => 'تعديل بيانات المريض';

  @override
  String get callAction => 'اتصال';

  @override
  String get whatsAppAction => 'واتساب';

  @override
  String get bookAppointmentAction => 'حجز موعد';

  @override
  String get recordVisitAction => 'تسجيل زيارة';

  @override
  String get balanceDue => 'الرصيد المستحق';

  @override
  String get noBalanceDue => 'لا رصيد مستحق';

  @override
  String get recordPayment => 'تسجيل دفعة';

  @override
  String get tabOverview => 'نظرة عامة';

  @override
  String get tabVisits => 'الزيارات';

  @override
  String get tabMoney => 'المال';

  @override
  String get tabFiles => 'الملفات';

  @override
  String get patientLoadFailed => 'تعذّر تحميل ملف المريض.';

  @override
  String get medicalAlerts => 'تنبيهات طبية';

  @override
  String get basicData => 'البيانات الأساسية';

  @override
  String get fullNameRequired => 'الاسم الكامل *';

  @override
  String get patientNameLabel => 'اسم المريض';

  @override
  String get phoneRequired => 'رقم الهاتف *';

  @override
  String get phoneLabel => 'رقم الهاتف';

  @override
  String get patientNameMissing => 'أدخل اسم المريض.';

  @override
  String get enterPhone => 'أدخل رقم الهاتف.';

  @override
  String get chooseSex => 'اختر الجنس.';

  @override
  String get sexRequired => 'الجنس *';

  @override
  String get searchProcedures => 'ابحث عن إجراء';

  @override
  String get addShort => 'إضافة';

  @override
  String get chooseTooth => 'اختر السن';

  @override
  String get searchMedical => 'ابحث أو أضف مرضًا أو حساسية';

  @override
  String get addDisease => 'إضافة مرض';

  @override
  String get addAllergy => 'إضافة حساسية';

  @override
  String get otherDiseases => 'أمراض أضافتها العيادة';

  @override
  String get listAddFailed =>
      'تعذّر حفظ الاسم في قائمة العيادة، وبقي محددًا لهذا المريض.';

  @override
  String allergiesLine(String names) {
    return 'حساسية: $names';
  }

  @override
  String diseasesLine(String names) {
    return 'أمراض أخرى: $names';
  }

  @override
  String get birthDateLabel => 'تاريخ الميلاد';

  @override
  String get birthDateCalendar => 'فتح التقويم';

  @override
  String get ageLabel => 'العمر بالسنوات';

  @override
  String get birthDateRequired => 'تاريخ الميلاد *';

  @override
  String get birthDateHint => 'يوم/شهر/سنة';

  @override
  String get enterBirthDate => 'أدخل تاريخ الميلاد، أو اختر «أعرف العمر فقط».';

  @override
  String get birthDateFormat => 'اكتب التاريخ هكذا: 15/3/1990';

  @override
  String get birthDateRange => 'التاريخ بين 1900 واليوم.';

  @override
  String get ageRequired => 'العمر بالسنوات *';

  @override
  String get ageHelper => 'يُحفظ تاريخ ميلاد تقريبي';

  @override
  String get enterAge => 'أدخل العمر بالسنوات، من 0 إلى 120.';

  @override
  String get knowBirthDate => 'أعرف تاريخ الميلاد';

  @override
  String get knowAgeOnly => 'أعرف العمر فقط';

  @override
  String get moreData => 'بيانات إضافية (اختيارية)';

  @override
  String get moreDataHint => 'المنطقة، المهنة، كيف عرف العيادة، ملاحظات';

  @override
  String get cityOrArea => 'المدينة أو المنطقة';

  @override
  String get occupationLabel => 'المهنة';

  @override
  String get occupationList => 'المهن';

  @override
  String get governorateLabel => 'المحافظة';

  @override
  String get governorateList => 'المحافظات';

  @override
  String get areaLabel => 'المنطقة أو الحي';

  @override
  String get areaList => 'المناطق';

  @override
  String get listPlaceholder => 'اختر من القائمة أو اكتب';

  @override
  String get listNewEntryHint =>
      'جديد: يُحفظ كما كتبته ويظهر في القائمة لاحقًا';

  @override
  String get referralQuestion => 'كيف عرف العيادة؟';

  @override
  String get notesLabel => 'ملاحظات';

  @override
  String get medicalOptional => 'التاريخ الطبي (اختياري)';

  @override
  String get medicalOptionalHint =>
      'الأمراض والحساسية والأدوية. يمكن إكماله لاحقًا من الملف.';

  @override
  String get noKnownConditions => 'لا توجد حالات معروفة';

  @override
  String get currentMedications => 'الأدوية الحالية';

  @override
  String get discardChanges => 'تجاهل التغييرات؟';

  @override
  String get notSavedYet => 'لم تُحفظ البيانات التي أدخلتها.';

  @override
  String get keepEditing => 'متابعة التعديل';

  @override
  String get discard => 'تجاهل';

  @override
  String get saveEdit => 'حفظ التعديل';

  @override
  String get savePatient => 'حفظ المريض';

  @override
  String get patientAdded => 'تمت إضافة المريض';

  @override
  String get patientAddedNoMedical =>
      'تمت إضافة المريض، لكن تعذّر حفظ التاريخ الطبي. أعد إدخاله من الملف.';

  @override
  String get saveUncertain =>
      'تعذّر التأكد من الحفظ. ابحث عن المريض قبل المحاولة مجددًا.';

  @override
  String get patientSaveFailed => 'تعذّر حفظ المريض. حاول مرة أخرى.';

  @override
  String get openHisFile => 'فتح ملفه';

  @override
  String similarPatient(String phone) {
    return 'يوجد مريض بالاسم نفسه، رقمه $phone. تأكّد أنه شخص آخر.';
  }

  @override
  String get medicalHistory => 'التاريخ الطبي';

  @override
  String get editLabel => 'تعديل';

  @override
  String get medicalLoadFailed => 'تعذّر تحميل التاريخ الطبي.';

  @override
  String get medicalPick => 'اختر الحالات الموجودة، أو «لا توجد حالات معروفة».';

  @override
  String get medicalNotSaved => 'لم يُحفظ التاريخ الطبي.';

  @override
  String get neverRecorded => 'لم يُسجَّل من قبل.';

  @override
  String lastReview(String date) {
    return 'آخر مراجعة: $date';
  }

  @override
  String get noneKnownSub =>
      'سأل الطبيب المريض، ولا يوجد مرض أو حساسية أو دواء مهم.';

  @override
  String get otherDetails => 'تفاصيل أخرى';

  @override
  String get saveMedical => 'حفظ التاريخ الطبي';

  @override
  String get medicalReviewSaved => 'سُجّلت مراجعة التاريخ الطبي اليوم';

  @override
  String get saveFailedRetry => 'تعذّر الحفظ. حاول مرة أخرى.';

  @override
  String get medicalNotRecordedYet =>
      'لم يُسجَّل التاريخ الطبي بعد. اسأل المريض عن الأمراض والحساسية والأدوية.';

  @override
  String get recordMedical => 'تسجيل التاريخ الطبي';

  @override
  String get noKnownConditionsDot => 'لا توجد حالات معروفة.';

  @override
  String get noAlerts => 'لا توجد تنبيهات.';

  @override
  String alsoRecorded(String items) {
    return 'مسجّل أيضًا: $items';
  }

  @override
  String medicationsLine(String text) {
    return 'الأدوية: $text';
  }

  @override
  String get noChange => 'لا تغيير';

  @override
  String get highRiskLabel => 'خطر عالٍ';

  @override
  String get procedures => 'الإجراءات';

  @override
  String get otherProcedure => 'إجراء آخر';

  @override
  String get addProcedure => 'إضافة الإجراء';

  @override
  String get removeProcedure => 'حذف الإجراء';

  @override
  String get toothWord => 'السن';

  @override
  String toothNumber(String code) {
    return 'السن $code';
  }

  @override
  String get visitNotes => 'ملاحظات (اختياري)';

  @override
  String get visitFee => 'أجر الزيارة (اختياري)';

  @override
  String get saveVisit => 'حفظ الزيارة';

  @override
  String get visitSaved => 'تم حفظ الزيارة';

  @override
  String get visitNeedsItem => 'أضف إجراءً واحدًا على الأقل أو اكتب ملاحظات.';

  @override
  String get visitFeeInvalid =>
      'الأجر: اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.';

  @override
  String get confirmVisitTitle => 'حفظ الزيارة؟';

  @override
  String get confirmVisitBody =>
      'راجِع الإجراءات وأرقام الأسنان. إن ظهر خطأ لاحقًا فأضِف زيارة جديدة تصحّحه.';

  @override
  String confirmVisitFee(String amount) {
    return 'سيُضاف أجر $amount إلى حساب المريض.';
  }

  @override
  String get reviewAction => 'مراجعة';

  @override
  String get visitMaybeSaved =>
      'قد تكون الزيارة حُفظت. افتح قائمة زيارات المريض وتحقق قبل أن تسجّلها مرة أخرى.';

  @override
  String get visitSaveFailed => 'تعذّر حفظ الزيارة. حاول مجددًا.';

  @override
  String get visitsLoadFailed => 'تعذّر تحميل الزيارات.';

  @override
  String get noVisitsYet => 'لا توجد زيارات مسجّلة بعد.';

  @override
  String get noVisitsHint => 'سجّل أول زيارة بعد المعاينة.';

  @override
  String get showAllVisits => 'عرض كل الزيارات';

  @override
  String get addFile => 'إضافة ملف';

  @override
  String get uploadingFile => 'جارٍ الرفع';

  @override
  String get filesLoadFailed => 'تعذّر تحميل الملفات.';

  @override
  String get noFilesYet => 'لا توجد ملفات بعد.';

  @override
  String get noFilesHint => 'أضف أشعة أو صورة أو تقريرًا.';

  @override
  String get takePhotoHint => 'للأشعة وصور الفم';

  @override
  String get fromGallery => 'من المعرض';

  @override
  String get fromFiles => 'من الملفات';

  @override
  String get fromFilesHint => 'PDF أو JPG أو PNG حتى 5 ميغابايت';

  @override
  String get cameraUnavailable =>
      'تعذّر فتح الكاميرا أو الملفات على هذا الجهاز.';

  @override
  String get fileAdded => 'أُضيف الملف';

  @override
  String get fileUploadFailed => 'تعذّر رفع الملف. حاول مجددًا.';

  @override
  String get pdfUnavailable =>
      'فتح ملفات PDF غير متاح على هذا الجهاز بعد، وهو متاح في المتصفح.';

  @override
  String get fileOpenFailed => 'تعذّر فتح الملف.';

  @override
  String get imageShowFailed => 'تعذّر عرض الصورة.';

  @override
  String get pickTooth => 'اختر السن';

  @override
  String get pickTeeth => 'اختر الأسنان';

  @override
  String get pickToothHint => 'كما تنظر إلى المريض: يمين المريض على يسارك.';

  @override
  String get permanentTeeth => 'دائمة';

  @override
  String get primaryTeeth => 'لبنية';

  @override
  String quadrantTeeth(int number) {
    return 'أسنان الربع $number';
  }

  @override
  String quadrantSemantics(int number, String label) {
    return 'الربع $number: $label';
  }

  @override
  String get orTypeNumber => 'أو اكتب الرقم';

  @override
  String get confirmAction => 'تأكيد';

  @override
  String get noTooth => 'بدون سن';

  @override
  String get toothInvalid => 'رقم السن من رقمين، مثل 46 أو 84.';

  @override
  String get paymentAdded => 'سُجّلت الدفعة';

  @override
  String get chargeAdded => 'أُضيف المستحق';

  @override
  String get addChargeAction => 'إضافة مستحق';

  @override
  String get amountLabel => 'المبلغ';

  @override
  String get paymentMethodLabel => 'طريقة الدفع';

  @override
  String get paymentNoteOptional => 'ملاحظة (اختياري)';

  @override
  String get reviewAndSave => 'مراجعة وحفظ';

  @override
  String get amountInvalid =>
      'اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.';

  @override
  String get confirmPaymentTitle => 'تسجيل الدفعة؟';

  @override
  String get confirmChargeTitle => 'إضافة مستحق؟';

  @override
  String balanceAfterThat(String balance) {
    return 'الرصيد بعد ذلك: $balance';
  }

  @override
  String get ledgerImmutable =>
      'لا يُعدَّل القيد ولا يُحذف بعد الحفظ، وتصحيحه يكون بقيد عكسي.';

  @override
  String get moneySaveFailed => 'تعذّر الحفظ. حاول مجددًا.';

  @override
  String balanceAfterPayment(String balance) {
    return 'الرصيد بعد الدفعة: $balance';
  }

  @override
  String balanceAfterCharge(String balance) {
    return 'الرصيد بعد الإضافة: $balance';
  }

  @override
  String get accountLoadFailed => 'تعذّر تحميل الحساب.';

  @override
  String get reversePaymentTitle => 'عكس الدفعة؟';

  @override
  String get reverseChargeTitle => 'عكس المستحق؟';

  @override
  String get reverseExplain =>
      'لن يُحذف شيء: يُضاف قيد عكسي يعيد الرصيد إلى ما كان عليه، ويبقى القيد الأصلي ظاهرًا.';

  @override
  String get reasonOptional => 'السبب (اختياري)';

  @override
  String get reverseEntry => 'عكس القيد';

  @override
  String get reversalAdded => 'أُضيف القيد العكسي';

  @override
  String get reverseFailed => 'تعذّر عكس القيد.';

  @override
  String get tagReversed => 'معكوس';

  @override
  String get accountAdjust => 'تعديل الحساب';

  @override
  String get adjustChargeHint => 'مبلغ إضافي على المريض';

  @override
  String get adjustRefundHint => 'إعادة نقود إلى المريض';

  @override
  String payFullRemaining(String amount) {
    return 'كامل المتبقي: $amount';
  }

  @override
  String get visitPaidNow => 'المدفوع الآن (اختياري)';

  @override
  String get visitPaidFee => 'دفع الأجر كاملًا';

  @override
  String get visitPaidInvalid =>
      'المدفوع: اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.';

  @override
  String confirmVisitPaid(String amount) {
    return 'وستُسجَّل دفعة $amount.';
  }

  @override
  String get visitPaymentFailed =>
      'حُفظت الزيارة، لكن تعذّر تسجيل الدفعة. سجّلها من ملف المريض.';

  @override
  String get refundAction => 'إرجاع مبلغ';

  @override
  String get refundAdded => 'سُجّل إرجاع المبلغ';

  @override
  String get refundReason => 'السبب (مطلوب)';

  @override
  String get refundReasonRequired => 'اكتب سبب إرجاع المبلغ.';

  @override
  String get confirmRefundTitle => 'تأكيد إرجاع المبلغ؟';

  @override
  String get balancesTitle => 'الأرصدة';

  @override
  String get balancesRowHint => 'من عليه مال للعيادة ومن له رصيد عندها';

  @override
  String get balancesOwes => 'عليهم';

  @override
  String get balancesCredit => 'لهم رصيد';

  @override
  String get balancesNoneOwes => 'لا أحد عليه مال';

  @override
  String get balancesNoneCredit => 'لا أحد له رصيد';

  @override
  String get balancesLoadFailed => 'تعذّر تحميل الأرصدة.';

  @override
  String get balancesTotal => 'الإجمالي';

  @override
  String balancesLastEntry(String date) {
    return 'آخر قيد: $date';
  }

  @override
  String get tagVisitFee => 'أجر زيارة';

  @override
  String get noEntriesYet => 'لا توجد قيود بعد.';

  @override
  String get showAllEntries => 'عرض كل القيود';

  @override
  String get statsTitle => 'الإحصاءات';

  @override
  String get statsMaxRange => 'الفترة القصوى 93 يومًا.';

  @override
  String get statsLoadFailed => 'تعذّر تحميل الإحصاءات.';

  @override
  String get statsAppointments => 'المواعيد';

  @override
  String get statAll => 'الكل';

  @override
  String get statArrived => 'وصلوا';

  @override
  String get statWaiting => 'بالانتظار';

  @override
  String get statNoShow => 'لم يحضروا';

  @override
  String get statCancelled => 'ملغاة';

  @override
  String get statsActivity => 'النشاط';

  @override
  String get statVisits => 'الزيارات';

  @override
  String get statNewPatients => 'مرضى جدد';

  @override
  String get statsCollected => 'المقبوض';

  @override
  String get statsPerCurrency => 'كل عملة على حدة، دون تحويل بينهما.';

  @override
  String get staffTitle => 'الموظفون';

  @override
  String get staffRowHint => 'الفريق وصلاحياتهم ورموز دخولهم';

  @override
  String get addStaff => 'إضافة موظف';

  @override
  String get statsRowHint => 'المواعيد والزيارات والمرضى والمقبوض';

  @override
  String get assistantHelpTitle => 'ماذا يستطيع المساعد؟';

  @override
  String get assistantHelpHint => 'أمثلة لما تقوله أو تكتبه له';

  @override
  String get aboutApp => 'حول التطبيق';

  @override
  String get demoVersion => 'نسخة تجريبية';

  @override
  String get demoNotice => 'نسخة تجريبية. استخدم بيانات وهمية فقط.';

  @override
  String get updateChecking => 'جارٍ التحقق…';

  @override
  String updateAvailable(String version) {
    return 'يتوفر الإصدار $version';
  }

  @override
  String get updateCheckFailed => 'تعذّر التحقق. تأكد من الاتصال';

  @override
  String get updateCurrent => 'أنت على أحدث إصدار';

  @override
  String get updateTapToCheck => 'اضغط للتحقق من وجود تحديث';

  @override
  String updateTo(String version) {
    return 'تحديث إلى $version';
  }

  @override
  String versionLine(String version) {
    return 'الإصدار $version';
  }

  @override
  String updateOptionalTitle(String version) {
    return 'يتوفر إصدار جديد $version';
  }

  @override
  String get updateLater => 'لاحقًا';

  @override
  String get updateButton => 'تحديث';

  @override
  String get updateRequiredTitle => 'تحديث مطلوب';

  @override
  String updateRequiredBody(String version) {
    return 'هذه النسخة لم تعد مدعومة. ثبّت الإصدار $version لتتابع العمل. بياناتك محفوظة على الخادم ولن تضيع.';
  }

  @override
  String get updateNowButton => 'تحديث الآن';

  @override
  String get updateRecheck => 'ثبّتُّ التحديث، تحقق مجددًا';

  @override
  String get updateCheckingShort => 'جارٍ التحقق';

  @override
  String updateMandatoryFrom(String date, String time) {
    return 'سيصبح هذا التحديث إلزاميًا يوم $date الساعة $time.';
  }

  @override
  String updateSize(String size) {
    return 'الحجم $size ميغابايت';
  }

  @override
  String get updateDownloadHint =>
      'يُفتح رابط التنزيل في المتصفح. بعد انتهائه افتح الملف لتثبيته.';

  @override
  String get updateRequiredNoLink =>
      'هذه النسخة لم تعد مدعومة. تواصل مع الدعم للحصول على الإصدار الجديد. بياناتك محفوظة على الخادم ولن تضيع.';

  @override
  String get maintenanceTitle => 'الخدمة في صيانة مؤقتة';

  @override
  String get maintenanceBody =>
      'بياناتك محفوظة على الخادم ولن تضيع. جرّب مجددًا بعد قليل.';

  @override
  String maintenanceUntil(String when) {
    return 'تنتهي الصيانة نحو $when.';
  }

  @override
  String get maintenanceStill => 'ما زالت الصيانة مستمرة.';

  @override
  String get updateInAppHint =>
      'يُنزَّل التحديث داخل التطبيق، وإن انقطع الاتصال يكمل من حيث توقف.';

  @override
  String updateProgress(String done, String total) {
    return '$done من $total ميغابايت';
  }

  @override
  String updateResumeNote(String done, String total) {
    return 'نُزّل $done من $total ميغابايت، ويكمل التنزيل من حيث توقف.';
  }

  @override
  String get updateHide => 'إخفاء';

  @override
  String get updateStop => 'إلغاء التنزيل';

  @override
  String get updateRetryNow => 'حاول الآن';

  @override
  String get updateInstall => 'تثبيت';

  @override
  String get updateWaitingConnection =>
      'انقطع الاتصال. ما نُزّل محفوظ، وسيكمل التنزيل تلقائيًا.';

  @override
  String get updateWaitingServer =>
      'تعذّر التنزيل الآن. ما نُزّل محفوظ، وسنحاول مجددًا تلقائيًا.';

  @override
  String get updateVerifying => 'جارٍ التحقق من الملف…';

  @override
  String get updateReady => 'اكتمل التنزيل. اضغط «تثبيت» ثم وافق على التثبيت.';

  @override
  String get updateAllowInstall =>
      'اسمح لهذا التطبيق بتثبيت التحديثات، ثم ارجع واضغط «تثبيت». لن يُعاد التنزيل.';

  @override
  String get updateServerFailed =>
      'تعذّر تنزيل الملف من الخادم. حاول لاحقًا أو نزّله من المتصفح.';

  @override
  String get updateStorageFailed =>
      'تعذّر حفظ الملف على الهاتف. أفرغ بعض المساحة ثم حاول مجددًا.';

  @override
  String get updateMismatch =>
      'الملف المنزَّل غير سليم فحذفناه. حاول مجددًا أو نزّله من المتصفح.';

  @override
  String get updateInstallFailed =>
      'تعذّر فتح المثبّت. حاول مجددًا أو نزّل من المتصفح.';

  @override
  String get updateFromBrowser => 'تنزيل من المتصفح';

  @override
  String get assistantAlsoAsked => 'وطلبتَ أيضًا:';

  @override
  String get assistantRetry => 'حاول مجددًا';

  @override
  String get assistantTypeAnother => 'اكتب طلبًا آخر…';

  @override
  String get assistantSend => 'إرسال';

  @override
  String get assistantTypeRequest => 'اكتب طلبك';

  @override
  String get assistantExampleHint => 'مثل: احجز لليلى حسن بكرا الساعة عشرة';

  @override
  String get assistantExamples => 'أمثلة:';

  @override
  String get assistantNewPatientChoice => 'مريض جديد';

  @override
  String assistantYouAsked(String text) {
    return 'طلبت: «$text»';
  }

  @override
  String assistantYouSaid(String text) {
    return 'سمعت: «$text»';
  }

  @override
  String get assistantHideNote => 'إخفاء الملاحظة';

  @override
  String get activationNeeded => 'تطبيقك بحاجة للتنشيط';

  @override
  String get activationExpired => 'انتهت الفترة التجريبية أو مدة الاشتراك.';

  @override
  String get activationStopped => 'أُوقف حساب العيادة.';

  @override
  String get activationContact =>
      'تواصل مع فريق الدعم على واتساب لتحصل على رمز التنشيط، ثم أدخله هنا.';

  @override
  String get activationStaff =>
      'اطلب من طبيب العيادة أن ينشّط التطبيق من حسابه.';

  @override
  String get activationSupport => 'فريق الدعم على واتساب';

  @override
  String get activationCode => 'رمز التنشيط';

  @override
  String get activationCodeRequired => 'أدخل رمز التنشيط.';

  @override
  String get activate => 'تنشيط';

  @override
  String get activating => 'جارٍ التنشيط…';

  @override
  String get activationReadOnly => 'متابعة للقراءة فقط';

  @override
  String get tabTeeth => 'الأسنان';

  @override
  String get teethLoadFailed => 'تعذّر تحميل مخطط الأسنان.';

  @override
  String get patientRight => 'يمين المريض';

  @override
  String get patientLeft => 'يسار المريض';

  @override
  String get chartOrientation => 'كما تنظر إلى المريض: يمين المريض على يسارك.';

  @override
  String get chartNotExaminedLegend =>
      'الخانة الفارغة تعني أن السن لم يُفحص بعد، وليست سليمة.';

  @override
  String get chartEmpty => 'لم يُفحص أي سن بعد. اضغط على سن لتسجيل حالته.';

  @override
  String get needsTreatmentChip => 'ما يحتاج علاجًا';

  @override
  String get needsTreatmentNone => 'لا توجد أسنان تحتاج علاجًا.';

  @override
  String get chartFilterOff => 'اضغط على العدّاد نفسه مرة أخرى لإلغاء التصفية.';

  @override
  String get notExamined => 'لم يُفحص';

  @override
  String toothCellSemantics(String code, String state) {
    return 'السن $code: $state';
  }

  @override
  String get needsTreatmentSuffix => 'يحتاج علاجًا';

  @override
  String get toothStateTitle => 'الحالة';

  @override
  String get toothSurfacesTitle => 'الأسطح';

  @override
  String get toothSurfacesNone => 'لا أسطح لسن مفقود أو زرعة.';

  @override
  String get toothSurfacesHint => 'اضغط على الأسطح المصابة.';

  @override
  String get toothNote => 'ملاحظة (اختياري)';

  @override
  String get toothHistory => 'سجل هذا السن';

  @override
  String get toothHistoryEmpty => 'لم يُفحص هذا السن بعد.';

  @override
  String get toothHistoryFailed => 'تعذّر تحميل سجل هذا السن.';

  @override
  String toothChangeBy(String state, String who, String when) {
    return '$state · $who · $when';
  }

  @override
  String get saveToothState => 'حفظ حالة السن';

  @override
  String get toothChooseState => 'اختر حالة السن ثم احفظ.';

  @override
  String toothSaved(String code) {
    return 'حُفظت حالة السن $code';
  }

  @override
  String get toothStale =>
      'تغيّرت بيانات هذا السن منذ فتحته. حُدِّث المخطط؛ راجع الحالة ثم احفظ.';

  @override
  String get toothSaveFailed => 'تعذّر حفظ حالة السن. حاول مجددًا.';

  @override
  String get toothReadOnly => 'للعرض فقط: لا تملك صلاحية تسجيل الزيارات.';

  @override
  String get recordTreatment => 'تسجيل معالجة';

  @override
  String visitToothHint(String code) {
    return 'المعالجات التي تضيفها هنا تُسجَّل على السن $code.';
  }

  @override
  String get tabDiagnosis => 'التشخيص';

  @override
  String get diagLoadFailed => 'تعذّر تحميل نماذج التشخيص.';

  @override
  String get diagNew => 'تشخيص جديد';

  @override
  String get diagEmptyTitle => 'لا توجد نماذج تشخيص بعد';

  @override
  String get diagEmptyHint =>
      'اضغط «تشخيص جديد» لتسجّل الفحص والتشخيص خطوة بخطوة.';

  @override
  String get diagEmptyReadOnly => 'لم يسجّل الطبيب أي نموذج تشخيص لهذا المريض.';

  @override
  String get diagDraft => 'مسودة';

  @override
  String get diagCompleted => 'مكتمل';

  @override
  String diagSavedOn(String when) {
    return 'آخر حفظ: $when';
  }

  @override
  String diagCompletedOn(String when) {
    return 'اكتمل: $when';
  }

  @override
  String get diagFindingsOne => 'سن واحد مشخَّص';

  @override
  String get diagFindingsTwo => 'سنّان مشخَّصان';

  @override
  String diagFindingsFew(String count) {
    return '$count أسنان مشخَّصة';
  }

  @override
  String diagFindingsMany(String count) {
    return '$count سنًّا مشخَّصًا';
  }

  @override
  String get diagNoFindingsCount => 'بلا تشخيص أسنان';

  @override
  String get diagChooseTemplate => 'اختر نموذج التشخيص';

  @override
  String get diagTemplatesFailed => 'تعذّر تحميل قوالب التشخيص. حاول مجددًا.';

  @override
  String get diagNoTemplates => 'لا يوجد قالب تشخيص متاح لعيادتك.';

  @override
  String get diagFormLoadFailed => 'تعذّر فتح النموذج.';

  @override
  String get diagTemplateMissing =>
      'قالب هذا النموذج غير متاح في هذه النسخة من التطبيق.';

  @override
  String get diagDraftWording =>
      'صياغة هذا النموذج مسودة بانتظار مراجعة أطباء الأسنان.';

  @override
  String diagStepOf(String step, String total) {
    return 'الخطوة $step من $total';
  }

  @override
  String diagStepSemantics(String step, String title) {
    return 'الخطوة $step: $title';
  }

  @override
  String get diagNext => 'التالي';

  @override
  String get diagSaveDraft => 'حفظ كمسودة';

  @override
  String get diagComplete => 'إكمال';

  @override
  String get diagSaveCorrection => 'حفظ التصحيح';

  @override
  String get diagCorrect => 'تصحيح';

  @override
  String get diagReadOnly => 'للعرض فقط: لا تملك صلاحية تسجيل الزيارات.';

  @override
  String get diagCompletedNotice =>
      'هذا النموذج مكتمل. اضغط «تصحيح» لتعديله؛ يبقى مكتملًا بعد الحفظ.';

  @override
  String get diagCorrecting =>
      'أنت تصحّح نموذجًا مكتملًا. يُحفظ التصحيح كاملًا ولا يعود النموذج مسودة.';

  @override
  String get diagRequiredWord => 'مطلوب';

  @override
  String get diagFieldRequired => 'هذا الحقل مطلوب.';

  @override
  String diagRequiredMissing(String field) {
    return 'أكمل الحقل المطلوب: $field';
  }

  @override
  String get diagNumberFormat => 'أدخل رقمًا صحيحًا.';

  @override
  String diagNumberRange(String min, String max) {
    return 'أدخل رقمًا بين $min و$max.';
  }

  @override
  String diagFixNumber(String field) {
    return 'صحّح الرقم المدخل في الحقل: $field';
  }

  @override
  String get diagTypeHere => 'اكتب هنا';

  @override
  String get diagNotRecorded => 'لم يُسجَّل';

  @override
  String get diagPickDate => 'اختر التاريخ';

  @override
  String get diagClear => 'مسح';

  @override
  String diagToothNow(String state) {
    return 'في المخطط: $state';
  }

  @override
  String get diagAddTooth => 'إضافة سن';

  @override
  String diagFindingTitle(String code) {
    return 'تشخيص السن $code';
  }

  @override
  String get diagFindingHint =>
      'اختر التشخيص الأقرب. الحالة المقترحة للمخطط تظهر بجانبه.';

  @override
  String get diagFindingNote => 'ملاحظة (اختياري)';

  @override
  String get diagRemoveRow => 'حذف هذا السن من التشخيص';

  @override
  String get diagNoFindings => 'لم تُضف أسنان بعد. اضغط «إضافة سن».';

  @override
  String get diagDuplicate => 'هذا التشخيص مسجّل لهذا السن.';

  @override
  String get diagMaxRows => 'وصلت إلى الحد الأعلى من الأسنان في هذا النموذج.';

  @override
  String diagSuggestsChip(String state) {
    return 'يقترح: $state';
  }

  @override
  String get diagDraftSaved => 'حُفظت المسودة.';

  @override
  String get diagCompletedSaved => 'اكتمل التشخيص وحُفظ.';

  @override
  String get diagSaveFailed =>
      'تعذّر حفظ النموذج. ما كتبته ما زال هنا؛ حاول مجددًا.';

  @override
  String get diagStale =>
      'تغيّر هذا النموذج منذ فتحته، ربما من جهاز آخر. ما كتبته ما زال هنا. أعد التحميل لتراجع آخر نسخة، وسيُستبدل ما على الشاشة بها.';

  @override
  String get diagCompletedElsewhere =>
      'اكتمل هذا النموذج من جهاز آخر، ولا يقبل مسودة جديدة. أعد التحميل لعرض النسخة المكتملة، وسيُستبدل ما على الشاشة بها.';

  @override
  String get diagInputKept => 'ما كتبته ما زال هنا.';

  @override
  String get diagIdConflict =>
      'تعذّر حفظ النموذج لأن رقمه مستخدم لسجل آخر. ابدأ نموذجًا جديدًا.';

  @override
  String get diagReload => 'إعادة التحميل';

  @override
  String get diagReloaded => 'حُمّلت آخر نسخة من النموذج.';

  @override
  String get diagNotSaved => 'ما أدخلته في النموذج لم يُحفظ بعد.';

  @override
  String get diagSuggestTitle => 'تحديث مخطط الأسنان؟';

  @override
  String get diagSuggestHint =>
      'اقترح التشخيص تغيير حالة هذه الأسنان في المخطط. لا يتغيّر شيء قبل أن تضغط «تطبيق».';

  @override
  String diagSuggestRow(String code, String proposed, String current) {
    return 'السن $code: $proposed (الحالة الحالية: $current)';
  }

  @override
  String diagSuggestFrom(String finding) {
    return 'من تشخيص: $finding';
  }

  @override
  String diagSuggestApply(String count) {
    return 'تطبيق المحدد ($count)';
  }

  @override
  String diagSuggestRetry(String count) {
    return 'إعادة محاولة المتعثر ($count)';
  }

  @override
  String get diagSuggestNotNow => 'ليس الآن';

  @override
  String get diagSuggestDone => 'تم';

  @override
  String get diagSuggestApplying => 'جارٍ تحديث المخطط…';

  @override
  String get diagSuggestRowOk => 'تم تحديث السن';

  @override
  String diagSuggestRowFailed(String reason) {
    return 'تعذّر: $reason';
  }

  @override
  String get diagSuggestStale =>
      'تغيّر هذا السن منذ فتح النموذج. حدّثه من تبويب «الأسنان».';

  @override
  String diagSuggestSummary(String done, String total) {
    return 'حُدّث $done من $total.';
  }

  @override
  String get diagSuggestChartFailed =>
      'تعذّر قراءة مخطط الأسنان لاقتراح التحديثات. يمكنك تحديثه من تبويب «الأسنان».';

  @override
  String get tabPrescriptions => 'الوصفات';

  @override
  String get rxLoadFailed => 'تعذّر تحميل الوصفات.';

  @override
  String get rxNew => 'وصفة جديدة';

  @override
  String get rxEmptyTitle => 'لا توجد وصفات بعد';

  @override
  String get rxEmptyHint => 'اضغط «وصفة جديدة» لتكتب أدوية هذا المريض.';

  @override
  String get rxEmptyReadOnly => 'لم تُصدر أي وصفة لهذا المريض بعد.';

  @override
  String rxNumber(String number) {
    return 'وصفة رقم $number';
  }

  @override
  String get rxActive => 'سارية';

  @override
  String get rxCancelled => 'ملغاة';

  @override
  String get rxWarningTag => 'تنبيه حساسية';

  @override
  String get rxMedicinesOne => 'دواء واحد';

  @override
  String get rxMedicinesTwo => 'دواءان';

  @override
  String rxMedicinesFew(String count) {
    return '$count أدوية';
  }

  @override
  String rxMedicinesMany(String count) {
    return '$count دواءً';
  }

  @override
  String rxMoreNames(String count) {
    return 'و$count أخرى';
  }

  @override
  String get rxShowMore => 'عرض وصفات أقدم';

  @override
  String get rxLoadMoreFailed => 'تعذّر تحميل المزيد. حاول مجددًا.';

  @override
  String rxIssuedAt(String when) {
    return 'صدرت: $when';
  }

  @override
  String rxIssuedBy(String name) {
    return 'أصدرها: $name';
  }

  @override
  String rxCancelledAt(String when) {
    return 'أُلغيت: $when';
  }

  @override
  String rxCancelledBy(String name) {
    return 'ألغاها: $name';
  }

  @override
  String rxCancelReason(String reason) {
    return 'سبب الإلغاء: $reason';
  }

  @override
  String get rxLinkedVisit => 'مرتبطة بزيارة';

  @override
  String get rxWarnedOnIssue =>
      'نُبّه عند إصدارها إلى احتمال حساسية. الفحص مطابقة نصية فقط، وغياب التنبيه لا يعني أن الدواء آمن.';

  @override
  String get rxDose => 'الجرعة';

  @override
  String get rxFrequency => 'التكرار';

  @override
  String get rxDuration => 'المدة';

  @override
  String get rxLineNote => 'ملاحظة الدواء';

  @override
  String get rxNote => 'ملاحظة عامة';

  @override
  String get rxNoteOptional => 'ملاحظة عامة (اختيارية)';

  @override
  String get rxCancelAction => 'إلغاء الوصفة';

  @override
  String rxCancelTitle(String number) {
    return 'إلغاء الوصفة رقم $number';
  }

  @override
  String get rxCancelWarning =>
      'لا يمكن التراجع عن الإلغاء. تبقى الوصفة في السجل بحالة ملغاة، وتصحيحها يكون بإلغائها وإصدار وصفة جديدة.';

  @override
  String get rxCancelReasonField => 'سبب الإلغاء (مطلوب)';

  @override
  String get rxCancelReasonRequired => 'اكتب سبب الإلغاء.';

  @override
  String get rxCancelConfirm => 'تأكيد الإلغاء';

  @override
  String get rxCancelBack => 'تراجع';

  @override
  String rxCancelDone(String number) {
    return 'أُلغيت الوصفة رقم $number.';
  }

  @override
  String get rxCancelFailed => 'تعذّر إلغاء الوصفة. حاول مجددًا.';

  @override
  String get rxReadOnly =>
      'للعرض فقط: لا تملك صلاحية إصدار الوصفات أو إلغائها.';

  @override
  String rxMedicineN(String n) {
    return 'الدواء $n';
  }

  @override
  String get rxMedicineLabel => 'اسم الدواء';

  @override
  String get rxMedicineListTitle => 'أدوية عيادتك وأدوية شائعة';

  @override
  String get rxMedicinePlaceholder => 'اكتب اسم الدواء أو اضغط للاختيار';

  @override
  String get rxSuggestionsFailed =>
      'تعذّر تحميل الأسماء المقترحة. اكتب اسم الدواء بنفسك.';

  @override
  String get rxAddMedicine => 'إضافة دواء';

  @override
  String get rxRemoveMedicine => 'حذف هذا الدواء';

  @override
  String rxMaxMedicines(String count) {
    return 'وصلت إلى الحد الأعلى: $count دواءً في الوصفة.';
  }

  @override
  String get rxLinkVisit => 'ربط بزيارة (اختياري)';

  @override
  String rxLinkedTo(String when) {
    return 'مرتبطة بزيارة $when';
  }

  @override
  String get rxLinkClear => 'إزالة الربط بالزيارة';

  @override
  String get rxChooseVisit => 'اختر الزيارة';

  @override
  String get rxNoLink => 'بدون ربط بزيارة';

  @override
  String get rxNoVisits => 'لا توجد زيارات مسجّلة لهذا المريض.';

  @override
  String get rxVisitsFailed => 'تعذّر تحميل الزيارات.';

  @override
  String get rxReview => 'مراجعة وإصدار';

  @override
  String get rxChecking => 'جارٍ فحص الحساسية…';

  @override
  String get rxNeedMedicine => 'أضف دواءً واحدًا على الأقل.';

  @override
  String rxMedicineMissing(String n) {
    return 'الدواء $n: اكتب اسم الدواء أو احذف هذا السطر.';
  }

  @override
  String get rxReviewTitle => 'مراجعة الوصفة';

  @override
  String rxReviewPatient(String name) {
    return 'المريض: $name';
  }

  @override
  String get rxBackToEdit => 'رجوع للتعديل';

  @override
  String get rxIssue => 'إصدار الوصفة';

  @override
  String get rxIssuing => 'جارٍ الإصدار…';

  @override
  String get rxFinalNotice =>
      'بعد الإصدار لا يمكن تعديل الوصفة ولا حذفها. تصحيحها يكون بإلغائها وإصدار وصفة جديدة.';

  @override
  String get rxConfirmWarnings =>
      'اطّلعتُ على التنبيهات وأريد إصدار الوصفة رغم ذلك';

  @override
  String get rxNoWarnings =>
      'لم يظهر تنبيه حساسية. هذا لا يعني أن الأدوية آمنة، فالفحص مطابقة نصية فقط. راجع السجل الطبي.';

  @override
  String get rxCheckUnavailable =>
      'تعذّر فحص الحساسية الآن. راجع السجل الطبي قبل الإصدار.';

  @override
  String get rxCheckUnavailableLine =>
      'تعذّر فحص الحساسية لهذا الدواء. راجع السجل الطبي.';

  @override
  String get rxWarnTitle => 'تنبيه حساسية محتمل';

  @override
  String rxWarnNamed(String allergy) {
    return 'اسم الدواء يطابق نصًّا حساسية مسجّلة: $allergy';
  }

  @override
  String get rxWarnGeneric =>
      'للمريض حساسية مسجّلة قد تتعلق بهذا الدواء. راجع السجل الطبي.';

  @override
  String get rxWarnCaveat =>
      'هذا فحص مطابقة نصية فقط، وغياب التنبيه لا يعني أن الدواء آمن. القرار للطبيب.';

  @override
  String rxIssued(String number) {
    return 'صدرت الوصفة رقم $number.';
  }

  @override
  String get rxIssueFailed =>
      'تعذّر إصدار الوصفة. ما كتبته ما زال هنا؛ حاول مجددًا.';

  @override
  String get rxIssueMaybe =>
      'لم يصل رد الخادم، فقد تكون الوصفة صدرت. أعد المحاولة بأمان: الطلب نفسه لا يُنشئ وصفتين. ما كتبته ما زال هنا.';

  @override
  String get rxIdConflict =>
      'تعذّر الإصدار: ربما صدرت هذه الوصفة فعلًا. افتح قائمة الوصفات وتحقق منها قبل أن تكتب غيرها.';

  @override
  String get rxInputKept => 'ما كتبته ما زال هنا.';

  @override
  String get rxNotSaved =>
      'لم تُصدر هذه الوصفة بعد. إن خرجت الآن فسيضيع ما كتبته.';

  @override
  String get rxLateTitle => 'تنبيهات ظهرت عند الإصدار';

  @override
  String rxLateBody(String medicines) {
    return 'صدرت الوصفة، وظهر تنبيه حساسية محتمل للأدوية: $medicines. راجع السجل الطبي.';
  }

  @override
  String get rxMedicinesTitle => 'الأدوية';

  @override
  String get betaWarning => 'هذه نسخة تجريبية، يُمنع إدخال بيانات مرضى حقيقيين';

  @override
  String get trialDaysOne => 'متبقٍّ يوم واحد من الفترة التجريبية';

  @override
  String get trialDaysTwo => 'متبقٍّ يومان من الفترة التجريبية';

  @override
  String trialDaysFew(String count) {
    return 'متبقٍّ $count أيام من الفترة التجريبية';
  }

  @override
  String trialDaysMany(String count) {
    return 'متبقٍّ $count يومًا من الفترة التجريبية';
  }

  @override
  String get trialContact => 'تواصل مع مزوّد الخدمة للتفعيل';

  @override
  String get lockTitle => 'متى نطلب الرمز؟';

  @override
  String get lockHint => 'هذا الاختيار لهذا الجهاز وحده';

  @override
  String get lockAlways => 'عند كل فتح';

  @override
  String get lockAlwaysHint => 'للأجهزة المشتركة في العيادة';

  @override
  String get lockQuarter => 'بعد 15 دقيقة دون استخدام';

  @override
  String get lockHour => 'بعد ساعة دون استخدام';

  @override
  String get lockMonth => 'مرة كل 30 يومًا';

  @override
  String get lockMonthHint =>
      'من يمسك الجهاز يرى بيانات العيادة. اختره لجهازك الشخصي المقفل فقط';
}
