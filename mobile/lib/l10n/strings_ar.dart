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
  String get visit => 'مراجعة';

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
  String get visitReason => 'سبب المراجعة (اختياري)';

  @override
  String get visitReasonPlaceholder => 'اكتب أو اختر من القائمة';

  @override
  String get visitReasons => 'أسباب المراجعة';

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
  String get recordVisitAction => 'تسجيل مراجعة';

  @override
  String get balanceDue => 'الرصيد المستحق';

  @override
  String get noBalanceDue => 'لا رصيد مستحق';

  @override
  String get recordPayment => 'تسجيل دفعة';

  @override
  String get tabOverview => 'نظرة عامة';

  @override
  String get tabVisits => 'المراجعات';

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
    return 'آخر تأكيد: $date';
  }

  @override
  String get noneKnownSub =>
      'سأل الطبيب المريض، ولا يوجد مرض أو حساسية أو دواء مهم.';

  @override
  String get otherDetails => 'تفاصيل أخرى';

  @override
  String get saveMedical => 'حفظ التاريخ الطبي';

  @override
  String get medicalReviewSaved => 'سُجّل تأكيد التاريخ الطبي اليوم';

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
  String get visitFee => 'أجر المراجعة (اختياري)';

  @override
  String get saveVisit => 'حفظ المراجعة';

  @override
  String get visitSaved => 'تم حفظ المراجعة';

  @override
  String get visitNeedsItem => 'أضف إجراءً واحدًا على الأقل أو اكتب ملاحظات.';

  @override
  String get visitFeeInvalid =>
      'الأجر: اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.';

  @override
  String get confirmVisitTitle => 'حفظ المراجعة؟';

  @override
  String get confirmVisitBody =>
      'لا تُعدَّل المراجعة بعد حفظها. أي خطأ يُصحَّح بمراجعة جديدة.';

  @override
  String confirmVisitFee(String amount) {
    return 'سيُضاف أجر $amount إلى حساب المريض.';
  }

  @override
  String get reviewAction => 'تعديل';

  @override
  String get visitMaybeSaved =>
      'قد تكون المراجعة حُفظت. افتح قائمة مراجعات المريض وتحقق قبل أن تسجّلها مرة أخرى.';

  @override
  String get visitSaveFailed => 'تعذّر حفظ المراجعة. حاول مجددًا.';

  @override
  String get visitsLoadFailed => 'تعذّر تحميل المراجعات.';

  @override
  String get noVisitsYet => 'لا توجد مراجعات مسجّلة بعد.';

  @override
  String get noVisitsHint => 'سجّل أول مراجعة بعد المعاينة.';

  @override
  String get showAllVisits => 'عرض كل المراجعات';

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
  String get reviewAndSave => 'متابعة وحفظ';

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
      'حُفظت المراجعة، لكن تعذّر تسجيل الدفعة. سجّلها من ملف المريض.';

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
  String get tagVisitFee => 'أجر مراجعة';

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
  String get statVisits => 'المراجعات';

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
  String get statsRowHint => 'المواعيد والمراجعات والمرضى والمقبوض';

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
  String get toothReadOnly => 'للعرض فقط: لا تملك صلاحية تسجيل المراجعات.';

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
  String get diagReadOnly => 'للعرض فقط: لا تملك صلاحية تسجيل المراجعات.';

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
  String get rxLinkedVisit => 'مرتبطة بمراجعة';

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
  String get rxLinkVisit => 'ربط بمراجعة (اختياري)';

  @override
  String rxLinkedTo(String when) {
    return 'مرتبطة بمراجعة $when';
  }

  @override
  String get rxLinkClear => 'إزالة الربط بالمراجعة';

  @override
  String get rxChooseVisit => 'اختر المراجعة';

  @override
  String get rxNoLink => 'بدون ربط بمراجعة';

  @override
  String get rxNoVisits => 'لا توجد مراجعات مسجّلة لهذا المريض.';

  @override
  String get rxVisitsFailed => 'تعذّر تحميل المراجعات.';

  @override
  String get rxReview => 'معاينة وإصدار';

  @override
  String get rxChecking => 'جارٍ فحص الحساسية…';

  @override
  String get rxNeedMedicine => 'أضف دواءً واحدًا على الأقل.';

  @override
  String rxMedicineMissing(String n) {
    return 'الدواء $n: اكتب اسم الدواء أو احذف هذا السطر.';
  }

  @override
  String get rxReviewTitle => 'معاينة الوصفة';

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

  @override
  String get listSeparator => '، ';

  @override
  String get unknownInitial => '؟';

  @override
  String get apiInvalidCredentials => 'رقم الهاتف أو رمز الدخول غير صحيح.';

  @override
  String get apiWeakPassword =>
      'اختر رمزًا من ثمانية أرقام، غير متكررة ولا متتابعة، وليس من رقم هاتفك.';

  @override
  String get apiInvalidCurrentPassword => 'الرمز الحالي غير صحيح.';

  @override
  String get apiInvalidPhone =>
      'رقم الموبايل غير صحيح. تأكد من الرقم ومن رمز الدولة.';

  @override
  String get apiPhoneTaken => 'هذا الرقم مسجّل لحساب آخر.';

  @override
  String get apiTooManyAttempts => 'محاولات كثيرة. انتظر ربع ساعة ثم حاول.';

  @override
  String get apiInvalidActivationCode =>
      'رمز التنشيط غير صحيح أو انتهت صلاحيته. تأكد منه أو اطلب رمزًا جديدًا.';

  @override
  String get apiLicenseReadOnly =>
      'التطبيق للقراءة فقط حتى يُنشَّط. لم يُحفظ التغيير.';

  @override
  String get apiLicenseBlocked => 'تطبيقك بحاجة للتنشيط. تواصل مع فريق الدعم.';

  @override
  String get apiLegalAcceptanceRequired =>
      'وافق على الشروط وسياسة الخصوصية بنسختهما الحالية للمتابعة.';

  @override
  String get apiLegalVersionStale =>
      'تغيّر النص قبل موافقتك. اقرأ النسخة الجديدة ثم وافق.';

  @override
  String get apiRegistrationClosed =>
      'إنشاء الحسابات مغلق. تواصل مع مزوّد الخدمة.';

  @override
  String get apiStaleVersion => 'تغيّرت البيانات. أعد فتح السجل قبل التعديل.';

  @override
  String get apiFormCompleted =>
      'هذا النموذج مكتمل ولا يقبل مسودة جديدة. أعد تحميله.';

  @override
  String get apiDataConflict =>
      'تعارضت البيانات مع سجل موجود. راجعها وحاول مجددًا.';

  @override
  String get apiValidationFailed => 'راجع الحقول المطلوبة وصيغتها.';

  @override
  String get apiIdempotencyConflict =>
      'تغيّر طلب الحجز. راجع البيانات قبل المحاولة مجددًا.';

  @override
  String get apiAttachmentTooLarge => 'حجم الملف أكبر من 5 ميغابايت.';

  @override
  String get apiPhotoTooLarge => 'الصورة أكبر من ميغابايت واحد.';

  @override
  String get apiUnsupportedPhotoType => 'اختر صورة من نوع JPEG أو PNG أو WebP.';

  @override
  String get apiAlreadyReversed => 'سبق عكس هذا القيد.';

  @override
  String get apiInvalidStatusTransition =>
      'تغيّرت حالة الموعد أو لم يحن يومه بعد. راجع القائمة وحاول مجددًا.';

  @override
  String get apiAssistantUnavailable => 'المساعد غير متاح الآن. أكمل يدويًا.';

  @override
  String get apiAssistantTimeout =>
      'تأخر المساعد في الرد. حاول مجددًا أو أكمل يدويًا.';

  @override
  String get apiAssistantProviderError =>
      'لم يستطع المساعد تجهيز الطلب. حاول مجددًا أو أكمل يدويًا.';

  @override
  String get apiAssistantRateLimited =>
      'طلبات كثيرة للمساعد. انتظر دقيقة ثم حاول.';

  @override
  String get apiAudioTooLarge =>
      'التسجيل أطول من المسموح. اختصر الطلب في أقل من ١٥ ثانية.';

  @override
  String get apiUnsupportedAudio => 'تعذّر قراءة التسجيل. حاول مجددًا.';

  @override
  String get apiPermissionNotGrantable =>
      'إدارة الموظفين لطبيب العيادة وحده، ولا تُمنح لغيره.';

  @override
  String get apiUnknownPermission =>
      'إحدى الصلاحيات غير معروفة. حدّث التطبيق وحاول مجددًا.';

  @override
  String get apiUnknownTemplate =>
      'هذا القالب غير معروف. حدّث التطبيق وحاول مجددًا.';

  @override
  String get apiClinicDoctorProtected =>
      'حساب طبيب العيادة لا يُعدَّل من شاشة الموظفين.';

  @override
  String get apiUpgradeRequired => 'يلزم تحديث التطبيق لمتابعة العمل.';

  @override
  String get apiMaintenance => 'الخدمة في صيانة مؤقتة. حاول بعد قليل.';

  @override
  String get apiHttp401 => 'انتهت الجلسة. سجّل الدخول مجددًا.';

  @override
  String get apiHttp403 => 'تعذّر تأكيد صلاحية الطلب. حاول مجددًا.';

  @override
  String get apiHttp404 => 'السجل غير متاح.';

  @override
  String get apiNoServerAddress =>
      'لم يُضبط عنوان الخادم في هذه النسخة من التطبيق.';

  @override
  String get apiSessionChanged => 'تغيّرت الجلسة. حاول مجددًا.';

  @override
  String get apiRequestFailed => 'تعذّر تنفيذ الطلب. حاول مجددًا.';

  @override
  String get apiNetworkTimeout =>
      'تأخر الرد. قد يكون الحفظ قد تم؛ أعد المحاولة بالبيانات نفسها.';

  @override
  String get apiNoConnection =>
      'تعذّر الاتصال بالخادم. تحقق من الاتصال وحاول مجددًا.';

  @override
  String get apiUnexpectedResponse =>
      'استجابة الخادم غير متوقعة. أعد المحاولة.';

  @override
  String get apiTimeMissing =>
      'الوقت المحدد غير موجود في توقيت العيادة. اختر وقتًا آخر.';

  @override
  String get apiTimeRepeated =>
      'هذا الوقت يتكرر بسبب تغيير الساعة. اختر وقتًا آخر.';

  @override
  String get sexMale => 'ذكر';

  @override
  String get sexFemale => 'أنثى';

  @override
  String get referralFamilyFriend => 'صديق أو قريب';

  @override
  String get referralExistingPatient => 'مريض لدينا';

  @override
  String get referralDoctor => 'إحالة طبيب';

  @override
  String get referralSocialMedia => 'وسائل التواصل';

  @override
  String get referralInternet => 'بحث أو خرائط';

  @override
  String get referralClinicSign => 'لافتة العيادة';

  @override
  String get codeOther => 'أخرى';

  @override
  String get medGroupHeart => 'القلب والدم';

  @override
  String get medGroupEndocrine => 'الغدد';

  @override
  String get medGroupChest => 'الصدر';

  @override
  String get medGroupKidneyLiver => 'الكلى والكبد';

  @override
  String get medGroupNerves => 'الأعصاب والنفس';

  @override
  String get medGroupTreatments => 'علاجات خاصة';

  @override
  String get medGroupInfections => 'العدوى';

  @override
  String get medGroupAllergies => 'الحساسية';

  @override
  String get medGroupPregnancy => 'الحمل والإرضاع';

  @override
  String get condHypertension => 'ارتفاع الضغط';

  @override
  String get condHeartDisease => 'مرض قلبي';

  @override
  String get condValveOrEndocarditis => 'صمام صناعي أو التهاب شغاف سابق';

  @override
  String get condCongenitalHeart => 'عيب قلبي خلقي';

  @override
  String get condPacemakerArrhythmia => 'ناظم قلب أو اضطراب نظم';

  @override
  String get condStroke => 'سكتة دماغية سابقة';

  @override
  String get condAnticoagulant => 'مميعات دم';

  @override
  String get condAntiplatelet => 'أسبرين أو مضاد صفيحات';

  @override
  String get condBleedingDisorder => 'اضطراب نزف';

  @override
  String get condAnemia => 'فقر دم أو تلاسيميا';

  @override
  String get condDiabetes => 'سكري';

  @override
  String get condThyroid => 'أمراض الغدة الدرقية';

  @override
  String get condLongTermSteroids => 'كورتيزون لمدة طويلة';

  @override
  String get condAsthma => 'ربو';

  @override
  String get condChronicLung => 'مرض رئوي مزمن';

  @override
  String get condTuberculosis => 'سل';

  @override
  String get condKidneyDisease => 'قصور كلوي أو غسيل';

  @override
  String get condLiverDisease => 'مرض كبدي أو يرقان';

  @override
  String get condEpilepsy => 'صرع';

  @override
  String get condPsychiatric => 'أدوية نفسية';

  @override
  String get condAntiresorptive => 'أدوية هشاشة العظام';

  @override
  String get condHeadNeckRadiotherapy => 'أشعة على الرأس أو العنق';

  @override
  String get condChemotherapy => 'علاج كيميائي حالي';

  @override
  String get condImmunosuppression => 'ضعف مناعة أو زرع عضو';

  @override
  String get condJointReplacement => 'مفصل صناعي';

  @override
  String get condHepatitis => 'التهاب كبد B أو C';

  @override
  String get condHiv => 'نقص المناعة المكتسب';

  @override
  String get condAllergyPenicillin => 'حساسية البنسلين';

  @override
  String get condAllergyLocalAnesthetic => 'حساسية المخدر الموضعي';

  @override
  String get condAllergyNsaid => 'حساسية المسكنات';

  @override
  String get condAllergyLatex => 'حساسية اللاتكس';

  @override
  String get condAllergyOther => 'حساسية أخرى';

  @override
  String get condPregnancy => 'حمل';

  @override
  String get condBreastfeeding => 'إرضاع';

  @override
  String get condSmoking => 'تدخين';

  @override
  String get condPriorComplication => 'مضاعفات سابقة مع التخدير أو القلع';

  @override
  String get condRheumaticFever => 'حمى روماتيزمية';

  @override
  String get condChestPainDyspnea => 'ألم صدر أو ضيق نفس';

  @override
  String get condAnkleSwelling => 'تورم الكاحلين';

  @override
  String get condHayFever => 'حمى القش';

  @override
  String get condChronicCough => 'سعال مزمن أو نفث دم';

  @override
  String get condPepticUlcer => 'قرحة معدية';

  @override
  String get condArthritis => 'التهاب مفاصل';

  @override
  String get condSkinDisease => 'أمراض جلدية';

  @override
  String get condTumourHistory => 'ورم أو سرطان سابق';

  @override
  String get condSyphilis => 'الزهري';

  @override
  String get condBleedAfterExtraction => 'نزف غير طبيعي بعد قلع أو جراحة';

  @override
  String get condEasyBruising => 'كدمات بسهولة';

  @override
  String get condNitroglycerin => 'نتروغليسرين';

  @override
  String get condInsulin => 'إنسولين';

  @override
  String get condHeartDrug => 'أدوية القلب';

  @override
  String get condSedative => 'مهدئات';

  @override
  String get condAllergySulfa => 'حساسية السلفا';

  @override
  String get condAllergyIodine => 'حساسية اليود';

  @override
  String get condAllergyCodeineHypnotic => 'حساسية الكوديين أو المنومات';

  @override
  String get condAllergySevere => 'حساسية دوائية شديدة';

  @override
  String get condUnderTreatment => 'يتلقى علاجًا طبيًا حاليًا';

  @override
  String get condSeriousIllness => 'مرض خطير سابق';

  @override
  String get condPossiblePregnancy => 'احتمال حمل';

  @override
  String get condReviewWithDoctor => 'يتطلب مراجعة الطبيب';

  @override
  String get arrivalStatusBooked => 'محجوز';

  @override
  String get arrivalStatusArrived => 'وصل';

  @override
  String get arrivalStatusCancelled => 'ملغى';

  @override
  String get arrivalStatusNoShow => 'لم يحضر';

  @override
  String get treatCheckup => 'فحص';

  @override
  String get treatCleaning => 'تنظيف';

  @override
  String get treatFilling => 'حشوة';

  @override
  String get treatExtraction => 'خلع';

  @override
  String get treatRootCanal => 'علاج عصب';

  @override
  String get reasonProsthodontics => 'تركيبات';

  @override
  String get treatOrthodontics => 'تقويم';

  @override
  String get reasonEmergency => 'ألم طارئ';

  @override
  String get reasonFollowUp => 'متابعة';

  @override
  String get treatCrown => 'تاج';

  @override
  String get treatBridge => 'جسر';

  @override
  String get procDenture => 'طقم';

  @override
  String get procXray => 'أشعة';

  @override
  String get procConsultation => 'استشارة';

  @override
  String get toothStateSound => 'سليم';

  @override
  String get toothPluralSound => 'سليم';

  @override
  String get toothStateCaries => 'نخر';

  @override
  String get toothPluralCaries => 'نخور';

  @override
  String get toothStateFilled => 'محشو';

  @override
  String get toothPluralFilled => 'محشو';

  @override
  String get toothStateRootCanal => 'معالجة جذور';

  @override
  String get toothPluralRootCanal => 'معالجة جذور';

  @override
  String get toothPluralCrown => 'تيجان';

  @override
  String get toothPluralBridge => 'جسور';

  @override
  String get toothStateImplant => 'زرعة';

  @override
  String get toothPluralImplant => 'زرعات';

  @override
  String get toothStateMissing => 'مفقود';

  @override
  String get toothPluralMissing => 'مفقود';

  @override
  String get toothStateExtractionNeeded => 'يحتاج قلع';

  @override
  String get toothPluralExtractionNeeded => 'يحتاج قلع';

  @override
  String get toothStateFractured => 'مكسور';

  @override
  String get toothPluralFractured => 'مكسور';

  @override
  String get toothStateImpacted => 'مطمور';

  @override
  String get toothPluralImpacted => 'مطمور';

  @override
  String get surfaceMesial => 'إنسي';

  @override
  String get surfaceDistal => 'وحشي';

  @override
  String get surfaceOcclusal => 'إطباقي أو قاطع';

  @override
  String get surfaceBuccal => 'دهليزي أو شفوي';

  @override
  String get surfaceLingual => 'لساني أو حنكي';

  @override
  String get currencySypName => 'ليرة سورية';

  @override
  String get currencySypSymbol => 'ل.س';

  @override
  String get currencyUsdName => 'دولار';

  @override
  String get payMethodCash => 'نقدًا';

  @override
  String get payMethodCard => 'بطاقة';

  @override
  String get payMethodTransfer => 'حوالة';

  @override
  String get payMethodWallet => 'محفظة إلكترونية';

  @override
  String get reasonWhitening => 'تبييض';

  @override
  String get reasonImplant => 'زراعة';

  @override
  String get quadrantUpperRight => 'أعلى يمين المريض';

  @override
  String get quadrantUpperLeft => 'أعلى يسار المريض';

  @override
  String get quadrantLowerLeft => 'أسفل يسار المريض';

  @override
  String get quadrantLowerRight => 'أسفل يمين المريض';

  @override
  String get balanceNone => 'لا رصيد';

  @override
  String balanceOwes(String amount) {
    return 'عليه $amount';
  }

  @override
  String balanceCredit(String amount) {
    return 'له $amount';
  }

  @override
  String get weekdayMonday => 'الاثنين';

  @override
  String get weekdayTuesday => 'الثلاثاء';

  @override
  String get weekdayWednesday => 'الأربعاء';

  @override
  String get weekdayThursday => 'الخميس';

  @override
  String get weekdayFriday => 'الجمعة';

  @override
  String get weekdaySaturday => 'السبت';

  @override
  String get weekdaySunday => 'الأحد';

  @override
  String get incompleteTag => 'ناقص';

  @override
  String get assistantLeaveTitle => 'العودة إلى قائمة المواعيد؟';

  @override
  String get assistantLeaveBody =>
      'ستُغلق الشاشات المفتوحة، وما لم يُحفظ فيها لن يُحفظ.';

  @override
  String get assistantLeaveStay => 'البقاء هنا';

  @override
  String get assistantLeaveReturn => 'العودة';

  @override
  String get apptActionArrived => 'وصل';

  @override
  String get apptActionLateArrival => 'وصل متأخرًا';

  @override
  String get apptActionNoShow => 'لم يحضر';

  @override
  String get apptActionReschedule => 'تغيير الوقت';

  @override
  String get apptActionCancel => 'إلغاء الموعد';

  @override
  String get apptActionRestore => 'إرجاع إلى «محجوز»';

  @override
  String get apptVisitDone => 'تمت المراجعة';

  @override
  String get apptActionsTooltip => 'إجراءات الموعد';

  @override
  String apptArrivedNotice(String name) {
    return '$name: سُجّل الوصول.';
  }

  @override
  String apptNoShowNotice(String name) {
    return '$name: سُجّل أنه لم يحضر.';
  }

  @override
  String apptCancelledNotice(String name) {
    return '$name: أُلغي الموعد.';
  }

  @override
  String apptRebookedNotice(String name) {
    return '$name: عاد الموعد «محجوزًا».';
  }

  @override
  String get apptUndo => 'تراجع';

  @override
  String get apptStatusChangeFailed => 'تعذّر تغيير حالة الموعد. حاول مجددًا.';

  @override
  String get apptUndone => 'تم التراجع.';

  @override
  String get apptUndoFailed => 'تعذّر التراجع. غيّر الحالة من قائمة الموعد.';

  @override
  String apptCancelTitle(String name) {
    return 'إلغاء موعد $name؟';
  }

  @override
  String get apptCancelReasonOptional => 'سبب الإلغاء (اختياري)';

  @override
  String get apptCancelRescheduleHint =>
      'إن كان المريض سيأتي في وقت آخر، فغيّر الوقت بدل الإلغاء.';

  @override
  String get apptRescheduleInstead => 'تغيير الوقت بدلًا من ذلك';

  @override
  String apptMovedNotice(String name, String date, String time) {
    return '$name: الموعد الجديد $date · $time';
  }

  @override
  String get apptRescheduleFailed => 'تعذّر تغيير الوقت. حاول مجددًا.';

  @override
  String get apptRescheduleTitle => 'تغيير وقت الموعد';

  @override
  String apptCurrentTime(String date, String time) {
    return 'الموعد الحالي: $date · $time';
  }

  @override
  String get apptTimeKeptHint =>
      'لم يُذكر وقت، فأبقيتُ الوقت الحالي. غيّره إن لزم.';

  @override
  String get apptSaveNewTime => 'حفظ الوقت الجديد';

  @override
  String get apptNoneForDay => 'لم أجد موعدًا لهذا المريض في ذلك اليوم.';

  @override
  String get apptNoBookedToReschedule =>
      'لا يوجد موعد محجوز لهذا المريض لتغيير وقته.';

  @override
  String apptAlreadyStatus(String status) {
    return 'مسجّل «$status» مسبقًا.';
  }

  @override
  String get apptDayNotCome => 'لم يحن يوم هذا الموعد بعد.';

  @override
  String apptChangeNotAllowed(String status) {
    return 'لا يمكن هذا التغيير وحالة الموعد «$status».';
  }

  @override
  String get apptStatusSheetTitle => 'تأكيد حالة الموعد';

  @override
  String get apptStatusSheetHint =>
      'جهّزه المساعد، ولن يُحفظ حتى تضغط زر التأكيد.';

  @override
  String apptConfirmAction(String action) {
    return 'تأكيد: $action';
  }

  @override
  String get apptNoneYet => 'لا توجد مواعيد بعد.';

  @override
  String get apptUpcoming => 'القادمة';

  @override
  String get apptPast => 'السابقة';

  @override
  String apptShowAllPast(int count) {
    return 'عرض كل المواعيد السابقة ($count)';
  }

  @override
  String get todayNoneThisDay => 'لا توجد مواعيد في هذا اليوم.';

  @override
  String get todayNoneWithStatus => 'لا توجد مواعيد بهذه الحالة.';

  @override
  String get todayListTitle => 'قائمة المواعيد';

  @override
  String get todayClinicTitle => 'مواعيد العيادة';

  @override
  String get todayPreviousWeek => 'الأسبوع السابق';

  @override
  String get todayNextWeek => 'الأسبوع التالي';

  @override
  String get bookingFieldName => 'الاسم';

  @override
  String get bookingFieldPhone => 'الهاتف';

  @override
  String bookingNewPatientNamed(String name) {
    return 'مريض جديد $name';
  }

  @override
  String get bookingFieldReason => 'سبب المراجعة';

  @override
  String get bookingFieldNote => 'ملاحظة الموعد';

  @override
  String visitSessionLine(int number, int total, String description) {
    return 'المراجعة $number من $total · $description';
  }

  @override
  String visitSessionLineTooth(
    int number,
    int total,
    String description,
    String tooth,
  ) {
    return 'المراجعة $number من $total · $description · السن $tooth';
  }

  @override
  String visitPaySessionShare(String amount) {
    return 'حصة المراجعة: $amount';
  }

  @override
  String get visitPaidNothing => 'لم يدفع الآن';

  @override
  String get visitPaidFromCredit => 'مسدَّد من رصيد المريض السابق.';

  @override
  String get statsThisWeek => 'هذا الأسبوع';

  @override
  String get statsThisMonth => 'هذا الشهر';

  @override
  String get statsLastMonth => 'الشهر الماضي';

  @override
  String get statsCustomRange => 'فترة محددة';

  @override
  String get filesPdfOrImage => 'PDF أو صورة';

  @override
  String filesSizeMegabytes(String size) {
    return '$size م.ب';
  }

  @override
  String filesSizeKilobytes(int size) {
    return '$size ك.ب';
  }

  @override
  String get assistantAssumedHint => 'افتراضي من المساعد — تحقّق منه';

  @override
  String get assistantSuggestedHint => 'مقترح من المساعد';

  @override
  String get assistantReplaceTitle => 'استبدال ما كتبته؟';

  @override
  String get assistantReplaceIntro => 'اقترح المساعد قيمًا مختلفة عمّا أدخلته:';

  @override
  String assistantChangeLine(String label, String current, String proposed) {
    return '$label: «$current» ← «$proposed»';
  }

  @override
  String get assistantKeepMine => 'إبقاء ما كتبته';

  @override
  String get assistantReplace => 'استبدال';

  @override
  String get speechUnavailableInBuild =>
      'التعرّف الصوتي غير متاح في هذه النسخة.';

  @override
  String get speechMicGranted =>
      'تم السماح بالميكروفون. اضغط مطوّلًا مرة أخرى.';

  @override
  String get speechMicDeniedApp =>
      'اسمح بالميكروفون من إعدادات التطبيق، أو أكمل يدويًا.';

  @override
  String get speechArabicUnavailable =>
      'التعرّف بالعربية غير متاح على هذا الجهاز. اضغط مرة أخرى وسيُرسل الصوت إلى الخادم.';

  @override
  String get speechNotHeard => 'لم أسمع طلبًا واضحًا. حاول مرة أخرى.';

  @override
  String get speechMicDeniedBrowser =>
      'اسمح بالميكروفون من إعدادات المتصفح أو الجهاز، أو أكمل يدويًا.';

  @override
  String get assistantNotUnderstoodTitle => 'لم أفهم';

  @override
  String get assistantNotUnderstoodText =>
      'لم أفهم الطلب. أعد صياغته أو أكمل يدويًا.';

  @override
  String get assistantNoServerAudio =>
      'التعرّف بالعربية غير متاح على هذا الجهاز، والخادم لا يقبل الصوت حاليًا. أكمل يدويًا.';

  @override
  String get assistantMicStartFailed => 'تعذّر تشغيل الميكروفون. أكمل يدويًا.';

  @override
  String get assistantRecordingStopFailed =>
      'تعذّر إنهاء التسجيل. حاول مرة أخرى.';

  @override
  String get assistantNothingHeard =>
      'لم أسمع طلبًا واضحًا. اضغط مطوّلًا وتكلّم.';

  @override
  String get assistantCanDoTitle => 'ماذا أستطيع أن أفعل؟';

  @override
  String get assistantHelpText =>
      'اضغط على الميكروفون مطوّلًا وتكلّم. أجهّز لك الشاشة وتراجعها أنت وتحفظ. اضغط مثالًا لتجربته:';

  @override
  String get assistantScreenChanged =>
      'تغيّرت الشاشة أثناء التحليل، فلم أفتح شيئًا. أعد الطلب إن لزم.';

  @override
  String get assistantUnfinishedTitle => 'لم أكمل الطلب';

  @override
  String get assistantWhichPatient => 'أي مريض تقصد؟';

  @override
  String get assistantWhatMean => 'ماذا تقصد؟';

  @override
  String get assistantRepeatRequest => 'أعد الطلب بصوتك أو اكتبه من فضلك.';

  @override
  String get assistantPartlyHeardTitle => 'لم أسمع الطلب كاملًا';

  @override
  String get assistantSeveralPatients =>
      'يوجد أكثر من مريض بهذا الاسم. اختر المقصود:';

  @override
  String get assistantPatientNotFound =>
      'لم أجد مريضًا بهذا الاسم، ففتحت البحث.';

  @override
  String get assistantSimilarPatient =>
      'يوجد مريض بالاسم نفسه. تأكّد قبل الحفظ.';

  @override
  String get assistantShowedDay => 'عرضتُ مواعيد اليوم المطلوب.';

  @override
  String get assistantSearchedPatients => 'بحثتُ لك في المرضى.';

  @override
  String get assistantOpenedRecord => 'فتحتُ ملف المريض.';

  @override
  String get assistantOpenedMore => 'فتحتُ قسم المزيد.';

  @override
  String get assistantPreparedStatus =>
      'جهّزتُ تغيير حالة الموعد. لن يُحفظ حتى تضغط زر التأكيد.';

  @override
  String get assistantPreparedTime =>
      'جهّزتُ الوقت الجديد. راجِعه ثم احفظ بنفسك.';

  @override
  String get assistantPreparedScreen =>
      'جهّزتُ الشاشة. راجِع الحقول المقترحة ثم احفظ بنفسك.';

  @override
  String get assistantNoScreenYet =>
      'لا توجد شاشة لهذا الطلب بعد. أكمل يدويًا.';

  @override
  String get assistantRequestFailedTitle => 'تعذّر تنفيذ الطلب';

  @override
  String assistantListening(int seconds) {
    return 'أستمع… $seconds ث';
  }

  @override
  String get assistantPreparing => 'أجهّز الطلب…';

  @override
  String get assistantStopAndSend => 'إيقاف الاستماع وإرسال الطلب';

  @override
  String get assistantMicLabel => 'المساعد الصوتي: اضغط مطوّلًا وتكلّم';

  @override
  String get assistantTypeButton => 'كتابة طلب للمساعد';

  @override
  String get assistantCancelListening => 'إلغاء الاستماع';

  @override
  String patientSummaryAge(int age) {
    return '$age سنة';
  }

  @override
  String patientSummaryAgeAbout(int age) {
    return '$age سنة تقريبًا';
  }

  @override
  String get attachmentCheckEmpty => 'الملف فارغ.';

  @override
  String get attachmentCheckTooLarge =>
      'حجم الملف أكبر من 5 ميغابايت. صغّر الصورة أو اختر ملفًا أصغر.';

  @override
  String get attachmentCheckType => 'الأنواع المقبولة: PDF وJPG وPNG.';

  @override
  String get planStatusProposed => 'مقترح';

  @override
  String get planStatusAccepted => 'متفق عليه';

  @override
  String get planStatusInProgress => 'جارٍ';

  @override
  String get planStatusDone => 'انتهى';

  @override
  String get planStatusDeclined => 'ملغى';

  @override
  String get ledgerKindCharge => 'مستحق';

  @override
  String get ledgerKindRefund => 'إرجاع مبلغ';

  @override
  String ledgerKindReversalOf(String kind) {
    return 'عكس $kind';
  }

  @override
  String get pinCheckLength => 'ثمانية أرقام بالضبط';

  @override
  String get pinCheckEasy =>
      'رمز سهل التخمين، اختر أرقاماً غير متكررة أو متتابعة';

  @override
  String get pinCheckPhone => 'لا تستعمل رقم الهاتف نفسه';

  @override
  String get allergyReactionRash => 'طفح جلدي';

  @override
  String get allergyReactionSwelling => 'تورم';

  @override
  String get allergyReactionBreathing => 'ضيق نفس';

  @override
  String get allergyReactionAnaphylaxis => 'صدمة تحسسية';

  @override
  String get allergyReactionOther => 'تفاعل آخر';

  @override
  String get allergySeverityMild => 'خفيفة';

  @override
  String get allergySeverityModerate => 'متوسطة';

  @override
  String get allergySeveritySevere => 'شديدة';

  @override
  String get allergyRecordedUnknown => 'حساسية مسجّلة';

  @override
  String get staffGroupPatients => 'المرضى والمواعيد';

  @override
  String get staffGroupPatientsHint =>
      'البحث وإضافة المرضى وحجز المواعيد وتغيير حالتها';

  @override
  String get staffPermPatientsRead => 'رؤية المرضى';

  @override
  String get staffPermPatientsWrite => 'إضافة المرضى وتعديلهم';

  @override
  String get staffPermAppointmentsRead => 'رؤية المواعيد';

  @override
  String get staffPermAppointmentsWrite => 'الحجز والتعديل';

  @override
  String get staffGroupMedical => 'السجل الطبي والمراجعات';

  @override
  String get staffGroupMedicalHint => 'ما يخص صحة المريض وعلاجه';

  @override
  String get staffPermMedicalRead => 'قراءة السجل الطبي والتنبيهات';

  @override
  String get staffPermMedicalWrite => 'تعديل السجل الطبي';

  @override
  String get staffPermVisitsRead => 'قراءة المراجعات';

  @override
  String get staffGroupFilesHint => 'الصور والأشعة والمستندات';

  @override
  String get staffPermFilesRead => 'فتح الملفات';

  @override
  String get staffPermFilesWrite => 'رفع الملفات';

  @override
  String get staffGroupMoneyHint =>
      'الأرصدة والدفعات والمصروفات. بدونه لا يصل أي رقم مالي';

  @override
  String get staffPermFinanceRead => 'رؤية الأرصدة والدفعات';

  @override
  String get staffPermFinanceWrite => 'تسجيل الدفعات وإلغاؤها';

  @override
  String get staffPermFinanceRefund => 'إرجاع المبالغ للمرضى';

  @override
  String get staffGroupInsights => 'الإحصاءات والمساعد';

  @override
  String get staffGroupInsightsHint => 'أعداد العيادة والمساعد الذكي';

  @override
  String get staffPermAssistant => 'المساعد الذكي';

  @override
  String get staffCustom => 'مخصّص';

  @override
  String get staffCustomHint => 'تختار الصلاحيات واحدة واحدة';

  @override
  String get staffTileTeam => 'الفريق';

  @override
  String get staffActive => 'نشط';

  @override
  String get staffTileSeesMoney => 'يرى المال';

  @override
  String get staffListAll => 'كل الفريق';

  @override
  String get staffListActive => 'النشطون';

  @override
  String get staffListMoney => 'من يصله المال';

  @override
  String get staffEmpty => 'لا أحد في الفريق بعد. أضف أول موظف.';

  @override
  String get staffListEmpty => 'لا أحد في هذه القائمة.';

  @override
  String get staffAllPermissions => 'كل الصلاحيات';

  @override
  String get staffDisabled => 'معطّل';

  @override
  String get staffEnabled => 'مفعّل';

  @override
  String get staffHasMoney => 'يصله المال';

  @override
  String get staffNoMoney => 'لا يصله المال';

  @override
  String staffAccountEnabled(String name) {
    return 'حساب $name مفعّل';
  }

  @override
  String get staffPinChanged => 'تغيّر رمز الدخول. أخبره بالرمز الجديد مباشرة.';

  @override
  String staffPermissionsOf(String name) {
    return 'صلاحيات $name';
  }

  @override
  String get staffNewMember => 'موظف جديد';

  @override
  String get staffNameExample => 'مثال: رنا يوسف';

  @override
  String get staffPhoneHelper => 'هو اسم الدخول. رقم سوري يبدأ بـ 09.';

  @override
  String get staffPhoneError => 'رقم موبايل سوري، مثل 0944000000';

  @override
  String get staffWhatCanDo => 'ماذا يستطيع أن يفعل؟';

  @override
  String get staffHideDetails => 'إخفاء التفاصيل';

  @override
  String get staffShowDetails => 'عرض التفاصيل وتعديلها';

  @override
  String get staffNewPinLabel => 'رمز الدخول الجديد';

  @override
  String get staffSaveNewPin => 'حفظ الرمز الجديد';

  @override
  String get staffSavePermissions => 'حفظ الصلاحيات';

  @override
  String get staffAddMember => 'إضافة الموظف';

  @override
  String get staffSuggestPin => 'اقترح رمزاً';

  @override
  String get staffPinHelper => 'رمز دائم من ثمانية أرقام. أخبره به مباشرة.';

  @override
  String get staffSensitive => 'حساس';

  @override
  String planTitleWithTooth(String description, String tooth) {
    return '$description · السن $tooth';
  }

  @override
  String get planChangeFailed => 'تعذّر حفظ التغيير. حاول مجددًا.';

  @override
  String get planMoreVisit => 'مراجعة إضافية';

  @override
  String get planMoreVisitHint => 'يحتاج العلاج مراجعة أخرى؛ الكلفة لا تتغير';

  @override
  String get planFewerVisit => 'إنقاص مراجعة';

  @override
  String get planFewerVisitHint => 'العلاج يحتاج مراجعات أقل';

  @override
  String get planEdit => 'تعديل العلاج';

  @override
  String get planEditHint => 'الوصف، السن، الكلفة، عدد المراجعات';

  @override
  String get planFinish => 'انتهى العلاج';

  @override
  String get planFinishHint => 'يخرج من القائمة ويبقى في السجل';

  @override
  String get planDecline => 'إلغاء العلاج';

  @override
  String get planDeclineHint => 'المريض لن يكمله؛ ما سُجّل من مراجعات يبقى';

  @override
  String get planVisitAdded => 'أُضيفت مراجعة.';

  @override
  String get planVisitRemoved => 'أُنقصت مراجعة.';

  @override
  String get planFinished => 'انتهى العلاج.';

  @override
  String get planDeclined => 'أُلغي العلاج.';

  @override
  String planVisitsDone(int done, int total) {
    return 'تمّت $done من $total مراجعات';
  }

  @override
  String planVisitNext(int number, int total) {
    return 'المراجعة $number من $total';
  }

  @override
  String planCostRecorded(String cost) {
    return 'الكلفة $cost · سُجّلت كاملة';
  }

  @override
  String planCostRemaining(String cost, String remaining) {
    return 'الكلفة $cost · الباقي $remaining';
  }

  @override
  String get planOptions => 'خيارات العلاج';

  @override
  String get planAnotherVisit => 'مراجعة أخرى';

  @override
  String get planRecordVisit => 'تسجيل مراجعة';

  @override
  String planRecordVisitAmount(String amount) {
    return 'تسجيل مراجعة · $amount';
  }

  @override
  String get planTitleCard => 'خطة العلاج';

  @override
  String get planLoadFailed => 'تعذّر تحميل خطة العلاج.';

  @override
  String get planNoneOpenHint =>
      'لا علاج جارٍ. لعلاج يحتاج أكثر من مراجعة، أضِفه هنا بكلفته وعدد مراجعاته.';

  @override
  String get planNoneOpen => 'لا علاج جارٍ.';

  @override
  String planClosedCount(int count) {
    return 'علاجات منتهية أو ملغاة: $count';
  }

  @override
  String get planNew => 'علاج جديد';

  @override
  String get planDescriptionMissing => 'اكتب ما هو العلاج، أو اختر إجراءً.';

  @override
  String get planCostInvalid =>
      'الكلفة: اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.';

  @override
  String get planSaveFailed => 'تعذّر حفظ العلاج. حاول مجددًا.';

  @override
  String get planSave => 'حفظ العلاج';

  @override
  String get planSection => 'العلاج';

  @override
  String get planDescription => 'وصف العلاج';

  @override
  String get planChooseTooth => 'اختيار السن (اختياري)';

  @override
  String get planCostSection => 'الكلفة والمراجعات';

  @override
  String get planTotalCost => 'كلفة العلاج كاملًا';

  @override
  String get planVisitCount => 'عدد المراجعات';

  @override
  String get planLessVisitsTooltip => 'مراجعة أقل';

  @override
  String get planMoreVisitsTooltip => 'مراجعة أكثر';

  @override
  String get planEstimateHint =>
      'العدد تقديري: تزيده أو تنقصه في أي وقت أثناء العلاج.';

  @override
  String planShareHint(String share) {
    return 'حصة كل مراجعة قادمة: $share. العدد تقديري وتغيّره في أي وقت.';
  }

  @override
  String medicalAlertHighLabel(String text) {
    return 'تنبيه طبي عالٍ: $text';
  }

  @override
  String medicalAlertLabel(String text) {
    return 'تنبيه طبي: $text';
  }

  @override
  String get medicalDetailsField => 'التفاصيل';

  @override
  String get patientFieldPhone => 'الهاتف';

  @override
  String get patientFieldAge => 'العمر';

  @override
  String get patientFieldArea => 'المنطقة';

  @override
  String get patientFieldNotes => 'الملاحظات';

  @override
  String get patientFieldSex => 'الجنس';

  @override
  String get patientFieldReferral => 'كيف عرف العيادة';

  @override
  String patientAgeYears(int years) {
    return 'العمر: $years سنة';
  }

  @override
  String get patientIncompleteWithPhone =>
      'ملف ناقص: أكمِل الهاتف والجنس وتاريخ الميلاد';

  @override
  String get patientIncomplete => 'ملف ناقص: أكمِل الجنس وتاريخ الميلاد';

  @override
  String get patientBirthDateApprox => 'تاريخ الميلاد (تقريبي)';

  @override
  String get patientAddress => 'العنوان';

  @override
  String get patientDetailsTitle => 'البيانات';

  @override
  String get patientNoDetails => 'لا توجد بيانات إضافية بعد.';

  @override
  String get searchPickPatient => 'اختيار مريض';

  @override
  String get searchFieldLabel => 'اسم المريض أو رقم الهاتف';

  @override
  String get searchAddPatient => 'إضافة مريض جديد';

  @override
  String get searchFailed => 'تعذّر البحث عن المرضى.';

  @override
  String get searchNoPatients => 'لا يوجد مرضى بعد.';

  @override
  String get searchNoMatch => 'لم نجد مريضًا بهذا الاسم أو الرقم.';

  @override
  String searchAddAsNew(String name) {
    return 'إضافة «$name» كمريض جديد';
  }

  @override
  String get searchPrevious => 'السابق';

  @override
  String get rxDoseOnePill => 'حبة واحدة';

  @override
  String get rxDoseOneCapsule => 'كبسولة واحدة';

  @override
  String get rxDoseRinse => 'مضمضة';

  @override
  String get rxFreqEvery8Hours => 'كل 8 ساعات';

  @override
  String get rxFreqEvery12Hours => 'كل 12 ساعة';

  @override
  String get rxFreqOnceDaily => 'مرة يوميًا';

  @override
  String get rxFreqAsNeeded => 'عند اللزوم';

  @override
  String rxQuickDays(int days) {
    return '$days أيام';
  }

  @override
  String get rxMedChlorhexidine => 'Chlorhexidine 0.12% غسول فم';

  @override
  String get rxMedNystatin => 'Nystatin معلق فموي';

  @override
  String get rxMedMiconazole => 'Miconazole جل فموي';

  @override
  String get rxMedAcyclovir => 'Acyclovir 5% كريم';

  @override
  String get rxMedLidocaine => 'Lidocaine جل موضعي';

  @override
  String get rxMedBenzydamine => 'Benzydamine غسول فم';

  @override
  String get rxMedFluoride => 'Fluoride غسول فم';

  @override
  String get expense => 'مصروف';

  @override
  String get expensesTitle => 'الدخل والمصاريف';

  @override
  String get expensesOnlyTitle => 'المصاريف';

  @override
  String get expensesRowHint => 'ما دخل العيادة وما صُرف وما بقي';

  @override
  String get expensesOnlyRowHint => 'ما صرفته العيادة';

  @override
  String get expensesTab => 'المصاريف';

  @override
  String get incomeTab => 'الدخل';

  @override
  String get expensesNet => 'الصافي';

  @override
  String get expensesOther => 'فترة محددة';

  @override
  String get expensesMaxRange => 'الفترة القصوى سنة واحدة.';

  @override
  String get expensesAdd => 'إضافة مصروف';

  @override
  String get expensesNone => 'لا مصاريف في هذه الفترة';

  @override
  String get incomeNone => 'لا دفعات في هذه الفترة';

  @override
  String get incomeAuto => 'يأتي وحده من دفعات المرضى. لا تُدخل شيئًا هنا.';

  @override
  String get expensesLoadFailed => 'تعذّر تحميل المصاريف.';

  @override
  String get expensesMore => 'عرض المزيد';

  @override
  String get expenseVoid => 'ملغى · لا يُحسب';

  @override
  String get incomeRefund => 'مبلغ مُرجَع';

  @override
  String incomeReversal(String kind) {
    return 'عكس $kind';
  }

  @override
  String get incomeReversed => 'عُكس لاحقًا';

  @override
  String get expensesWhere => 'أين ذهب المال؟';

  @override
  String get expensesCategory => 'التصنيف';

  @override
  String get expensesSum => 'المجموع';

  @override
  String get expensesPerCurrency => 'كل عملة على حدة، دون تحويل بينهما.';

  @override
  String get expenseNew => 'مصروف جديد';

  @override
  String get expenseFix => 'تصحيح المصروف';

  @override
  String get expenseOnWhat => 'على ماذا؟';

  @override
  String get expenseManage => 'إدارة التصنيفات';

  @override
  String get expenseNewCategory => 'تصنيف جديد';

  @override
  String expenseTodayIs(String date) {
    return 'اليوم · $date';
  }

  @override
  String get expenseNoteLabel => 'ملاحظة (اختيارية)';

  @override
  String get expenseNoteHint => 'لمن دُفع، أو ماذا اشتريت';

  @override
  String get expenseSave => 'حفظ المصروف';

  @override
  String get expenseChooseCategory => 'اختر على ماذا صُرف المبلغ.';

  @override
  String get expenseSaved => 'سُجّل المصروف';

  @override
  String get expenseFixed => 'صُحّح المصروف';

  @override
  String get expenseDetails => 'تفاصيل المصروف';

  @override
  String get expenseDate => 'التاريخ';

  @override
  String get expenseNote => 'ملاحظة';

  @override
  String expenseBy(String name, String time) {
    return 'سجّله $name · $time';
  }

  @override
  String get expenseReplaces => 'سُجّل تصحيحًا لمصروف ملغى.';

  @override
  String get expenseFixAction => 'تصحيح';

  @override
  String get expenseCancelAction => 'إلغاء المصروف';

  @override
  String get expenseExplain =>
      '«تصحيح» يفتح النموذج معبّأً، فتغيّر الخطأ وتحفظ. لا يُحذف شيء: يبقى القيد القديم ظاهرًا بعلامة «ملغى».';

  @override
  String get expenseCancelTitle => 'إلغاء هذا المصروف؟';

  @override
  String get expenseCancelText =>
      'يبقى ظاهرًا بعلامة «ملغى» ولا يُحسب في المجموع. لا يمكن التراجع عن الإلغاء.';

  @override
  String get expenseCancelled => 'أُلغي المصروف';

  @override
  String get categoriesTitle => 'تصنيفات المصاريف';

  @override
  String get categoriesHint => 'مثل: ضيافة';

  @override
  String get categoriesAdd => 'إضافة';

  @override
  String get categoriesOwn => 'أضافته العيادة';

  @override
  String get categoriesFixed => 'ثابت';

  @override
  String categoriesRemove(String name) {
    return 'حذف $name';
  }

  @override
  String categoriesRemoved(String name) {
    return 'حُذف «$name»';
  }

  @override
  String get categoriesUndo => 'تراجع';

  @override
  String get categoriesFailed => 'تعذّر تحميل التصنيفات.';

  @override
  String get categoriesExplain =>
      'الحذف يخفي التصنيف من الاختيارات فقط. المصاريف القديمة تبقى باسمه وتُحسب كما هي.';

  @override
  String get apiAlreadyCancelled => 'سبق إلغاء هذا المصروف أو تصحيحه.';

  @override
  String get staffPermExpensesRead => 'رؤية المصاريف';

  @override
  String get staffPermExpensesWrite => 'تسجيل المصاريف وتصنيفاتها';

  @override
  String get manageProcedures => 'إدارة الإجراءات';

  @override
  String get manageProceduresHint => 'أضف واحذف ما يظهر عند تسجيل المراجعة';

  @override
  String get manageMedicines => 'إدارة الأدوية';

  @override
  String get manageMedicinesHint => 'أدويتك المفضلة، جاهزة عند كتابة الوصفة';

  @override
  String get manageOthers => 'قوائم أخرى';

  @override
  String get manageOthersHint => 'عبارات الوصفة والأمراض وأسباب الموعد وغيرها';

  @override
  String get manageDoses => 'عبارات الجرعة';

  @override
  String get manageFrequencies => 'عبارات التكرار';

  @override
  String get manageDurations => 'عبارات المدة';

  @override
  String get manageDiseases => 'الأمراض';

  @override
  String get manageAllergies => 'أنواع الحساسية';

  @override
  String get manageReasons => 'أسباب الموعد';

  @override
  String get manageAreas => 'المناطق والأحياء';

  @override
  String get manageOccupations => 'المهن';

  @override
  String get manageRxHint => 'تُكتب بلمسة في الوصفة';

  @override
  String get manageMedicalHint => 'تظهر في التاريخ الطبي للمريض';

  @override
  String get manageReasonsHint => 'تظهر عند حجز الموعد';

  @override
  String get managePatientHint => 'تظهر في بيانات المريض';

  @override
  String get manageCategoriesHint => 'تظهر عند تسجيل مصروف';

  @override
  String get manageSearchOrAdd => 'ابحث أو أضف';

  @override
  String manageNoMatch(String name) {
    return '«$name» غير موجود في القائمة. اضغط «إضافة» لحفظه.';
  }

  @override
  String get manageEmpty => 'القائمة فارغة. اكتب اسمًا واضغط «إضافة».';

  @override
  String manageAdded(String name) {
    return 'أُضيف «$name»';
  }

  @override
  String manageAlready(String name) {
    return '«$name» موجود في القائمة.';
  }

  @override
  String get manageRemoved => 'المحذوفة';

  @override
  String get manageRestore => 'إرجاع';

  @override
  String get manageFixedNote =>
      '«ثابت» يعني حالة تُطلق تنبيهًا لسلامة المريض، فلا تُحذف من القائمة.';

  @override
  String get manageAreasNote =>
      'هنا ما أضافته عيادتك. المناطق الجاهزة تظهر في بيانات المريض حسب المحافظة.';

  @override
  String get manageExplain =>
      'الحذف من الاختيارات فقط. ما سُجّل للمرضى من قبل يبقى كما هو.';

  @override
  String get manageFailed => 'تعذّر تحميل القائمة.';

  @override
  String get manageSaveFailed => 'تعذّر حفظ التغيير. حاول مجددًا.';

  @override
  String get pricesTitle => 'قائمة الأسعار';

  @override
  String get pricesRowHint => 'سعر كل إجراء، يملأ أجر المراجعة وحده';

  @override
  String get pricesExplain =>
      'تملأ هذه الأسعار أجر المراجعة وكلفة العلاج الجديد، ويمكنك تعديلهما كل مرة. ما سُجّل من قبل لا يتغير.';

  @override
  String get pricesCurrency => 'عملة القائمة';

  @override
  String get pricesCurrencyTitle => 'تغيير عملة القائمة؟';

  @override
  String get pricesCurrencyBody =>
      'لا نحوّل بين العملات، فستُمسح الأسعار من هذه الشاشة لتكتبها بالعملة الجديدة.';

  @override
  String get pricesCurrencyClear => 'تغيير ومسح الأسعار';

  @override
  String get pricesNone => 'بلا سعر';

  @override
  String get pricesNew => 'إجراء جديد';

  @override
  String get pricesAddFailed => 'تعذّرت إضافة الإجراء. حاول مجددًا.';

  @override
  String pricesOf(String name) {
    return 'سعر $name';
  }

  @override
  String pricesInvalid(String name) {
    return 'سعر $name: اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.';
  }

  @override
  String get pricesInvalidShort =>
      'اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.';

  @override
  String get pricesSave => 'حفظ الأسعار';

  @override
  String get pricesSaveOne => 'حفظ السعر';

  @override
  String get pricesSaved => 'حُفظت قائمة الأسعار.';

  @override
  String get pricesSaveFailed => 'تعذّر حفظ الأسعار. حاول مجددًا.';

  @override
  String get pricesLoadFailed => 'تعذّر تحميل قائمة الأسعار.';

  @override
  String get pricesNotSaved => 'لم تُحفظ الأسعار التي كتبتها.';

  @override
  String get visitMoney => 'الأجر والدفع';

  @override
  String get visitFeeFromPrices => 'من قائمة الأسعار، ويمكنك تعديله.';

  @override
  String visitFeeUsePrices(String amount) {
    return 'مجموع القائمة: $amount';
  }

  @override
  String visitFeeUnpriced(String names) {
    return 'لا يشمل ما لا سعر له: $names';
  }

  @override
  String get visitFeeSetUpPrices => 'ضع أسعارك ليُملأ الأجر وحده';

  @override
  String get visitFeeSession => 'الأجر هو حصة هذه المراجعة من كلفة العلاج.';

  @override
  String get visitFeeSessionExtra =>
      'الإجراء الآخر لا يُضاف إلى الأجر. إن كان خارج هذا العلاج فسجّله في مراجعة منفصلة.';

  @override
  String get visitAddPrice => 'أضف سعرًا';

  @override
  String visitPriceTimes(int count, String price, String total) {
    return '$count × $price = $total';
  }

  @override
  String visitMore(String name) {
    return 'زيادة $name';
  }

  @override
  String visitLess(String name) {
    return 'إنقاص $name';
  }

  @override
  String get visitChooseTeeth => 'اختر الأسنان';

  @override
  String visitTeeth(String codes) {
    return 'الأسنان $codes';
  }

  @override
  String visitTeethLeft(String teeth, int left) {
    return '$teeth · بقي $left';
  }

  @override
  String get visitTooMany => 'المراجعة تتسع لخمسين إجراءً على الأكثر.';

  @override
  String get planCostFromPrices => 'الكلفة من قائمة الأسعار، ويمكنك تعديلها.';

  @override
  String get docPatient => 'المريض';

  @override
  String get docDate => 'التاريخ';

  @override
  String get docDoctor => 'الطبيب';

  @override
  String docPrescription(String number) {
    return 'وصفة طبية رقم $number';
  }

  @override
  String get docReceipt => 'إيصال دفع';

  @override
  String get docStatement => 'كشف حساب';

  @override
  String get docPaid => 'المبلغ المدفوع';

  @override
  String get docMethod => 'طريقة الدفع';

  @override
  String get docRemaining => 'المتبقي';

  @override
  String get docNothingLeft => 'لا شيء';

  @override
  String get docCredit => 'رصيد لك لدى العيادة';

  @override
  String docAccountIn(String currency) {
    return 'الحساب بعملة $currency';
  }

  @override
  String get docEarlierDue => 'متبقٍّ من قبل';

  @override
  String get docEarlierCredit => 'رصيد لك من قبل';

  @override
  String get docSignature => 'التوقيع والختم: ..............................';

  @override
  String get sendPrescription => 'إرسال الوصفة';

  @override
  String get sendReceipt => 'إرسال الإيصال';

  @override
  String get sendStatement => 'إرسال كشف الحساب';

  @override
  String get sendAction => 'إرسال';

  @override
  String sendTo(String name, String phone) {
    return 'إلى $name · $phone';
  }

  @override
  String sendNoNumber(String name) {
    return 'لا رقم مكتمل في ملف $name. اختر المحادثة بنفسك.';
  }

  @override
  String get sendAsMessage => 'رسالة نصية';

  @override
  String get sendAsPdf => 'ملف PDF';

  @override
  String get sendWhatsApp => 'إرسال عبر واتساب';

  @override
  String get sendCopy => 'نسخ النص';

  @override
  String get sendCopied => 'نُسخ النص';

  @override
  String get sendOpen => 'فتح أو طباعة';

  @override
  String get sendPasteIt => 'نُسخت الرسالة. الصقها في المحادثة ثم أرسلها.';

  @override
  String get sendAttachIt => 'نُزّل الملف. أرفقه في المحادثة ثم أرسله.';

  @override
  String get sendFailed => 'تعذّر فتح واتساب على هذا الجهاز.';

  @override
  String get sendOpenFailed => 'تعذّر فتح الملف على هذا الجهاز.';

  @override
  String get sendPdfFailed => 'تعذّر تجهيز الملف. أرسلها رسالةً نصية.';

  @override
  String get nextVisitTitle => 'الموعد القادم';

  @override
  String get nextVisitWeek => 'بعد أسبوع';

  @override
  String get nextVisitMonth => 'بعد شهر';

  @override
  String get nextVisitChoose => 'اختر اليوم';

  @override
  String get nextVisitNone => 'بلا موعد الآن';

  @override
  String get nextVisitDone => 'تم';

  @override
  String get nextVisitAnother => 'إضافة موعد آخر';

  @override
  String nextVisitAlready(String when) {
    return 'محجوز: $when';
  }

  @override
  String nextVisitBooked(String when) {
    return 'حُجز الموعد: $when';
  }

  @override
  String nextVisitDayCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count موعدًا في هذا اليوم',
      few: '$count مواعيد في هذا اليوم',
      two: 'موعدان في هذا اليوم',
      one: 'موعد واحد في هذا اليوم',
      zero: 'لا مواعيد في هذا اليوم بعد',
    );
    return '$_temp0';
  }

  @override
  String afterVisitPaid(String amount) {
    return 'دفع $amount';
  }

  @override
  String afterVisitSession(String treatment, int number, int total) {
    return '$treatment: المراجعة $number من $total';
  }

  @override
  String get entryActions => 'خيارات القيد';

  @override
  String get afterVisitPrescribe => 'كتابة وصفة';

  @override
  String get docPhone => 'هاتف';

  @override
  String get docLicense => 'رقم الترخيص';

  @override
  String get headTitle => 'معلومات الوصفة';

  @override
  String get headRowHint => 'الشعار وبيانات الطبيب والعيادة على ما ترسله';

  @override
  String get headExplain =>
      'تظهر هذه المعلومات على الوصفة والإيصال وكشف الحساب. الحقل الفارغ لا يظهر.';

  @override
  String get headLogo => 'شعار العيادة';

  @override
  String get headLogoHint =>
      'صورة واضحة، ويفضَّل أن تكون خلفيتها بيضاء أو شفافة.';

  @override
  String get headLogoAdd => 'إضافة الشعار';

  @override
  String get headLogoChange => 'تغيير الشعار';

  @override
  String get headLogoRemove => 'حذف الشعار';

  @override
  String get headLogoSaved => 'حُفظ الشعار';

  @override
  String get headLogoRemoved => 'حُذف الشعار';

  @override
  String get headLogoFailed => 'تعذّر حفظ الشعار. حاول مرة أخرى.';

  @override
  String get headDoctor => 'الطبيب';

  @override
  String get headDoctorName => 'اسم الطبيب';

  @override
  String get headDoctorNameHint => 'د. …';

  @override
  String get headCredentials => 'الاختصاص والشهادات';

  @override
  String get headLicense => 'رقم الترخيص أو النقابة';

  @override
  String get headClinic => 'العيادة';

  @override
  String get headPhone => 'هاتف العيادة';

  @override
  String get headAddress => 'العنوان';

  @override
  String get headHours => 'أوقات الدوام';

  @override
  String get headFooter => 'عبارة أسفل الوصفة';

  @override
  String get headFooterHint => 'مثل: يُرجى إحضار الوصفة في المراجعة القادمة';

  @override
  String get headPreview => 'هكذا تظهر الوصفة';

  @override
  String get headPreviewPatient => 'اسم المريض';

  @override
  String get headPreviewMedicine => 'اسم الدواء';

  @override
  String get headSave => 'حفظ المعلومات';

  @override
  String get headSaved => 'حُفظت معلومات الوصفة';

  @override
  String get headSaveFailed => 'تعذّر حفظ المعلومات. حاول مرة أخرى.';

  @override
  String get headLoadFailed => 'تعذّر تحميل معلومات الوصفة.';

  @override
  String get headNotSaved => 'لم تُحفظ المعلومات التي كتبتها.';

  @override
  String get notNow => 'ليس الآن';

  @override
  String offlineLine(String when) {
    return 'لا يوجد اتصال. ترى نسخة هاتفك، آخر تحديث $when';
  }

  @override
  String phoneWelcome(String name) {
    return 'أهلًا $name';
  }

  @override
  String get phonePreparing => 'نجهّز بيانات عيادتك للعمل دون إنترنت';

  @override
  String get phonePreparingHint => 'تستطيع بدء العمل الآن.';

  @override
  String get phoneReady => 'بيانات عيادتك جاهزة للعمل دون إنترنت';

  @override
  String get fingerprintOffer => 'افتح التطبيق ببصمتك';

  @override
  String get fingerprintOfferHint =>
      'أسرع من كتابة الرمز، ويعمل دون إنترنت. يبقى رمزك صالحًا دائمًا.';

  @override
  String get fingerprintTurnOn => 'تفعيل البصمة';

  @override
  String get fingerprintPrompt => 'افتح مينا ببصمتك';

  @override
  String get fingerprintTouch => 'المس مستشعر البصمة';

  @override
  String get fingerprintUse => 'استخدام البصمة';

  @override
  String get fingerprintChanged =>
      'تغيّرت بصمات هذا الهاتف. ادخل بالرمز، ثم فعّل البصمة من «المزيد».';

  @override
  String get fingerprintLocked =>
      'أوقف الهاتف البصمة بعد محاولات كثيرة. ادخل بالرمز.';

  @override
  String get fingerprintUnavailable => 'تعذّر استخدام البصمة. ادخل بالرمز.';

  @override
  String get fingerprintRow => 'الدخول بالبصمة';

  @override
  String get fingerprintRowHint =>
      'بصمة هذا الهاتف أو الوجه، ويبقى الرمز صالحًا';

  @override
  String get enterWithPin => 'الدخول بالرمز';

  @override
  String enterAfter(String time) {
    return 'الدخول بعد $time';
  }

  @override
  String get otherAccount => 'حساب آخر';

  @override
  String backToAccount(String name) {
    return 'العودة إلى حساب $name';
  }

  @override
  String get pinWrong => 'الرمز غير صحيح. حاول مجددًا.';

  @override
  String pinWrongWait(String wait) {
    return 'الرمز غير صحيح. حاول مجددًا بعد $wait.';
  }

  @override
  String waitSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ثانية',
      few: '$count ثوانٍ',
      two: 'ثانيتين',
      one: 'ثانية',
    );
    return '$_temp0';
  }

  @override
  String waitMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دقيقة',
      few: '$count دقائق',
      two: 'دقيقتين',
      one: 'دقيقة',
    );
    return '$_temp0';
  }

  @override
  String get pinWrongNote =>
      'بعد 10 محاولات خاطئة تُمسح نسخة هذا الهاتف، وتبقى بياناتك على الخادم.';

  @override
  String get pinWrongUnsentNote =>
      'بعد 10 محاولات خاطئة تُمسح نسخة هذا الهاتف، ومعها التغييرات التي لم تُرسل بعد.';

  @override
  String get phoneCopyErased =>
      'مُسحت نسخة هذا الهاتف بعد محاولات خاطئة كثيرة. بياناتك محفوظة على الخادم؛ سجّل الدخول من جديد.';

  @override
  String get phoneCopyGone =>
      'تعذّر فتح نسخة هذا الهاتف. بياناتك محفوظة على الخادم؛ سجّل الدخول من جديد.';

  @override
  String get pinChangedElsewhere =>
      'تغيّر رمز هذا الحساب أو توقّف الحساب. سجّل الدخول من جديد.';

  @override
  String get sessionNeedsPin => 'انتهت الجلسة. اكتب رمزك مرة واحدة للمتابعة.';

  @override
  String get connectToContinue => 'اتصل بالإنترنت للمتابعة';

  @override
  String get connectToContinueHint =>
      'لم يتصل هذا الهاتف منذ 7 أيام. اتصال واحد يكفي لفتح التطبيق، وهو يحمي بيانات المرضى إذا ضاع الهاتف.';

  @override
  String get syncTitle => 'المزامنة';

  @override
  String get syncRowHint => 'ما لم يُرسل بعد، وآخر تحديث';

  @override
  String get syncAllSaved => 'كل شيء محفوظ على الخادم';

  @override
  String syncWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تغييرًا على هذا الهاتف فقط',
      few: '$count تغييرات على هذا الهاتف فقط',
      two: 'تغييران على هذا الهاتف فقط',
      one: 'تغيير واحد على هذا الهاتف فقط',
    );
    return '$_temp0';
  }

  @override
  String syncLast(String when) {
    return 'آخر مزامنة: $when';
  }

  @override
  String get syncNow => 'مزامنة الآن';

  @override
  String get refusedTitle => 'تغييرات تحتاج مراجعتك';

  @override
  String get refusedLine => 'تغييرات تحتاج مراجعتك. افتح المزيد ثم المزامنة.';

  @override
  String get refusedStale =>
      'عدّله شخص آخر قبل وصول تعديلك. افتحه وعدّله من جديد إن لزم.';

  @override
  String get refusedBlocked => 'يعتمد على تغيير سابق لم يُقبل.';

  @override
  String get refusedAccess => 'لم تعد لديك صلاحية هذا التغيير.';

  @override
  String get refusedOther => 'رفضه الخادم. أدخله من جديد.';

  @override
  String get discardQueued => 'حذف';

  @override
  String get discardChange => 'حذف هذا التغيير؟';

  @override
  String get discardChangeHint => 'لن يُرسل إلى الخادم، ولا يمكن استرجاعه.';

  @override
  String get changePatient => 'مريض جديد';

  @override
  String get changePatientEdit => 'تعديل مريض';

  @override
  String get changeBooking => 'موعد جديد';

  @override
  String get changeStatus => 'حالة موعد';

  @override
  String get changeSchedule => 'وقت موعد';

  @override
  String get changePayment => 'دفعة';

  @override
  String get changeCharge => 'رسم';

  @override
  String get changeVisit => 'مراجعة';

  @override
  String get changeMedical => 'التاريخ المرضي';

  @override
  String get changeTooth => 'مخطط الأسنان';

  @override
  String get changePlan => 'خطة العلاج';

  @override
  String get changePrescription => 'وصفة';

  @override
  String get refusedNewWarning =>
      'أُرسلت، لكن ظهر عليها تنبيه حساسية لم تره عند كتابتها. افتح الوصفة وراجعها.';

  @override
  String get markSeen => 'راجعتها';

  @override
  String rxCheckedHere(String when) {
    return 'فُحصت الحساسية بمعلومات هذا الهاتف، آخر تحديث $when. ما سُجّل بعده على جهاز آخر لا يظهر هنا.';
  }

  @override
  String get signOutUnsent =>
      'لا يمكن تسجيل الخروج: لديك تغييرات لم تُرسل. اتصل بالإنترنت، أو راجعها في صفحة المزامنة.';

  @override
  String get otherAccountUnsent =>
      'على هذا الهاتف تغييرات لم تُرسل لحساب آخر. ادخل بذلك الحساب أولًا ليرسلها.';

  @override
  String get oldPinNeeded =>
      'تغيّر رمزك. اكتب رمزك القديم مرة واحدة لإرسال ما حفظه هذا الهاتف.';

  @override
  String get unsentKept =>
      'تغيّر رمز هذا الحساب أو توقّف. ادخل بالرمز الجديد كي لا تضيع التغييرات المحفوظة.';
}
