// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'strings.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class StringsAr extends Strings {
  StringsAr([String locale = 'ar']) : super(locale);

  @override
  String get appName => 'إدارة مينا';

  @override
  String get loading => 'جارٍ التحميل';

  @override
  String get failed => 'تعذّر التحميل.';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get copy => 'نسخ';

  @override
  String get copied => 'تم النسخ.';

  @override
  String get required => 'هذا الحقل مطلوب.';

  @override
  String get wait => 'لحظة…';

  @override
  String get save => 'حفظ';

  @override
  String get saved => 'تم الحفظ.';

  @override
  String get cancel => 'تراجع';

  @override
  String get done => 'تم';

  @override
  String get next => 'التالي';

  @override
  String get enter => 'دخول';

  @override
  String get confirm => 'تأكيد';

  @override
  String get usd => 'دولار';

  @override
  String get syp => 'ليرة سورية';

  @override
  String get signIn => 'تسجيل الدخول';

  @override
  String get username => 'اسم المستخدم';

  @override
  String get password => 'كلمة المرور';

  @override
  String get secondStep => 'الخطوة الثانية';

  @override
  String get code => 'الرمز';

  @override
  String get codeHint => 'أدخل الرمز المكوّن من ستة أرقام من تطبيق المصادقة.';

  @override
  String get codeHelper =>
      'أو أحد رموز الاسترجاع إن لم يكن الهاتف معك. كل رمز يُستعمل مرة واحدة.';

  @override
  String get enrolTitle => 'إعداد تطبيق المصادقة';

  @override
  String get enrolHint =>
      'هذه أول مرة تدخل فيها. أضف هذا المفتاح إلى تطبيق مصادقة (مثل Google Authenticator) باختيار «إدخال مفتاح الإعداد»، ثم أدخل الرمز الذي يعرضه.';

  @override
  String get recoveryTitle => 'رموز الاسترجاع';

  @override
  String get recoveryHint =>
      'احفظ هذه الرموز في مكان آمن خارج هذا الهاتف. تُعرض الآن فقط، وكل رمز يدخلك مرة واحدة إن فقدت تطبيق المصادقة.';

  @override
  String get savedThem => 'حفظتها، متابعة';

  @override
  String get enrolledSignIn => 'تم إعداد تطبيق المصادقة. سجّل الدخول الآن.';

  @override
  String get signInAgain => 'انتهت مهلة هذه الخطوة. ابدأ من جديد.';

  @override
  String get startOver => 'البدء من جديد';

  @override
  String get sessionEnded => 'انتهت الجلسة. سجّل الدخول من جديد.';

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String get overview => 'الرئيسية';

  @override
  String get clinics => 'العيادات';

  @override
  String get plans => 'الخطط';

  @override
  String get more => 'المزيد';

  @override
  String get clinic => 'العيادة';

  @override
  String get statusTrial => 'تجريبية';

  @override
  String get statusActive => 'فعّالة';

  @override
  String get statusExpired => 'منتهية';

  @override
  String get statusSuspended => 'موقوفة';

  @override
  String get statusRevoked => 'ملغاة';

  @override
  String get stopped => 'موقوفة';

  @override
  String get allClinics => 'كل العيادات';

  @override
  String get newLast30Days => 'جديدة في آخر 30 يومًا';

  @override
  String get activeAccounts => 'حسابات تعمل الآن (أطباء وموظفون)';

  @override
  String get revenue => 'الإيرادات';

  @override
  String get thisMonth => 'هذا الشهر';

  @override
  String get lastMonth => 'الشهر الماضي';

  @override
  String get allTime => 'الإجمالي';

  @override
  String get nothing => 'لا شيء';

  @override
  String endingWithin(int days) {
    return 'تنتهي خلال $days يومًا';
  }

  @override
  String get noneEnding => 'لا عيادة تنتهي مدتها قريبًا.';

  @override
  String daysLeft(int days) {
    return 'بقي $days يومًا';
  }

  @override
  String days(int days) {
    return '$days يومًا';
  }

  @override
  String get revenueByPlan => 'الإيرادات حسب الخطة';

  @override
  String get revenueByMonth => 'الإيرادات حسب الشهر';

  @override
  String get searchClinics => 'ابحث باسم العيادة أو الطبيب أو الهاتف';

  @override
  String get all => 'الكل';

  @override
  String get noClinics => 'لا عيادات مسجّلة بعد.';

  @override
  String get noMatch => 'لا عيادة تطابق البحث.';

  @override
  String get remaining => 'المدة الباقية';

  @override
  String get endsOn => 'تنتهي في';

  @override
  String get endedOn => 'انتهت في';

  @override
  String get noEndDate => 'بلا تاريخ انتهاء';

  @override
  String get doctor => 'الطبيب';

  @override
  String get phone => 'الهاتف';

  @override
  String get email => 'البريد';

  @override
  String get accounts => 'الحسابات الفعّالة';

  @override
  String get registeredOn => 'تاريخ التسجيل';

  @override
  String get createdBy => 'أنشأها';

  @override
  String get byDoctor => 'الطبيب نفسه';

  @override
  String get byOwner => 'الإدارة';

  @override
  String get activateOrCode => 'تفعيل أو رمز تنشيط';

  @override
  String get renew => 'تجديد الاشتراك';

  @override
  String get suspend => 'إيقاف الحساب';

  @override
  String get resume => 'إلغاء الإيقاف';

  @override
  String get revoke => 'إلغاء نهائي';

  @override
  String get suspendQuestion => 'إيقاف هذه العيادة؟';

  @override
  String get suspendHint =>
      'سيرى مستخدموها فورًا أن التطبيق بحاجة للتنشيط ولن يستطيعوا القراءة أو الكتابة. لا تُحذف أي بيانات، وتُلغى رموز التنشيط غير المستعملة.';

  @override
  String get suspended => 'أُوقفت العيادة.';

  @override
  String get resumed => 'أُلغي الإيقاف وعادت المدة الباقية.';

  @override
  String get resumedExpired =>
      'أُلغي الإيقاف، لكن مدتها انتهت: تحتاج إلى تفعيل.';

  @override
  String get revokeQuestion => 'إلغاء نهائي لهذه العيادة؟';

  @override
  String get revokeHint =>
      'الإلغاء يحجب العيادة تمامًا ولا يُرفع من هذا التطبيق. للتأكيد أدخل رمزًا جديدًا من تطبيق المصادقة.';

  @override
  String get revoked => 'أُلغيت العيادة.';

  @override
  String get reasonOptional => 'السبب (اختياري)';

  @override
  String get payments => 'الدفعات';

  @override
  String get noPayments => 'لا دفعات مسجّلة.';

  @override
  String get history => 'سجل الترخيص';

  @override
  String get byCode => 'برمز';

  @override
  String get direct => 'مباشر';

  @override
  String get choosePlan => 'اختر الخطة';

  @override
  String get amountTaken => 'المبلغ المقبوض (اختياري)';

  @override
  String get amountHelper =>
      'اتركه فارغًا ليُسجَّل سعر الخطة. اكتب مبلغًا آخر إن قبضت غيره.';

  @override
  String get amountInvalid => 'اكتب مبلغًا صحيحًا، بخانتين عشريتين على الأكثر.';

  @override
  String get noteOptional => 'ملاحظة (اختياري)';

  @override
  String get activateNow => 'تفعيل الآن';

  @override
  String get makeCode => 'توليد رمز تنشيط';

  @override
  String get activationExplained =>
      '«تفعيل الآن» يفعّل العيادة فورًا ويسجّل الدفعة. «توليد رمز» يعطيك رمزًا لهذه العيادة وحدها، صالحًا سبعة أيام ولمرة واحدة، يدخله الطبيب في تطبيقه؛ وتُسجَّل الدفعة عند إدخاله. التجديد قبل انتهاء المدة يُضاف إلى الأيام الباقية.';

  @override
  String get activated => 'تم تفعيل العيادة.';

  @override
  String get codeReady => 'رمز التنشيط';

  @override
  String codeReadyHint(String date, String amount) {
    return 'أرسله إلى طبيب العيادة. يُعرض الآن فقط. صالح حتى $date، والمبلغ الذي سيُسجَّل: $amount.';
  }

  @override
  String get noPlansYet => 'لا خطط فعّالة بعد. أضف خطة من قسم «الخطط» أولًا.';

  @override
  String get newPlan => 'خطة جديدة';

  @override
  String get editPlan => 'تعديل الخطة';

  @override
  String get planName => 'اسم الخطة';

  @override
  String get planNameHint => 'مثل: شهري';

  @override
  String get planDays => 'المدة بالأيام';

  @override
  String get planDaysInvalid => 'المدة من 1 إلى 3660 يومًا.';

  @override
  String get planPrice => 'السعر';

  @override
  String get planActive => 'متاحة للتفعيل';

  @override
  String get planActiveHint =>
      'إيقافها يخفيها من التفعيلات الجديدة ولا يغيّر ما سبق.';

  @override
  String get planOff => 'موقوفة';

  @override
  String get settings => 'الإعدادات';

  @override
  String get settingsHint => 'المدة التجريبية ورقم الدعم';

  @override
  String get paymentsHint => 'كل التفعيلات المسجّلة';

  @override
  String get audit => 'سجل الإدارة';

  @override
  String get auditHint => 'ما فعلته من هذا التطبيق';

  @override
  String get trialDays => 'المدة التجريبية بالأيام';

  @override
  String get trialDaysHelper =>
      'لكل عيادة تسجّل من الآن. صفر يعني أن العيادة الجديدة تحتاج إلى تفعيل قبل أن تعمل. العيادات المسجّلة تبقى على تواريخها.';

  @override
  String get trialDaysInvalid => 'المدة من 0 إلى 365 يومًا.';

  @override
  String get supportWhatsapp => 'رقم واتساب الدعم';

  @override
  String get supportWhatsappHelper => 'يظهر للعيادة التي تحتاج إلى تنشيط.';

  @override
  String get supportWhatsappInvalid =>
      'اكتب الرقم بالصيغة الدولية، مثل ‎+963935200536.';

  @override
  String get auditLogin => 'تسجيل دخول';

  @override
  String get auditLogout => 'تسجيل خروج';

  @override
  String get auditAdminCreated => 'إنشاء حساب الإدارة';

  @override
  String get auditEnrolled => 'إعداد تطبيق المصادقة';

  @override
  String get auditStepUp => 'تأكيد بالرمز';

  @override
  String get auditRecoveryUsed => 'استعمال رمز استرجاع';

  @override
  String get auditClinicCreated => 'إنشاء عيادة';

  @override
  String get auditLicenseChanged => 'تغيير ترخيص';

  @override
  String get auditSettingsChanged => 'تغيير الإعدادات';

  @override
  String get auditPlanCreated => 'إنشاء خطة';

  @override
  String get auditPlanUpdated => 'تعديل خطة';

  @override
  String get auditClinicActivated => 'تفعيل عيادة';

  @override
  String get auditCodeCreated => 'توليد رمز تنشيط';

  @override
  String get demoHint =>
      'نسخة للمراجعة ببيانات وهمية، لا تتصل بأي خادم. اكتب أي اسم وأي كلمة مرور، والرمز 123456. المدير الذي تضيفه من التطبيق يدخل باسمه وكلمة المرور المؤقتة التي ظهرت.';

  @override
  String get extend => 'تمديد مجاني';

  @override
  String get extendQuestion => 'تمديد مدة العيادة';

  @override
  String get extendHint =>
      'تُضاف الأيام إلى المدة الباقية دون تسجيل دفعة. إن كانت المدة منتهية فتبدأ من اليوم.';

  @override
  String get daysToAdd => 'عدد الأيام';

  @override
  String extended(int days) {
    return 'أُضيف $days يومًا.';
  }

  @override
  String get unrevoke => 'رفع الإلغاء النهائي';

  @override
  String get unrevokeQuestion => 'رفع الإلغاء النهائي؟';

  @override
  String get unrevokeHint =>
      'تعود العيادة إلى حالة «منتهية»: تقرأ بياناتها ولا تكتب حتى تفعّلها على خطة.';

  @override
  String get unrevoked => 'رُفع الإلغاء. العيادة الآن منتهية وتحتاج إلى تفعيل.';

  @override
  String get doctorPin => 'رمز دخول جديد للطبيب';

  @override
  String get doctorPinHint =>
      'للطبيب الذي نسي رمزه. اكتب رمزًا جديدًا من ثمانية أرقام وأرسله له، واطلب منه تغييره بعد الدخول. تنتهي جلساته المفتوحة فورًا.';

  @override
  String get newPin => 'الرمز الجديد (8 أرقام)';

  @override
  String get pinInvalid => 'الرمز ثمانية أرقام.';

  @override
  String get authCode => 'رمز من تطبيق المصادقة';

  @override
  String get doctorPinDone => 'تم وضع الرمز الجديد للطبيب.';

  @override
  String get pendingCodes => 'رموز تنشيط لم تُستعمل';

  @override
  String validUntil(String date) {
    return 'صالح حتى $date';
  }

  @override
  String get cancelCode => 'إلغاء الرمز';

  @override
  String get cancelCodeQuestion => 'إلغاء هذا الرمز؟';

  @override
  String get cancelCodeHint =>
      'لن يستطيع الطبيب استعماله بعد الآن. الرموز الأخرى تبقى صالحة.';

  @override
  String get codeCancelled => 'أُلغي الرمز.';

  @override
  String get voidPayment => 'إلغاء الدفعة';

  @override
  String get voidQuestion => 'إلغاء هذه الدفعة؟';

  @override
  String get voidHint =>
      'للدفعة المسجّلة خطأً. تبقى ظاهرة ومشطوبة ولا تُحسب في الإيرادات. مدة العيادة لا تتغير: عدّلها بالإيقاف أو التمديد إن لزم.';

  @override
  String get voided => 'ملغاة';

  @override
  String get paymentVoided => 'أُلغيت الدفعة ولم تعد تُحسب في الإيرادات.';

  @override
  String get account => 'حسابي';

  @override
  String get accountHint => 'كلمة المرور ورموز الاسترجاع';

  @override
  String get changePassword => 'تغيير كلمة المرور';

  @override
  String get currentPassword => 'كلمة المرور الحالية';

  @override
  String get newPassword => 'كلمة المرور الجديدة';

  @override
  String get repeatPassword => 'أعد كتابة الجديدة';

  @override
  String get passwordsDiffer => 'الكلمتان غير متطابقتين.';

  @override
  String get passwordRule => '12 حرفًا على الأقل.';

  @override
  String get passwordChangedHint =>
      'بعد التغيير تنتهي كل الجلسات وتسجّل الدخول من جديد.';

  @override
  String get renewCodes => 'رموز استرجاع جديدة';

  @override
  String get renewCodesHint =>
      'أدخل رمزًا من تطبيق المصادقة. الرموز القديمة تتوقف عن العمل.';

  @override
  String get renewCodesAbout =>
      'رموز الاسترجاع تدخلك إن فقدت تطبيق المصادقة. جدّدها إن استعملت بعضها أو شككت أن أحدًا رآها.';

  @override
  String get auditPaymentVoided => 'إلغاء دفعة';

  @override
  String get auditCodeCancelled => 'إلغاء رمز تنشيط';

  @override
  String get auditPinReset => 'رمز جديد لطبيب';

  @override
  String get auditPasswordChanged => 'تغيير كلمة مرور الإدارة';

  @override
  String get auditCodesRenewed => 'تجديد رموز الاسترجاع';

  @override
  String get releases => 'الإصدارات';

  @override
  String get releasesAbout =>
      'نسخ تطبيق الطبيب: متى تُعرض للأطباء، ومتى يصبح التحديث إلزاميًا.';

  @override
  String get releaseClinicsTotal => 'عدد العيادات';

  @override
  String get releaseClinicsUnknown => 'عيادات لم تُبلغ نسخة';

  @override
  String get releaseClinicsUnknownHint =>
      'لم يتصل تطبيق طبيبها بعد بنسخة تُرسل رقمها، فلا تدخل في أعداد العيادات على كل نسخة أدناه.';

  @override
  String get registerRelease => 'تسجيل إصدار جديد';

  @override
  String get noReleases => 'لا توجد إصدارات مسجّلة بعد.';

  @override
  String get policyEntry => 'الحد الأدنى والصيانة';

  @override
  String buildNumber(int build) {
    return 'البناء $build';
  }

  @override
  String get relStaged => 'مجهّز (غير منشور)';

  @override
  String get relPublished => 'منشور';

  @override
  String get relPaused => 'موقوف مؤقتًا';

  @override
  String get relRevoked => 'مسحوب';

  @override
  String get reqOptional => 'اختياري';

  @override
  String get reqMandatory => 'إلزامي';

  @override
  String get mandatoryNowTag => 'ملزِم الآن';

  @override
  String fromDateLine(String date) {
    return 'من تاريخ $date';
  }

  @override
  String rolloutLine(int percent) {
    return 'نسبة الطرح $percent%';
  }

  @override
  String adoptionLine(int count) {
    return 'عيادات على هذه النسخة: $count';
  }

  @override
  String get release => 'الإصدار';

  @override
  String get versionNameLabel => 'اسم النسخة';

  @override
  String get buildLabel => 'رقم البناء';

  @override
  String get sizeLabel => 'الحجم';

  @override
  String sizeMb(String size) {
    return '$size ميغابايت';
  }

  @override
  String get sha256Label => 'بصمة الملف (SHA-256)';

  @override
  String get apkUrlLabel => 'رابط التنزيل';

  @override
  String get notesLabel => 'ما الجديد';

  @override
  String get publishedOn => 'نُشر في';

  @override
  String get revokeReasonLabel => 'سبب السحب';

  @override
  String get rolloutLabel => 'نسبة الطرح';

  @override
  String get requirementLabel => 'نوع التحديث';

  @override
  String get mandatoryFromLabel => 'إلزامي من';

  @override
  String get adoptionLabel => 'عيادات على هذه النسخة';

  @override
  String get mandatoryAtOnce => 'فورًا من نشره';

  @override
  String get releaseGone => 'لم يعد هذا الإصدار في القائمة.';

  @override
  String get publish => 'نشر';

  @override
  String get publishQuestion => 'نشر هذا الإصدار؟';

  @override
  String get publishHint =>
      'سيُعرض على أطباء عياداتك كتحديث اختياري بحسب نسبة الطرح الحالية. لا يُجبر أحد على التحديث ما لم تجعله إلزاميًا.';

  @override
  String get publishDone => 'نُشر الإصدار.';

  @override
  String get pause => 'إيقاف مؤقت';

  @override
  String get pauseQuestion => 'إيقاف هذا الإصدار مؤقتًا؟';

  @override
  String get pauseHint =>
      'لن يُعرض الإصدار لأحد بعد الآن. من ثبّته يبقى يعمل، ويمكنك استئنافه لاحقًا.';

  @override
  String get pauseDone => 'أُوقف الإصدار مؤقتًا.';

  @override
  String get resumeQuestion => 'استئناف هذا الإصدار؟';

  @override
  String get resumeHint => 'سيعود الإصدار يُعرض على الأطباء كتحديث اختياري.';

  @override
  String get resumeDone => 'استُؤنف الإصدار.';

  @override
  String get revokeReleaseButton => 'سحب الإصدار';

  @override
  String get revokeReleaseQuestion => 'سحب هذا الإصدار؟';

  @override
  String get revokeReleaseHint =>
      'يُطلب ممن يستعمله أن ينتقل إلى إصدار أحدث منشور إن وُجد. لا يمكن التراجع عن السحب. اكتب سببه ليبقى في السجل.';

  @override
  String get revokeReleaseEffect =>
      'من يستعمل هذه النسخة سيُجبر على التحديث إلى أحدث إصدار منشور ولن يعمل التطبيق عنده قبل ذلك. إن لم يوجد إصدار أحدث منشور يبقى يعمل. لا يمكن التراجع عن السحب.';

  @override
  String get releaseRevoked => 'سُحب الإصدار.';

  @override
  String get requirementButton => 'النوع ونسبة الطرح';

  @override
  String get requirementTitle => 'نوع التحديث ونسبة الطرح';

  @override
  String get requirementAbout =>
      'الاختياري يظهر للطبيب كعرض يستطيع تأجيله. الإلزامي يمنع النسخ الأقدم من العمل حتى تُحدَّث.';

  @override
  String get mandatoryNeedsPublished =>
      'يمكن جعل الإصدار إلزاميًا بعد نشره فقط.';

  @override
  String get mandatoryWhen => 'متى يبدأ الإلزام';

  @override
  String get mandatoryAtTime => 'في وقت محدد';

  @override
  String get pickDateTime => 'اختر اليوم والوقت';

  @override
  String get rolloutField => 'نسبة الطرح (%)';

  @override
  String get rolloutHelper =>
      'نسبة التثبيتات التي يُعرض عليها الإصدار. ابدأ بنسبة صغيرة لتجربته ثم ارفعها.';

  @override
  String get rolloutInvalid => 'النسبة عدد صحيح من 0 إلى 100.';

  @override
  String get requirementSaved => 'حُفظ نوع التحديث.';

  @override
  String get mandatoryEffect =>
      'الأطباء الذين يستعملون نسخة أقدم لن يستطيعوا استعمال التطبيق حتى يحدّثوه، ويرفض الخادم طلباتهم. تأكد أن ملف التحديث سليم وأن رابطه يعمل قبل المتابعة.';

  @override
  String mandatoryScheduledEffect(String date) {
    return 'يبدأ الإلزام في $date. بعدها لن يستطيع من يستعمل نسخة أقدم أن يعمل حتى يحدّث.';
  }

  @override
  String get optionalEffect =>
      'يصبح التحديث اختياريًا من جديد: من لم يحدّث يعمل بنسخته إلى أن يختار.';

  @override
  String get resumeMandatoryEffect =>
      'هذا الإصدار إلزامي، فاستئنافه يُجبر الأطباء على التحديث ولا يعمل التطبيق عندهم قبل ذلك.';

  @override
  String impactLine(int affected, int unknown) {
    return 'يؤثر على $affected عيادة (+$unknown لم تُبلغ نسخة)';
  }

  @override
  String get impactHint =>
      'العدد حدّ أعلى، فالخادم لا يعرف أي التثبيتات تقع في نسبة الطرح.';

  @override
  String get confirmCodeHint => 'للتأكيد أدخل رمزًا جديدًا من تطبيق المصادقة.';

  @override
  String get confirmChange => 'تأكيد التغيير';

  @override
  String get checkingImpact => 'جارٍ حساب الأثر…';

  @override
  String get newRelease => 'إصدار جديد';

  @override
  String get newReleaseHint =>
      'يُسجَّل الإصدار «مجهّزًا» ولا يراه أحد حتى تنشره. ارفع ملف APK إلى الرابط الثابت أولًا ثم أدخل بياناته هنا.';

  @override
  String get buildField => 'رقم البناء (versionCode)';

  @override
  String get buildInvalid => 'رقم البناء عدد صحيح من 1.';

  @override
  String get versionNameField => 'اسم النسخة';

  @override
  String get versionNameInvalid =>
      'حتى 40 حرفًا: أحرف إنكليزية وأرقام ونقاط وشرطات، وتبدأ بحرف أو رقم.';

  @override
  String get apkUrlField => 'رابط تنزيل APK (https)';

  @override
  String get apkUrlInvalid =>
      'أدخل رابطًا يبدأ بـ https وبه اسم موقع، حتى 500 حرف.';

  @override
  String get shaField => 'بصمة الملف SHA-256';

  @override
  String get shaInvalid => '64 خانة سداسية عشرية (الأرقام 0-9 والحروف a-f).';

  @override
  String get sizeField => 'الحجم بالبايت';

  @override
  String get sizeInvalid => 'الحجم من 1 بايت إلى 2 غيغابايت.';

  @override
  String get notesField => 'ما الجديد (بالعربية)';

  @override
  String get notesInvalid => 'اكتب ما الجديد في هذا الإصدار، حتى 1000 حرف.';

  @override
  String get releaseRegistered => 'سُجّل الإصدار ولم يُنشر بعد.';

  @override
  String get policyTitle => 'الحد الأدنى والصيانة';

  @override
  String get minBuildField => 'الحد الأدنى للبناء';

  @override
  String get minBuildAbout =>
      'الحد الأدنى: كل نسخة رقم بنائها أقل منه تُجبر على التحديث ولا تعمل قبله. اتركه 0 لعدم إجبار أحد.';

  @override
  String get minBuildInvalid => 'عدد صحيح من 0.';

  @override
  String get maintenanceAbout =>
      'الصيانة: توقف التطبيق مؤقتًا عند كل الأطباء وتعرض لهم رسالتك حتى الوقت الذي تحدده، بحد أقصى سبعة أيام.';

  @override
  String get maintenanceOn => 'صيانة مؤقتة';

  @override
  String get maintenanceMessageField => 'رسالة الصيانة للأطباء';

  @override
  String get maintenanceMessageInvalid => 'اكتب رسالة للأطباء، حتى 300 حرف.';

  @override
  String get maintenanceUntilLabel => 'تنتهي الصيانة';

  @override
  String get maintenanceTimeInvalid =>
      'اختر وقت انتهاء يقع في المستقبل وخلال سبعة أيام.';

  @override
  String maintenanceRunning(String until) {
    return 'الصيانة قائمة الآن حتى $until';
  }

  @override
  String get maintenanceNone => 'لا صيانة حاليًا.';

  @override
  String get endMaintenance => 'إنهاء الصيانة الآن';

  @override
  String get policyNoChange => 'لا تغيير لحفظه.';

  @override
  String get policySaved => 'حُفظ الحد الأدنى والصيانة.';

  @override
  String get maintenanceEnded => 'انتهت الصيانة.';

  @override
  String minBuildRaiseEffect(int build) {
    return 'كل من رقم بنائه أقل من $build سيُجبر على التحديث ولن يعمل التطبيق عنده قبل ذلك.';
  }

  @override
  String get minBuildLowerEffect =>
      'يُخفَّض الحد الأدنى فتعمل النسخ الأقدم من جديد.';

  @override
  String maintenanceStartEffect(String until) {
    return 'سيتوقف التطبيق عند كل الأطباء ويعرض رسالتك حتى $until. لن يستطيع أحد العمل في هذه الفترة.';
  }

  @override
  String get maintenanceEndEffect =>
      'ستنتهي الصيانة الآن ويعود التطبيق للعمل عند الأطباء.';

  @override
  String get pickerTitle => 'اليوم والوقت';

  @override
  String get pickerHour => 'الساعة';

  @override
  String get pickerMinute => 'الدقيقة';

  @override
  String get pickerAm => 'صباحًا';

  @override
  String get pickerPm => 'مساءً';

  @override
  String get amShort => 'ص';

  @override
  String get pmShort => 'م';

  @override
  String get previousMonth => 'الشهر السابق';

  @override
  String get nextMonth => 'الشهر التالي';

  @override
  String get pickerChoose => 'اختيار';

  @override
  String get auditReleaseRegistered => 'تسجيل إصدار';

  @override
  String get auditReleasePublished => 'نشر إصدار';

  @override
  String get auditReleasePaused => 'إيقاف إصدار مؤقتًا';

  @override
  String get auditReleaseResumed => 'استئناف إصدار';

  @override
  String get auditReleaseRevoked => 'سحب إصدار';

  @override
  String get auditReleaseRequirement => 'تغيير نوع تحديث إصدار';

  @override
  String get auditPolicyChanged => 'تغيير الحد الأدنى أو الصيانة';

  @override
  String get resumeRelease => 'استئناف';

  @override
  String get reasonRequired => 'السبب (مطلوب)';

  @override
  String get reasonRequiredHint => 'اكتب سبب السحب أولًا.';

  @override
  String get makeMandatoryQuestion => 'جعل التحديث إلزاميًا؟';

  @override
  String get makeOptionalQuestion => 'جعل التحديث اختياريًا؟';

  @override
  String get newClinic => 'عيادة جديدة';

  @override
  String get newClinicAbout =>
      'لطبيب لم يسجّل بنفسه. يدخل الطبيب برقم هاتفه والرمز الذي تكتبه هنا، وتبدأ عيادته بفترة تجريبية.';

  @override
  String get clinicNameField => 'اسم العيادة';

  @override
  String get doctorNameField => 'اسم الطبيب';

  @override
  String get doctorPhoneField => 'هاتف الطبيب';

  @override
  String get doctorPhoneHint => 'يسجّل الطبيب الدخول بهذا الرقم.';

  @override
  String get phoneInvalid => 'اكتب رقم هاتف صحيحًا.';

  @override
  String get firstPin => 'رمز الدخول الأول (8 أرقام)';

  @override
  String get firstPinHint => 'أرسله للطبيب، ويغيّره بعد أول دخول.';

  @override
  String get trialDaysNew => 'أيام التجربة';

  @override
  String get newTrialDaysInvalid => 'من يوم واحد إلى 3660 يومًا.';

  @override
  String get createClinic => 'إنشاء العيادة';

  @override
  String get clinicCreated =>
      'أُنشئت العيادة. أرسل للطبيب رقم هاتفه ورمز الدخول.';

  @override
  String get whatsappDoctor => 'مراسلة الطبيب على واتساب';

  @override
  String get cannotOpenWhatsapp => 'تعذّر فتح واتساب على هذا الجهاز.';

  @override
  String get legal => 'الشروط والخصوصية';

  @override
  String get legalHint =>
      'شروط الاستخدام وسياسة الخصوصية التي يوافق عليها المستخدمون';

  @override
  String get legalTerms => 'شروط الاستخدام';

  @override
  String get legalPrivacy => 'سياسة الخصوصية';

  @override
  String legalVersionLine(int version, String date) {
    return 'النسخة $version، نُشرت في $date';
  }

  @override
  String get legalNeverPublished => 'لم تُنشر بعد';

  @override
  String get legalDraftNote =>
      'هذه مسودة غير منشورة ولا يراها أحد بعد. املأ ما بين القوسين [ ] قبل النشر، واعرض النص على محامٍ ليراجعه.';

  @override
  String get legalBody => 'نص الوثيقة';

  @override
  String legalCount(int count, int limit) {
    return '$count / $limit';
  }

  @override
  String get legalTooLong => 'النص أطول من الحد المسموح.';

  @override
  String get legalPublish => 'نشر نسخة جديدة';

  @override
  String legalPublishQuestion(String name) {
    return 'نشر نسخة جديدة من «$name»؟';
  }

  @override
  String get legalPublishEffect =>
      'سيُطلب من كل مستخدم أن يوافق على النسخة الجديدة عند دخوله القادم إلى التطبيق. النسخة المنشورة لا تُعدَّل ولا تُحذف، وأي تصحيح بعدها نسخة جديدة.';

  @override
  String legalPublished(int version) {
    return 'نُشرت النسخة $version.';
  }

  @override
  String get legalUnchanged => 'لم يتغيّر النص.';

  @override
  String get legalLeaveQuestion => 'الخروج دون نشر؟';

  @override
  String get legalLeaveHint => 'في النص تعديلات لم تُنشر، وستضيع إن خرجت الآن.';

  @override
  String get legalLeave => 'خروج';

  @override
  String get auditLegalPublished => 'نشر نسخة من الشروط أو الخصوصية';

  @override
  String get administrators => 'المديرون';

  @override
  String get administratorsHint => 'إضافة مدير وتعطيله';

  @override
  String get adminsAbout =>
      'لكل مدير الصلاحيات نفسها. يُعطَّل المدير ولا يُحذف، فيبقى اسمه في السجل.';

  @override
  String get addAdmin => 'إضافة مدير';

  @override
  String get addAdminAction => 'إضافة';

  @override
  String get adminActive => 'فعّال';

  @override
  String get adminDisabled => 'معطّل';

  @override
  String get adminEnrolled => 'أكمل إعداد المصادقة';

  @override
  String get adminNotEnrolled => 'لم يكمل إعداد المصادقة';

  @override
  String get thisIsYou => 'أنت';

  @override
  String trustedPhonesCount(int count) {
    return 'الهواتف الموثوقة: $count';
  }

  @override
  String addedOnLine(String date) {
    return 'أُضيف في $date';
  }

  @override
  String get disableAdmin => 'تعطيل';

  @override
  String get enableAdmin => 'إعادة التفعيل';

  @override
  String disableAdminQuestion(String name) {
    return 'تعطيل $name؟';
  }

  @override
  String disableAdminEffect(String name) {
    return 'لن يستطيع $name الدخول، وتنتهي كل جلساته ويُلغى ما وثق به من هواتف. لا يُحذف حسابه ويبقى اسمه في السجل، ويمكنك إعادة تفعيله لاحقًا.';
  }

  @override
  String enableAdminQuestion(String name) {
    return 'إعادة تفعيل $name؟';
  }

  @override
  String enableAdminEffect(String name) {
    return 'سيستطيع $name الدخول من جديد بكلمة المرور والرمز. هواتفه الموثوقة السابقة تبقى ملغاة، وعليه تفعيل البصمة من جديد.';
  }

  @override
  String get adminDisabledDone => 'عُطّل المدير.';

  @override
  String get adminEnabledDone => 'أُعيد تفعيل المدير.';

  @override
  String get newAdminAbout =>
      'اكتب اسم مستخدم للمدير الجديد. يولّد الخادم كلمة مرور مؤقتة تظهر لك مرة واحدة، ويغيّرها المدير الجديد عند أول دخول ثم يربط تطبيق المصادقة.';

  @override
  String get adminUsernameHelper =>
      'من 3 إلى 40 خانة: أحرف إنكليزية صغيرة وأرقام ونقاط وشرطات.';

  @override
  String get adminNameInvalid =>
      'اسم المستخدم من 3 إلى 40 خانة: أحرف إنكليزية صغيرة وأرقام ونقاط وشرطات.';

  @override
  String get adminNameTaken => 'اسم المستخدم هذا مستعمل. اختر اسمًا آخر.';

  @override
  String addAdminEffect(String name) {
    return 'سيُضاف المدير $name بالصلاحيات نفسها التي لديك، وتظهر لك كلمة مرور مؤقتة مرة واحدة فقط.';
  }

  @override
  String get tempPasswordTitle => 'كلمة المرور المؤقتة';

  @override
  String tempPasswordHint(String name) {
    return 'تمّت إضافة $name. سلّم له هذه الكلمة مباشرة وبسرّية. يغيّرها عند أول دخول، ثم يربط تطبيق المصادقة ويحفظ رموز الاسترجاع.';
  }

  @override
  String get tempPasswordWarning =>
      'تظهر هذه الكلمة الآن مرة واحدة فقط ولا يمكن عرضها لاحقًا. لا تتركها في رسالة عامة أو لقطة شاشة.';

  @override
  String get tempPasswordHanded => 'سلّمتها، تم';

  @override
  String get trustedDevices => 'الأجهزة الموثوقة';

  @override
  String get trustedDevicesHint => 'الهواتف التي تدخل بالبصمة';

  @override
  String get trustedDevicesAbout =>
      'الهاتف الموثوق يدخل بالبصمة وحدها دون كلمة مرور ولا رمز، وتؤكد به الإجراءات الحساسة. تنتهي الثقة بالهاتف إن لم يُستعمل 90 يومًا، وعند تغيير كلمة المرور أو تجديد رموز الاسترجاع أو تعطيل المدير. الحد الأقصى خمسة هواتف. ألغِ الثقة بأي هاتف ضاع فورًا.';

  @override
  String get noTrustedDevices => 'لا هواتف موثوقة بعد.';

  @override
  String get thisPhoneTag => 'هذا الهاتف';

  @override
  String deviceLastUsed(String date) {
    return 'آخر استعمال: $date';
  }

  @override
  String get deviceNeverUsed => 'لم يُستعمل بعد';

  @override
  String get deviceIdle =>
      'انتهت الثقة: لم يُستعمل منذ 90 يومًا. ألغِ الثقة به لإزالته من القائمة.';

  @override
  String get revokeDevice => 'إلغاء الثقة';

  @override
  String get revokeDeviceQuestion => 'إلغاء الثقة بهذا الهاتف؟';

  @override
  String revokeDeviceHint(String label) {
    return 'لن يستطيع $label الدخول بالبصمة بعد الآن. يمكن تفعيلها عليه من جديد لاحقًا.';
  }

  @override
  String get deviceRevoked => 'أُلغيت الثقة بالهاتف.';

  @override
  String get fingerprintSwitch => 'الدخول بالبصمة على هذا الهاتف';

  @override
  String get fingerprintSwitchHint =>
      'يدخل هذا الهاتف ويؤكد الإجراءات الحساسة بالبصمة.';

  @override
  String get fingerprintUnavailable =>
      'هذا الهاتف لا يوفّر البصمة لهذا التطبيق، فالدخول بكلمة المرور والرمز.';

  @override
  String phoneTakenByOther(String name) {
    return 'هذا الهاتف موثوق لمدير آخر ($name) ولا يحمل أكثر من حساب.';
  }

  @override
  String get accountEndsTrustedPhones =>
      'تغيير كلمة المرور أو تجديد الرموز يُلغي الثقة بكل الهواتف الموثوقة.';

  @override
  String get offerTitle => 'تفعيل البصمة على هذا الهاتف؟';

  @override
  String get offerBody =>
      'تدخل بعدها بالبصمة وحدها دون كلمة مرور ولا رمز، وتؤكد بها الإجراءات الحساسة. يُنشأ مفتاح داخل الهاتف لا يخرج منه، ويتوقف إن أضفت بصمة جديدة إلى الهاتف. يمكنك إلغاؤها في أي وقت من «الأجهزة الموثوقة».';

  @override
  String get offerEnable => 'تفعيل';

  @override
  String get offerLater => 'ليس الآن';

  @override
  String get phoneNameField => 'اسم الهاتف';

  @override
  String get phoneNameHelper => 'اسم تتعرف عليه في قائمة الهواتف.';

  @override
  String get defaultPhoneName => 'هذا الهاتف';

  @override
  String get fingerprintEnabled => 'تم تفعيل البصمة على هذا الهاتف.';

  @override
  String get enableFingerprintTitle => 'تفعيل البصمة';

  @override
  String get enableFingerprintEffect =>
      'تفعيل البصمة على هذا الهاتف يحتاج إلى تأكيد الهوية من جديد.';

  @override
  String get signInWithFingerprint => 'الدخول بالبصمة';

  @override
  String get orPassword => 'أو بكلمة المرور';

  @override
  String get fingerprintRemoved =>
      'أُزيلت الثقة بهذا الهاتف. بعد الدخول بكلمة المرور والرمز يمكنك تفعيل البصمة من جديد.';

  @override
  String get proveWithFingerprint => 'التأكيد بالبصمة';

  @override
  String get orTypeCode => 'أو أدخل رمزًا من تطبيق المصادقة.';

  @override
  String get newPasswordTitle => 'كلمة مرور جديدة';

  @override
  String get newPasswordHint =>
      'دخلت بكلمة مرور مؤقتة. اختر كلمة مرور خاصة بك لا يعرفها غيرك، ثم تُعدّ تطبيق المصادقة.';

  @override
  String get passwordSameAsTemporary => 'اختر كلمة مختلفة عن المؤقتة.';

  @override
  String get savePasswordNext => 'حفظ ومتابعة';

  @override
  String get auditAdminDisabled => 'تعطيل مدير';

  @override
  String get auditAdminEnabled => 'إعادة تفعيل مدير';

  @override
  String get auditDeviceEnrolled => 'تفعيل البصمة على هاتف';

  @override
  String get auditDeviceRevoked => 'إلغاء الثقة بهاتف';

  @override
  String get auditDeviceLogin => 'دخول بالبصمة';

  @override
  String get auditDeviceStepUp => 'تأكيد بالبصمة';

  @override
  String get demoFingerprintTitle => 'البصمة (محاكاة)';

  @override
  String get demoFingerprintBody =>
      'في الهاتف الحقيقي يظهر هنا نظام البصمة. هذه نسخة للمراجعة: اضغط «بصمتي مطابقة» لمحاكاة بصمة صحيحة.';

  @override
  String get demoFingerprintMatch => 'بصمتي مطابقة';

  @override
  String get updateTitle => 'يتوفر تحديث';

  @override
  String get updateAbout =>
      'صدرت نسخة أحدث من تطبيق الإدارة. حدّث الآن من هنا، وسيطلب منك أندرويد تأكيد التثبيت.';

  @override
  String get updateAllow =>
      'اسمح لتطبيق الإدارة بتثبيت التطبيقات من الإعدادات التي فُتحت، ثم ارجع واضغط «تحديث».';

  @override
  String get updateFailed =>
      'تعذّر تنزيل التحديث. تحقق من الاتصال وحاول مجددًا.';

  @override
  String get updateLater => 'لاحقًا';

  @override
  String get updateNow => 'تحديث';
}
