import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'strings_ar.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of Strings
/// returned by `Strings.of(context)`.
///
/// Applications need to include `Strings.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/strings.dart';
///
/// return MaterialApp(
///   localizationsDelegates: Strings.localizationsDelegates,
///   supportedLocales: Strings.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the Strings.supportedLocales
/// property.
abstract class Strings {
  Strings(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static Strings of(BuildContext context) {
    return Localizations.of<Strings>(context, Strings)!;
  }

  static const LocalizationsDelegate<Strings> delegate = _StringsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('ar')];

  /// No description provided for @appName.
  ///
  /// In ar, this message translates to:
  /// **'مينا'**
  String get appName;

  /// No description provided for @demoClinic.
  ///
  /// In ar, this message translates to:
  /// **'عيادة الأسنان التجريبية'**
  String get demoClinic;

  /// No description provided for @tabHome.
  ///
  /// In ar, this message translates to:
  /// **'الرئيسية'**
  String get tabHome;

  /// No description provided for @tabAppointments.
  ///
  /// In ar, this message translates to:
  /// **'المواعيد'**
  String get tabAppointments;

  /// No description provided for @tabPatients.
  ///
  /// In ar, this message translates to:
  /// **'المرضى'**
  String get tabPatients;

  /// No description provided for @tabMore.
  ///
  /// In ar, this message translates to:
  /// **'المزيد'**
  String get tabMore;

  /// No description provided for @newAppointment.
  ///
  /// In ar, this message translates to:
  /// **'موعد جديد'**
  String get newAppointment;

  /// No description provided for @newPatient.
  ///
  /// In ar, this message translates to:
  /// **'مريض جديد'**
  String get newPatient;

  /// No description provided for @payment.
  ///
  /// In ar, this message translates to:
  /// **'دفعة'**
  String get payment;

  /// No description provided for @visit.
  ///
  /// In ar, this message translates to:
  /// **'مراجعة'**
  String get visit;

  /// No description provided for @quickAddMenu.
  ///
  /// In ar, this message translates to:
  /// **'إضافة سريعة'**
  String get quickAddMenu;

  /// No description provided for @quickAddHint.
  ///
  /// In ar, this message translates to:
  /// **'اضغط مطولًا لخيارات أخرى'**
  String get quickAddHint;

  /// No description provided for @goodMorning.
  ///
  /// In ar, this message translates to:
  /// **'صباح الخير'**
  String get goodMorning;

  /// No description provided for @goodEvening.
  ///
  /// In ar, this message translates to:
  /// **'مساء الخير'**
  String get goodEvening;

  /// No description provided for @searchPatient.
  ///
  /// In ar, this message translates to:
  /// **'بحث عن مريض'**
  String get searchPatient;

  /// No description provided for @back.
  ///
  /// In ar, this message translates to:
  /// **'رجوع'**
  String get back;

  /// No description provided for @retry.
  ///
  /// In ar, this message translates to:
  /// **'إعادة المحاولة'**
  String get retry;

  /// No description provided for @cancel.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In ar, this message translates to:
  /// **'حفظ'**
  String get save;

  /// No description provided for @todayAppointments.
  ///
  /// In ar, this message translates to:
  /// **'مواعيد اليوم'**
  String get todayAppointments;

  /// No description provided for @waiting.
  ///
  /// In ar, this message translates to:
  /// **'بالانتظار'**
  String get waiting;

  /// No description provided for @arrivedCount.
  ///
  /// In ar, this message translates to:
  /// **'وصلوا'**
  String get arrivedCount;

  /// No description provided for @collectedToday.
  ///
  /// In ar, this message translates to:
  /// **'مقبوض اليوم'**
  String get collectedToday;

  /// No description provided for @thousand.
  ///
  /// In ar, this message translates to:
  /// **'{amount} ألف'**
  String thousand(String amount);

  /// No description provided for @million.
  ///
  /// In ar, this message translates to:
  /// **'{amount} مليون'**
  String million(String amount);

  /// No description provided for @nextPatient.
  ///
  /// In ar, this message translates to:
  /// **'المريض التالي'**
  String get nextPatient;

  /// No description provided for @patientArrived.
  ///
  /// In ar, this message translates to:
  /// **'وصل المريض'**
  String get patientArrived;

  /// No description provided for @callPatient.
  ///
  /// In ar, this message translates to:
  /// **'اتصال بالمريض'**
  String get callPatient;

  /// No description provided for @showAll.
  ///
  /// In ar, this message translates to:
  /// **'عرض الكل'**
  String get showAll;

  /// No description provided for @noAppointmentsToday.
  ///
  /// In ar, this message translates to:
  /// **'لا مواعيد اليوم'**
  String get noAppointmentsToday;

  /// No description provided for @noAppointmentsTodayHint.
  ///
  /// In ar, this message translates to:
  /// **'أضف موعدًا وسيظهر هنا.'**
  String get noAppointmentsTodayHint;

  /// No description provided for @allSeenToday.
  ///
  /// In ar, this message translates to:
  /// **'لا أحد بالانتظار الآن'**
  String get allSeenToday;

  /// No description provided for @allSeenTodayHint.
  ///
  /// In ar, this message translates to:
  /// **'كل مواعيد اليوم لها حالة.'**
  String get allSeenTodayHint;

  /// No description provided for @loadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل المواعيد.'**
  String get loadFailed;

  /// No description provided for @cannotOpenApp.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فتح التطبيق على هذا الجهاز.'**
  String get cannotOpenApp;

  /// No description provided for @myAccount.
  ///
  /// In ar, this message translates to:
  /// **'حسابي'**
  String get myAccount;

  /// No description provided for @clinicDoctor.
  ///
  /// In ar, this message translates to:
  /// **'طبيب العيادة'**
  String get clinicDoctor;

  /// No description provided for @staffMember.
  ///
  /// In ar, this message translates to:
  /// **'موظف'**
  String get staffMember;

  /// No description provided for @appColor.
  ///
  /// In ar, this message translates to:
  /// **'لون التطبيق'**
  String get appColor;

  /// No description provided for @colorWheelHint.
  ///
  /// In ar, this message translates to:
  /// **'اسحب على العجلة لاختيار أي لون. يضبط التطبيق الدرجات ليبقى النص واضحًا.'**
  String get colorWheelHint;

  /// No description provided for @colorWheel.
  ///
  /// In ar, this message translates to:
  /// **'عجلة الألوان'**
  String get colorWheel;

  /// No description provided for @colorBlue.
  ///
  /// In ar, this message translates to:
  /// **'أزرق ملكي'**
  String get colorBlue;

  /// No description provided for @colorViolet.
  ///
  /// In ar, this message translates to:
  /// **'بنفسجي'**
  String get colorViolet;

  /// No description provided for @colorPink.
  ///
  /// In ar, this message translates to:
  /// **'وردي'**
  String get colorPink;

  /// No description provided for @colorRed.
  ///
  /// In ar, this message translates to:
  /// **'أحمر'**
  String get colorRed;

  /// No description provided for @colorOrange.
  ///
  /// In ar, this message translates to:
  /// **'برتقالي'**
  String get colorOrange;

  /// No description provided for @colorGreen.
  ///
  /// In ar, this message translates to:
  /// **'أخضر'**
  String get colorGreen;

  /// No description provided for @colorTeal.
  ///
  /// In ar, this message translates to:
  /// **'فيروزي'**
  String get colorTeal;

  /// No description provided for @colorSky.
  ///
  /// In ar, this message translates to:
  /// **'سماوي'**
  String get colorSky;

  /// No description provided for @appearance.
  ///
  /// In ar, this message translates to:
  /// **'المظهر'**
  String get appearance;

  /// No description provided for @appearanceTitle.
  ///
  /// In ar, this message translates to:
  /// **'المظهر والألوان'**
  String get appearanceTitle;

  /// No description provided for @appearanceHint.
  ///
  /// In ar, this message translates to:
  /// **'فاتح أو داكن، ولون التطبيق'**
  String get appearanceHint;

  /// No description provided for @gradientColors.
  ///
  /// In ar, this message translates to:
  /// **'ألوان متدرّجة'**
  String get gradientColors;

  /// No description provided for @solidColors.
  ///
  /// In ar, this message translates to:
  /// **'ألوان سادة'**
  String get solidColors;

  /// No description provided for @colorEmerald.
  ///
  /// In ar, this message translates to:
  /// **'زمردي'**
  String get colorEmerald;

  /// No description provided for @colorTurquoise.
  ///
  /// In ar, this message translates to:
  /// **'تركوازي'**
  String get colorTurquoise;

  /// No description provided for @colorSapphire.
  ///
  /// In ar, this message translates to:
  /// **'ياقوتي أزرق'**
  String get colorSapphire;

  /// No description provided for @colorIndigo.
  ///
  /// In ar, this message translates to:
  /// **'نيلي'**
  String get colorIndigo;

  /// No description provided for @colorPurple.
  ///
  /// In ar, this message translates to:
  /// **'أرجواني'**
  String get colorPurple;

  /// No description provided for @colorRuby.
  ///
  /// In ar, this message translates to:
  /// **'ياقوتي'**
  String get colorRuby;

  /// No description provided for @colorCrimson.
  ///
  /// In ar, this message translates to:
  /// **'قرمزي'**
  String get colorCrimson;

  /// No description provided for @colorAmber.
  ///
  /// In ar, this message translates to:
  /// **'كهرماني'**
  String get colorAmber;

  /// No description provided for @myDetails.
  ///
  /// In ar, this message translates to:
  /// **'بياناتي'**
  String get myDetails;

  /// No description provided for @myName.
  ///
  /// In ar, this message translates to:
  /// **'الاسم'**
  String get myName;

  /// No description provided for @clinicNameLabel.
  ///
  /// In ar, this message translates to:
  /// **'اسم العيادة'**
  String get clinicNameLabel;

  /// No description provided for @signInPhone.
  ///
  /// In ar, this message translates to:
  /// **'رقم الدخول'**
  String get signInPhone;

  /// No description provided for @signInPhoneHint.
  ///
  /// In ar, this message translates to:
  /// **'لا يتغيّر من هنا'**
  String get signInPhoneHint;

  /// No description provided for @roleLabel.
  ///
  /// In ar, this message translates to:
  /// **'الصفة'**
  String get roleLabel;

  /// No description provided for @editDetails.
  ///
  /// In ar, this message translates to:
  /// **'تعديل'**
  String get editDetails;

  /// No description provided for @editMyDetails.
  ///
  /// In ar, this message translates to:
  /// **'تعديل بياناتي'**
  String get editMyDetails;

  /// No description provided for @detailsSaved.
  ///
  /// In ar, this message translates to:
  /// **'حُفظت البيانات.'**
  String get detailsSaved;

  /// No description provided for @nameRequired.
  ///
  /// In ar, this message translates to:
  /// **'أدخل الاسم.'**
  String get nameRequired;

  /// No description provided for @securityTitle.
  ///
  /// In ar, this message translates to:
  /// **'الأمان'**
  String get securityTitle;

  /// No description provided for @themeAuto.
  ///
  /// In ar, this message translates to:
  /// **'تلقائي'**
  String get themeAuto;

  /// No description provided for @themeLight.
  ///
  /// In ar, this message translates to:
  /// **'فاتح'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In ar, this message translates to:
  /// **'داكن'**
  String get themeDark;

  /// No description provided for @language.
  ///
  /// In ar, this message translates to:
  /// **'اللغة'**
  String get language;

  /// No description provided for @languageName.
  ///
  /// In ar, this message translates to:
  /// **'العربية'**
  String get languageName;

  /// No description provided for @changePin.
  ///
  /// In ar, this message translates to:
  /// **'تغيير رمز الدخول'**
  String get changePin;

  /// No description provided for @currentPin.
  ///
  /// In ar, this message translates to:
  /// **'الرمز الحالي'**
  String get currentPin;

  /// No description provided for @newPin.
  ///
  /// In ar, this message translates to:
  /// **'الرمز الجديد'**
  String get newPin;

  /// No description provided for @pinHint.
  ///
  /// In ar, this message translates to:
  /// **'8 أرقام'**
  String get pinHint;

  /// No description provided for @showPin.
  ///
  /// In ar, this message translates to:
  /// **'إظهار الرمز'**
  String get showPin;

  /// No description provided for @hidePin.
  ///
  /// In ar, this message translates to:
  /// **'إخفاء الرمز'**
  String get hidePin;

  /// No description provided for @pinChanged.
  ///
  /// In ar, this message translates to:
  /// **'تغيّر رمز الدخول. ستحتاج الأجهزة الأخرى إلى الدخول من جديد.'**
  String get pinChanged;

  /// No description provided for @signOut.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الخروج'**
  String get signOut;

  /// No description provided for @signOutQuestion.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الخروج؟'**
  String get signOutQuestion;

  /// No description provided for @signOutHint.
  ///
  /// In ar, this message translates to:
  /// **'ستحتاج إلى رقم هاتفك ورمز الدخول للدخول مرة أخرى.'**
  String get signOutHint;

  /// No description provided for @leave.
  ///
  /// In ar, this message translates to:
  /// **'خروج'**
  String get leave;

  /// No description provided for @changePhoto.
  ///
  /// In ar, this message translates to:
  /// **'تغيير الصورة'**
  String get changePhoto;

  /// No description provided for @takePhoto.
  ///
  /// In ar, this message translates to:
  /// **'التقاط صورة'**
  String get takePhoto;

  /// No description provided for @choosePhoto.
  ///
  /// In ar, this message translates to:
  /// **'اختيار من المعرض'**
  String get choosePhoto;

  /// No description provided for @removePhoto.
  ///
  /// In ar, this message translates to:
  /// **'حذف الصورة'**
  String get removePhoto;

  /// No description provided for @photoSaved.
  ///
  /// In ar, this message translates to:
  /// **'حُفظت الصورة'**
  String get photoSaved;

  /// No description provided for @photoRemoved.
  ///
  /// In ar, this message translates to:
  /// **'حُذفت الصورة'**
  String get photoRemoved;

  /// No description provided for @photoFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فتح الصورة. حاول بصورة أخرى.'**
  String get photoFailed;

  /// No description provided for @close.
  ///
  /// In ar, this message translates to:
  /// **'إغلاق'**
  String get close;

  /// No description provided for @today.
  ///
  /// In ar, this message translates to:
  /// **'اليوم'**
  String get today;

  /// No description provided for @tomorrow.
  ///
  /// In ar, this message translates to:
  /// **'غدًا'**
  String get tomorrow;

  /// No description provided for @otherDate.
  ///
  /// In ar, this message translates to:
  /// **'تاريخ آخر'**
  String get otherDate;

  /// No description provided for @previousMonth.
  ///
  /// In ar, this message translates to:
  /// **'الشهر السابق'**
  String get previousMonth;

  /// No description provided for @nextMonth.
  ///
  /// In ar, this message translates to:
  /// **'الشهر التالي'**
  String get nextMonth;

  /// No description provided for @weekdayShort.
  ///
  /// In ar, this message translates to:
  /// **'{day, select, d1{اثنين} d2{ثلاثاء} d3{أربعاء} d4{خميس} d5{جمعة} d6{سبت} other{أحد}}'**
  String weekdayShort(String day);

  /// No description provided for @hour.
  ///
  /// In ar, this message translates to:
  /// **'الساعة'**
  String get hour;

  /// No description provided for @minute.
  ///
  /// In ar, this message translates to:
  /// **'الدقيقة'**
  String get minute;

  /// No description provided for @dayPart.
  ///
  /// In ar, this message translates to:
  /// **'صباحًا أو مساءً'**
  String get dayPart;

  /// No description provided for @morning.
  ///
  /// In ar, this message translates to:
  /// **'صباحًا'**
  String get morning;

  /// No description provided for @evening.
  ///
  /// In ar, this message translates to:
  /// **'مساءً'**
  String get evening;

  /// No description provided for @dayPartAuto.
  ///
  /// In ar, this message translates to:
  /// **'صباحًا أو مساءً: تلقائي حسب الدوام (6 صباحًا إلى 5 مساءً).'**
  String get dayPartAuto;

  /// No description provided for @dayPartByHand.
  ///
  /// In ar, this message translates to:
  /// **'صباحًا أو مساءً: ثابت كما هو، ولا يتبدّل مع الساعة.'**
  String get dayPartByHand;

  /// No description provided for @hideList.
  ///
  /// In ar, this message translates to:
  /// **'إخفاء القائمة'**
  String get hideList;

  /// No description provided for @patient.
  ///
  /// In ar, this message translates to:
  /// **'المريض'**
  String get patient;

  /// No description provided for @patientPlaceholder.
  ///
  /// In ar, this message translates to:
  /// **'اسم المريض أو رقم هاتفه'**
  String get patientPlaceholder;

  /// No description provided for @similarPatients.
  ///
  /// In ar, this message translates to:
  /// **'مرضى مشابهون'**
  String get similarPatients;

  /// No description provided for @patientSearchFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر البحث في المرضى. يمكنك متابعة الكتابة.'**
  String get patientSearchFailed;

  /// No description provided for @knownPatient.
  ///
  /// In ar, this message translates to:
  /// **'مريض سابق · {phone}'**
  String knownPatient(String phone);

  /// No description provided for @noPhone.
  ///
  /// In ar, this message translates to:
  /// **'بلا رقم هاتف'**
  String get noPhone;

  /// No description provided for @newPatientHint.
  ///
  /// In ar, this message translates to:
  /// **'مريض جديد: سيُحفظ بهذا الاسم'**
  String get newPatientHint;

  /// No description provided for @sameNameExists.
  ///
  /// In ar, this message translates to:
  /// **'يوجد مريض بهذا الاسم. اختره من القائمة إن كان هو نفسه.'**
  String get sameNameExists;

  /// No description provided for @newPatientPhone.
  ///
  /// In ar, this message translates to:
  /// **'رقم المريض'**
  String get newPatientPhone;

  /// No description provided for @optionalHint.
  ///
  /// In ar, this message translates to:
  /// **'اختياري'**
  String get optionalHint;

  /// No description provided for @day.
  ///
  /// In ar, this message translates to:
  /// **'اليوم'**
  String get day;

  /// No description provided for @arrivalTime.
  ///
  /// In ar, this message translates to:
  /// **'وقت الوصول'**
  String get arrivalTime;

  /// No description provided for @visitReason.
  ///
  /// In ar, this message translates to:
  /// **'سبب المراجعة (اختياري)'**
  String get visitReason;

  /// No description provided for @visitReasonPlaceholder.
  ///
  /// In ar, this message translates to:
  /// **'اكتب أو اختر من القائمة'**
  String get visitReasonPlaceholder;

  /// No description provided for @visitReasons.
  ///
  /// In ar, this message translates to:
  /// **'أسباب المراجعة'**
  String get visitReasons;

  /// No description provided for @newReasonHint.
  ///
  /// In ar, this message translates to:
  /// **'سبب جديد: يُحفظ كما كتبته ويظهر في القائمة لاحقًا'**
  String get newReasonHint;

  /// No description provided for @appointmentNote.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة للموعد (اختياري)'**
  String get appointmentNote;

  /// No description provided for @bookAppointment.
  ///
  /// In ar, this message translates to:
  /// **'حجز الموعد'**
  String get bookAppointment;

  /// No description provided for @saving.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ الحفظ'**
  String get saving;

  /// No description provided for @retrySameBooking.
  ///
  /// In ar, this message translates to:
  /// **'إعادة محاولة الحجز نفسه'**
  String get retrySameBooking;

  /// No description provided for @enterPatientName.
  ///
  /// In ar, this message translates to:
  /// **'اكتب اسم المريض أولًا.'**
  String get enterPatientName;

  /// No description provided for @enterNameNotPhone.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد مريض بهذا الرقم. اكتب اسم المريض الجديد هنا ورقمه في حقل الهاتف.'**
  String get enterNameNotPhone;

  /// No description provided for @bookingFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ الموعد. حاول مرة أخرى.'**
  String get bookingFailed;

  /// No description provided for @suggestedPatientFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل المريض المقترح.'**
  String get suggestedPatientFailed;

  /// No description provided for @appointmentBooked.
  ///
  /// In ar, this message translates to:
  /// **'تم حجز الموعد'**
  String get appointmentBooked;

  /// No description provided for @appTagline.
  ///
  /// In ar, this message translates to:
  /// **'إدارة عيادة الأسنان بسهولة'**
  String get appTagline;

  /// No description provided for @connecting.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ الاتصال'**
  String get connecting;

  /// No description provided for @connectionFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر الاتصال'**
  String get connectionFailed;

  /// No description provided for @sessionExpired.
  ///
  /// In ar, this message translates to:
  /// **'انتهت الجلسة. سجّل الدخول من جديد.'**
  String get sessionExpired;

  /// No description provided for @signIn.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الدخول'**
  String get signIn;

  /// No description provided for @enter.
  ///
  /// In ar, this message translates to:
  /// **'دخول'**
  String get enter;

  /// No description provided for @dialCode.
  ///
  /// In ar, this message translates to:
  /// **'الرمز'**
  String get dialCode;

  /// No description provided for @phoneNumber.
  ///
  /// In ar, this message translates to:
  /// **'رقم الهاتف'**
  String get phoneNumber;

  /// No description provided for @phoneNumberInvalid.
  ///
  /// In ar, this message translates to:
  /// **'رقم جوال غير صحيح'**
  String get phoneNumberInvalid;

  /// No description provided for @emailAddress.
  ///
  /// In ar, this message translates to:
  /// **'البريد الإلكتروني'**
  String get emailAddress;

  /// No description provided for @useEmail.
  ///
  /// In ar, this message translates to:
  /// **'التسجيل بالبريد الإلكتروني'**
  String get useEmail;

  /// No description provided for @usePhone.
  ///
  /// In ar, this message translates to:
  /// **'التسجيل برقم الهاتف'**
  String get usePhone;

  /// No description provided for @pinConfirm.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد رمز الدخول'**
  String get pinConfirm;

  /// No description provided for @pinMismatch.
  ///
  /// In ar, this message translates to:
  /// **'الرمزان غير متطابقين'**
  String get pinMismatch;

  /// No description provided for @legalTitle.
  ///
  /// In ar, this message translates to:
  /// **'الشروط والخصوصية'**
  String get legalTitle;

  /// No description provided for @legalTerms.
  ///
  /// In ar, this message translates to:
  /// **'شروط الاستخدام'**
  String get legalTerms;

  /// No description provided for @legalPrivacy.
  ///
  /// In ar, this message translates to:
  /// **'سياسة الخصوصية'**
  String get legalPrivacy;

  /// No description provided for @legalVersion.
  ///
  /// In ar, this message translates to:
  /// **'النسخة'**
  String get legalVersion;

  /// No description provided for @legalNone.
  ///
  /// In ar, this message translates to:
  /// **'لم تُنشر الشروط وسياسة الخصوصية بعد.'**
  String get legalNone;

  /// No description provided for @legalAgreePrefix.
  ///
  /// In ar, this message translates to:
  /// **'أوافق على'**
  String get legalAgreePrefix;

  /// No description provided for @legalAnd.
  ///
  /// In ar, this message translates to:
  /// **'و'**
  String get legalAnd;

  /// No description provided for @legalMustAgree.
  ///
  /// In ar, this message translates to:
  /// **'وافق على الشروط وسياسة الخصوصية للمتابعة.'**
  String get legalMustAgree;

  /// No description provided for @legalGateHint.
  ///
  /// In ar, this message translates to:
  /// **'لمتابعة استخدام التطبيق، اقرأ ما يلي ووافق عليه.'**
  String get legalGateHint;

  /// No description provided for @legalGateAgree.
  ///
  /// In ar, this message translates to:
  /// **'قرأتُ ما سبق وأوافق عليه'**
  String get legalGateAgree;

  /// No description provided for @legalAccept.
  ///
  /// In ar, this message translates to:
  /// **'موافقة ومتابعة'**
  String get legalAccept;

  /// No description provided for @suggestPin.
  ///
  /// In ar, this message translates to:
  /// **'اقترح رمزًا'**
  String get suggestPin;

  /// No description provided for @suggestedPin.
  ///
  /// In ar, this message translates to:
  /// **'رمز دخول مقترح'**
  String get suggestedPin;

  /// No description provided for @copyPin.
  ///
  /// In ar, this message translates to:
  /// **'نسخ'**
  String get copyPin;

  /// No description provided for @pinCopied.
  ///
  /// In ar, this message translates to:
  /// **'نُسخ'**
  String get pinCopied;

  /// No description provided for @anotherPin.
  ///
  /// In ar, this message translates to:
  /// **'رمز آخر'**
  String get anotherPin;

  /// No description provided for @usePin.
  ///
  /// In ar, this message translates to:
  /// **'اعتماد الرمز'**
  String get usePin;

  /// No description provided for @pinCopyHint.
  ///
  /// In ar, this message translates to:
  /// **'انسخ الرمز أو دوّنه قبل اعتماده، فستحتاجه في كل دخول.'**
  String get pinCopyHint;

  /// No description provided for @chooseCountry.
  ///
  /// In ar, this message translates to:
  /// **'رمز الدولة'**
  String get chooseCountry;

  /// No description provided for @searchCountry.
  ///
  /// In ar, this message translates to:
  /// **'ابحث باسم الدولة أو رمزها'**
  String get searchCountry;

  /// No description provided for @noCountryFound.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد دولة بهذا الاسم أو الرمز'**
  String get noCountryFound;

  /// No description provided for @phoneOrEmail.
  ///
  /// In ar, this message translates to:
  /// **'رقم الهاتف أو البريد'**
  String get phoneOrEmail;

  /// No description provided for @phoneOrEmailInvalid.
  ///
  /// In ar, this message translates to:
  /// **'أدخل رقم موبايل سوري أو بريدًا إلكترونيًا.'**
  String get phoneOrEmailInvalid;

  /// No description provided for @pin.
  ///
  /// In ar, this message translates to:
  /// **'رمز الدخول'**
  String get pin;

  /// No description provided for @pinRequired.
  ///
  /// In ar, this message translates to:
  /// **'أدخل رمز الدخول.'**
  String get pinRequired;

  /// No description provided for @pinRules.
  ///
  /// In ar, this message translates to:
  /// **'ثمانية أرقام، غير متكررة ولا متتابعة.'**
  String get pinRules;

  /// No description provided for @forgotPin.
  ///
  /// In ar, this message translates to:
  /// **'نسيت رمز الدخول؟'**
  String get forgotPin;

  /// No description provided for @forgotPinHelp.
  ///
  /// In ar, this message translates to:
  /// **'إن كنت موظفًا في عيادة، فاطلب من طبيبها رمزًا جديدًا. يضعه لك من شاشة الموظفين.\n\nوإن كنت طبيب العيادة، فلا يمكن استرجاع الرمز من التطبيق بعد. تواصل مع من جهّز لك التطبيق.'**
  String get forgotPinHelp;

  /// No description provided for @understood.
  ///
  /// In ar, this message translates to:
  /// **'حسنًا'**
  String get understood;

  /// No description provided for @createAccount.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء حساب'**
  String get createAccount;

  /// No description provided for @createDoctorAccount.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء حساب طبيب'**
  String get createDoctorAccount;

  /// No description provided for @createTheAccount.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء الحساب'**
  String get createTheAccount;

  /// No description provided for @haveAccount.
  ///
  /// In ar, this message translates to:
  /// **'لدي حساب'**
  String get haveAccount;

  /// No description provided for @accountCreated.
  ///
  /// In ar, this message translates to:
  /// **'تم إنشاء الحساب. اكتب رمزك للدخول.'**
  String get accountCreated;

  /// No description provided for @yourName.
  ///
  /// In ar, this message translates to:
  /// **'اسمك'**
  String get yourName;

  /// No description provided for @yourNameRequired.
  ///
  /// In ar, this message translates to:
  /// **'أدخل اسمك.'**
  String get yourNameRequired;

  /// No description provided for @clinicName.
  ///
  /// In ar, this message translates to:
  /// **'اسم العيادة'**
  String get clinicName;

  /// No description provided for @clinicNameRequired.
  ///
  /// In ar, this message translates to:
  /// **'أدخل اسم العيادة.'**
  String get clinicNameRequired;

  /// No description provided for @clinicCountry.
  ///
  /// In ar, this message translates to:
  /// **'بلد العيادة'**
  String get clinicCountry;

  /// No description provided for @syria.
  ///
  /// In ar, this message translates to:
  /// **'سوريا'**
  String get syria;

  /// No description provided for @iraq.
  ///
  /// In ar, this message translates to:
  /// **'العراق'**
  String get iraq;

  /// No description provided for @patientFile.
  ///
  /// In ar, this message translates to:
  /// **'ملف المريض'**
  String get patientFile;

  /// No description provided for @editPatient.
  ///
  /// In ar, this message translates to:
  /// **'تعديل بيانات المريض'**
  String get editPatient;

  /// No description provided for @callAction.
  ///
  /// In ar, this message translates to:
  /// **'اتصال'**
  String get callAction;

  /// No description provided for @whatsAppAction.
  ///
  /// In ar, this message translates to:
  /// **'واتساب'**
  String get whatsAppAction;

  /// No description provided for @bookAppointmentAction.
  ///
  /// In ar, this message translates to:
  /// **'حجز موعد'**
  String get bookAppointmentAction;

  /// No description provided for @recordVisitAction.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل مراجعة'**
  String get recordVisitAction;

  /// No description provided for @balanceDue.
  ///
  /// In ar, this message translates to:
  /// **'الرصيد المستحق'**
  String get balanceDue;

  /// No description provided for @noBalanceDue.
  ///
  /// In ar, this message translates to:
  /// **'لا رصيد مستحق'**
  String get noBalanceDue;

  /// No description provided for @recordPayment.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل دفعة'**
  String get recordPayment;

  /// No description provided for @tabOverview.
  ///
  /// In ar, this message translates to:
  /// **'نظرة عامة'**
  String get tabOverview;

  /// No description provided for @tabVisits.
  ///
  /// In ar, this message translates to:
  /// **'المراجعات'**
  String get tabVisits;

  /// No description provided for @tabMoney.
  ///
  /// In ar, this message translates to:
  /// **'المال'**
  String get tabMoney;

  /// No description provided for @tabFiles.
  ///
  /// In ar, this message translates to:
  /// **'الملفات'**
  String get tabFiles;

  /// No description provided for @patientLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل ملف المريض.'**
  String get patientLoadFailed;

  /// No description provided for @medicalAlerts.
  ///
  /// In ar, this message translates to:
  /// **'تنبيهات طبية'**
  String get medicalAlerts;

  /// No description provided for @basicData.
  ///
  /// In ar, this message translates to:
  /// **'البيانات الأساسية'**
  String get basicData;

  /// No description provided for @fullNameRequired.
  ///
  /// In ar, this message translates to:
  /// **'الاسم الكامل *'**
  String get fullNameRequired;

  /// No description provided for @patientNameLabel.
  ///
  /// In ar, this message translates to:
  /// **'اسم المريض'**
  String get patientNameLabel;

  /// No description provided for @phoneRequired.
  ///
  /// In ar, this message translates to:
  /// **'رقم الهاتف *'**
  String get phoneRequired;

  /// No description provided for @phoneLabel.
  ///
  /// In ar, this message translates to:
  /// **'رقم الهاتف'**
  String get phoneLabel;

  /// No description provided for @patientNameMissing.
  ///
  /// In ar, this message translates to:
  /// **'أدخل اسم المريض.'**
  String get patientNameMissing;

  /// No description provided for @enterPhone.
  ///
  /// In ar, this message translates to:
  /// **'أدخل رقم الهاتف.'**
  String get enterPhone;

  /// No description provided for @chooseSex.
  ///
  /// In ar, this message translates to:
  /// **'اختر الجنس.'**
  String get chooseSex;

  /// No description provided for @sexRequired.
  ///
  /// In ar, this message translates to:
  /// **'الجنس *'**
  String get sexRequired;

  /// No description provided for @searchProcedures.
  ///
  /// In ar, this message translates to:
  /// **'ابحث عن إجراء'**
  String get searchProcedures;

  /// No description provided for @addShort.
  ///
  /// In ar, this message translates to:
  /// **'إضافة'**
  String get addShort;

  /// No description provided for @chooseTooth.
  ///
  /// In ar, this message translates to:
  /// **'اختر السن'**
  String get chooseTooth;

  /// No description provided for @searchMedical.
  ///
  /// In ar, this message translates to:
  /// **'ابحث أو أضف مرضًا أو حساسية'**
  String get searchMedical;

  /// No description provided for @addDisease.
  ///
  /// In ar, this message translates to:
  /// **'إضافة مرض'**
  String get addDisease;

  /// No description provided for @addAllergy.
  ///
  /// In ar, this message translates to:
  /// **'إضافة حساسية'**
  String get addAllergy;

  /// No description provided for @otherDiseases.
  ///
  /// In ar, this message translates to:
  /// **'أمراض أضافتها العيادة'**
  String get otherDiseases;

  /// No description provided for @listAddFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ الاسم في قائمة العيادة، وبقي محددًا لهذا المريض.'**
  String get listAddFailed;

  /// No description provided for @allergiesLine.
  ///
  /// In ar, this message translates to:
  /// **'حساسية: {names}'**
  String allergiesLine(String names);

  /// No description provided for @diseasesLine.
  ///
  /// In ar, this message translates to:
  /// **'أمراض أخرى: {names}'**
  String diseasesLine(String names);

  /// No description provided for @birthDateLabel.
  ///
  /// In ar, this message translates to:
  /// **'تاريخ الميلاد'**
  String get birthDateLabel;

  /// No description provided for @birthDateCalendar.
  ///
  /// In ar, this message translates to:
  /// **'فتح التقويم'**
  String get birthDateCalendar;

  /// No description provided for @ageLabel.
  ///
  /// In ar, this message translates to:
  /// **'العمر بالسنوات'**
  String get ageLabel;

  /// No description provided for @birthDateRequired.
  ///
  /// In ar, this message translates to:
  /// **'تاريخ الميلاد *'**
  String get birthDateRequired;

  /// No description provided for @birthDateHint.
  ///
  /// In ar, this message translates to:
  /// **'يوم/شهر/سنة'**
  String get birthDateHint;

  /// No description provided for @enterBirthDate.
  ///
  /// In ar, this message translates to:
  /// **'أدخل تاريخ الميلاد، أو اختر «أعرف العمر فقط».'**
  String get enterBirthDate;

  /// No description provided for @birthDateFormat.
  ///
  /// In ar, this message translates to:
  /// **'اكتب التاريخ هكذا: 15/3/1990'**
  String get birthDateFormat;

  /// No description provided for @birthDateRange.
  ///
  /// In ar, this message translates to:
  /// **'التاريخ بين 1900 واليوم.'**
  String get birthDateRange;

  /// No description provided for @ageRequired.
  ///
  /// In ar, this message translates to:
  /// **'العمر بالسنوات *'**
  String get ageRequired;

  /// No description provided for @ageHelper.
  ///
  /// In ar, this message translates to:
  /// **'يُحفظ تاريخ ميلاد تقريبي'**
  String get ageHelper;

  /// No description provided for @enterAge.
  ///
  /// In ar, this message translates to:
  /// **'أدخل العمر بالسنوات، من 0 إلى 120.'**
  String get enterAge;

  /// No description provided for @knowBirthDate.
  ///
  /// In ar, this message translates to:
  /// **'أعرف تاريخ الميلاد'**
  String get knowBirthDate;

  /// No description provided for @knowAgeOnly.
  ///
  /// In ar, this message translates to:
  /// **'أعرف العمر فقط'**
  String get knowAgeOnly;

  /// No description provided for @moreData.
  ///
  /// In ar, this message translates to:
  /// **'بيانات إضافية (اختيارية)'**
  String get moreData;

  /// No description provided for @moreDataHint.
  ///
  /// In ar, this message translates to:
  /// **'المنطقة، المهنة، كيف عرف العيادة، ملاحظات'**
  String get moreDataHint;

  /// No description provided for @cityOrArea.
  ///
  /// In ar, this message translates to:
  /// **'المدينة أو المنطقة'**
  String get cityOrArea;

  /// No description provided for @occupationLabel.
  ///
  /// In ar, this message translates to:
  /// **'المهنة'**
  String get occupationLabel;

  /// No description provided for @occupationList.
  ///
  /// In ar, this message translates to:
  /// **'المهن'**
  String get occupationList;

  /// No description provided for @governorateLabel.
  ///
  /// In ar, this message translates to:
  /// **'المحافظة'**
  String get governorateLabel;

  /// No description provided for @governorateList.
  ///
  /// In ar, this message translates to:
  /// **'المحافظات'**
  String get governorateList;

  /// No description provided for @areaLabel.
  ///
  /// In ar, this message translates to:
  /// **'المنطقة أو الحي'**
  String get areaLabel;

  /// No description provided for @areaList.
  ///
  /// In ar, this message translates to:
  /// **'المناطق'**
  String get areaList;

  /// No description provided for @listPlaceholder.
  ///
  /// In ar, this message translates to:
  /// **'اختر من القائمة أو اكتب'**
  String get listPlaceholder;

  /// No description provided for @listNewEntryHint.
  ///
  /// In ar, this message translates to:
  /// **'جديد: يُحفظ كما كتبته ويظهر في القائمة لاحقًا'**
  String get listNewEntryHint;

  /// No description provided for @referralQuestion.
  ///
  /// In ar, this message translates to:
  /// **'كيف عرف العيادة؟'**
  String get referralQuestion;

  /// No description provided for @notesLabel.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظات'**
  String get notesLabel;

  /// No description provided for @medicalOptional.
  ///
  /// In ar, this message translates to:
  /// **'التاريخ الطبي (اختياري)'**
  String get medicalOptional;

  /// No description provided for @medicalOptionalHint.
  ///
  /// In ar, this message translates to:
  /// **'الأمراض والحساسية والأدوية. يمكن إكماله لاحقًا من الملف.'**
  String get medicalOptionalHint;

  /// No description provided for @noKnownConditions.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد حالات معروفة'**
  String get noKnownConditions;

  /// No description provided for @currentMedications.
  ///
  /// In ar, this message translates to:
  /// **'الأدوية الحالية'**
  String get currentMedications;

  /// No description provided for @discardChanges.
  ///
  /// In ar, this message translates to:
  /// **'تجاهل التغييرات؟'**
  String get discardChanges;

  /// No description provided for @notSavedYet.
  ///
  /// In ar, this message translates to:
  /// **'لم تُحفظ البيانات التي أدخلتها.'**
  String get notSavedYet;

  /// No description provided for @keepEditing.
  ///
  /// In ar, this message translates to:
  /// **'متابعة التعديل'**
  String get keepEditing;

  /// No description provided for @discard.
  ///
  /// In ar, this message translates to:
  /// **'تجاهل'**
  String get discard;

  /// No description provided for @saveEdit.
  ///
  /// In ar, this message translates to:
  /// **'حفظ التعديل'**
  String get saveEdit;

  /// No description provided for @savePatient.
  ///
  /// In ar, this message translates to:
  /// **'حفظ المريض'**
  String get savePatient;

  /// No description provided for @patientAdded.
  ///
  /// In ar, this message translates to:
  /// **'تمت إضافة المريض'**
  String get patientAdded;

  /// No description provided for @patientAddedNoMedical.
  ///
  /// In ar, this message translates to:
  /// **'تمت إضافة المريض، لكن تعذّر حفظ التاريخ الطبي. أعد إدخاله من الملف.'**
  String get patientAddedNoMedical;

  /// No description provided for @saveUncertain.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر التأكد من الحفظ. ابحث عن المريض قبل المحاولة مجددًا.'**
  String get saveUncertain;

  /// No description provided for @patientSaveFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ المريض. حاول مرة أخرى.'**
  String get patientSaveFailed;

  /// No description provided for @openHisFile.
  ///
  /// In ar, this message translates to:
  /// **'فتح ملفه'**
  String get openHisFile;

  /// No description provided for @similarPatient.
  ///
  /// In ar, this message translates to:
  /// **'يوجد مريض بالاسم نفسه، رقمه {phone}. تأكّد أنه شخص آخر.'**
  String similarPatient(String phone);

  /// No description provided for @medicalHistory.
  ///
  /// In ar, this message translates to:
  /// **'التاريخ الطبي'**
  String get medicalHistory;

  /// No description provided for @editLabel.
  ///
  /// In ar, this message translates to:
  /// **'تعديل'**
  String get editLabel;

  /// No description provided for @medicalLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل التاريخ الطبي.'**
  String get medicalLoadFailed;

  /// No description provided for @medicalPick.
  ///
  /// In ar, this message translates to:
  /// **'اختر الحالات الموجودة، أو «لا توجد حالات معروفة».'**
  String get medicalPick;

  /// No description provided for @medicalNotSaved.
  ///
  /// In ar, this message translates to:
  /// **'لم يُحفظ التاريخ الطبي.'**
  String get medicalNotSaved;

  /// No description provided for @neverRecorded.
  ///
  /// In ar, this message translates to:
  /// **'لم يُسجَّل من قبل.'**
  String get neverRecorded;

  /// No description provided for @lastReview.
  ///
  /// In ar, this message translates to:
  /// **'آخر تأكيد: {date}'**
  String lastReview(String date);

  /// No description provided for @noneKnownSub.
  ///
  /// In ar, this message translates to:
  /// **'سأل الطبيب المريض، ولا يوجد مرض أو حساسية أو دواء مهم.'**
  String get noneKnownSub;

  /// No description provided for @otherDetails.
  ///
  /// In ar, this message translates to:
  /// **'تفاصيل أخرى'**
  String get otherDetails;

  /// No description provided for @saveMedical.
  ///
  /// In ar, this message translates to:
  /// **'حفظ التاريخ الطبي'**
  String get saveMedical;

  /// No description provided for @medicalReviewSaved.
  ///
  /// In ar, this message translates to:
  /// **'سُجّل تأكيد التاريخ الطبي اليوم'**
  String get medicalReviewSaved;

  /// No description provided for @saveFailedRetry.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر الحفظ. حاول مرة أخرى.'**
  String get saveFailedRetry;

  /// No description provided for @medicalNotRecordedYet.
  ///
  /// In ar, this message translates to:
  /// **'لم يُسجَّل التاريخ الطبي بعد. اسأل المريض عن الأمراض والحساسية والأدوية.'**
  String get medicalNotRecordedYet;

  /// No description provided for @recordMedical.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل التاريخ الطبي'**
  String get recordMedical;

  /// No description provided for @noKnownConditionsDot.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد حالات معروفة.'**
  String get noKnownConditionsDot;

  /// No description provided for @noAlerts.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد تنبيهات.'**
  String get noAlerts;

  /// No description provided for @alsoRecorded.
  ///
  /// In ar, this message translates to:
  /// **'مسجّل أيضًا: {items}'**
  String alsoRecorded(String items);

  /// No description provided for @medicationsLine.
  ///
  /// In ar, this message translates to:
  /// **'الأدوية: {text}'**
  String medicationsLine(String text);

  /// No description provided for @noChange.
  ///
  /// In ar, this message translates to:
  /// **'لا تغيير'**
  String get noChange;

  /// No description provided for @highRiskLabel.
  ///
  /// In ar, this message translates to:
  /// **'خطر عالٍ'**
  String get highRiskLabel;

  /// No description provided for @procedures.
  ///
  /// In ar, this message translates to:
  /// **'الإجراءات'**
  String get procedures;

  /// No description provided for @otherProcedure.
  ///
  /// In ar, this message translates to:
  /// **'إجراء آخر'**
  String get otherProcedure;

  /// No description provided for @addProcedure.
  ///
  /// In ar, this message translates to:
  /// **'إضافة الإجراء'**
  String get addProcedure;

  /// No description provided for @removeProcedure.
  ///
  /// In ar, this message translates to:
  /// **'حذف الإجراء'**
  String get removeProcedure;

  /// No description provided for @toothWord.
  ///
  /// In ar, this message translates to:
  /// **'السن'**
  String get toothWord;

  /// No description provided for @toothNumber.
  ///
  /// In ar, this message translates to:
  /// **'السن {code}'**
  String toothNumber(String code);

  /// No description provided for @visitNotes.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظات (اختياري)'**
  String get visitNotes;

  /// No description provided for @visitFee.
  ///
  /// In ar, this message translates to:
  /// **'أجر المراجعة (اختياري)'**
  String get visitFee;

  /// No description provided for @saveVisit.
  ///
  /// In ar, this message translates to:
  /// **'حفظ المراجعة'**
  String get saveVisit;

  /// No description provided for @visitSaved.
  ///
  /// In ar, this message translates to:
  /// **'تم حفظ المراجعة'**
  String get visitSaved;

  /// No description provided for @visitNeedsItem.
  ///
  /// In ar, this message translates to:
  /// **'أضف إجراءً واحدًا على الأقل أو اكتب ملاحظات.'**
  String get visitNeedsItem;

  /// No description provided for @visitFeeInvalid.
  ///
  /// In ar, this message translates to:
  /// **'الأجر: اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.'**
  String get visitFeeInvalid;

  /// No description provided for @confirmVisitTitle.
  ///
  /// In ar, this message translates to:
  /// **'حفظ المراجعة؟'**
  String get confirmVisitTitle;

  /// No description provided for @confirmVisitBody.
  ///
  /// In ar, this message translates to:
  /// **'لا تُعدَّل المراجعة بعد حفظها. أي خطأ يُصحَّح بمراجعة جديدة.'**
  String get confirmVisitBody;

  /// No description provided for @confirmVisitFee.
  ///
  /// In ar, this message translates to:
  /// **'سيُضاف أجر {amount} إلى حساب المريض.'**
  String confirmVisitFee(String amount);

  /// No description provided for @reviewAction.
  ///
  /// In ar, this message translates to:
  /// **'تعديل'**
  String get reviewAction;

  /// No description provided for @visitMaybeSaved.
  ///
  /// In ar, this message translates to:
  /// **'قد تكون المراجعة حُفظت. افتح قائمة مراجعات المريض وتحقق قبل أن تسجّلها مرة أخرى.'**
  String get visitMaybeSaved;

  /// No description provided for @visitSaveFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ المراجعة. حاول مجددًا.'**
  String get visitSaveFailed;

  /// No description provided for @visitsLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل المراجعات.'**
  String get visitsLoadFailed;

  /// No description provided for @noVisitsYet.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد مراجعات مسجّلة بعد.'**
  String get noVisitsYet;

  /// No description provided for @noVisitsHint.
  ///
  /// In ar, this message translates to:
  /// **'سجّل أول مراجعة بعد المعاينة.'**
  String get noVisitsHint;

  /// No description provided for @showAllVisits.
  ///
  /// In ar, this message translates to:
  /// **'عرض كل المراجعات'**
  String get showAllVisits;

  /// No description provided for @addFile.
  ///
  /// In ar, this message translates to:
  /// **'إضافة ملف'**
  String get addFile;

  /// No description provided for @uploadingFile.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ الرفع'**
  String get uploadingFile;

  /// No description provided for @filesLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل الملفات.'**
  String get filesLoadFailed;

  /// No description provided for @noFilesYet.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد ملفات بعد.'**
  String get noFilesYet;

  /// No description provided for @noFilesHint.
  ///
  /// In ar, this message translates to:
  /// **'أضف أشعة أو صورة أو تقريرًا.'**
  String get noFilesHint;

  /// No description provided for @takePhotoHint.
  ///
  /// In ar, this message translates to:
  /// **'للأشعة وصور الفم'**
  String get takePhotoHint;

  /// No description provided for @fromGallery.
  ///
  /// In ar, this message translates to:
  /// **'من المعرض'**
  String get fromGallery;

  /// No description provided for @fromFiles.
  ///
  /// In ar, this message translates to:
  /// **'من الملفات'**
  String get fromFiles;

  /// No description provided for @fromFilesHint.
  ///
  /// In ar, this message translates to:
  /// **'PDF أو JPG أو PNG حتى 5 ميغابايت'**
  String get fromFilesHint;

  /// No description provided for @cameraUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فتح الكاميرا أو الملفات على هذا الجهاز.'**
  String get cameraUnavailable;

  /// No description provided for @fileAdded.
  ///
  /// In ar, this message translates to:
  /// **'أُضيف الملف'**
  String get fileAdded;

  /// No description provided for @fileUploadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر رفع الملف. حاول مجددًا.'**
  String get fileUploadFailed;

  /// No description provided for @pdfUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'فتح ملفات PDF غير متاح على هذا الجهاز بعد، وهو متاح في المتصفح.'**
  String get pdfUnavailable;

  /// No description provided for @fileOpenFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فتح الملف.'**
  String get fileOpenFailed;

  /// No description provided for @imageShowFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر عرض الصورة.'**
  String get imageShowFailed;

  /// No description provided for @pickTooth.
  ///
  /// In ar, this message translates to:
  /// **'اختر السن'**
  String get pickTooth;

  /// No description provided for @pickTeeth.
  ///
  /// In ar, this message translates to:
  /// **'اختر الأسنان'**
  String get pickTeeth;

  /// No description provided for @pickToothHint.
  ///
  /// In ar, this message translates to:
  /// **'كما تنظر إلى المريض: يمين المريض على يسارك.'**
  String get pickToothHint;

  /// No description provided for @permanentTeeth.
  ///
  /// In ar, this message translates to:
  /// **'دائمة'**
  String get permanentTeeth;

  /// No description provided for @primaryTeeth.
  ///
  /// In ar, this message translates to:
  /// **'لبنية'**
  String get primaryTeeth;

  /// No description provided for @quadrantTeeth.
  ///
  /// In ar, this message translates to:
  /// **'أسنان الربع {number}'**
  String quadrantTeeth(int number);

  /// No description provided for @quadrantSemantics.
  ///
  /// In ar, this message translates to:
  /// **'الربع {number}: {label}'**
  String quadrantSemantics(int number, String label);

  /// No description provided for @orTypeNumber.
  ///
  /// In ar, this message translates to:
  /// **'أو اكتب الرقم'**
  String get orTypeNumber;

  /// No description provided for @confirmAction.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد'**
  String get confirmAction;

  /// No description provided for @noTooth.
  ///
  /// In ar, this message translates to:
  /// **'بدون سن'**
  String get noTooth;

  /// No description provided for @toothInvalid.
  ///
  /// In ar, this message translates to:
  /// **'رقم السن من رقمين، مثل 46 أو 84.'**
  String get toothInvalid;

  /// No description provided for @paymentAdded.
  ///
  /// In ar, this message translates to:
  /// **'سُجّلت الدفعة'**
  String get paymentAdded;

  /// No description provided for @chargeAdded.
  ///
  /// In ar, this message translates to:
  /// **'أُضيف المستحق'**
  String get chargeAdded;

  /// No description provided for @addChargeAction.
  ///
  /// In ar, this message translates to:
  /// **'إضافة مستحق'**
  String get addChargeAction;

  /// No description provided for @amountLabel.
  ///
  /// In ar, this message translates to:
  /// **'المبلغ'**
  String get amountLabel;

  /// No description provided for @paymentMethodLabel.
  ///
  /// In ar, this message translates to:
  /// **'طريقة الدفع'**
  String get paymentMethodLabel;

  /// No description provided for @paymentNoteOptional.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة (اختياري)'**
  String get paymentNoteOptional;

  /// No description provided for @reviewAndSave.
  ///
  /// In ar, this message translates to:
  /// **'متابعة وحفظ'**
  String get reviewAndSave;

  /// No description provided for @amountInvalid.
  ///
  /// In ar, this message translates to:
  /// **'اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.'**
  String get amountInvalid;

  /// No description provided for @confirmPaymentTitle.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الدفعة؟'**
  String get confirmPaymentTitle;

  /// No description provided for @confirmChargeTitle.
  ///
  /// In ar, this message translates to:
  /// **'إضافة مستحق؟'**
  String get confirmChargeTitle;

  /// No description provided for @balanceAfterThat.
  ///
  /// In ar, this message translates to:
  /// **'الرصيد بعد ذلك: {balance}'**
  String balanceAfterThat(String balance);

  /// No description provided for @ledgerImmutable.
  ///
  /// In ar, this message translates to:
  /// **'لا يُعدَّل القيد ولا يُحذف بعد الحفظ، وتصحيحه يكون بقيد عكسي.'**
  String get ledgerImmutable;

  /// No description provided for @moneySaveFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر الحفظ. حاول مجددًا.'**
  String get moneySaveFailed;

  /// No description provided for @balanceAfterPayment.
  ///
  /// In ar, this message translates to:
  /// **'الرصيد بعد الدفعة: {balance}'**
  String balanceAfterPayment(String balance);

  /// No description provided for @balanceAfterCharge.
  ///
  /// In ar, this message translates to:
  /// **'الرصيد بعد الإضافة: {balance}'**
  String balanceAfterCharge(String balance);

  /// No description provided for @accountLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل الحساب.'**
  String get accountLoadFailed;

  /// No description provided for @reversePaymentTitle.
  ///
  /// In ar, this message translates to:
  /// **'عكس الدفعة؟'**
  String get reversePaymentTitle;

  /// No description provided for @reverseChargeTitle.
  ///
  /// In ar, this message translates to:
  /// **'عكس المستحق؟'**
  String get reverseChargeTitle;

  /// No description provided for @reverseExplain.
  ///
  /// In ar, this message translates to:
  /// **'لن يُحذف شيء: يُضاف قيد عكسي يعيد الرصيد إلى ما كان عليه، ويبقى القيد الأصلي ظاهرًا.'**
  String get reverseExplain;

  /// No description provided for @reasonOptional.
  ///
  /// In ar, this message translates to:
  /// **'السبب (اختياري)'**
  String get reasonOptional;

  /// No description provided for @reverseEntry.
  ///
  /// In ar, this message translates to:
  /// **'عكس القيد'**
  String get reverseEntry;

  /// No description provided for @reversalAdded.
  ///
  /// In ar, this message translates to:
  /// **'أُضيف القيد العكسي'**
  String get reversalAdded;

  /// No description provided for @reverseFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر عكس القيد.'**
  String get reverseFailed;

  /// No description provided for @tagReversed.
  ///
  /// In ar, this message translates to:
  /// **'معكوس'**
  String get tagReversed;

  /// No description provided for @accountAdjust.
  ///
  /// In ar, this message translates to:
  /// **'تعديل الحساب'**
  String get accountAdjust;

  /// No description provided for @adjustChargeHint.
  ///
  /// In ar, this message translates to:
  /// **'مبلغ إضافي على المريض'**
  String get adjustChargeHint;

  /// No description provided for @adjustRefundHint.
  ///
  /// In ar, this message translates to:
  /// **'إعادة نقود إلى المريض'**
  String get adjustRefundHint;

  /// No description provided for @payFullRemaining.
  ///
  /// In ar, this message translates to:
  /// **'كامل المتبقي: {amount}'**
  String payFullRemaining(String amount);

  /// No description provided for @visitPaidNow.
  ///
  /// In ar, this message translates to:
  /// **'المدفوع الآن (اختياري)'**
  String get visitPaidNow;

  /// No description provided for @visitPaidFee.
  ///
  /// In ar, this message translates to:
  /// **'دفع الأجر كاملًا'**
  String get visitPaidFee;

  /// No description provided for @visitPaidInvalid.
  ///
  /// In ar, this message translates to:
  /// **'المدفوع: اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.'**
  String get visitPaidInvalid;

  /// No description provided for @confirmVisitPaid.
  ///
  /// In ar, this message translates to:
  /// **'وستُسجَّل دفعة {amount}.'**
  String confirmVisitPaid(String amount);

  /// No description provided for @visitPaymentFailed.
  ///
  /// In ar, this message translates to:
  /// **'حُفظت المراجعة، لكن تعذّر تسجيل الدفعة. سجّلها من ملف المريض.'**
  String get visitPaymentFailed;

  /// No description provided for @refundAction.
  ///
  /// In ar, this message translates to:
  /// **'إرجاع مبلغ'**
  String get refundAction;

  /// No description provided for @refundAdded.
  ///
  /// In ar, this message translates to:
  /// **'سُجّل إرجاع المبلغ'**
  String get refundAdded;

  /// No description provided for @refundReason.
  ///
  /// In ar, this message translates to:
  /// **'السبب (مطلوب)'**
  String get refundReason;

  /// No description provided for @refundReasonRequired.
  ///
  /// In ar, this message translates to:
  /// **'اكتب سبب إرجاع المبلغ.'**
  String get refundReasonRequired;

  /// No description provided for @confirmRefundTitle.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد إرجاع المبلغ؟'**
  String get confirmRefundTitle;

  /// No description provided for @balancesTitle.
  ///
  /// In ar, this message translates to:
  /// **'الأرصدة'**
  String get balancesTitle;

  /// No description provided for @balancesRowHint.
  ///
  /// In ar, this message translates to:
  /// **'من عليه مال للعيادة ومن له رصيد عندها'**
  String get balancesRowHint;

  /// No description provided for @balancesOwes.
  ///
  /// In ar, this message translates to:
  /// **'عليهم'**
  String get balancesOwes;

  /// No description provided for @balancesCredit.
  ///
  /// In ar, this message translates to:
  /// **'لهم رصيد'**
  String get balancesCredit;

  /// No description provided for @balancesNoneOwes.
  ///
  /// In ar, this message translates to:
  /// **'لا أحد عليه مال'**
  String get balancesNoneOwes;

  /// No description provided for @balancesNoneCredit.
  ///
  /// In ar, this message translates to:
  /// **'لا أحد له رصيد'**
  String get balancesNoneCredit;

  /// No description provided for @balancesLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل الأرصدة.'**
  String get balancesLoadFailed;

  /// No description provided for @balancesTotal.
  ///
  /// In ar, this message translates to:
  /// **'الإجمالي'**
  String get balancesTotal;

  /// No description provided for @balancesLastEntry.
  ///
  /// In ar, this message translates to:
  /// **'آخر قيد: {date}'**
  String balancesLastEntry(String date);

  /// No description provided for @tagVisitFee.
  ///
  /// In ar, this message translates to:
  /// **'أجر مراجعة'**
  String get tagVisitFee;

  /// No description provided for @noEntriesYet.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد قيود بعد.'**
  String get noEntriesYet;

  /// No description provided for @showAllEntries.
  ///
  /// In ar, this message translates to:
  /// **'عرض كل القيود'**
  String get showAllEntries;

  /// No description provided for @statsTitle.
  ///
  /// In ar, this message translates to:
  /// **'الإحصاءات'**
  String get statsTitle;

  /// No description provided for @statsMaxRange.
  ///
  /// In ar, this message translates to:
  /// **'الفترة القصوى 93 يومًا.'**
  String get statsMaxRange;

  /// No description provided for @statsLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل الإحصاءات.'**
  String get statsLoadFailed;

  /// No description provided for @statsAppointments.
  ///
  /// In ar, this message translates to:
  /// **'المواعيد'**
  String get statsAppointments;

  /// No description provided for @statAll.
  ///
  /// In ar, this message translates to:
  /// **'الكل'**
  String get statAll;

  /// No description provided for @statArrived.
  ///
  /// In ar, this message translates to:
  /// **'وصلوا'**
  String get statArrived;

  /// No description provided for @statWaiting.
  ///
  /// In ar, this message translates to:
  /// **'بالانتظار'**
  String get statWaiting;

  /// No description provided for @statNoShow.
  ///
  /// In ar, this message translates to:
  /// **'لم يحضروا'**
  String get statNoShow;

  /// No description provided for @statCancelled.
  ///
  /// In ar, this message translates to:
  /// **'ملغاة'**
  String get statCancelled;

  /// No description provided for @statsActivity.
  ///
  /// In ar, this message translates to:
  /// **'النشاط'**
  String get statsActivity;

  /// No description provided for @statVisits.
  ///
  /// In ar, this message translates to:
  /// **'المراجعات'**
  String get statVisits;

  /// No description provided for @statNewPatients.
  ///
  /// In ar, this message translates to:
  /// **'مرضى جدد'**
  String get statNewPatients;

  /// No description provided for @statsCollected.
  ///
  /// In ar, this message translates to:
  /// **'المقبوض'**
  String get statsCollected;

  /// No description provided for @statsPerCurrency.
  ///
  /// In ar, this message translates to:
  /// **'كل عملة على حدة، دون تحويل بينهما.'**
  String get statsPerCurrency;

  /// No description provided for @staffTitle.
  ///
  /// In ar, this message translates to:
  /// **'الموظفون'**
  String get staffTitle;

  /// No description provided for @staffRowHint.
  ///
  /// In ar, this message translates to:
  /// **'الفريق وصلاحياتهم ورموز دخولهم'**
  String get staffRowHint;

  /// No description provided for @addStaff.
  ///
  /// In ar, this message translates to:
  /// **'إضافة موظف'**
  String get addStaff;

  /// No description provided for @statsRowHint.
  ///
  /// In ar, this message translates to:
  /// **'المواعيد والمراجعات والمرضى والمقبوض'**
  String get statsRowHint;

  /// No description provided for @assistantHelpTitle.
  ///
  /// In ar, this message translates to:
  /// **'ماذا يستطيع المساعد؟'**
  String get assistantHelpTitle;

  /// No description provided for @assistantHelpHint.
  ///
  /// In ar, this message translates to:
  /// **'أمثلة لما تقوله أو تكتبه له'**
  String get assistantHelpHint;

  /// No description provided for @aboutApp.
  ///
  /// In ar, this message translates to:
  /// **'حول التطبيق'**
  String get aboutApp;

  /// No description provided for @demoVersion.
  ///
  /// In ar, this message translates to:
  /// **'نسخة تجريبية'**
  String get demoVersion;

  /// No description provided for @demoNotice.
  ///
  /// In ar, this message translates to:
  /// **'نسخة تجريبية. استخدم بيانات وهمية فقط.'**
  String get demoNotice;

  /// No description provided for @updateChecking.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التحقق…'**
  String get updateChecking;

  /// No description provided for @updateAvailable.
  ///
  /// In ar, this message translates to:
  /// **'يتوفر الإصدار {version}'**
  String updateAvailable(String version);

  /// No description provided for @updateCheckFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر التحقق. تأكد من الاتصال'**
  String get updateCheckFailed;

  /// No description provided for @updateCurrent.
  ///
  /// In ar, this message translates to:
  /// **'أنت على أحدث إصدار'**
  String get updateCurrent;

  /// No description provided for @updateTapToCheck.
  ///
  /// In ar, this message translates to:
  /// **'اضغط للتحقق من وجود تحديث'**
  String get updateTapToCheck;

  /// No description provided for @updateTo.
  ///
  /// In ar, this message translates to:
  /// **'تحديث إلى {version}'**
  String updateTo(String version);

  /// No description provided for @versionLine.
  ///
  /// In ar, this message translates to:
  /// **'الإصدار {version}'**
  String versionLine(String version);

  /// No description provided for @updateOptionalTitle.
  ///
  /// In ar, this message translates to:
  /// **'يتوفر إصدار جديد {version}'**
  String updateOptionalTitle(String version);

  /// No description provided for @updateLater.
  ///
  /// In ar, this message translates to:
  /// **'لاحقًا'**
  String get updateLater;

  /// No description provided for @updateButton.
  ///
  /// In ar, this message translates to:
  /// **'تحديث'**
  String get updateButton;

  /// No description provided for @updateRequiredTitle.
  ///
  /// In ar, this message translates to:
  /// **'تحديث مطلوب'**
  String get updateRequiredTitle;

  /// No description provided for @updateRequiredBody.
  ///
  /// In ar, this message translates to:
  /// **'هذه النسخة لم تعد مدعومة. ثبّت الإصدار {version} لتتابع العمل. بياناتك محفوظة على الخادم ولن تضيع.'**
  String updateRequiredBody(String version);

  /// No description provided for @updateNowButton.
  ///
  /// In ar, this message translates to:
  /// **'تحديث الآن'**
  String get updateNowButton;

  /// No description provided for @updateRecheck.
  ///
  /// In ar, this message translates to:
  /// **'ثبّتُّ التحديث، تحقق مجددًا'**
  String get updateRecheck;

  /// No description provided for @updateCheckingShort.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التحقق'**
  String get updateCheckingShort;

  /// No description provided for @updateMandatoryFrom.
  ///
  /// In ar, this message translates to:
  /// **'سيصبح هذا التحديث إلزاميًا يوم {date} الساعة {time}.'**
  String updateMandatoryFrom(String date, String time);

  /// No description provided for @updateSize.
  ///
  /// In ar, this message translates to:
  /// **'الحجم {size} ميغابايت'**
  String updateSize(String size);

  /// No description provided for @updateDownloadHint.
  ///
  /// In ar, this message translates to:
  /// **'يُفتح رابط التنزيل في المتصفح. بعد انتهائه افتح الملف لتثبيته.'**
  String get updateDownloadHint;

  /// No description provided for @updateRequiredNoLink.
  ///
  /// In ar, this message translates to:
  /// **'هذه النسخة لم تعد مدعومة. تواصل مع الدعم للحصول على الإصدار الجديد. بياناتك محفوظة على الخادم ولن تضيع.'**
  String get updateRequiredNoLink;

  /// No description provided for @maintenanceTitle.
  ///
  /// In ar, this message translates to:
  /// **'الخدمة في صيانة مؤقتة'**
  String get maintenanceTitle;

  /// No description provided for @maintenanceBody.
  ///
  /// In ar, this message translates to:
  /// **'بياناتك محفوظة على الخادم ولن تضيع. جرّب مجددًا بعد قليل.'**
  String get maintenanceBody;

  /// No description provided for @maintenanceUntil.
  ///
  /// In ar, this message translates to:
  /// **'تنتهي الصيانة نحو {when}.'**
  String maintenanceUntil(String when);

  /// No description provided for @maintenanceStill.
  ///
  /// In ar, this message translates to:
  /// **'ما زالت الصيانة مستمرة.'**
  String get maintenanceStill;

  /// No description provided for @updateInAppHint.
  ///
  /// In ar, this message translates to:
  /// **'يُنزَّل التحديث داخل التطبيق، وإن انقطع الاتصال يكمل من حيث توقف.'**
  String get updateInAppHint;

  /// No description provided for @updateProgress.
  ///
  /// In ar, this message translates to:
  /// **'{done} من {total} ميغابايت'**
  String updateProgress(String done, String total);

  /// No description provided for @updateResumeNote.
  ///
  /// In ar, this message translates to:
  /// **'نُزّل {done} من {total} ميغابايت، ويكمل التنزيل من حيث توقف.'**
  String updateResumeNote(String done, String total);

  /// No description provided for @updateHide.
  ///
  /// In ar, this message translates to:
  /// **'إخفاء'**
  String get updateHide;

  /// No description provided for @updateStop.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء التنزيل'**
  String get updateStop;

  /// No description provided for @updateRetryNow.
  ///
  /// In ar, this message translates to:
  /// **'حاول الآن'**
  String get updateRetryNow;

  /// No description provided for @updateInstall.
  ///
  /// In ar, this message translates to:
  /// **'تثبيت'**
  String get updateInstall;

  /// No description provided for @updateWaitingConnection.
  ///
  /// In ar, this message translates to:
  /// **'انقطع الاتصال. ما نُزّل محفوظ، وسيكمل التنزيل تلقائيًا.'**
  String get updateWaitingConnection;

  /// No description provided for @updateWaitingServer.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر التنزيل الآن. ما نُزّل محفوظ، وسنحاول مجددًا تلقائيًا.'**
  String get updateWaitingServer;

  /// No description provided for @updateVerifying.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التحقق من الملف…'**
  String get updateVerifying;

  /// No description provided for @updateReady.
  ///
  /// In ar, this message translates to:
  /// **'اكتمل التنزيل. اضغط «تثبيت» ثم وافق على التثبيت.'**
  String get updateReady;

  /// No description provided for @updateAllowInstall.
  ///
  /// In ar, this message translates to:
  /// **'اسمح لهذا التطبيق بتثبيت التحديثات، ثم ارجع واضغط «تثبيت». لن يُعاد التنزيل.'**
  String get updateAllowInstall;

  /// No description provided for @updateServerFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تنزيل الملف من الخادم. حاول لاحقًا أو نزّله من المتصفح.'**
  String get updateServerFailed;

  /// No description provided for @updateStorageFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ الملف على الهاتف. أفرغ بعض المساحة ثم حاول مجددًا.'**
  String get updateStorageFailed;

  /// No description provided for @updateMismatch.
  ///
  /// In ar, this message translates to:
  /// **'الملف المنزَّل غير سليم فحذفناه. حاول مجددًا أو نزّله من المتصفح.'**
  String get updateMismatch;

  /// No description provided for @updateInstallFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فتح المثبّت. حاول مجددًا أو نزّل من المتصفح.'**
  String get updateInstallFailed;

  /// No description provided for @updateFromBrowser.
  ///
  /// In ar, this message translates to:
  /// **'تنزيل من المتصفح'**
  String get updateFromBrowser;

  /// No description provided for @assistantAlsoAsked.
  ///
  /// In ar, this message translates to:
  /// **'وطلبتَ أيضًا:'**
  String get assistantAlsoAsked;

  /// No description provided for @assistantRetry.
  ///
  /// In ar, this message translates to:
  /// **'حاول مجددًا'**
  String get assistantRetry;

  /// No description provided for @assistantTypeAnother.
  ///
  /// In ar, this message translates to:
  /// **'اكتب طلبًا آخر…'**
  String get assistantTypeAnother;

  /// No description provided for @assistantSend.
  ///
  /// In ar, this message translates to:
  /// **'إرسال'**
  String get assistantSend;

  /// No description provided for @assistantTypeRequest.
  ///
  /// In ar, this message translates to:
  /// **'اكتب طلبك'**
  String get assistantTypeRequest;

  /// No description provided for @assistantExampleHint.
  ///
  /// In ar, this message translates to:
  /// **'مثل: احجز لليلى حسن بكرا الساعة عشرة'**
  String get assistantExampleHint;

  /// No description provided for @assistantExamples.
  ///
  /// In ar, this message translates to:
  /// **'أمثلة:'**
  String get assistantExamples;

  /// No description provided for @assistantNewPatientChoice.
  ///
  /// In ar, this message translates to:
  /// **'مريض جديد'**
  String get assistantNewPatientChoice;

  /// No description provided for @assistantYouAsked.
  ///
  /// In ar, this message translates to:
  /// **'طلبت: «{text}»'**
  String assistantYouAsked(String text);

  /// No description provided for @assistantYouSaid.
  ///
  /// In ar, this message translates to:
  /// **'سمعت: «{text}»'**
  String assistantYouSaid(String text);

  /// No description provided for @assistantHideNote.
  ///
  /// In ar, this message translates to:
  /// **'إخفاء الملاحظة'**
  String get assistantHideNote;

  /// No description provided for @activationNeeded.
  ///
  /// In ar, this message translates to:
  /// **'تطبيقك بحاجة للتنشيط'**
  String get activationNeeded;

  /// No description provided for @activationExpired.
  ///
  /// In ar, this message translates to:
  /// **'انتهت الفترة التجريبية أو مدة الاشتراك.'**
  String get activationExpired;

  /// No description provided for @activationStopped.
  ///
  /// In ar, this message translates to:
  /// **'أُوقف حساب العيادة.'**
  String get activationStopped;

  /// No description provided for @activationContact.
  ///
  /// In ar, this message translates to:
  /// **'تواصل مع فريق الدعم على واتساب لتحصل على رمز التنشيط، ثم أدخله هنا.'**
  String get activationContact;

  /// No description provided for @activationStaff.
  ///
  /// In ar, this message translates to:
  /// **'اطلب من طبيب العيادة أن ينشّط التطبيق من حسابه.'**
  String get activationStaff;

  /// No description provided for @activationSupport.
  ///
  /// In ar, this message translates to:
  /// **'فريق الدعم على واتساب'**
  String get activationSupport;

  /// No description provided for @activationCode.
  ///
  /// In ar, this message translates to:
  /// **'رمز التنشيط'**
  String get activationCode;

  /// No description provided for @activationCodeRequired.
  ///
  /// In ar, this message translates to:
  /// **'أدخل رمز التنشيط.'**
  String get activationCodeRequired;

  /// No description provided for @activate.
  ///
  /// In ar, this message translates to:
  /// **'تنشيط'**
  String get activate;

  /// No description provided for @activating.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التنشيط…'**
  String get activating;

  /// No description provided for @activationReadOnly.
  ///
  /// In ar, this message translates to:
  /// **'متابعة للقراءة فقط'**
  String get activationReadOnly;

  /// No description provided for @tabTeeth.
  ///
  /// In ar, this message translates to:
  /// **'الأسنان'**
  String get tabTeeth;

  /// No description provided for @teethLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل مخطط الأسنان.'**
  String get teethLoadFailed;

  /// No description provided for @patientRight.
  ///
  /// In ar, this message translates to:
  /// **'يمين المريض'**
  String get patientRight;

  /// No description provided for @patientLeft.
  ///
  /// In ar, this message translates to:
  /// **'يسار المريض'**
  String get patientLeft;

  /// No description provided for @chartOrientation.
  ///
  /// In ar, this message translates to:
  /// **'كما تنظر إلى المريض: يمين المريض على يسارك.'**
  String get chartOrientation;

  /// No description provided for @chartNotExaminedLegend.
  ///
  /// In ar, this message translates to:
  /// **'الخانة الفارغة تعني أن السن لم يُفحص بعد، وليست سليمة.'**
  String get chartNotExaminedLegend;

  /// No description provided for @chartEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لم يُفحص أي سن بعد. اضغط على سن لتسجيل حالته.'**
  String get chartEmpty;

  /// No description provided for @needsTreatmentChip.
  ///
  /// In ar, this message translates to:
  /// **'ما يحتاج علاجًا'**
  String get needsTreatmentChip;

  /// No description provided for @needsTreatmentNone.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد أسنان تحتاج علاجًا.'**
  String get needsTreatmentNone;

  /// No description provided for @chartFilterOff.
  ///
  /// In ar, this message translates to:
  /// **'اضغط على العدّاد نفسه مرة أخرى لإلغاء التصفية.'**
  String get chartFilterOff;

  /// No description provided for @notExamined.
  ///
  /// In ar, this message translates to:
  /// **'لم يُفحص'**
  String get notExamined;

  /// No description provided for @toothCellSemantics.
  ///
  /// In ar, this message translates to:
  /// **'السن {code}: {state}'**
  String toothCellSemantics(String code, String state);

  /// No description provided for @needsTreatmentSuffix.
  ///
  /// In ar, this message translates to:
  /// **'يحتاج علاجًا'**
  String get needsTreatmentSuffix;

  /// No description provided for @toothStateTitle.
  ///
  /// In ar, this message translates to:
  /// **'الحالة'**
  String get toothStateTitle;

  /// No description provided for @toothSurfacesTitle.
  ///
  /// In ar, this message translates to:
  /// **'الأسطح'**
  String get toothSurfacesTitle;

  /// No description provided for @toothSurfacesNone.
  ///
  /// In ar, this message translates to:
  /// **'لا أسطح لسن مفقود أو زرعة.'**
  String get toothSurfacesNone;

  /// No description provided for @toothSurfacesHint.
  ///
  /// In ar, this message translates to:
  /// **'اضغط على الأسطح المصابة.'**
  String get toothSurfacesHint;

  /// No description provided for @toothNote.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة (اختياري)'**
  String get toothNote;

  /// No description provided for @toothHistory.
  ///
  /// In ar, this message translates to:
  /// **'سجل هذا السن'**
  String get toothHistory;

  /// No description provided for @toothHistoryEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لم يُفحص هذا السن بعد.'**
  String get toothHistoryEmpty;

  /// No description provided for @toothHistoryFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل سجل هذا السن.'**
  String get toothHistoryFailed;

  /// No description provided for @toothChangeBy.
  ///
  /// In ar, this message translates to:
  /// **'{state} · {who} · {when}'**
  String toothChangeBy(String state, String who, String when);

  /// No description provided for @saveToothState.
  ///
  /// In ar, this message translates to:
  /// **'حفظ حالة السن'**
  String get saveToothState;

  /// No description provided for @toothChooseState.
  ///
  /// In ar, this message translates to:
  /// **'اختر حالة السن ثم احفظ.'**
  String get toothChooseState;

  /// No description provided for @toothSaved.
  ///
  /// In ar, this message translates to:
  /// **'حُفظت حالة السن {code}'**
  String toothSaved(String code);

  /// No description provided for @toothStale.
  ///
  /// In ar, this message translates to:
  /// **'تغيّرت بيانات هذا السن منذ فتحته. حُدِّث المخطط؛ راجع الحالة ثم احفظ.'**
  String get toothStale;

  /// No description provided for @toothSaveFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ حالة السن. حاول مجددًا.'**
  String get toothSaveFailed;

  /// No description provided for @toothReadOnly.
  ///
  /// In ar, this message translates to:
  /// **'للعرض فقط: لا تملك صلاحية تسجيل المراجعات.'**
  String get toothReadOnly;

  /// No description provided for @recordTreatment.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل معالجة'**
  String get recordTreatment;

  /// No description provided for @visitToothHint.
  ///
  /// In ar, this message translates to:
  /// **'المعالجات التي تضيفها هنا تُسجَّل على السن {code}.'**
  String visitToothHint(String code);

  /// No description provided for @tabDiagnosis.
  ///
  /// In ar, this message translates to:
  /// **'التشخيص'**
  String get tabDiagnosis;

  /// No description provided for @diagLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل نماذج التشخيص.'**
  String get diagLoadFailed;

  /// No description provided for @diagNew.
  ///
  /// In ar, this message translates to:
  /// **'تشخيص جديد'**
  String get diagNew;

  /// No description provided for @diagEmptyTitle.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد نماذج تشخيص بعد'**
  String get diagEmptyTitle;

  /// No description provided for @diagEmptyHint.
  ///
  /// In ar, this message translates to:
  /// **'اضغط «تشخيص جديد» لتسجّل الفحص والتشخيص خطوة بخطوة.'**
  String get diagEmptyHint;

  /// No description provided for @diagEmptyReadOnly.
  ///
  /// In ar, this message translates to:
  /// **'لم يسجّل الطبيب أي نموذج تشخيص لهذا المريض.'**
  String get diagEmptyReadOnly;

  /// No description provided for @diagDraft.
  ///
  /// In ar, this message translates to:
  /// **'مسودة'**
  String get diagDraft;

  /// No description provided for @diagCompleted.
  ///
  /// In ar, this message translates to:
  /// **'مكتمل'**
  String get diagCompleted;

  /// No description provided for @diagSavedOn.
  ///
  /// In ar, this message translates to:
  /// **'آخر حفظ: {when}'**
  String diagSavedOn(String when);

  /// No description provided for @diagCompletedOn.
  ///
  /// In ar, this message translates to:
  /// **'اكتمل: {when}'**
  String diagCompletedOn(String when);

  /// No description provided for @diagFindingsOne.
  ///
  /// In ar, this message translates to:
  /// **'سن واحد مشخَّص'**
  String get diagFindingsOne;

  /// No description provided for @diagFindingsTwo.
  ///
  /// In ar, this message translates to:
  /// **'سنّان مشخَّصان'**
  String get diagFindingsTwo;

  /// No description provided for @diagFindingsFew.
  ///
  /// In ar, this message translates to:
  /// **'{count} أسنان مشخَّصة'**
  String diagFindingsFew(String count);

  /// No description provided for @diagFindingsMany.
  ///
  /// In ar, this message translates to:
  /// **'{count} سنًّا مشخَّصًا'**
  String diagFindingsMany(String count);

  /// No description provided for @diagNoFindingsCount.
  ///
  /// In ar, this message translates to:
  /// **'بلا تشخيص أسنان'**
  String get diagNoFindingsCount;

  /// No description provided for @diagChooseTemplate.
  ///
  /// In ar, this message translates to:
  /// **'اختر نموذج التشخيص'**
  String get diagChooseTemplate;

  /// No description provided for @diagTemplatesFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل قوالب التشخيص. حاول مجددًا.'**
  String get diagTemplatesFailed;

  /// No description provided for @diagNoTemplates.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد قالب تشخيص متاح لعيادتك.'**
  String get diagNoTemplates;

  /// No description provided for @diagFormLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فتح النموذج.'**
  String get diagFormLoadFailed;

  /// No description provided for @diagTemplateMissing.
  ///
  /// In ar, this message translates to:
  /// **'قالب هذا النموذج غير متاح في هذه النسخة من التطبيق.'**
  String get diagTemplateMissing;

  /// No description provided for @diagDraftWording.
  ///
  /// In ar, this message translates to:
  /// **'صياغة هذا النموذج مسودة بانتظار مراجعة أطباء الأسنان.'**
  String get diagDraftWording;

  /// No description provided for @diagStepOf.
  ///
  /// In ar, this message translates to:
  /// **'الخطوة {step} من {total}'**
  String diagStepOf(String step, String total);

  /// No description provided for @diagStepSemantics.
  ///
  /// In ar, this message translates to:
  /// **'الخطوة {step}: {title}'**
  String diagStepSemantics(String step, String title);

  /// No description provided for @diagNext.
  ///
  /// In ar, this message translates to:
  /// **'التالي'**
  String get diagNext;

  /// No description provided for @diagSaveDraft.
  ///
  /// In ar, this message translates to:
  /// **'حفظ كمسودة'**
  String get diagSaveDraft;

  /// No description provided for @diagComplete.
  ///
  /// In ar, this message translates to:
  /// **'إكمال'**
  String get diagComplete;

  /// No description provided for @diagSaveCorrection.
  ///
  /// In ar, this message translates to:
  /// **'حفظ التصحيح'**
  String get diagSaveCorrection;

  /// No description provided for @diagCorrect.
  ///
  /// In ar, this message translates to:
  /// **'تصحيح'**
  String get diagCorrect;

  /// No description provided for @diagReadOnly.
  ///
  /// In ar, this message translates to:
  /// **'للعرض فقط: لا تملك صلاحية تسجيل المراجعات.'**
  String get diagReadOnly;

  /// No description provided for @diagCompletedNotice.
  ///
  /// In ar, this message translates to:
  /// **'هذا النموذج مكتمل. اضغط «تصحيح» لتعديله؛ يبقى مكتملًا بعد الحفظ.'**
  String get diagCompletedNotice;

  /// No description provided for @diagCorrecting.
  ///
  /// In ar, this message translates to:
  /// **'أنت تصحّح نموذجًا مكتملًا. يُحفظ التصحيح كاملًا ولا يعود النموذج مسودة.'**
  String get diagCorrecting;

  /// No description provided for @diagRequiredWord.
  ///
  /// In ar, this message translates to:
  /// **'مطلوب'**
  String get diagRequiredWord;

  /// No description provided for @diagFieldRequired.
  ///
  /// In ar, this message translates to:
  /// **'هذا الحقل مطلوب.'**
  String get diagFieldRequired;

  /// No description provided for @diagRequiredMissing.
  ///
  /// In ar, this message translates to:
  /// **'أكمل الحقل المطلوب: {field}'**
  String diagRequiredMissing(String field);

  /// No description provided for @diagNumberFormat.
  ///
  /// In ar, this message translates to:
  /// **'أدخل رقمًا صحيحًا.'**
  String get diagNumberFormat;

  /// No description provided for @diagNumberRange.
  ///
  /// In ar, this message translates to:
  /// **'أدخل رقمًا بين {min} و{max}.'**
  String diagNumberRange(String min, String max);

  /// No description provided for @diagFixNumber.
  ///
  /// In ar, this message translates to:
  /// **'صحّح الرقم المدخل في الحقل: {field}'**
  String diagFixNumber(String field);

  /// No description provided for @diagTypeHere.
  ///
  /// In ar, this message translates to:
  /// **'اكتب هنا'**
  String get diagTypeHere;

  /// No description provided for @diagNotRecorded.
  ///
  /// In ar, this message translates to:
  /// **'لم يُسجَّل'**
  String get diagNotRecorded;

  /// No description provided for @diagPickDate.
  ///
  /// In ar, this message translates to:
  /// **'اختر التاريخ'**
  String get diagPickDate;

  /// No description provided for @diagClear.
  ///
  /// In ar, this message translates to:
  /// **'مسح'**
  String get diagClear;

  /// No description provided for @diagToothNow.
  ///
  /// In ar, this message translates to:
  /// **'في المخطط: {state}'**
  String diagToothNow(String state);

  /// No description provided for @diagAddTooth.
  ///
  /// In ar, this message translates to:
  /// **'إضافة سن'**
  String get diagAddTooth;

  /// No description provided for @diagFindingTitle.
  ///
  /// In ar, this message translates to:
  /// **'تشخيص السن {code}'**
  String diagFindingTitle(String code);

  /// No description provided for @diagFindingHint.
  ///
  /// In ar, this message translates to:
  /// **'اختر التشخيص الأقرب. الحالة المقترحة للمخطط تظهر بجانبه.'**
  String get diagFindingHint;

  /// No description provided for @diagFindingNote.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة (اختياري)'**
  String get diagFindingNote;

  /// No description provided for @diagRemoveRow.
  ///
  /// In ar, this message translates to:
  /// **'حذف هذا السن من التشخيص'**
  String get diagRemoveRow;

  /// No description provided for @diagNoFindings.
  ///
  /// In ar, this message translates to:
  /// **'لم تُضف أسنان بعد. اضغط «إضافة سن».'**
  String get diagNoFindings;

  /// No description provided for @diagDuplicate.
  ///
  /// In ar, this message translates to:
  /// **'هذا التشخيص مسجّل لهذا السن.'**
  String get diagDuplicate;

  /// No description provided for @diagMaxRows.
  ///
  /// In ar, this message translates to:
  /// **'وصلت إلى الحد الأعلى من الأسنان في هذا النموذج.'**
  String get diagMaxRows;

  /// No description provided for @diagSuggestsChip.
  ///
  /// In ar, this message translates to:
  /// **'يقترح: {state}'**
  String diagSuggestsChip(String state);

  /// No description provided for @diagDraftSaved.
  ///
  /// In ar, this message translates to:
  /// **'حُفظت المسودة.'**
  String get diagDraftSaved;

  /// No description provided for @diagCompletedSaved.
  ///
  /// In ar, this message translates to:
  /// **'اكتمل التشخيص وحُفظ.'**
  String get diagCompletedSaved;

  /// No description provided for @diagSaveFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ النموذج. ما كتبته ما زال هنا؛ حاول مجددًا.'**
  String get diagSaveFailed;

  /// No description provided for @diagStale.
  ///
  /// In ar, this message translates to:
  /// **'تغيّر هذا النموذج منذ فتحته، ربما من جهاز آخر. ما كتبته ما زال هنا. أعد التحميل لتراجع آخر نسخة، وسيُستبدل ما على الشاشة بها.'**
  String get diagStale;

  /// No description provided for @diagCompletedElsewhere.
  ///
  /// In ar, this message translates to:
  /// **'اكتمل هذا النموذج من جهاز آخر، ولا يقبل مسودة جديدة. أعد التحميل لعرض النسخة المكتملة، وسيُستبدل ما على الشاشة بها.'**
  String get diagCompletedElsewhere;

  /// No description provided for @diagInputKept.
  ///
  /// In ar, this message translates to:
  /// **'ما كتبته ما زال هنا.'**
  String get diagInputKept;

  /// No description provided for @diagIdConflict.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ النموذج لأن رقمه مستخدم لسجل آخر. ابدأ نموذجًا جديدًا.'**
  String get diagIdConflict;

  /// No description provided for @diagReload.
  ///
  /// In ar, this message translates to:
  /// **'إعادة التحميل'**
  String get diagReload;

  /// No description provided for @diagReloaded.
  ///
  /// In ar, this message translates to:
  /// **'حُمّلت آخر نسخة من النموذج.'**
  String get diagReloaded;

  /// No description provided for @diagNotSaved.
  ///
  /// In ar, this message translates to:
  /// **'ما أدخلته في النموذج لم يُحفظ بعد.'**
  String get diagNotSaved;

  /// No description provided for @diagSuggestTitle.
  ///
  /// In ar, this message translates to:
  /// **'تحديث مخطط الأسنان؟'**
  String get diagSuggestTitle;

  /// No description provided for @diagSuggestHint.
  ///
  /// In ar, this message translates to:
  /// **'اقترح التشخيص تغيير حالة هذه الأسنان في المخطط. لا يتغيّر شيء قبل أن تضغط «تطبيق».'**
  String get diagSuggestHint;

  /// No description provided for @diagSuggestRow.
  ///
  /// In ar, this message translates to:
  /// **'السن {code}: {proposed} (الحالة الحالية: {current})'**
  String diagSuggestRow(String code, String proposed, String current);

  /// No description provided for @diagSuggestFrom.
  ///
  /// In ar, this message translates to:
  /// **'من تشخيص: {finding}'**
  String diagSuggestFrom(String finding);

  /// No description provided for @diagSuggestApply.
  ///
  /// In ar, this message translates to:
  /// **'تطبيق المحدد ({count})'**
  String diagSuggestApply(String count);

  /// No description provided for @diagSuggestRetry.
  ///
  /// In ar, this message translates to:
  /// **'إعادة محاولة المتعثر ({count})'**
  String diagSuggestRetry(String count);

  /// No description provided for @diagSuggestNotNow.
  ///
  /// In ar, this message translates to:
  /// **'ليس الآن'**
  String get diagSuggestNotNow;

  /// No description provided for @diagSuggestDone.
  ///
  /// In ar, this message translates to:
  /// **'تم'**
  String get diagSuggestDone;

  /// No description provided for @diagSuggestApplying.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ تحديث المخطط…'**
  String get diagSuggestApplying;

  /// No description provided for @diagSuggestRowOk.
  ///
  /// In ar, this message translates to:
  /// **'تم تحديث السن'**
  String get diagSuggestRowOk;

  /// No description provided for @diagSuggestRowFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر: {reason}'**
  String diagSuggestRowFailed(String reason);

  /// No description provided for @diagSuggestStale.
  ///
  /// In ar, this message translates to:
  /// **'تغيّر هذا السن منذ فتح النموذج. حدّثه من تبويب «الأسنان».'**
  String get diagSuggestStale;

  /// No description provided for @diagSuggestSummary.
  ///
  /// In ar, this message translates to:
  /// **'حُدّث {done} من {total}.'**
  String diagSuggestSummary(String done, String total);

  /// No description provided for @diagSuggestChartFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر قراءة مخطط الأسنان لاقتراح التحديثات. يمكنك تحديثه من تبويب «الأسنان».'**
  String get diagSuggestChartFailed;

  /// No description provided for @tabPrescriptions.
  ///
  /// In ar, this message translates to:
  /// **'الوصفات'**
  String get tabPrescriptions;

  /// No description provided for @rxLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل الوصفات.'**
  String get rxLoadFailed;

  /// No description provided for @rxNew.
  ///
  /// In ar, this message translates to:
  /// **'وصفة جديدة'**
  String get rxNew;

  /// No description provided for @rxEmptyTitle.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد وصفات بعد'**
  String get rxEmptyTitle;

  /// No description provided for @rxEmptyHint.
  ///
  /// In ar, this message translates to:
  /// **'اضغط «وصفة جديدة» لتكتب أدوية هذا المريض.'**
  String get rxEmptyHint;

  /// No description provided for @rxEmptyReadOnly.
  ///
  /// In ar, this message translates to:
  /// **'لم تُصدر أي وصفة لهذا المريض بعد.'**
  String get rxEmptyReadOnly;

  /// No description provided for @rxNumber.
  ///
  /// In ar, this message translates to:
  /// **'وصفة رقم {number}'**
  String rxNumber(String number);

  /// No description provided for @rxActive.
  ///
  /// In ar, this message translates to:
  /// **'سارية'**
  String get rxActive;

  /// No description provided for @rxCancelled.
  ///
  /// In ar, this message translates to:
  /// **'ملغاة'**
  String get rxCancelled;

  /// No description provided for @rxWarningTag.
  ///
  /// In ar, this message translates to:
  /// **'تنبيه حساسية'**
  String get rxWarningTag;

  /// No description provided for @rxMedicinesOne.
  ///
  /// In ar, this message translates to:
  /// **'دواء واحد'**
  String get rxMedicinesOne;

  /// No description provided for @rxMedicinesTwo.
  ///
  /// In ar, this message translates to:
  /// **'دواءان'**
  String get rxMedicinesTwo;

  /// No description provided for @rxMedicinesFew.
  ///
  /// In ar, this message translates to:
  /// **'{count} أدوية'**
  String rxMedicinesFew(String count);

  /// No description provided for @rxMedicinesMany.
  ///
  /// In ar, this message translates to:
  /// **'{count} دواءً'**
  String rxMedicinesMany(String count);

  /// No description provided for @rxMoreNames.
  ///
  /// In ar, this message translates to:
  /// **'و{count} أخرى'**
  String rxMoreNames(String count);

  /// No description provided for @rxShowMore.
  ///
  /// In ar, this message translates to:
  /// **'عرض وصفات أقدم'**
  String get rxShowMore;

  /// No description provided for @rxLoadMoreFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل المزيد. حاول مجددًا.'**
  String get rxLoadMoreFailed;

  /// No description provided for @rxIssuedAt.
  ///
  /// In ar, this message translates to:
  /// **'صدرت: {when}'**
  String rxIssuedAt(String when);

  /// No description provided for @rxIssuedBy.
  ///
  /// In ar, this message translates to:
  /// **'أصدرها: {name}'**
  String rxIssuedBy(String name);

  /// No description provided for @rxCancelledAt.
  ///
  /// In ar, this message translates to:
  /// **'أُلغيت: {when}'**
  String rxCancelledAt(String when);

  /// No description provided for @rxCancelledBy.
  ///
  /// In ar, this message translates to:
  /// **'ألغاها: {name}'**
  String rxCancelledBy(String name);

  /// No description provided for @rxCancelReason.
  ///
  /// In ar, this message translates to:
  /// **'سبب الإلغاء: {reason}'**
  String rxCancelReason(String reason);

  /// No description provided for @rxLinkedVisit.
  ///
  /// In ar, this message translates to:
  /// **'مرتبطة بمراجعة'**
  String get rxLinkedVisit;

  /// No description provided for @rxWarnedOnIssue.
  ///
  /// In ar, this message translates to:
  /// **'نُبّه عند إصدارها إلى احتمال حساسية. الفحص مطابقة نصية فقط، وغياب التنبيه لا يعني أن الدواء آمن.'**
  String get rxWarnedOnIssue;

  /// No description provided for @rxDose.
  ///
  /// In ar, this message translates to:
  /// **'الجرعة'**
  String get rxDose;

  /// No description provided for @rxFrequency.
  ///
  /// In ar, this message translates to:
  /// **'التكرار'**
  String get rxFrequency;

  /// No description provided for @rxDuration.
  ///
  /// In ar, this message translates to:
  /// **'المدة'**
  String get rxDuration;

  /// No description provided for @rxLineNote.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة الدواء'**
  String get rxLineNote;

  /// No description provided for @rxNote.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة عامة'**
  String get rxNote;

  /// No description provided for @rxNoteOptional.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة عامة (اختيارية)'**
  String get rxNoteOptional;

  /// No description provided for @rxCancelAction.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الوصفة'**
  String get rxCancelAction;

  /// No description provided for @rxCancelTitle.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الوصفة رقم {number}'**
  String rxCancelTitle(String number);

  /// No description provided for @rxCancelWarning.
  ///
  /// In ar, this message translates to:
  /// **'لا يمكن التراجع عن الإلغاء. تبقى الوصفة في السجل بحالة ملغاة، وتصحيحها يكون بإلغائها وإصدار وصفة جديدة.'**
  String get rxCancelWarning;

  /// No description provided for @rxCancelReasonField.
  ///
  /// In ar, this message translates to:
  /// **'سبب الإلغاء (مطلوب)'**
  String get rxCancelReasonField;

  /// No description provided for @rxCancelReasonRequired.
  ///
  /// In ar, this message translates to:
  /// **'اكتب سبب الإلغاء.'**
  String get rxCancelReasonRequired;

  /// No description provided for @rxCancelConfirm.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد الإلغاء'**
  String get rxCancelConfirm;

  /// No description provided for @rxCancelBack.
  ///
  /// In ar, this message translates to:
  /// **'تراجع'**
  String get rxCancelBack;

  /// No description provided for @rxCancelDone.
  ///
  /// In ar, this message translates to:
  /// **'أُلغيت الوصفة رقم {number}.'**
  String rxCancelDone(String number);

  /// No description provided for @rxCancelFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر إلغاء الوصفة. حاول مجددًا.'**
  String get rxCancelFailed;

  /// No description provided for @rxReadOnly.
  ///
  /// In ar, this message translates to:
  /// **'للعرض فقط: لا تملك صلاحية إصدار الوصفات أو إلغائها.'**
  String get rxReadOnly;

  /// No description provided for @rxMedicineN.
  ///
  /// In ar, this message translates to:
  /// **'الدواء {n}'**
  String rxMedicineN(String n);

  /// No description provided for @rxMedicineLabel.
  ///
  /// In ar, this message translates to:
  /// **'اسم الدواء'**
  String get rxMedicineLabel;

  /// No description provided for @rxMedicineListTitle.
  ///
  /// In ar, this message translates to:
  /// **'أدوية عيادتك وأدوية شائعة'**
  String get rxMedicineListTitle;

  /// No description provided for @rxMedicinePlaceholder.
  ///
  /// In ar, this message translates to:
  /// **'اكتب اسم الدواء أو اضغط للاختيار'**
  String get rxMedicinePlaceholder;

  /// No description provided for @rxSuggestionsFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل الأسماء المقترحة. اكتب اسم الدواء بنفسك.'**
  String get rxSuggestionsFailed;

  /// No description provided for @rxAddMedicine.
  ///
  /// In ar, this message translates to:
  /// **'إضافة دواء'**
  String get rxAddMedicine;

  /// No description provided for @rxRemoveMedicine.
  ///
  /// In ar, this message translates to:
  /// **'حذف هذا الدواء'**
  String get rxRemoveMedicine;

  /// No description provided for @rxMaxMedicines.
  ///
  /// In ar, this message translates to:
  /// **'وصلت إلى الحد الأعلى: {count} دواءً في الوصفة.'**
  String rxMaxMedicines(String count);

  /// No description provided for @rxLinkVisit.
  ///
  /// In ar, this message translates to:
  /// **'ربط بمراجعة (اختياري)'**
  String get rxLinkVisit;

  /// No description provided for @rxLinkedTo.
  ///
  /// In ar, this message translates to:
  /// **'مرتبطة بمراجعة {when}'**
  String rxLinkedTo(String when);

  /// No description provided for @rxLinkClear.
  ///
  /// In ar, this message translates to:
  /// **'إزالة الربط بالمراجعة'**
  String get rxLinkClear;

  /// No description provided for @rxChooseVisit.
  ///
  /// In ar, this message translates to:
  /// **'اختر المراجعة'**
  String get rxChooseVisit;

  /// No description provided for @rxNoLink.
  ///
  /// In ar, this message translates to:
  /// **'بدون ربط بمراجعة'**
  String get rxNoLink;

  /// No description provided for @rxNoVisits.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد مراجعات مسجّلة لهذا المريض.'**
  String get rxNoVisits;

  /// No description provided for @rxVisitsFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل المراجعات.'**
  String get rxVisitsFailed;

  /// No description provided for @rxReview.
  ///
  /// In ar, this message translates to:
  /// **'معاينة وإصدار'**
  String get rxReview;

  /// No description provided for @rxChecking.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ فحص الحساسية…'**
  String get rxChecking;

  /// No description provided for @rxNeedMedicine.
  ///
  /// In ar, this message translates to:
  /// **'أضف دواءً واحدًا على الأقل.'**
  String get rxNeedMedicine;

  /// No description provided for @rxMedicineMissing.
  ///
  /// In ar, this message translates to:
  /// **'الدواء {n}: اكتب اسم الدواء أو احذف هذا السطر.'**
  String rxMedicineMissing(String n);

  /// No description provided for @rxReviewTitle.
  ///
  /// In ar, this message translates to:
  /// **'معاينة الوصفة'**
  String get rxReviewTitle;

  /// No description provided for @rxReviewPatient.
  ///
  /// In ar, this message translates to:
  /// **'المريض: {name}'**
  String rxReviewPatient(String name);

  /// No description provided for @rxBackToEdit.
  ///
  /// In ar, this message translates to:
  /// **'رجوع للتعديل'**
  String get rxBackToEdit;

  /// No description provided for @rxIssue.
  ///
  /// In ar, this message translates to:
  /// **'إصدار الوصفة'**
  String get rxIssue;

  /// No description provided for @rxIssuing.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ الإصدار…'**
  String get rxIssuing;

  /// No description provided for @rxFinalNotice.
  ///
  /// In ar, this message translates to:
  /// **'بعد الإصدار لا يمكن تعديل الوصفة ولا حذفها. تصحيحها يكون بإلغائها وإصدار وصفة جديدة.'**
  String get rxFinalNotice;

  /// No description provided for @rxConfirmWarnings.
  ///
  /// In ar, this message translates to:
  /// **'اطّلعتُ على التنبيهات وأريد إصدار الوصفة رغم ذلك'**
  String get rxConfirmWarnings;

  /// No description provided for @rxNoWarnings.
  ///
  /// In ar, this message translates to:
  /// **'لم يظهر تنبيه حساسية. هذا لا يعني أن الأدوية آمنة، فالفحص مطابقة نصية فقط. راجع السجل الطبي.'**
  String get rxNoWarnings;

  /// No description provided for @rxCheckUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فحص الحساسية الآن. راجع السجل الطبي قبل الإصدار.'**
  String get rxCheckUnavailable;

  /// No description provided for @rxCheckUnavailableLine.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فحص الحساسية لهذا الدواء. راجع السجل الطبي.'**
  String get rxCheckUnavailableLine;

  /// No description provided for @rxWarnTitle.
  ///
  /// In ar, this message translates to:
  /// **'تنبيه حساسية محتمل'**
  String get rxWarnTitle;

  /// No description provided for @rxWarnNamed.
  ///
  /// In ar, this message translates to:
  /// **'اسم الدواء يطابق نصًّا حساسية مسجّلة: {allergy}'**
  String rxWarnNamed(String allergy);

  /// No description provided for @rxWarnGeneric.
  ///
  /// In ar, this message translates to:
  /// **'للمريض حساسية مسجّلة قد تتعلق بهذا الدواء. راجع السجل الطبي.'**
  String get rxWarnGeneric;

  /// No description provided for @rxWarnCaveat.
  ///
  /// In ar, this message translates to:
  /// **'هذا فحص مطابقة نصية فقط، وغياب التنبيه لا يعني أن الدواء آمن. القرار للطبيب.'**
  String get rxWarnCaveat;

  /// No description provided for @rxIssued.
  ///
  /// In ar, this message translates to:
  /// **'صدرت الوصفة رقم {number}.'**
  String rxIssued(String number);

  /// No description provided for @rxIssueFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر إصدار الوصفة. ما كتبته ما زال هنا؛ حاول مجددًا.'**
  String get rxIssueFailed;

  /// No description provided for @rxIssueMaybe.
  ///
  /// In ar, this message translates to:
  /// **'لم يصل رد الخادم، فقد تكون الوصفة صدرت. أعد المحاولة بأمان: الطلب نفسه لا يُنشئ وصفتين. ما كتبته ما زال هنا.'**
  String get rxIssueMaybe;

  /// No description provided for @rxIdConflict.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر الإصدار: ربما صدرت هذه الوصفة فعلًا. افتح قائمة الوصفات وتحقق منها قبل أن تكتب غيرها.'**
  String get rxIdConflict;

  /// No description provided for @rxInputKept.
  ///
  /// In ar, this message translates to:
  /// **'ما كتبته ما زال هنا.'**
  String get rxInputKept;

  /// No description provided for @rxNotSaved.
  ///
  /// In ar, this message translates to:
  /// **'لم تُصدر هذه الوصفة بعد. إن خرجت الآن فسيضيع ما كتبته.'**
  String get rxNotSaved;

  /// No description provided for @rxLateTitle.
  ///
  /// In ar, this message translates to:
  /// **'تنبيهات ظهرت عند الإصدار'**
  String get rxLateTitle;

  /// No description provided for @rxLateBody.
  ///
  /// In ar, this message translates to:
  /// **'صدرت الوصفة، وظهر تنبيه حساسية محتمل للأدوية: {medicines}. راجع السجل الطبي.'**
  String rxLateBody(String medicines);

  /// No description provided for @rxMedicinesTitle.
  ///
  /// In ar, this message translates to:
  /// **'الأدوية'**
  String get rxMedicinesTitle;

  /// No description provided for @betaWarning.
  ///
  /// In ar, this message translates to:
  /// **'هذه نسخة تجريبية، يُمنع إدخال بيانات مرضى حقيقيين'**
  String get betaWarning;

  /// No description provided for @trialDaysOne.
  ///
  /// In ar, this message translates to:
  /// **'متبقٍّ يوم واحد من الفترة التجريبية'**
  String get trialDaysOne;

  /// No description provided for @trialDaysTwo.
  ///
  /// In ar, this message translates to:
  /// **'متبقٍّ يومان من الفترة التجريبية'**
  String get trialDaysTwo;

  /// No description provided for @trialDaysFew.
  ///
  /// In ar, this message translates to:
  /// **'متبقٍّ {count} أيام من الفترة التجريبية'**
  String trialDaysFew(String count);

  /// No description provided for @trialDaysMany.
  ///
  /// In ar, this message translates to:
  /// **'متبقٍّ {count} يومًا من الفترة التجريبية'**
  String trialDaysMany(String count);

  /// No description provided for @trialContact.
  ///
  /// In ar, this message translates to:
  /// **'تواصل مع مزوّد الخدمة للتفعيل'**
  String get trialContact;

  /// No description provided for @lockTitle.
  ///
  /// In ar, this message translates to:
  /// **'متى نطلب الرمز؟'**
  String get lockTitle;

  /// No description provided for @lockHint.
  ///
  /// In ar, this message translates to:
  /// **'هذا الاختيار لهذا الجهاز وحده'**
  String get lockHint;

  /// No description provided for @lockAlways.
  ///
  /// In ar, this message translates to:
  /// **'عند كل فتح'**
  String get lockAlways;

  /// No description provided for @lockAlwaysHint.
  ///
  /// In ar, this message translates to:
  /// **'للأجهزة المشتركة في العيادة'**
  String get lockAlwaysHint;

  /// No description provided for @lockQuarter.
  ///
  /// In ar, this message translates to:
  /// **'بعد 15 دقيقة دون استخدام'**
  String get lockQuarter;

  /// No description provided for @lockHour.
  ///
  /// In ar, this message translates to:
  /// **'بعد ساعة دون استخدام'**
  String get lockHour;

  /// No description provided for @lockMonth.
  ///
  /// In ar, this message translates to:
  /// **'مرة كل 30 يومًا'**
  String get lockMonth;

  /// No description provided for @lockMonthHint.
  ///
  /// In ar, this message translates to:
  /// **'من يمسك الجهاز يرى بيانات العيادة. اختره لجهازك الشخصي المقفل فقط'**
  String get lockMonthHint;

  /// No description provided for @listSeparator.
  ///
  /// In ar, this message translates to:
  /// **'، '**
  String get listSeparator;

  /// No description provided for @unknownInitial.
  ///
  /// In ar, this message translates to:
  /// **'؟'**
  String get unknownInitial;

  /// No description provided for @apiInvalidCredentials.
  ///
  /// In ar, this message translates to:
  /// **'رقم الهاتف أو رمز الدخول غير صحيح.'**
  String get apiInvalidCredentials;

  /// No description provided for @apiWeakPassword.
  ///
  /// In ar, this message translates to:
  /// **'اختر رمزًا من ثمانية أرقام، غير متكررة ولا متتابعة، وليس من رقم هاتفك.'**
  String get apiWeakPassword;

  /// No description provided for @apiInvalidCurrentPassword.
  ///
  /// In ar, this message translates to:
  /// **'الرمز الحالي غير صحيح.'**
  String get apiInvalidCurrentPassword;

  /// No description provided for @apiInvalidPhone.
  ///
  /// In ar, this message translates to:
  /// **'رقم الموبايل غير صحيح. تأكد من الرقم ومن رمز الدولة.'**
  String get apiInvalidPhone;

  /// No description provided for @apiPhoneTaken.
  ///
  /// In ar, this message translates to:
  /// **'هذا الرقم مسجّل لحساب آخر.'**
  String get apiPhoneTaken;

  /// No description provided for @apiTooManyAttempts.
  ///
  /// In ar, this message translates to:
  /// **'محاولات كثيرة. انتظر ربع ساعة ثم حاول.'**
  String get apiTooManyAttempts;

  /// No description provided for @apiInvalidActivationCode.
  ///
  /// In ar, this message translates to:
  /// **'رمز التنشيط غير صحيح أو انتهت صلاحيته. تأكد منه أو اطلب رمزًا جديدًا.'**
  String get apiInvalidActivationCode;

  /// No description provided for @apiLicenseReadOnly.
  ///
  /// In ar, this message translates to:
  /// **'التطبيق للقراءة فقط حتى يُنشَّط. لم يُحفظ التغيير.'**
  String get apiLicenseReadOnly;

  /// No description provided for @apiLicenseBlocked.
  ///
  /// In ar, this message translates to:
  /// **'تطبيقك بحاجة للتنشيط. تواصل مع فريق الدعم.'**
  String get apiLicenseBlocked;

  /// No description provided for @apiLegalAcceptanceRequired.
  ///
  /// In ar, this message translates to:
  /// **'وافق على الشروط وسياسة الخصوصية بنسختهما الحالية للمتابعة.'**
  String get apiLegalAcceptanceRequired;

  /// No description provided for @apiLegalVersionStale.
  ///
  /// In ar, this message translates to:
  /// **'تغيّر النص قبل موافقتك. اقرأ النسخة الجديدة ثم وافق.'**
  String get apiLegalVersionStale;

  /// No description provided for @apiRegistrationClosed.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء الحسابات مغلق. تواصل مع مزوّد الخدمة.'**
  String get apiRegistrationClosed;

  /// No description provided for @apiStaleVersion.
  ///
  /// In ar, this message translates to:
  /// **'تغيّرت البيانات. أعد فتح السجل قبل التعديل.'**
  String get apiStaleVersion;

  /// No description provided for @apiFormCompleted.
  ///
  /// In ar, this message translates to:
  /// **'هذا النموذج مكتمل ولا يقبل مسودة جديدة. أعد تحميله.'**
  String get apiFormCompleted;

  /// No description provided for @apiDataConflict.
  ///
  /// In ar, this message translates to:
  /// **'تعارضت البيانات مع سجل موجود. راجعها وحاول مجددًا.'**
  String get apiDataConflict;

  /// No description provided for @apiValidationFailed.
  ///
  /// In ar, this message translates to:
  /// **'راجع الحقول المطلوبة وصيغتها.'**
  String get apiValidationFailed;

  /// No description provided for @apiIdempotencyConflict.
  ///
  /// In ar, this message translates to:
  /// **'تغيّر طلب الحجز. راجع البيانات قبل المحاولة مجددًا.'**
  String get apiIdempotencyConflict;

  /// No description provided for @apiAttachmentTooLarge.
  ///
  /// In ar, this message translates to:
  /// **'حجم الملف أكبر من 5 ميغابايت.'**
  String get apiAttachmentTooLarge;

  /// No description provided for @apiPhotoTooLarge.
  ///
  /// In ar, this message translates to:
  /// **'الصورة أكبر من ميغابايت واحد.'**
  String get apiPhotoTooLarge;

  /// No description provided for @apiUnsupportedPhotoType.
  ///
  /// In ar, this message translates to:
  /// **'اختر صورة من نوع JPEG أو PNG أو WebP.'**
  String get apiUnsupportedPhotoType;

  /// No description provided for @apiAlreadyReversed.
  ///
  /// In ar, this message translates to:
  /// **'سبق عكس هذا القيد.'**
  String get apiAlreadyReversed;

  /// No description provided for @apiInvalidStatusTransition.
  ///
  /// In ar, this message translates to:
  /// **'تغيّرت حالة الموعد أو لم يحن يومه بعد. راجع القائمة وحاول مجددًا.'**
  String get apiInvalidStatusTransition;

  /// No description provided for @apiAssistantUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'المساعد غير متاح الآن. أكمل يدويًا.'**
  String get apiAssistantUnavailable;

  /// No description provided for @apiAssistantTimeout.
  ///
  /// In ar, this message translates to:
  /// **'تأخر المساعد في الرد. حاول مجددًا أو أكمل يدويًا.'**
  String get apiAssistantTimeout;

  /// No description provided for @apiAssistantProviderError.
  ///
  /// In ar, this message translates to:
  /// **'لم يستطع المساعد تجهيز الطلب. حاول مجددًا أو أكمل يدويًا.'**
  String get apiAssistantProviderError;

  /// No description provided for @apiAssistantRateLimited.
  ///
  /// In ar, this message translates to:
  /// **'طلبات كثيرة للمساعد. انتظر دقيقة ثم حاول.'**
  String get apiAssistantRateLimited;

  /// No description provided for @apiAudioTooLarge.
  ///
  /// In ar, this message translates to:
  /// **'التسجيل أطول من المسموح. اختصر الطلب في أقل من ١٥ ثانية.'**
  String get apiAudioTooLarge;

  /// No description provided for @apiUnsupportedAudio.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر قراءة التسجيل. حاول مجددًا.'**
  String get apiUnsupportedAudio;

  /// No description provided for @apiPermissionNotGrantable.
  ///
  /// In ar, this message translates to:
  /// **'إدارة الموظفين لطبيب العيادة وحده، ولا تُمنح لغيره.'**
  String get apiPermissionNotGrantable;

  /// No description provided for @apiUnknownPermission.
  ///
  /// In ar, this message translates to:
  /// **'إحدى الصلاحيات غير معروفة. حدّث التطبيق وحاول مجددًا.'**
  String get apiUnknownPermission;

  /// No description provided for @apiUnknownTemplate.
  ///
  /// In ar, this message translates to:
  /// **'هذا القالب غير معروف. حدّث التطبيق وحاول مجددًا.'**
  String get apiUnknownTemplate;

  /// No description provided for @apiClinicDoctorProtected.
  ///
  /// In ar, this message translates to:
  /// **'حساب طبيب العيادة لا يُعدَّل من شاشة الموظفين.'**
  String get apiClinicDoctorProtected;

  /// No description provided for @apiUpgradeRequired.
  ///
  /// In ar, this message translates to:
  /// **'يلزم تحديث التطبيق لمتابعة العمل.'**
  String get apiUpgradeRequired;

  /// No description provided for @apiMaintenance.
  ///
  /// In ar, this message translates to:
  /// **'الخدمة في صيانة مؤقتة. حاول بعد قليل.'**
  String get apiMaintenance;

  /// No description provided for @apiHttp401.
  ///
  /// In ar, this message translates to:
  /// **'انتهت الجلسة. سجّل الدخول مجددًا.'**
  String get apiHttp401;

  /// No description provided for @apiHttp403.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تأكيد صلاحية الطلب. حاول مجددًا.'**
  String get apiHttp403;

  /// No description provided for @apiHttp404.
  ///
  /// In ar, this message translates to:
  /// **'السجل غير متاح.'**
  String get apiHttp404;

  /// No description provided for @apiNoServerAddress.
  ///
  /// In ar, this message translates to:
  /// **'لم يُضبط عنوان الخادم في هذه النسخة من التطبيق.'**
  String get apiNoServerAddress;

  /// No description provided for @apiSessionChanged.
  ///
  /// In ar, this message translates to:
  /// **'تغيّرت الجلسة. حاول مجددًا.'**
  String get apiSessionChanged;

  /// No description provided for @apiRequestFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تنفيذ الطلب. حاول مجددًا.'**
  String get apiRequestFailed;

  /// No description provided for @apiNetworkTimeout.
  ///
  /// In ar, this message translates to:
  /// **'تأخر الرد. قد يكون الحفظ قد تم؛ أعد المحاولة بالبيانات نفسها.'**
  String get apiNetworkTimeout;

  /// No description provided for @apiNoConnection.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر الاتصال بالخادم. تحقق من الاتصال وحاول مجددًا.'**
  String get apiNoConnection;

  /// No description provided for @apiUnexpectedResponse.
  ///
  /// In ar, this message translates to:
  /// **'استجابة الخادم غير متوقعة. أعد المحاولة.'**
  String get apiUnexpectedResponse;

  /// No description provided for @apiTimeMissing.
  ///
  /// In ar, this message translates to:
  /// **'الوقت المحدد غير موجود في توقيت العيادة. اختر وقتًا آخر.'**
  String get apiTimeMissing;

  /// No description provided for @apiTimeRepeated.
  ///
  /// In ar, this message translates to:
  /// **'هذا الوقت يتكرر بسبب تغيير الساعة. اختر وقتًا آخر.'**
  String get apiTimeRepeated;

  /// No description provided for @sexMale.
  ///
  /// In ar, this message translates to:
  /// **'ذكر'**
  String get sexMale;

  /// No description provided for @sexFemale.
  ///
  /// In ar, this message translates to:
  /// **'أنثى'**
  String get sexFemale;

  /// No description provided for @referralFamilyFriend.
  ///
  /// In ar, this message translates to:
  /// **'صديق أو قريب'**
  String get referralFamilyFriend;

  /// No description provided for @referralExistingPatient.
  ///
  /// In ar, this message translates to:
  /// **'مريض لدينا'**
  String get referralExistingPatient;

  /// No description provided for @referralDoctor.
  ///
  /// In ar, this message translates to:
  /// **'إحالة طبيب'**
  String get referralDoctor;

  /// No description provided for @referralSocialMedia.
  ///
  /// In ar, this message translates to:
  /// **'وسائل التواصل'**
  String get referralSocialMedia;

  /// No description provided for @referralInternet.
  ///
  /// In ar, this message translates to:
  /// **'بحث أو خرائط'**
  String get referralInternet;

  /// No description provided for @referralClinicSign.
  ///
  /// In ar, this message translates to:
  /// **'لافتة العيادة'**
  String get referralClinicSign;

  /// No description provided for @codeOther.
  ///
  /// In ar, this message translates to:
  /// **'أخرى'**
  String get codeOther;

  /// No description provided for @medGroupHeart.
  ///
  /// In ar, this message translates to:
  /// **'القلب والدم'**
  String get medGroupHeart;

  /// No description provided for @medGroupEndocrine.
  ///
  /// In ar, this message translates to:
  /// **'الغدد'**
  String get medGroupEndocrine;

  /// No description provided for @medGroupChest.
  ///
  /// In ar, this message translates to:
  /// **'الصدر'**
  String get medGroupChest;

  /// No description provided for @medGroupKidneyLiver.
  ///
  /// In ar, this message translates to:
  /// **'الكلى والكبد'**
  String get medGroupKidneyLiver;

  /// No description provided for @medGroupNerves.
  ///
  /// In ar, this message translates to:
  /// **'الأعصاب والنفس'**
  String get medGroupNerves;

  /// No description provided for @medGroupTreatments.
  ///
  /// In ar, this message translates to:
  /// **'علاجات خاصة'**
  String get medGroupTreatments;

  /// No description provided for @medGroupInfections.
  ///
  /// In ar, this message translates to:
  /// **'العدوى'**
  String get medGroupInfections;

  /// No description provided for @medGroupAllergies.
  ///
  /// In ar, this message translates to:
  /// **'الحساسية'**
  String get medGroupAllergies;

  /// No description provided for @medGroupPregnancy.
  ///
  /// In ar, this message translates to:
  /// **'الحمل والإرضاع'**
  String get medGroupPregnancy;

  /// No description provided for @condHypertension.
  ///
  /// In ar, this message translates to:
  /// **'ارتفاع الضغط'**
  String get condHypertension;

  /// No description provided for @condHeartDisease.
  ///
  /// In ar, this message translates to:
  /// **'مرض قلبي'**
  String get condHeartDisease;

  /// No description provided for @condValveOrEndocarditis.
  ///
  /// In ar, this message translates to:
  /// **'صمام صناعي أو التهاب شغاف سابق'**
  String get condValveOrEndocarditis;

  /// No description provided for @condCongenitalHeart.
  ///
  /// In ar, this message translates to:
  /// **'عيب قلبي خلقي'**
  String get condCongenitalHeart;

  /// No description provided for @condPacemakerArrhythmia.
  ///
  /// In ar, this message translates to:
  /// **'ناظم قلب أو اضطراب نظم'**
  String get condPacemakerArrhythmia;

  /// No description provided for @condStroke.
  ///
  /// In ar, this message translates to:
  /// **'سكتة دماغية سابقة'**
  String get condStroke;

  /// No description provided for @condAnticoagulant.
  ///
  /// In ar, this message translates to:
  /// **'مميعات دم'**
  String get condAnticoagulant;

  /// No description provided for @condAntiplatelet.
  ///
  /// In ar, this message translates to:
  /// **'أسبرين أو مضاد صفيحات'**
  String get condAntiplatelet;

  /// No description provided for @condBleedingDisorder.
  ///
  /// In ar, this message translates to:
  /// **'اضطراب نزف'**
  String get condBleedingDisorder;

  /// No description provided for @condAnemia.
  ///
  /// In ar, this message translates to:
  /// **'فقر دم أو تلاسيميا'**
  String get condAnemia;

  /// No description provided for @condDiabetes.
  ///
  /// In ar, this message translates to:
  /// **'سكري'**
  String get condDiabetes;

  /// No description provided for @condThyroid.
  ///
  /// In ar, this message translates to:
  /// **'أمراض الغدة الدرقية'**
  String get condThyroid;

  /// No description provided for @condLongTermSteroids.
  ///
  /// In ar, this message translates to:
  /// **'كورتيزون لمدة طويلة'**
  String get condLongTermSteroids;

  /// No description provided for @condAsthma.
  ///
  /// In ar, this message translates to:
  /// **'ربو'**
  String get condAsthma;

  /// No description provided for @condChronicLung.
  ///
  /// In ar, this message translates to:
  /// **'مرض رئوي مزمن'**
  String get condChronicLung;

  /// No description provided for @condTuberculosis.
  ///
  /// In ar, this message translates to:
  /// **'سل'**
  String get condTuberculosis;

  /// No description provided for @condKidneyDisease.
  ///
  /// In ar, this message translates to:
  /// **'قصور كلوي أو غسيل'**
  String get condKidneyDisease;

  /// No description provided for @condLiverDisease.
  ///
  /// In ar, this message translates to:
  /// **'مرض كبدي أو يرقان'**
  String get condLiverDisease;

  /// No description provided for @condEpilepsy.
  ///
  /// In ar, this message translates to:
  /// **'صرع'**
  String get condEpilepsy;

  /// No description provided for @condPsychiatric.
  ///
  /// In ar, this message translates to:
  /// **'أدوية نفسية'**
  String get condPsychiatric;

  /// No description provided for @condAntiresorptive.
  ///
  /// In ar, this message translates to:
  /// **'أدوية هشاشة العظام'**
  String get condAntiresorptive;

  /// No description provided for @condHeadNeckRadiotherapy.
  ///
  /// In ar, this message translates to:
  /// **'أشعة على الرأس أو العنق'**
  String get condHeadNeckRadiotherapy;

  /// No description provided for @condChemotherapy.
  ///
  /// In ar, this message translates to:
  /// **'علاج كيميائي حالي'**
  String get condChemotherapy;

  /// No description provided for @condImmunosuppression.
  ///
  /// In ar, this message translates to:
  /// **'ضعف مناعة أو زرع عضو'**
  String get condImmunosuppression;

  /// No description provided for @condJointReplacement.
  ///
  /// In ar, this message translates to:
  /// **'مفصل صناعي'**
  String get condJointReplacement;

  /// No description provided for @condHepatitis.
  ///
  /// In ar, this message translates to:
  /// **'التهاب كبد B أو C'**
  String get condHepatitis;

  /// No description provided for @condHiv.
  ///
  /// In ar, this message translates to:
  /// **'نقص المناعة المكتسب'**
  String get condHiv;

  /// No description provided for @condAllergyPenicillin.
  ///
  /// In ar, this message translates to:
  /// **'حساسية البنسلين'**
  String get condAllergyPenicillin;

  /// No description provided for @condAllergyLocalAnesthetic.
  ///
  /// In ar, this message translates to:
  /// **'حساسية المخدر الموضعي'**
  String get condAllergyLocalAnesthetic;

  /// No description provided for @condAllergyNsaid.
  ///
  /// In ar, this message translates to:
  /// **'حساسية المسكنات'**
  String get condAllergyNsaid;

  /// No description provided for @condAllergyLatex.
  ///
  /// In ar, this message translates to:
  /// **'حساسية اللاتكس'**
  String get condAllergyLatex;

  /// No description provided for @condAllergyOther.
  ///
  /// In ar, this message translates to:
  /// **'حساسية أخرى'**
  String get condAllergyOther;

  /// No description provided for @condPregnancy.
  ///
  /// In ar, this message translates to:
  /// **'حمل'**
  String get condPregnancy;

  /// No description provided for @condBreastfeeding.
  ///
  /// In ar, this message translates to:
  /// **'إرضاع'**
  String get condBreastfeeding;

  /// No description provided for @condSmoking.
  ///
  /// In ar, this message translates to:
  /// **'تدخين'**
  String get condSmoking;

  /// No description provided for @condPriorComplication.
  ///
  /// In ar, this message translates to:
  /// **'مضاعفات سابقة مع التخدير أو القلع'**
  String get condPriorComplication;

  /// No description provided for @condRheumaticFever.
  ///
  /// In ar, this message translates to:
  /// **'حمى روماتيزمية'**
  String get condRheumaticFever;

  /// No description provided for @condChestPainDyspnea.
  ///
  /// In ar, this message translates to:
  /// **'ألم صدر أو ضيق نفس'**
  String get condChestPainDyspnea;

  /// No description provided for @condAnkleSwelling.
  ///
  /// In ar, this message translates to:
  /// **'تورم الكاحلين'**
  String get condAnkleSwelling;

  /// No description provided for @condHayFever.
  ///
  /// In ar, this message translates to:
  /// **'حمى القش'**
  String get condHayFever;

  /// No description provided for @condChronicCough.
  ///
  /// In ar, this message translates to:
  /// **'سعال مزمن أو نفث دم'**
  String get condChronicCough;

  /// No description provided for @condPepticUlcer.
  ///
  /// In ar, this message translates to:
  /// **'قرحة معدية'**
  String get condPepticUlcer;

  /// No description provided for @condArthritis.
  ///
  /// In ar, this message translates to:
  /// **'التهاب مفاصل'**
  String get condArthritis;

  /// No description provided for @condSkinDisease.
  ///
  /// In ar, this message translates to:
  /// **'أمراض جلدية'**
  String get condSkinDisease;

  /// No description provided for @condTumourHistory.
  ///
  /// In ar, this message translates to:
  /// **'ورم أو سرطان سابق'**
  String get condTumourHistory;

  /// No description provided for @condSyphilis.
  ///
  /// In ar, this message translates to:
  /// **'الزهري'**
  String get condSyphilis;

  /// No description provided for @condBleedAfterExtraction.
  ///
  /// In ar, this message translates to:
  /// **'نزف غير طبيعي بعد قلع أو جراحة'**
  String get condBleedAfterExtraction;

  /// No description provided for @condEasyBruising.
  ///
  /// In ar, this message translates to:
  /// **'كدمات بسهولة'**
  String get condEasyBruising;

  /// No description provided for @condNitroglycerin.
  ///
  /// In ar, this message translates to:
  /// **'نتروغليسرين'**
  String get condNitroglycerin;

  /// No description provided for @condInsulin.
  ///
  /// In ar, this message translates to:
  /// **'إنسولين'**
  String get condInsulin;

  /// No description provided for @condHeartDrug.
  ///
  /// In ar, this message translates to:
  /// **'أدوية القلب'**
  String get condHeartDrug;

  /// No description provided for @condSedative.
  ///
  /// In ar, this message translates to:
  /// **'مهدئات'**
  String get condSedative;

  /// No description provided for @condAllergySulfa.
  ///
  /// In ar, this message translates to:
  /// **'حساسية السلفا'**
  String get condAllergySulfa;

  /// No description provided for @condAllergyIodine.
  ///
  /// In ar, this message translates to:
  /// **'حساسية اليود'**
  String get condAllergyIodine;

  /// No description provided for @condAllergyCodeineHypnotic.
  ///
  /// In ar, this message translates to:
  /// **'حساسية الكوديين أو المنومات'**
  String get condAllergyCodeineHypnotic;

  /// No description provided for @condAllergySevere.
  ///
  /// In ar, this message translates to:
  /// **'حساسية دوائية شديدة'**
  String get condAllergySevere;

  /// No description provided for @condUnderTreatment.
  ///
  /// In ar, this message translates to:
  /// **'يتلقى علاجًا طبيًا حاليًا'**
  String get condUnderTreatment;

  /// No description provided for @condSeriousIllness.
  ///
  /// In ar, this message translates to:
  /// **'مرض خطير سابق'**
  String get condSeriousIllness;

  /// No description provided for @condPossiblePregnancy.
  ///
  /// In ar, this message translates to:
  /// **'احتمال حمل'**
  String get condPossiblePregnancy;

  /// No description provided for @condReviewWithDoctor.
  ///
  /// In ar, this message translates to:
  /// **'يتطلب مراجعة الطبيب'**
  String get condReviewWithDoctor;

  /// No description provided for @arrivalStatusBooked.
  ///
  /// In ar, this message translates to:
  /// **'محجوز'**
  String get arrivalStatusBooked;

  /// No description provided for @arrivalStatusArrived.
  ///
  /// In ar, this message translates to:
  /// **'وصل'**
  String get arrivalStatusArrived;

  /// No description provided for @arrivalStatusCancelled.
  ///
  /// In ar, this message translates to:
  /// **'ملغى'**
  String get arrivalStatusCancelled;

  /// No description provided for @arrivalStatusNoShow.
  ///
  /// In ar, this message translates to:
  /// **'لم يحضر'**
  String get arrivalStatusNoShow;

  /// No description provided for @treatCheckup.
  ///
  /// In ar, this message translates to:
  /// **'فحص'**
  String get treatCheckup;

  /// No description provided for @treatCleaning.
  ///
  /// In ar, this message translates to:
  /// **'تنظيف'**
  String get treatCleaning;

  /// No description provided for @treatFilling.
  ///
  /// In ar, this message translates to:
  /// **'حشوة'**
  String get treatFilling;

  /// No description provided for @treatExtraction.
  ///
  /// In ar, this message translates to:
  /// **'خلع'**
  String get treatExtraction;

  /// No description provided for @treatRootCanal.
  ///
  /// In ar, this message translates to:
  /// **'علاج عصب'**
  String get treatRootCanal;

  /// No description provided for @reasonProsthodontics.
  ///
  /// In ar, this message translates to:
  /// **'تركيبات'**
  String get reasonProsthodontics;

  /// No description provided for @treatOrthodontics.
  ///
  /// In ar, this message translates to:
  /// **'تقويم'**
  String get treatOrthodontics;

  /// No description provided for @reasonEmergency.
  ///
  /// In ar, this message translates to:
  /// **'ألم طارئ'**
  String get reasonEmergency;

  /// No description provided for @reasonFollowUp.
  ///
  /// In ar, this message translates to:
  /// **'متابعة'**
  String get reasonFollowUp;

  /// No description provided for @treatCrown.
  ///
  /// In ar, this message translates to:
  /// **'تاج'**
  String get treatCrown;

  /// No description provided for @treatBridge.
  ///
  /// In ar, this message translates to:
  /// **'جسر'**
  String get treatBridge;

  /// No description provided for @procDenture.
  ///
  /// In ar, this message translates to:
  /// **'طقم'**
  String get procDenture;

  /// No description provided for @procXray.
  ///
  /// In ar, this message translates to:
  /// **'أشعة'**
  String get procXray;

  /// No description provided for @procConsultation.
  ///
  /// In ar, this message translates to:
  /// **'استشارة'**
  String get procConsultation;

  /// No description provided for @toothStateSound.
  ///
  /// In ar, this message translates to:
  /// **'سليم'**
  String get toothStateSound;

  /// No description provided for @toothPluralSound.
  ///
  /// In ar, this message translates to:
  /// **'سليم'**
  String get toothPluralSound;

  /// No description provided for @toothStateCaries.
  ///
  /// In ar, this message translates to:
  /// **'نخر'**
  String get toothStateCaries;

  /// No description provided for @toothPluralCaries.
  ///
  /// In ar, this message translates to:
  /// **'نخور'**
  String get toothPluralCaries;

  /// No description provided for @toothStateFilled.
  ///
  /// In ar, this message translates to:
  /// **'محشو'**
  String get toothStateFilled;

  /// No description provided for @toothPluralFilled.
  ///
  /// In ar, this message translates to:
  /// **'محشو'**
  String get toothPluralFilled;

  /// No description provided for @toothStateRootCanal.
  ///
  /// In ar, this message translates to:
  /// **'معالجة جذور'**
  String get toothStateRootCanal;

  /// No description provided for @toothPluralRootCanal.
  ///
  /// In ar, this message translates to:
  /// **'معالجة جذور'**
  String get toothPluralRootCanal;

  /// No description provided for @toothPluralCrown.
  ///
  /// In ar, this message translates to:
  /// **'تيجان'**
  String get toothPluralCrown;

  /// No description provided for @toothPluralBridge.
  ///
  /// In ar, this message translates to:
  /// **'جسور'**
  String get toothPluralBridge;

  /// No description provided for @toothStateImplant.
  ///
  /// In ar, this message translates to:
  /// **'زرعة'**
  String get toothStateImplant;

  /// No description provided for @toothPluralImplant.
  ///
  /// In ar, this message translates to:
  /// **'زرعات'**
  String get toothPluralImplant;

  /// No description provided for @toothStateMissing.
  ///
  /// In ar, this message translates to:
  /// **'مفقود'**
  String get toothStateMissing;

  /// No description provided for @toothPluralMissing.
  ///
  /// In ar, this message translates to:
  /// **'مفقود'**
  String get toothPluralMissing;

  /// No description provided for @toothStateExtractionNeeded.
  ///
  /// In ar, this message translates to:
  /// **'يحتاج قلع'**
  String get toothStateExtractionNeeded;

  /// No description provided for @toothPluralExtractionNeeded.
  ///
  /// In ar, this message translates to:
  /// **'يحتاج قلع'**
  String get toothPluralExtractionNeeded;

  /// No description provided for @toothStateFractured.
  ///
  /// In ar, this message translates to:
  /// **'مكسور'**
  String get toothStateFractured;

  /// No description provided for @toothPluralFractured.
  ///
  /// In ar, this message translates to:
  /// **'مكسور'**
  String get toothPluralFractured;

  /// No description provided for @toothStateImpacted.
  ///
  /// In ar, this message translates to:
  /// **'مطمور'**
  String get toothStateImpacted;

  /// No description provided for @toothPluralImpacted.
  ///
  /// In ar, this message translates to:
  /// **'مطمور'**
  String get toothPluralImpacted;

  /// No description provided for @surfaceMesial.
  ///
  /// In ar, this message translates to:
  /// **'إنسي'**
  String get surfaceMesial;

  /// No description provided for @surfaceDistal.
  ///
  /// In ar, this message translates to:
  /// **'وحشي'**
  String get surfaceDistal;

  /// No description provided for @surfaceOcclusal.
  ///
  /// In ar, this message translates to:
  /// **'إطباقي أو قاطع'**
  String get surfaceOcclusal;

  /// No description provided for @surfaceBuccal.
  ///
  /// In ar, this message translates to:
  /// **'دهليزي أو شفوي'**
  String get surfaceBuccal;

  /// No description provided for @surfaceLingual.
  ///
  /// In ar, this message translates to:
  /// **'لساني أو حنكي'**
  String get surfaceLingual;

  /// No description provided for @currencySypName.
  ///
  /// In ar, this message translates to:
  /// **'ليرة سورية'**
  String get currencySypName;

  /// No description provided for @currencySypSymbol.
  ///
  /// In ar, this message translates to:
  /// **'ل.س'**
  String get currencySypSymbol;

  /// No description provided for @currencyUsdName.
  ///
  /// In ar, this message translates to:
  /// **'دولار'**
  String get currencyUsdName;

  /// No description provided for @payMethodCash.
  ///
  /// In ar, this message translates to:
  /// **'نقدًا'**
  String get payMethodCash;

  /// No description provided for @payMethodCard.
  ///
  /// In ar, this message translates to:
  /// **'بطاقة'**
  String get payMethodCard;

  /// No description provided for @payMethodTransfer.
  ///
  /// In ar, this message translates to:
  /// **'حوالة'**
  String get payMethodTransfer;

  /// No description provided for @payMethodWallet.
  ///
  /// In ar, this message translates to:
  /// **'محفظة إلكترونية'**
  String get payMethodWallet;

  /// No description provided for @reasonWhitening.
  ///
  /// In ar, this message translates to:
  /// **'تبييض'**
  String get reasonWhitening;

  /// No description provided for @reasonImplant.
  ///
  /// In ar, this message translates to:
  /// **'زراعة'**
  String get reasonImplant;

  /// No description provided for @quadrantUpperRight.
  ///
  /// In ar, this message translates to:
  /// **'أعلى يمين المريض'**
  String get quadrantUpperRight;

  /// No description provided for @quadrantUpperLeft.
  ///
  /// In ar, this message translates to:
  /// **'أعلى يسار المريض'**
  String get quadrantUpperLeft;

  /// No description provided for @quadrantLowerLeft.
  ///
  /// In ar, this message translates to:
  /// **'أسفل يسار المريض'**
  String get quadrantLowerLeft;

  /// No description provided for @quadrantLowerRight.
  ///
  /// In ar, this message translates to:
  /// **'أسفل يمين المريض'**
  String get quadrantLowerRight;

  /// No description provided for @balanceNone.
  ///
  /// In ar, this message translates to:
  /// **'لا رصيد'**
  String get balanceNone;

  /// No description provided for @balanceOwes.
  ///
  /// In ar, this message translates to:
  /// **'عليه {amount}'**
  String balanceOwes(String amount);

  /// No description provided for @balanceCredit.
  ///
  /// In ar, this message translates to:
  /// **'له {amount}'**
  String balanceCredit(String amount);

  /// No description provided for @weekdayMonday.
  ///
  /// In ar, this message translates to:
  /// **'الاثنين'**
  String get weekdayMonday;

  /// No description provided for @weekdayTuesday.
  ///
  /// In ar, this message translates to:
  /// **'الثلاثاء'**
  String get weekdayTuesday;

  /// No description provided for @weekdayWednesday.
  ///
  /// In ar, this message translates to:
  /// **'الأربعاء'**
  String get weekdayWednesday;

  /// No description provided for @weekdayThursday.
  ///
  /// In ar, this message translates to:
  /// **'الخميس'**
  String get weekdayThursday;

  /// No description provided for @weekdayFriday.
  ///
  /// In ar, this message translates to:
  /// **'الجمعة'**
  String get weekdayFriday;

  /// No description provided for @weekdaySaturday.
  ///
  /// In ar, this message translates to:
  /// **'السبت'**
  String get weekdaySaturday;

  /// No description provided for @weekdaySunday.
  ///
  /// In ar, this message translates to:
  /// **'الأحد'**
  String get weekdaySunday;

  /// No description provided for @incompleteTag.
  ///
  /// In ar, this message translates to:
  /// **'ناقص'**
  String get incompleteTag;

  /// No description provided for @assistantLeaveTitle.
  ///
  /// In ar, this message translates to:
  /// **'العودة إلى قائمة المواعيد؟'**
  String get assistantLeaveTitle;

  /// No description provided for @assistantLeaveBody.
  ///
  /// In ar, this message translates to:
  /// **'ستُغلق الشاشات المفتوحة، وما لم يُحفظ فيها لن يُحفظ.'**
  String get assistantLeaveBody;

  /// No description provided for @assistantLeaveStay.
  ///
  /// In ar, this message translates to:
  /// **'البقاء هنا'**
  String get assistantLeaveStay;

  /// No description provided for @assistantLeaveReturn.
  ///
  /// In ar, this message translates to:
  /// **'العودة'**
  String get assistantLeaveReturn;

  /// No description provided for @apptActionArrived.
  ///
  /// In ar, this message translates to:
  /// **'وصل'**
  String get apptActionArrived;

  /// No description provided for @apptActionLateArrival.
  ///
  /// In ar, this message translates to:
  /// **'وصل متأخرًا'**
  String get apptActionLateArrival;

  /// No description provided for @apptActionNoShow.
  ///
  /// In ar, this message translates to:
  /// **'لم يحضر'**
  String get apptActionNoShow;

  /// No description provided for @apptActionReschedule.
  ///
  /// In ar, this message translates to:
  /// **'تغيير الوقت'**
  String get apptActionReschedule;

  /// No description provided for @apptActionCancel.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الموعد'**
  String get apptActionCancel;

  /// No description provided for @apptActionRestore.
  ///
  /// In ar, this message translates to:
  /// **'إرجاع إلى «محجوز»'**
  String get apptActionRestore;

  /// No description provided for @apptVisitDone.
  ///
  /// In ar, this message translates to:
  /// **'تمت المراجعة'**
  String get apptVisitDone;

  /// No description provided for @apptActionsTooltip.
  ///
  /// In ar, this message translates to:
  /// **'إجراءات الموعد'**
  String get apptActionsTooltip;

  /// No description provided for @apptArrivedNotice.
  ///
  /// In ar, this message translates to:
  /// **'{name}: سُجّل الوصول.'**
  String apptArrivedNotice(String name);

  /// No description provided for @apptNoShowNotice.
  ///
  /// In ar, this message translates to:
  /// **'{name}: سُجّل أنه لم يحضر.'**
  String apptNoShowNotice(String name);

  /// No description provided for @apptCancelledNotice.
  ///
  /// In ar, this message translates to:
  /// **'{name}: أُلغي الموعد.'**
  String apptCancelledNotice(String name);

  /// No description provided for @apptRebookedNotice.
  ///
  /// In ar, this message translates to:
  /// **'{name}: عاد الموعد «محجوزًا».'**
  String apptRebookedNotice(String name);

  /// No description provided for @apptUndo.
  ///
  /// In ar, this message translates to:
  /// **'تراجع'**
  String get apptUndo;

  /// No description provided for @apptStatusChangeFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تغيير حالة الموعد. حاول مجددًا.'**
  String get apptStatusChangeFailed;

  /// No description provided for @apptUndone.
  ///
  /// In ar, this message translates to:
  /// **'تم التراجع.'**
  String get apptUndone;

  /// No description provided for @apptUndoFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر التراجع. غيّر الحالة من قائمة الموعد.'**
  String get apptUndoFailed;

  /// No description provided for @apptCancelTitle.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء موعد {name}؟'**
  String apptCancelTitle(String name);

  /// No description provided for @apptCancelReasonOptional.
  ///
  /// In ar, this message translates to:
  /// **'سبب الإلغاء (اختياري)'**
  String get apptCancelReasonOptional;

  /// No description provided for @apptCancelRescheduleHint.
  ///
  /// In ar, this message translates to:
  /// **'إن كان المريض سيأتي في وقت آخر، فغيّر الوقت بدل الإلغاء.'**
  String get apptCancelRescheduleHint;

  /// No description provided for @apptRescheduleInstead.
  ///
  /// In ar, this message translates to:
  /// **'تغيير الوقت بدلًا من ذلك'**
  String get apptRescheduleInstead;

  /// No description provided for @apptMovedNotice.
  ///
  /// In ar, this message translates to:
  /// **'{name}: الموعد الجديد {date} · {time}'**
  String apptMovedNotice(String name, String date, String time);

  /// No description provided for @apptRescheduleFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تغيير الوقت. حاول مجددًا.'**
  String get apptRescheduleFailed;

  /// No description provided for @apptRescheduleTitle.
  ///
  /// In ar, this message translates to:
  /// **'تغيير وقت الموعد'**
  String get apptRescheduleTitle;

  /// No description provided for @apptCurrentTime.
  ///
  /// In ar, this message translates to:
  /// **'الموعد الحالي: {date} · {time}'**
  String apptCurrentTime(String date, String time);

  /// No description provided for @apptTimeKeptHint.
  ///
  /// In ar, this message translates to:
  /// **'لم يُذكر وقت، فأبقيتُ الوقت الحالي. غيّره إن لزم.'**
  String get apptTimeKeptHint;

  /// No description provided for @apptSaveNewTime.
  ///
  /// In ar, this message translates to:
  /// **'حفظ الوقت الجديد'**
  String get apptSaveNewTime;

  /// No description provided for @apptNoneForDay.
  ///
  /// In ar, this message translates to:
  /// **'لم أجد موعدًا لهذا المريض في ذلك اليوم.'**
  String get apptNoneForDay;

  /// No description provided for @apptNoBookedToReschedule.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد موعد محجوز لهذا المريض لتغيير وقته.'**
  String get apptNoBookedToReschedule;

  /// No description provided for @apptAlreadyStatus.
  ///
  /// In ar, this message translates to:
  /// **'مسجّل «{status}» مسبقًا.'**
  String apptAlreadyStatus(String status);

  /// No description provided for @apptDayNotCome.
  ///
  /// In ar, this message translates to:
  /// **'لم يحن يوم هذا الموعد بعد.'**
  String get apptDayNotCome;

  /// No description provided for @apptChangeNotAllowed.
  ///
  /// In ar, this message translates to:
  /// **'لا يمكن هذا التغيير وحالة الموعد «{status}».'**
  String apptChangeNotAllowed(String status);

  /// No description provided for @apptStatusSheetTitle.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد حالة الموعد'**
  String get apptStatusSheetTitle;

  /// No description provided for @apptStatusSheetHint.
  ///
  /// In ar, this message translates to:
  /// **'جهّزه المساعد، ولن يُحفظ حتى تضغط زر التأكيد.'**
  String get apptStatusSheetHint;

  /// No description provided for @apptConfirmAction.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد: {action}'**
  String apptConfirmAction(String action);

  /// No description provided for @apptNoneYet.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد مواعيد بعد.'**
  String get apptNoneYet;

  /// No description provided for @apptUpcoming.
  ///
  /// In ar, this message translates to:
  /// **'القادمة'**
  String get apptUpcoming;

  /// No description provided for @apptPast.
  ///
  /// In ar, this message translates to:
  /// **'السابقة'**
  String get apptPast;

  /// No description provided for @apptShowAllPast.
  ///
  /// In ar, this message translates to:
  /// **'عرض كل المواعيد السابقة ({count})'**
  String apptShowAllPast(int count);

  /// No description provided for @todayNoneThisDay.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد مواعيد في هذا اليوم.'**
  String get todayNoneThisDay;

  /// No description provided for @todayNoneWithStatus.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد مواعيد بهذه الحالة.'**
  String get todayNoneWithStatus;

  /// No description provided for @todayListTitle.
  ///
  /// In ar, this message translates to:
  /// **'قائمة المواعيد'**
  String get todayListTitle;

  /// No description provided for @todayClinicTitle.
  ///
  /// In ar, this message translates to:
  /// **'مواعيد العيادة'**
  String get todayClinicTitle;

  /// No description provided for @todayPreviousWeek.
  ///
  /// In ar, this message translates to:
  /// **'الأسبوع السابق'**
  String get todayPreviousWeek;

  /// No description provided for @todayNextWeek.
  ///
  /// In ar, this message translates to:
  /// **'الأسبوع التالي'**
  String get todayNextWeek;

  /// No description provided for @bookingFieldName.
  ///
  /// In ar, this message translates to:
  /// **'الاسم'**
  String get bookingFieldName;

  /// No description provided for @bookingFieldPhone.
  ///
  /// In ar, this message translates to:
  /// **'الهاتف'**
  String get bookingFieldPhone;

  /// No description provided for @bookingNewPatientNamed.
  ///
  /// In ar, this message translates to:
  /// **'مريض جديد {name}'**
  String bookingNewPatientNamed(String name);

  /// No description provided for @bookingFieldReason.
  ///
  /// In ar, this message translates to:
  /// **'سبب المراجعة'**
  String get bookingFieldReason;

  /// No description provided for @bookingFieldNote.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة الموعد'**
  String get bookingFieldNote;

  /// No description provided for @visitSessionLine.
  ///
  /// In ar, this message translates to:
  /// **'المراجعة {number} من {total} · {description}'**
  String visitSessionLine(int number, int total, String description);

  /// No description provided for @visitSessionLineTooth.
  ///
  /// In ar, this message translates to:
  /// **'المراجعة {number} من {total} · {description} · السن {tooth}'**
  String visitSessionLineTooth(
    int number,
    int total,
    String description,
    String tooth,
  );

  /// No description provided for @visitPaySessionShare.
  ///
  /// In ar, this message translates to:
  /// **'حصة المراجعة: {amount}'**
  String visitPaySessionShare(String amount);

  /// No description provided for @visitPaidNothing.
  ///
  /// In ar, this message translates to:
  /// **'لم يدفع الآن'**
  String get visitPaidNothing;

  /// No description provided for @visitPaidFromCredit.
  ///
  /// In ar, this message translates to:
  /// **'مسدَّد من رصيد المريض السابق.'**
  String get visitPaidFromCredit;

  /// No description provided for @statsThisWeek.
  ///
  /// In ar, this message translates to:
  /// **'هذا الأسبوع'**
  String get statsThisWeek;

  /// No description provided for @statsThisMonth.
  ///
  /// In ar, this message translates to:
  /// **'هذا الشهر'**
  String get statsThisMonth;

  /// No description provided for @statsLastMonth.
  ///
  /// In ar, this message translates to:
  /// **'الشهر الماضي'**
  String get statsLastMonth;

  /// No description provided for @statsCustomRange.
  ///
  /// In ar, this message translates to:
  /// **'فترة محددة'**
  String get statsCustomRange;

  /// No description provided for @filesPdfOrImage.
  ///
  /// In ar, this message translates to:
  /// **'PDF أو صورة'**
  String get filesPdfOrImage;

  /// No description provided for @filesSizeMegabytes.
  ///
  /// In ar, this message translates to:
  /// **'{size} م.ب'**
  String filesSizeMegabytes(String size);

  /// No description provided for @filesSizeKilobytes.
  ///
  /// In ar, this message translates to:
  /// **'{size} ك.ب'**
  String filesSizeKilobytes(int size);

  /// No description provided for @assistantAssumedHint.
  ///
  /// In ar, this message translates to:
  /// **'افتراضي من المساعد — تحقّق منه'**
  String get assistantAssumedHint;

  /// No description provided for @assistantSuggestedHint.
  ///
  /// In ar, this message translates to:
  /// **'مقترح من المساعد'**
  String get assistantSuggestedHint;

  /// No description provided for @assistantReplaceTitle.
  ///
  /// In ar, this message translates to:
  /// **'استبدال ما كتبته؟'**
  String get assistantReplaceTitle;

  /// No description provided for @assistantReplaceIntro.
  ///
  /// In ar, this message translates to:
  /// **'اقترح المساعد قيمًا مختلفة عمّا أدخلته:'**
  String get assistantReplaceIntro;

  /// No description provided for @assistantChangeLine.
  ///
  /// In ar, this message translates to:
  /// **'{label}: «{current}» ← «{proposed}»'**
  String assistantChangeLine(String label, String current, String proposed);

  /// No description provided for @assistantKeepMine.
  ///
  /// In ar, this message translates to:
  /// **'إبقاء ما كتبته'**
  String get assistantKeepMine;

  /// No description provided for @assistantReplace.
  ///
  /// In ar, this message translates to:
  /// **'استبدال'**
  String get assistantReplace;

  /// No description provided for @speechUnavailableInBuild.
  ///
  /// In ar, this message translates to:
  /// **'التعرّف الصوتي غير متاح في هذه النسخة.'**
  String get speechUnavailableInBuild;

  /// No description provided for @speechMicGranted.
  ///
  /// In ar, this message translates to:
  /// **'تم السماح بالميكروفون. اضغط مطوّلًا مرة أخرى.'**
  String get speechMicGranted;

  /// No description provided for @speechMicDeniedApp.
  ///
  /// In ar, this message translates to:
  /// **'اسمح بالميكروفون من إعدادات التطبيق، أو أكمل يدويًا.'**
  String get speechMicDeniedApp;

  /// No description provided for @speechArabicUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'التعرّف بالعربية غير متاح على هذا الجهاز. اضغط مرة أخرى وسيُرسل الصوت إلى الخادم.'**
  String get speechArabicUnavailable;

  /// No description provided for @speechNotHeard.
  ///
  /// In ar, this message translates to:
  /// **'لم أسمع طلبًا واضحًا. حاول مرة أخرى.'**
  String get speechNotHeard;

  /// No description provided for @speechMicDeniedBrowser.
  ///
  /// In ar, this message translates to:
  /// **'اسمح بالميكروفون من إعدادات المتصفح أو الجهاز، أو أكمل يدويًا.'**
  String get speechMicDeniedBrowser;

  /// No description provided for @assistantNotUnderstoodTitle.
  ///
  /// In ar, this message translates to:
  /// **'لم أفهم'**
  String get assistantNotUnderstoodTitle;

  /// No description provided for @assistantNotUnderstoodText.
  ///
  /// In ar, this message translates to:
  /// **'لم أفهم الطلب. أعد صياغته أو أكمل يدويًا.'**
  String get assistantNotUnderstoodText;

  /// No description provided for @assistantNoServerAudio.
  ///
  /// In ar, this message translates to:
  /// **'التعرّف بالعربية غير متاح على هذا الجهاز، والخادم لا يقبل الصوت حاليًا. أكمل يدويًا.'**
  String get assistantNoServerAudio;

  /// No description provided for @assistantMicStartFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تشغيل الميكروفون. أكمل يدويًا.'**
  String get assistantMicStartFailed;

  /// No description provided for @assistantRecordingStopFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر إنهاء التسجيل. حاول مرة أخرى.'**
  String get assistantRecordingStopFailed;

  /// No description provided for @assistantNothingHeard.
  ///
  /// In ar, this message translates to:
  /// **'لم أسمع طلبًا واضحًا. اضغط مطوّلًا وتكلّم.'**
  String get assistantNothingHeard;

  /// No description provided for @assistantCanDoTitle.
  ///
  /// In ar, this message translates to:
  /// **'ماذا أستطيع أن أفعل؟'**
  String get assistantCanDoTitle;

  /// No description provided for @assistantHelpText.
  ///
  /// In ar, this message translates to:
  /// **'اضغط على الميكروفون مطوّلًا وتكلّم. أجهّز لك الشاشة وتراجعها أنت وتحفظ. اضغط مثالًا لتجربته:'**
  String get assistantHelpText;

  /// No description provided for @assistantScreenChanged.
  ///
  /// In ar, this message translates to:
  /// **'تغيّرت الشاشة أثناء التحليل، فلم أفتح شيئًا. أعد الطلب إن لزم.'**
  String get assistantScreenChanged;

  /// No description provided for @assistantUnfinishedTitle.
  ///
  /// In ar, this message translates to:
  /// **'لم أكمل الطلب'**
  String get assistantUnfinishedTitle;

  /// No description provided for @assistantWhichPatient.
  ///
  /// In ar, this message translates to:
  /// **'أي مريض تقصد؟'**
  String get assistantWhichPatient;

  /// No description provided for @assistantWhatMean.
  ///
  /// In ar, this message translates to:
  /// **'ماذا تقصد؟'**
  String get assistantWhatMean;

  /// No description provided for @assistantRepeatRequest.
  ///
  /// In ar, this message translates to:
  /// **'أعد الطلب بصوتك أو اكتبه من فضلك.'**
  String get assistantRepeatRequest;

  /// No description provided for @assistantPartlyHeardTitle.
  ///
  /// In ar, this message translates to:
  /// **'لم أسمع الطلب كاملًا'**
  String get assistantPartlyHeardTitle;

  /// No description provided for @assistantSeveralPatients.
  ///
  /// In ar, this message translates to:
  /// **'يوجد أكثر من مريض بهذا الاسم. اختر المقصود:'**
  String get assistantSeveralPatients;

  /// No description provided for @assistantPatientNotFound.
  ///
  /// In ar, this message translates to:
  /// **'لم أجد مريضًا بهذا الاسم، ففتحت البحث.'**
  String get assistantPatientNotFound;

  /// No description provided for @assistantSimilarPatient.
  ///
  /// In ar, this message translates to:
  /// **'يوجد مريض بالاسم نفسه. تأكّد قبل الحفظ.'**
  String get assistantSimilarPatient;

  /// No description provided for @assistantShowedDay.
  ///
  /// In ar, this message translates to:
  /// **'عرضتُ مواعيد اليوم المطلوب.'**
  String get assistantShowedDay;

  /// No description provided for @assistantSearchedPatients.
  ///
  /// In ar, this message translates to:
  /// **'بحثتُ لك في المرضى.'**
  String get assistantSearchedPatients;

  /// No description provided for @assistantOpenedRecord.
  ///
  /// In ar, this message translates to:
  /// **'فتحتُ ملف المريض.'**
  String get assistantOpenedRecord;

  /// No description provided for @assistantOpenedMore.
  ///
  /// In ar, this message translates to:
  /// **'فتحتُ قسم المزيد.'**
  String get assistantOpenedMore;

  /// No description provided for @assistantPreparedStatus.
  ///
  /// In ar, this message translates to:
  /// **'جهّزتُ تغيير حالة الموعد. لن يُحفظ حتى تضغط زر التأكيد.'**
  String get assistantPreparedStatus;

  /// No description provided for @assistantPreparedTime.
  ///
  /// In ar, this message translates to:
  /// **'جهّزتُ الوقت الجديد. راجِعه ثم احفظ بنفسك.'**
  String get assistantPreparedTime;

  /// No description provided for @assistantPreparedScreen.
  ///
  /// In ar, this message translates to:
  /// **'جهّزتُ الشاشة. راجِع الحقول المقترحة ثم احفظ بنفسك.'**
  String get assistantPreparedScreen;

  /// No description provided for @assistantNoScreenYet.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد شاشة لهذا الطلب بعد. أكمل يدويًا.'**
  String get assistantNoScreenYet;

  /// No description provided for @assistantRequestFailedTitle.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تنفيذ الطلب'**
  String get assistantRequestFailedTitle;

  /// No description provided for @assistantListening.
  ///
  /// In ar, this message translates to:
  /// **'أستمع… {seconds} ث'**
  String assistantListening(int seconds);

  /// No description provided for @assistantPreparing.
  ///
  /// In ar, this message translates to:
  /// **'أجهّز الطلب…'**
  String get assistantPreparing;

  /// No description provided for @assistantStopAndSend.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف الاستماع وإرسال الطلب'**
  String get assistantStopAndSend;

  /// No description provided for @assistantMicLabel.
  ///
  /// In ar, this message translates to:
  /// **'المساعد الصوتي: اضغط مطوّلًا وتكلّم'**
  String get assistantMicLabel;

  /// No description provided for @assistantTypeButton.
  ///
  /// In ar, this message translates to:
  /// **'كتابة طلب للمساعد'**
  String get assistantTypeButton;

  /// No description provided for @assistantCancelListening.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الاستماع'**
  String get assistantCancelListening;

  /// No description provided for @patientSummaryAge.
  ///
  /// In ar, this message translates to:
  /// **'{age} سنة'**
  String patientSummaryAge(int age);

  /// No description provided for @patientSummaryAgeAbout.
  ///
  /// In ar, this message translates to:
  /// **'{age} سنة تقريبًا'**
  String patientSummaryAgeAbout(int age);

  /// No description provided for @attachmentCheckEmpty.
  ///
  /// In ar, this message translates to:
  /// **'الملف فارغ.'**
  String get attachmentCheckEmpty;

  /// No description provided for @attachmentCheckTooLarge.
  ///
  /// In ar, this message translates to:
  /// **'حجم الملف أكبر من 5 ميغابايت. صغّر الصورة أو اختر ملفًا أصغر.'**
  String get attachmentCheckTooLarge;

  /// No description provided for @attachmentCheckType.
  ///
  /// In ar, this message translates to:
  /// **'الأنواع المقبولة: PDF وJPG وPNG.'**
  String get attachmentCheckType;

  /// No description provided for @planStatusProposed.
  ///
  /// In ar, this message translates to:
  /// **'مقترح'**
  String get planStatusProposed;

  /// No description provided for @planStatusAccepted.
  ///
  /// In ar, this message translates to:
  /// **'متفق عليه'**
  String get planStatusAccepted;

  /// No description provided for @planStatusInProgress.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ'**
  String get planStatusInProgress;

  /// No description provided for @planStatusDone.
  ///
  /// In ar, this message translates to:
  /// **'انتهى'**
  String get planStatusDone;

  /// No description provided for @planStatusDeclined.
  ///
  /// In ar, this message translates to:
  /// **'ملغى'**
  String get planStatusDeclined;

  /// No description provided for @ledgerKindCharge.
  ///
  /// In ar, this message translates to:
  /// **'مستحق'**
  String get ledgerKindCharge;

  /// No description provided for @ledgerKindRefund.
  ///
  /// In ar, this message translates to:
  /// **'إرجاع مبلغ'**
  String get ledgerKindRefund;

  /// No description provided for @ledgerKindReversalOf.
  ///
  /// In ar, this message translates to:
  /// **'عكس {kind}'**
  String ledgerKindReversalOf(String kind);

  /// No description provided for @pinCheckLength.
  ///
  /// In ar, this message translates to:
  /// **'ثمانية أرقام بالضبط'**
  String get pinCheckLength;

  /// No description provided for @pinCheckEasy.
  ///
  /// In ar, this message translates to:
  /// **'رمز سهل التخمين، اختر أرقاماً غير متكررة أو متتابعة'**
  String get pinCheckEasy;

  /// No description provided for @pinCheckPhone.
  ///
  /// In ar, this message translates to:
  /// **'لا تستعمل رقم الهاتف نفسه'**
  String get pinCheckPhone;

  /// No description provided for @allergyReactionRash.
  ///
  /// In ar, this message translates to:
  /// **'طفح جلدي'**
  String get allergyReactionRash;

  /// No description provided for @allergyReactionSwelling.
  ///
  /// In ar, this message translates to:
  /// **'تورم'**
  String get allergyReactionSwelling;

  /// No description provided for @allergyReactionBreathing.
  ///
  /// In ar, this message translates to:
  /// **'ضيق نفس'**
  String get allergyReactionBreathing;

  /// No description provided for @allergyReactionAnaphylaxis.
  ///
  /// In ar, this message translates to:
  /// **'صدمة تحسسية'**
  String get allergyReactionAnaphylaxis;

  /// No description provided for @allergyReactionOther.
  ///
  /// In ar, this message translates to:
  /// **'تفاعل آخر'**
  String get allergyReactionOther;

  /// No description provided for @allergySeverityMild.
  ///
  /// In ar, this message translates to:
  /// **'خفيفة'**
  String get allergySeverityMild;

  /// No description provided for @allergySeverityModerate.
  ///
  /// In ar, this message translates to:
  /// **'متوسطة'**
  String get allergySeverityModerate;

  /// No description provided for @allergySeveritySevere.
  ///
  /// In ar, this message translates to:
  /// **'شديدة'**
  String get allergySeveritySevere;

  /// No description provided for @allergyRecordedUnknown.
  ///
  /// In ar, this message translates to:
  /// **'حساسية مسجّلة'**
  String get allergyRecordedUnknown;

  /// No description provided for @staffGroupPatients.
  ///
  /// In ar, this message translates to:
  /// **'المرضى والمواعيد'**
  String get staffGroupPatients;

  /// No description provided for @staffGroupPatientsHint.
  ///
  /// In ar, this message translates to:
  /// **'البحث وإضافة المرضى وحجز المواعيد وتغيير حالتها'**
  String get staffGroupPatientsHint;

  /// No description provided for @staffPermPatientsRead.
  ///
  /// In ar, this message translates to:
  /// **'رؤية المرضى'**
  String get staffPermPatientsRead;

  /// No description provided for @staffPermPatientsWrite.
  ///
  /// In ar, this message translates to:
  /// **'إضافة المرضى وتعديلهم'**
  String get staffPermPatientsWrite;

  /// No description provided for @staffPermAppointmentsRead.
  ///
  /// In ar, this message translates to:
  /// **'رؤية المواعيد'**
  String get staffPermAppointmentsRead;

  /// No description provided for @staffPermAppointmentsWrite.
  ///
  /// In ar, this message translates to:
  /// **'الحجز والتعديل'**
  String get staffPermAppointmentsWrite;

  /// No description provided for @staffGroupMedical.
  ///
  /// In ar, this message translates to:
  /// **'السجل الطبي والمراجعات'**
  String get staffGroupMedical;

  /// No description provided for @staffGroupMedicalHint.
  ///
  /// In ar, this message translates to:
  /// **'ما يخص صحة المريض وعلاجه'**
  String get staffGroupMedicalHint;

  /// No description provided for @staffPermMedicalRead.
  ///
  /// In ar, this message translates to:
  /// **'قراءة السجل الطبي والتنبيهات'**
  String get staffPermMedicalRead;

  /// No description provided for @staffPermMedicalWrite.
  ///
  /// In ar, this message translates to:
  /// **'تعديل السجل الطبي'**
  String get staffPermMedicalWrite;

  /// No description provided for @staffPermVisitsRead.
  ///
  /// In ar, this message translates to:
  /// **'قراءة المراجعات'**
  String get staffPermVisitsRead;

  /// No description provided for @staffGroupFilesHint.
  ///
  /// In ar, this message translates to:
  /// **'الصور والأشعة والمستندات'**
  String get staffGroupFilesHint;

  /// No description provided for @staffPermFilesRead.
  ///
  /// In ar, this message translates to:
  /// **'فتح الملفات'**
  String get staffPermFilesRead;

  /// No description provided for @staffPermFilesWrite.
  ///
  /// In ar, this message translates to:
  /// **'رفع الملفات'**
  String get staffPermFilesWrite;

  /// No description provided for @staffGroupMoneyHint.
  ///
  /// In ar, this message translates to:
  /// **'الأرصدة والدفعات والمصروفات. بدونه لا يصل أي رقم مالي'**
  String get staffGroupMoneyHint;

  /// No description provided for @staffPermFinanceRead.
  ///
  /// In ar, this message translates to:
  /// **'رؤية الأرصدة والدفعات'**
  String get staffPermFinanceRead;

  /// No description provided for @staffPermFinanceWrite.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الدفعات وإلغاؤها'**
  String get staffPermFinanceWrite;

  /// No description provided for @staffPermFinanceRefund.
  ///
  /// In ar, this message translates to:
  /// **'إرجاع المبالغ للمرضى'**
  String get staffPermFinanceRefund;

  /// No description provided for @staffGroupInsights.
  ///
  /// In ar, this message translates to:
  /// **'الإحصاءات والمساعد'**
  String get staffGroupInsights;

  /// No description provided for @staffGroupInsightsHint.
  ///
  /// In ar, this message translates to:
  /// **'أعداد العيادة والمساعد الذكي'**
  String get staffGroupInsightsHint;

  /// No description provided for @staffPermAssistant.
  ///
  /// In ar, this message translates to:
  /// **'المساعد الذكي'**
  String get staffPermAssistant;

  /// No description provided for @staffCustom.
  ///
  /// In ar, this message translates to:
  /// **'مخصّص'**
  String get staffCustom;

  /// No description provided for @staffCustomHint.
  ///
  /// In ar, this message translates to:
  /// **'تختار الصلاحيات واحدة واحدة'**
  String get staffCustomHint;

  /// No description provided for @staffTileTeam.
  ///
  /// In ar, this message translates to:
  /// **'الفريق'**
  String get staffTileTeam;

  /// No description provided for @staffActive.
  ///
  /// In ar, this message translates to:
  /// **'نشط'**
  String get staffActive;

  /// No description provided for @staffTileSeesMoney.
  ///
  /// In ar, this message translates to:
  /// **'يرى المال'**
  String get staffTileSeesMoney;

  /// No description provided for @staffListAll.
  ///
  /// In ar, this message translates to:
  /// **'كل الفريق'**
  String get staffListAll;

  /// No description provided for @staffListActive.
  ///
  /// In ar, this message translates to:
  /// **'النشطون'**
  String get staffListActive;

  /// No description provided for @staffListMoney.
  ///
  /// In ar, this message translates to:
  /// **'من يصله المال'**
  String get staffListMoney;

  /// No description provided for @staffEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا أحد في الفريق بعد. أضف أول موظف.'**
  String get staffEmpty;

  /// No description provided for @staffListEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا أحد في هذه القائمة.'**
  String get staffListEmpty;

  /// No description provided for @staffAllPermissions.
  ///
  /// In ar, this message translates to:
  /// **'كل الصلاحيات'**
  String get staffAllPermissions;

  /// No description provided for @staffDisabled.
  ///
  /// In ar, this message translates to:
  /// **'معطّل'**
  String get staffDisabled;

  /// No description provided for @staffEnabled.
  ///
  /// In ar, this message translates to:
  /// **'مفعّل'**
  String get staffEnabled;

  /// No description provided for @staffHasMoney.
  ///
  /// In ar, this message translates to:
  /// **'يصله المال'**
  String get staffHasMoney;

  /// No description provided for @staffNoMoney.
  ///
  /// In ar, this message translates to:
  /// **'لا يصله المال'**
  String get staffNoMoney;

  /// No description provided for @staffAccountEnabled.
  ///
  /// In ar, this message translates to:
  /// **'حساب {name} مفعّل'**
  String staffAccountEnabled(String name);

  /// No description provided for @staffPinChanged.
  ///
  /// In ar, this message translates to:
  /// **'تغيّر رمز الدخول. أخبره بالرمز الجديد مباشرة.'**
  String get staffPinChanged;

  /// No description provided for @staffPermissionsOf.
  ///
  /// In ar, this message translates to:
  /// **'صلاحيات {name}'**
  String staffPermissionsOf(String name);

  /// No description provided for @staffNewMember.
  ///
  /// In ar, this message translates to:
  /// **'موظف جديد'**
  String get staffNewMember;

  /// No description provided for @staffNameExample.
  ///
  /// In ar, this message translates to:
  /// **'مثال: رنا يوسف'**
  String get staffNameExample;

  /// No description provided for @staffPhoneHelper.
  ///
  /// In ar, this message translates to:
  /// **'هو اسم الدخول. رقم سوري يبدأ بـ 09.'**
  String get staffPhoneHelper;

  /// No description provided for @staffPhoneError.
  ///
  /// In ar, this message translates to:
  /// **'رقم موبايل سوري، مثل 0944000000'**
  String get staffPhoneError;

  /// No description provided for @staffWhatCanDo.
  ///
  /// In ar, this message translates to:
  /// **'ماذا يستطيع أن يفعل؟'**
  String get staffWhatCanDo;

  /// No description provided for @staffHideDetails.
  ///
  /// In ar, this message translates to:
  /// **'إخفاء التفاصيل'**
  String get staffHideDetails;

  /// No description provided for @staffShowDetails.
  ///
  /// In ar, this message translates to:
  /// **'عرض التفاصيل وتعديلها'**
  String get staffShowDetails;

  /// No description provided for @staffNewPinLabel.
  ///
  /// In ar, this message translates to:
  /// **'رمز الدخول الجديد'**
  String get staffNewPinLabel;

  /// No description provided for @staffSaveNewPin.
  ///
  /// In ar, this message translates to:
  /// **'حفظ الرمز الجديد'**
  String get staffSaveNewPin;

  /// No description provided for @staffSavePermissions.
  ///
  /// In ar, this message translates to:
  /// **'حفظ الصلاحيات'**
  String get staffSavePermissions;

  /// No description provided for @staffAddMember.
  ///
  /// In ar, this message translates to:
  /// **'إضافة الموظف'**
  String get staffAddMember;

  /// No description provided for @staffSuggestPin.
  ///
  /// In ar, this message translates to:
  /// **'اقترح رمزاً'**
  String get staffSuggestPin;

  /// No description provided for @staffPinHelper.
  ///
  /// In ar, this message translates to:
  /// **'رمز دائم من ثمانية أرقام. أخبره به مباشرة.'**
  String get staffPinHelper;

  /// No description provided for @staffSensitive.
  ///
  /// In ar, this message translates to:
  /// **'حساس'**
  String get staffSensitive;

  /// No description provided for @planTitleWithTooth.
  ///
  /// In ar, this message translates to:
  /// **'{description} · السن {tooth}'**
  String planTitleWithTooth(String description, String tooth);

  /// No description provided for @planChangeFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ التغيير. حاول مجددًا.'**
  String get planChangeFailed;

  /// No description provided for @planMoreVisit.
  ///
  /// In ar, this message translates to:
  /// **'مراجعة إضافية'**
  String get planMoreVisit;

  /// No description provided for @planMoreVisitHint.
  ///
  /// In ar, this message translates to:
  /// **'يحتاج العلاج مراجعة أخرى؛ الكلفة لا تتغير'**
  String get planMoreVisitHint;

  /// No description provided for @planFewerVisit.
  ///
  /// In ar, this message translates to:
  /// **'إنقاص مراجعة'**
  String get planFewerVisit;

  /// No description provided for @planFewerVisitHint.
  ///
  /// In ar, this message translates to:
  /// **'العلاج يحتاج مراجعات أقل'**
  String get planFewerVisitHint;

  /// No description provided for @planEdit.
  ///
  /// In ar, this message translates to:
  /// **'تعديل العلاج'**
  String get planEdit;

  /// No description provided for @planEditHint.
  ///
  /// In ar, this message translates to:
  /// **'الوصف، السن، الكلفة، عدد المراجعات'**
  String get planEditHint;

  /// No description provided for @planFinish.
  ///
  /// In ar, this message translates to:
  /// **'انتهى العلاج'**
  String get planFinish;

  /// No description provided for @planFinishHint.
  ///
  /// In ar, this message translates to:
  /// **'يخرج من القائمة ويبقى في السجل'**
  String get planFinishHint;

  /// No description provided for @planDecline.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء العلاج'**
  String get planDecline;

  /// No description provided for @planDeclineHint.
  ///
  /// In ar, this message translates to:
  /// **'المريض لن يكمله؛ ما سُجّل من مراجعات يبقى'**
  String get planDeclineHint;

  /// No description provided for @planVisitAdded.
  ///
  /// In ar, this message translates to:
  /// **'أُضيفت مراجعة.'**
  String get planVisitAdded;

  /// No description provided for @planVisitRemoved.
  ///
  /// In ar, this message translates to:
  /// **'أُنقصت مراجعة.'**
  String get planVisitRemoved;

  /// No description provided for @planFinished.
  ///
  /// In ar, this message translates to:
  /// **'انتهى العلاج.'**
  String get planFinished;

  /// No description provided for @planDeclined.
  ///
  /// In ar, this message translates to:
  /// **'أُلغي العلاج.'**
  String get planDeclined;

  /// No description provided for @planVisitsDone.
  ///
  /// In ar, this message translates to:
  /// **'تمّت {done} من {total} مراجعات'**
  String planVisitsDone(int done, int total);

  /// No description provided for @planVisitNext.
  ///
  /// In ar, this message translates to:
  /// **'المراجعة {number} من {total}'**
  String planVisitNext(int number, int total);

  /// No description provided for @planCostRecorded.
  ///
  /// In ar, this message translates to:
  /// **'الكلفة {cost} · سُجّلت كاملة'**
  String planCostRecorded(String cost);

  /// No description provided for @planCostRemaining.
  ///
  /// In ar, this message translates to:
  /// **'الكلفة {cost} · الباقي {remaining}'**
  String planCostRemaining(String cost, String remaining);

  /// No description provided for @planOptions.
  ///
  /// In ar, this message translates to:
  /// **'خيارات العلاج'**
  String get planOptions;

  /// No description provided for @planAnotherVisit.
  ///
  /// In ar, this message translates to:
  /// **'مراجعة أخرى'**
  String get planAnotherVisit;

  /// No description provided for @planRecordVisit.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل مراجعة'**
  String get planRecordVisit;

  /// No description provided for @planRecordVisitAmount.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل مراجعة · {amount}'**
  String planRecordVisitAmount(String amount);

  /// No description provided for @planTitleCard.
  ///
  /// In ar, this message translates to:
  /// **'خطة العلاج'**
  String get planTitleCard;

  /// No description provided for @planLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل خطة العلاج.'**
  String get planLoadFailed;

  /// No description provided for @planNoneOpenHint.
  ///
  /// In ar, this message translates to:
  /// **'لا علاج جارٍ. لعلاج يحتاج أكثر من مراجعة، أضِفه هنا بكلفته وعدد مراجعاته.'**
  String get planNoneOpenHint;

  /// No description provided for @planNoneOpen.
  ///
  /// In ar, this message translates to:
  /// **'لا علاج جارٍ.'**
  String get planNoneOpen;

  /// No description provided for @planClosedCount.
  ///
  /// In ar, this message translates to:
  /// **'علاجات منتهية أو ملغاة: {count}'**
  String planClosedCount(int count);

  /// No description provided for @planNew.
  ///
  /// In ar, this message translates to:
  /// **'علاج جديد'**
  String get planNew;

  /// No description provided for @planDescriptionMissing.
  ///
  /// In ar, this message translates to:
  /// **'اكتب ما هو العلاج، أو اختر إجراءً.'**
  String get planDescriptionMissing;

  /// No description provided for @planCostInvalid.
  ///
  /// In ar, this message translates to:
  /// **'الكلفة: اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.'**
  String get planCostInvalid;

  /// No description provided for @planSaveFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ العلاج. حاول مجددًا.'**
  String get planSaveFailed;

  /// No description provided for @planSave.
  ///
  /// In ar, this message translates to:
  /// **'حفظ العلاج'**
  String get planSave;

  /// No description provided for @planSection.
  ///
  /// In ar, this message translates to:
  /// **'العلاج'**
  String get planSection;

  /// No description provided for @planDescription.
  ///
  /// In ar, this message translates to:
  /// **'وصف العلاج'**
  String get planDescription;

  /// No description provided for @planChooseTooth.
  ///
  /// In ar, this message translates to:
  /// **'اختيار السن (اختياري)'**
  String get planChooseTooth;

  /// No description provided for @planCostSection.
  ///
  /// In ar, this message translates to:
  /// **'الكلفة والمراجعات'**
  String get planCostSection;

  /// No description provided for @planTotalCost.
  ///
  /// In ar, this message translates to:
  /// **'كلفة العلاج كاملًا'**
  String get planTotalCost;

  /// No description provided for @planVisitCount.
  ///
  /// In ar, this message translates to:
  /// **'عدد المراجعات'**
  String get planVisitCount;

  /// No description provided for @planLessVisitsTooltip.
  ///
  /// In ar, this message translates to:
  /// **'مراجعة أقل'**
  String get planLessVisitsTooltip;

  /// No description provided for @planMoreVisitsTooltip.
  ///
  /// In ar, this message translates to:
  /// **'مراجعة أكثر'**
  String get planMoreVisitsTooltip;

  /// No description provided for @planEstimateHint.
  ///
  /// In ar, this message translates to:
  /// **'العدد تقديري: تزيده أو تنقصه في أي وقت أثناء العلاج.'**
  String get planEstimateHint;

  /// No description provided for @planShareHint.
  ///
  /// In ar, this message translates to:
  /// **'حصة كل مراجعة قادمة: {share}. العدد تقديري وتغيّره في أي وقت.'**
  String planShareHint(String share);

  /// No description provided for @medicalAlertHighLabel.
  ///
  /// In ar, this message translates to:
  /// **'تنبيه طبي عالٍ: {text}'**
  String medicalAlertHighLabel(String text);

  /// No description provided for @medicalAlertLabel.
  ///
  /// In ar, this message translates to:
  /// **'تنبيه طبي: {text}'**
  String medicalAlertLabel(String text);

  /// No description provided for @medicalDetailsField.
  ///
  /// In ar, this message translates to:
  /// **'التفاصيل'**
  String get medicalDetailsField;

  /// No description provided for @patientFieldPhone.
  ///
  /// In ar, this message translates to:
  /// **'الهاتف'**
  String get patientFieldPhone;

  /// No description provided for @patientFieldAge.
  ///
  /// In ar, this message translates to:
  /// **'العمر'**
  String get patientFieldAge;

  /// No description provided for @patientFieldArea.
  ///
  /// In ar, this message translates to:
  /// **'المنطقة'**
  String get patientFieldArea;

  /// No description provided for @patientFieldNotes.
  ///
  /// In ar, this message translates to:
  /// **'الملاحظات'**
  String get patientFieldNotes;

  /// No description provided for @patientFieldSex.
  ///
  /// In ar, this message translates to:
  /// **'الجنس'**
  String get patientFieldSex;

  /// No description provided for @patientFieldReferral.
  ///
  /// In ar, this message translates to:
  /// **'كيف عرف العيادة'**
  String get patientFieldReferral;

  /// No description provided for @patientAgeYears.
  ///
  /// In ar, this message translates to:
  /// **'العمر: {years} سنة'**
  String patientAgeYears(int years);

  /// No description provided for @patientIncompleteWithPhone.
  ///
  /// In ar, this message translates to:
  /// **'ملف ناقص: أكمِل الهاتف والجنس وتاريخ الميلاد'**
  String get patientIncompleteWithPhone;

  /// No description provided for @patientIncomplete.
  ///
  /// In ar, this message translates to:
  /// **'ملف ناقص: أكمِل الجنس وتاريخ الميلاد'**
  String get patientIncomplete;

  /// No description provided for @patientBirthDateApprox.
  ///
  /// In ar, this message translates to:
  /// **'تاريخ الميلاد (تقريبي)'**
  String get patientBirthDateApprox;

  /// No description provided for @patientAddress.
  ///
  /// In ar, this message translates to:
  /// **'العنوان'**
  String get patientAddress;

  /// No description provided for @patientDetailsTitle.
  ///
  /// In ar, this message translates to:
  /// **'البيانات'**
  String get patientDetailsTitle;

  /// No description provided for @patientNoDetails.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد بيانات إضافية بعد.'**
  String get patientNoDetails;

  /// No description provided for @searchPickPatient.
  ///
  /// In ar, this message translates to:
  /// **'اختيار مريض'**
  String get searchPickPatient;

  /// No description provided for @searchFieldLabel.
  ///
  /// In ar, this message translates to:
  /// **'اسم المريض أو رقم الهاتف'**
  String get searchFieldLabel;

  /// No description provided for @searchAddPatient.
  ///
  /// In ar, this message translates to:
  /// **'إضافة مريض جديد'**
  String get searchAddPatient;

  /// No description provided for @searchFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر البحث عن المرضى.'**
  String get searchFailed;

  /// No description provided for @searchNoPatients.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد مرضى بعد.'**
  String get searchNoPatients;

  /// No description provided for @searchNoMatch.
  ///
  /// In ar, this message translates to:
  /// **'لم نجد مريضًا بهذا الاسم أو الرقم.'**
  String get searchNoMatch;

  /// No description provided for @searchAddAsNew.
  ///
  /// In ar, this message translates to:
  /// **'إضافة «{name}» كمريض جديد'**
  String searchAddAsNew(String name);

  /// No description provided for @searchPrevious.
  ///
  /// In ar, this message translates to:
  /// **'السابق'**
  String get searchPrevious;

  /// No description provided for @rxDoseOnePill.
  ///
  /// In ar, this message translates to:
  /// **'حبة واحدة'**
  String get rxDoseOnePill;

  /// No description provided for @rxDoseOneCapsule.
  ///
  /// In ar, this message translates to:
  /// **'كبسولة واحدة'**
  String get rxDoseOneCapsule;

  /// No description provided for @rxDoseRinse.
  ///
  /// In ar, this message translates to:
  /// **'مضمضة'**
  String get rxDoseRinse;

  /// No description provided for @rxFreqEvery8Hours.
  ///
  /// In ar, this message translates to:
  /// **'كل 8 ساعات'**
  String get rxFreqEvery8Hours;

  /// No description provided for @rxFreqEvery12Hours.
  ///
  /// In ar, this message translates to:
  /// **'كل 12 ساعة'**
  String get rxFreqEvery12Hours;

  /// No description provided for @rxFreqOnceDaily.
  ///
  /// In ar, this message translates to:
  /// **'مرة يوميًا'**
  String get rxFreqOnceDaily;

  /// No description provided for @rxFreqAsNeeded.
  ///
  /// In ar, this message translates to:
  /// **'عند اللزوم'**
  String get rxFreqAsNeeded;

  /// No description provided for @rxQuickDays.
  ///
  /// In ar, this message translates to:
  /// **'{days} أيام'**
  String rxQuickDays(int days);

  /// No description provided for @rxMedChlorhexidine.
  ///
  /// In ar, this message translates to:
  /// **'Chlorhexidine 0.12% غسول فم'**
  String get rxMedChlorhexidine;

  /// No description provided for @rxMedNystatin.
  ///
  /// In ar, this message translates to:
  /// **'Nystatin معلق فموي'**
  String get rxMedNystatin;

  /// No description provided for @rxMedMiconazole.
  ///
  /// In ar, this message translates to:
  /// **'Miconazole جل فموي'**
  String get rxMedMiconazole;

  /// No description provided for @rxMedAcyclovir.
  ///
  /// In ar, this message translates to:
  /// **'Acyclovir 5% كريم'**
  String get rxMedAcyclovir;

  /// No description provided for @rxMedLidocaine.
  ///
  /// In ar, this message translates to:
  /// **'Lidocaine جل موضعي'**
  String get rxMedLidocaine;

  /// No description provided for @rxMedBenzydamine.
  ///
  /// In ar, this message translates to:
  /// **'Benzydamine غسول فم'**
  String get rxMedBenzydamine;

  /// No description provided for @rxMedFluoride.
  ///
  /// In ar, this message translates to:
  /// **'Fluoride غسول فم'**
  String get rxMedFluoride;

  /// No description provided for @expense.
  ///
  /// In ar, this message translates to:
  /// **'مصروف'**
  String get expense;

  /// No description provided for @expensesTitle.
  ///
  /// In ar, this message translates to:
  /// **'الدخل والمصاريف'**
  String get expensesTitle;

  /// No description provided for @expensesOnlyTitle.
  ///
  /// In ar, this message translates to:
  /// **'المصاريف'**
  String get expensesOnlyTitle;

  /// No description provided for @expensesRowHint.
  ///
  /// In ar, this message translates to:
  /// **'ما دخل العيادة وما صُرف وما بقي'**
  String get expensesRowHint;

  /// No description provided for @expensesOnlyRowHint.
  ///
  /// In ar, this message translates to:
  /// **'ما صرفته العيادة'**
  String get expensesOnlyRowHint;

  /// No description provided for @expensesTab.
  ///
  /// In ar, this message translates to:
  /// **'المصاريف'**
  String get expensesTab;

  /// No description provided for @incomeTab.
  ///
  /// In ar, this message translates to:
  /// **'الدخل'**
  String get incomeTab;

  /// No description provided for @expensesNet.
  ///
  /// In ar, this message translates to:
  /// **'الصافي'**
  String get expensesNet;

  /// No description provided for @expensesOther.
  ///
  /// In ar, this message translates to:
  /// **'فترة محددة'**
  String get expensesOther;

  /// No description provided for @expensesMaxRange.
  ///
  /// In ar, this message translates to:
  /// **'الفترة القصوى سنة واحدة.'**
  String get expensesMaxRange;

  /// No description provided for @expensesAdd.
  ///
  /// In ar, this message translates to:
  /// **'إضافة مصروف'**
  String get expensesAdd;

  /// No description provided for @expensesNone.
  ///
  /// In ar, this message translates to:
  /// **'لا مصاريف في هذه الفترة'**
  String get expensesNone;

  /// No description provided for @incomeNone.
  ///
  /// In ar, this message translates to:
  /// **'لا دفعات في هذه الفترة'**
  String get incomeNone;

  /// No description provided for @incomeAuto.
  ///
  /// In ar, this message translates to:
  /// **'يأتي وحده من دفعات المرضى. لا تُدخل شيئًا هنا.'**
  String get incomeAuto;

  /// No description provided for @expensesLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل المصاريف.'**
  String get expensesLoadFailed;

  /// No description provided for @expensesMore.
  ///
  /// In ar, this message translates to:
  /// **'عرض المزيد'**
  String get expensesMore;

  /// No description provided for @expenseVoid.
  ///
  /// In ar, this message translates to:
  /// **'ملغى · لا يُحسب'**
  String get expenseVoid;

  /// No description provided for @incomeRefund.
  ///
  /// In ar, this message translates to:
  /// **'مبلغ مُرجَع'**
  String get incomeRefund;

  /// No description provided for @incomeReversal.
  ///
  /// In ar, this message translates to:
  /// **'عكس {kind}'**
  String incomeReversal(String kind);

  /// No description provided for @incomeReversed.
  ///
  /// In ar, this message translates to:
  /// **'عُكس لاحقًا'**
  String get incomeReversed;

  /// No description provided for @expensesWhere.
  ///
  /// In ar, this message translates to:
  /// **'أين ذهب المال؟'**
  String get expensesWhere;

  /// No description provided for @expensesCategory.
  ///
  /// In ar, this message translates to:
  /// **'التصنيف'**
  String get expensesCategory;

  /// No description provided for @expensesSum.
  ///
  /// In ar, this message translates to:
  /// **'المجموع'**
  String get expensesSum;

  /// No description provided for @expensesPerCurrency.
  ///
  /// In ar, this message translates to:
  /// **'كل عملة على حدة، دون تحويل بينهما.'**
  String get expensesPerCurrency;

  /// No description provided for @expenseNew.
  ///
  /// In ar, this message translates to:
  /// **'مصروف جديد'**
  String get expenseNew;

  /// No description provided for @expenseFix.
  ///
  /// In ar, this message translates to:
  /// **'تصحيح المصروف'**
  String get expenseFix;

  /// No description provided for @expenseOnWhat.
  ///
  /// In ar, this message translates to:
  /// **'على ماذا؟'**
  String get expenseOnWhat;

  /// No description provided for @expenseManage.
  ///
  /// In ar, this message translates to:
  /// **'إدارة التصنيفات'**
  String get expenseManage;

  /// No description provided for @expenseNewCategory.
  ///
  /// In ar, this message translates to:
  /// **'تصنيف جديد'**
  String get expenseNewCategory;

  /// No description provided for @expenseTodayIs.
  ///
  /// In ar, this message translates to:
  /// **'اليوم · {date}'**
  String expenseTodayIs(String date);

  /// No description provided for @expenseNoteLabel.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة (اختيارية)'**
  String get expenseNoteLabel;

  /// No description provided for @expenseNoteHint.
  ///
  /// In ar, this message translates to:
  /// **'لمن دُفع، أو ماذا اشتريت'**
  String get expenseNoteHint;

  /// No description provided for @expenseSave.
  ///
  /// In ar, this message translates to:
  /// **'حفظ المصروف'**
  String get expenseSave;

  /// No description provided for @expenseChooseCategory.
  ///
  /// In ar, this message translates to:
  /// **'اختر على ماذا صُرف المبلغ.'**
  String get expenseChooseCategory;

  /// No description provided for @expenseSaved.
  ///
  /// In ar, this message translates to:
  /// **'سُجّل المصروف'**
  String get expenseSaved;

  /// No description provided for @expenseFixed.
  ///
  /// In ar, this message translates to:
  /// **'صُحّح المصروف'**
  String get expenseFixed;

  /// No description provided for @expenseDetails.
  ///
  /// In ar, this message translates to:
  /// **'تفاصيل المصروف'**
  String get expenseDetails;

  /// No description provided for @expenseDate.
  ///
  /// In ar, this message translates to:
  /// **'التاريخ'**
  String get expenseDate;

  /// No description provided for @expenseNote.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة'**
  String get expenseNote;

  /// No description provided for @expenseBy.
  ///
  /// In ar, this message translates to:
  /// **'سجّله {name} · {time}'**
  String expenseBy(String name, String time);

  /// No description provided for @expenseReplaces.
  ///
  /// In ar, this message translates to:
  /// **'سُجّل تصحيحًا لمصروف ملغى.'**
  String get expenseReplaces;

  /// No description provided for @expenseFixAction.
  ///
  /// In ar, this message translates to:
  /// **'تصحيح'**
  String get expenseFixAction;

  /// No description provided for @expenseCancelAction.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء المصروف'**
  String get expenseCancelAction;

  /// No description provided for @expenseExplain.
  ///
  /// In ar, this message translates to:
  /// **'«تصحيح» يفتح النموذج معبّأً، فتغيّر الخطأ وتحفظ. لا يُحذف شيء: يبقى القيد القديم ظاهرًا بعلامة «ملغى».'**
  String get expenseExplain;

  /// No description provided for @expenseCancelTitle.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء هذا المصروف؟'**
  String get expenseCancelTitle;

  /// No description provided for @expenseCancelText.
  ///
  /// In ar, this message translates to:
  /// **'يبقى ظاهرًا بعلامة «ملغى» ولا يُحسب في المجموع. لا يمكن التراجع عن الإلغاء.'**
  String get expenseCancelText;

  /// No description provided for @expenseCancelled.
  ///
  /// In ar, this message translates to:
  /// **'أُلغي المصروف'**
  String get expenseCancelled;

  /// No description provided for @categoriesTitle.
  ///
  /// In ar, this message translates to:
  /// **'تصنيفات المصاريف'**
  String get categoriesTitle;

  /// No description provided for @categoriesHint.
  ///
  /// In ar, this message translates to:
  /// **'مثل: ضيافة'**
  String get categoriesHint;

  /// No description provided for @categoriesAdd.
  ///
  /// In ar, this message translates to:
  /// **'إضافة'**
  String get categoriesAdd;

  /// No description provided for @categoriesOwn.
  ///
  /// In ar, this message translates to:
  /// **'أضافته العيادة'**
  String get categoriesOwn;

  /// No description provided for @categoriesFixed.
  ///
  /// In ar, this message translates to:
  /// **'ثابت'**
  String get categoriesFixed;

  /// No description provided for @categoriesRemove.
  ///
  /// In ar, this message translates to:
  /// **'حذف {name}'**
  String categoriesRemove(String name);

  /// No description provided for @categoriesRemoved.
  ///
  /// In ar, this message translates to:
  /// **'حُذف «{name}»'**
  String categoriesRemoved(String name);

  /// No description provided for @categoriesUndo.
  ///
  /// In ar, this message translates to:
  /// **'تراجع'**
  String get categoriesUndo;

  /// No description provided for @categoriesFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل التصنيفات.'**
  String get categoriesFailed;

  /// No description provided for @categoriesExplain.
  ///
  /// In ar, this message translates to:
  /// **'الحذف يخفي التصنيف من الاختيارات فقط. المصاريف القديمة تبقى باسمه وتُحسب كما هي.'**
  String get categoriesExplain;

  /// No description provided for @apiAlreadyCancelled.
  ///
  /// In ar, this message translates to:
  /// **'سبق إلغاء هذا المصروف أو تصحيحه.'**
  String get apiAlreadyCancelled;

  /// No description provided for @staffPermExpensesRead.
  ///
  /// In ar, this message translates to:
  /// **'رؤية المصاريف'**
  String get staffPermExpensesRead;

  /// No description provided for @staffPermExpensesWrite.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل المصاريف وتصنيفاتها'**
  String get staffPermExpensesWrite;

  /// No description provided for @manageProcedures.
  ///
  /// In ar, this message translates to:
  /// **'إدارة الإجراءات'**
  String get manageProcedures;

  /// No description provided for @manageProceduresHint.
  ///
  /// In ar, this message translates to:
  /// **'أضف واحذف ما يظهر عند تسجيل المراجعة'**
  String get manageProceduresHint;

  /// No description provided for @manageMedicines.
  ///
  /// In ar, this message translates to:
  /// **'إدارة الأدوية'**
  String get manageMedicines;

  /// No description provided for @manageMedicinesHint.
  ///
  /// In ar, this message translates to:
  /// **'أدويتك المفضلة، جاهزة عند كتابة الوصفة'**
  String get manageMedicinesHint;

  /// No description provided for @manageOthers.
  ///
  /// In ar, this message translates to:
  /// **'قوائم أخرى'**
  String get manageOthers;

  /// No description provided for @manageOthersHint.
  ///
  /// In ar, this message translates to:
  /// **'عبارات الوصفة والأمراض وأسباب الموعد وغيرها'**
  String get manageOthersHint;

  /// No description provided for @manageDoses.
  ///
  /// In ar, this message translates to:
  /// **'عبارات الجرعة'**
  String get manageDoses;

  /// No description provided for @manageFrequencies.
  ///
  /// In ar, this message translates to:
  /// **'عبارات التكرار'**
  String get manageFrequencies;

  /// No description provided for @manageDurations.
  ///
  /// In ar, this message translates to:
  /// **'عبارات المدة'**
  String get manageDurations;

  /// No description provided for @manageDiseases.
  ///
  /// In ar, this message translates to:
  /// **'الأمراض'**
  String get manageDiseases;

  /// No description provided for @manageAllergies.
  ///
  /// In ar, this message translates to:
  /// **'أنواع الحساسية'**
  String get manageAllergies;

  /// No description provided for @manageReasons.
  ///
  /// In ar, this message translates to:
  /// **'أسباب الموعد'**
  String get manageReasons;

  /// No description provided for @manageAreas.
  ///
  /// In ar, this message translates to:
  /// **'المناطق والأحياء'**
  String get manageAreas;

  /// No description provided for @manageOccupations.
  ///
  /// In ar, this message translates to:
  /// **'المهن'**
  String get manageOccupations;

  /// No description provided for @manageRxHint.
  ///
  /// In ar, this message translates to:
  /// **'تُكتب بلمسة في الوصفة'**
  String get manageRxHint;

  /// No description provided for @manageMedicalHint.
  ///
  /// In ar, this message translates to:
  /// **'تظهر في التاريخ الطبي للمريض'**
  String get manageMedicalHint;

  /// No description provided for @manageReasonsHint.
  ///
  /// In ar, this message translates to:
  /// **'تظهر عند حجز الموعد'**
  String get manageReasonsHint;

  /// No description provided for @managePatientHint.
  ///
  /// In ar, this message translates to:
  /// **'تظهر في بيانات المريض'**
  String get managePatientHint;

  /// No description provided for @manageCategoriesHint.
  ///
  /// In ar, this message translates to:
  /// **'تظهر عند تسجيل مصروف'**
  String get manageCategoriesHint;

  /// No description provided for @manageSearchOrAdd.
  ///
  /// In ar, this message translates to:
  /// **'ابحث أو أضف'**
  String get manageSearchOrAdd;

  /// No description provided for @manageNoMatch.
  ///
  /// In ar, this message translates to:
  /// **'«{name}» غير موجود في القائمة. اضغط «إضافة» لحفظه.'**
  String manageNoMatch(String name);

  /// No description provided for @manageEmpty.
  ///
  /// In ar, this message translates to:
  /// **'القائمة فارغة. اكتب اسمًا واضغط «إضافة».'**
  String get manageEmpty;

  /// No description provided for @manageAdded.
  ///
  /// In ar, this message translates to:
  /// **'أُضيف «{name}»'**
  String manageAdded(String name);

  /// No description provided for @manageAlready.
  ///
  /// In ar, this message translates to:
  /// **'«{name}» موجود في القائمة.'**
  String manageAlready(String name);

  /// No description provided for @manageRemoved.
  ///
  /// In ar, this message translates to:
  /// **'المحذوفة'**
  String get manageRemoved;

  /// No description provided for @manageRestore.
  ///
  /// In ar, this message translates to:
  /// **'إرجاع'**
  String get manageRestore;

  /// No description provided for @manageFixedNote.
  ///
  /// In ar, this message translates to:
  /// **'«ثابت» يعني حالة تُطلق تنبيهًا لسلامة المريض، فلا تُحذف من القائمة.'**
  String get manageFixedNote;

  /// No description provided for @manageAreasNote.
  ///
  /// In ar, this message translates to:
  /// **'هنا ما أضافته عيادتك. المناطق الجاهزة تظهر في بيانات المريض حسب المحافظة.'**
  String get manageAreasNote;

  /// No description provided for @manageExplain.
  ///
  /// In ar, this message translates to:
  /// **'الحذف من الاختيارات فقط. ما سُجّل للمرضى من قبل يبقى كما هو.'**
  String get manageExplain;

  /// No description provided for @manageFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل القائمة.'**
  String get manageFailed;

  /// No description provided for @manageSaveFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ التغيير. حاول مجددًا.'**
  String get manageSaveFailed;

  /// No description provided for @pricesTitle.
  ///
  /// In ar, this message translates to:
  /// **'قائمة الأسعار'**
  String get pricesTitle;

  /// No description provided for @pricesRowHint.
  ///
  /// In ar, this message translates to:
  /// **'سعر كل إجراء، يملأ أجر المراجعة وحده'**
  String get pricesRowHint;

  /// No description provided for @pricesExplain.
  ///
  /// In ar, this message translates to:
  /// **'تملأ هذه الأسعار أجر المراجعة وكلفة العلاج الجديد، ويمكنك تعديلهما كل مرة. ما سُجّل من قبل لا يتغير.'**
  String get pricesExplain;

  /// No description provided for @pricesCurrency.
  ///
  /// In ar, this message translates to:
  /// **'عملة القائمة'**
  String get pricesCurrency;

  /// No description provided for @pricesCurrencyTitle.
  ///
  /// In ar, this message translates to:
  /// **'تغيير عملة القائمة؟'**
  String get pricesCurrencyTitle;

  /// No description provided for @pricesCurrencyBody.
  ///
  /// In ar, this message translates to:
  /// **'لا نحوّل بين العملات، فستُمسح الأسعار من هذه الشاشة لتكتبها بالعملة الجديدة.'**
  String get pricesCurrencyBody;

  /// No description provided for @pricesCurrencyClear.
  ///
  /// In ar, this message translates to:
  /// **'تغيير ومسح الأسعار'**
  String get pricesCurrencyClear;

  /// No description provided for @pricesNone.
  ///
  /// In ar, this message translates to:
  /// **'بلا سعر'**
  String get pricesNone;

  /// No description provided for @pricesNew.
  ///
  /// In ar, this message translates to:
  /// **'إجراء جديد'**
  String get pricesNew;

  /// No description provided for @pricesAddFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّرت إضافة الإجراء. حاول مجددًا.'**
  String get pricesAddFailed;

  /// No description provided for @pricesOf.
  ///
  /// In ar, this message translates to:
  /// **'سعر {name}'**
  String pricesOf(String name);

  /// No description provided for @pricesInvalid.
  ///
  /// In ar, this message translates to:
  /// **'سعر {name}: اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.'**
  String pricesInvalid(String name);

  /// No description provided for @pricesInvalidShort.
  ///
  /// In ar, this message translates to:
  /// **'اكتب مبلغًا أكبر من صفر، بخانتين عشريتين على الأكثر.'**
  String get pricesInvalidShort;

  /// No description provided for @pricesSave.
  ///
  /// In ar, this message translates to:
  /// **'حفظ الأسعار'**
  String get pricesSave;

  /// No description provided for @pricesSaveOne.
  ///
  /// In ar, this message translates to:
  /// **'حفظ السعر'**
  String get pricesSaveOne;

  /// No description provided for @pricesSaved.
  ///
  /// In ar, this message translates to:
  /// **'حُفظت قائمة الأسعار.'**
  String get pricesSaved;

  /// No description provided for @pricesSaveFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ الأسعار. حاول مجددًا.'**
  String get pricesSaveFailed;

  /// No description provided for @pricesLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل قائمة الأسعار.'**
  String get pricesLoadFailed;

  /// No description provided for @pricesNotSaved.
  ///
  /// In ar, this message translates to:
  /// **'لم تُحفظ الأسعار التي كتبتها.'**
  String get pricesNotSaved;

  /// No description provided for @visitMoney.
  ///
  /// In ar, this message translates to:
  /// **'الأجر والدفع'**
  String get visitMoney;

  /// No description provided for @visitFeeFromPrices.
  ///
  /// In ar, this message translates to:
  /// **'من قائمة الأسعار، ويمكنك تعديله.'**
  String get visitFeeFromPrices;

  /// No description provided for @visitFeeUsePrices.
  ///
  /// In ar, this message translates to:
  /// **'مجموع القائمة: {amount}'**
  String visitFeeUsePrices(String amount);

  /// No description provided for @visitFeeUnpriced.
  ///
  /// In ar, this message translates to:
  /// **'لا يشمل ما لا سعر له: {names}'**
  String visitFeeUnpriced(String names);

  /// No description provided for @visitFeeSetUpPrices.
  ///
  /// In ar, this message translates to:
  /// **'ضع أسعارك ليُملأ الأجر وحده'**
  String get visitFeeSetUpPrices;

  /// No description provided for @visitFeeSession.
  ///
  /// In ar, this message translates to:
  /// **'الأجر هو حصة هذه المراجعة من كلفة العلاج.'**
  String get visitFeeSession;

  /// No description provided for @visitFeeSessionExtra.
  ///
  /// In ar, this message translates to:
  /// **'الإجراء الآخر لا يُضاف إلى الأجر. إن كان خارج هذا العلاج فسجّله في مراجعة منفصلة.'**
  String get visitFeeSessionExtra;

  /// No description provided for @visitAddPrice.
  ///
  /// In ar, this message translates to:
  /// **'أضف سعرًا'**
  String get visitAddPrice;

  /// No description provided for @visitPriceTimes.
  ///
  /// In ar, this message translates to:
  /// **'{count} × {price} = {total}'**
  String visitPriceTimes(int count, String price, String total);

  /// No description provided for @visitMore.
  ///
  /// In ar, this message translates to:
  /// **'زيادة {name}'**
  String visitMore(String name);

  /// No description provided for @visitLess.
  ///
  /// In ar, this message translates to:
  /// **'إنقاص {name}'**
  String visitLess(String name);

  /// No description provided for @visitChooseTeeth.
  ///
  /// In ar, this message translates to:
  /// **'اختر الأسنان'**
  String get visitChooseTeeth;

  /// No description provided for @visitTeeth.
  ///
  /// In ar, this message translates to:
  /// **'الأسنان {codes}'**
  String visitTeeth(String codes);

  /// No description provided for @visitTeethLeft.
  ///
  /// In ar, this message translates to:
  /// **'{teeth} · بقي {left}'**
  String visitTeethLeft(String teeth, int left);

  /// No description provided for @visitTooMany.
  ///
  /// In ar, this message translates to:
  /// **'المراجعة تتسع لخمسين إجراءً على الأكثر.'**
  String get visitTooMany;

  /// No description provided for @planCostFromPrices.
  ///
  /// In ar, this message translates to:
  /// **'الكلفة من قائمة الأسعار، ويمكنك تعديلها.'**
  String get planCostFromPrices;

  /// No description provided for @docPatient.
  ///
  /// In ar, this message translates to:
  /// **'المريض'**
  String get docPatient;

  /// No description provided for @docDate.
  ///
  /// In ar, this message translates to:
  /// **'التاريخ'**
  String get docDate;

  /// No description provided for @docDoctor.
  ///
  /// In ar, this message translates to:
  /// **'الطبيب'**
  String get docDoctor;

  /// No description provided for @docPrescription.
  ///
  /// In ar, this message translates to:
  /// **'وصفة طبية رقم {number}'**
  String docPrescription(String number);

  /// No description provided for @docReceipt.
  ///
  /// In ar, this message translates to:
  /// **'إيصال دفع'**
  String get docReceipt;

  /// No description provided for @docStatement.
  ///
  /// In ar, this message translates to:
  /// **'كشف حساب'**
  String get docStatement;

  /// No description provided for @docPaid.
  ///
  /// In ar, this message translates to:
  /// **'المبلغ المدفوع'**
  String get docPaid;

  /// No description provided for @docMethod.
  ///
  /// In ar, this message translates to:
  /// **'طريقة الدفع'**
  String get docMethod;

  /// No description provided for @docRemaining.
  ///
  /// In ar, this message translates to:
  /// **'المتبقي'**
  String get docRemaining;

  /// No description provided for @docNothingLeft.
  ///
  /// In ar, this message translates to:
  /// **'لا شيء'**
  String get docNothingLeft;

  /// No description provided for @docCredit.
  ///
  /// In ar, this message translates to:
  /// **'رصيد لك لدى العيادة'**
  String get docCredit;

  /// No description provided for @docAccountIn.
  ///
  /// In ar, this message translates to:
  /// **'الحساب بعملة {currency}'**
  String docAccountIn(String currency);

  /// No description provided for @docEarlierDue.
  ///
  /// In ar, this message translates to:
  /// **'متبقٍّ من قبل'**
  String get docEarlierDue;

  /// No description provided for @docEarlierCredit.
  ///
  /// In ar, this message translates to:
  /// **'رصيد لك من قبل'**
  String get docEarlierCredit;

  /// No description provided for @docSignature.
  ///
  /// In ar, this message translates to:
  /// **'التوقيع والختم: ..............................'**
  String get docSignature;

  /// No description provided for @sendPrescription.
  ///
  /// In ar, this message translates to:
  /// **'إرسال الوصفة'**
  String get sendPrescription;

  /// No description provided for @sendReceipt.
  ///
  /// In ar, this message translates to:
  /// **'إرسال الإيصال'**
  String get sendReceipt;

  /// No description provided for @sendStatement.
  ///
  /// In ar, this message translates to:
  /// **'إرسال كشف الحساب'**
  String get sendStatement;

  /// No description provided for @sendAction.
  ///
  /// In ar, this message translates to:
  /// **'إرسال'**
  String get sendAction;

  /// No description provided for @sendTo.
  ///
  /// In ar, this message translates to:
  /// **'إلى {name} · {phone}'**
  String sendTo(String name, String phone);

  /// No description provided for @sendNoNumber.
  ///
  /// In ar, this message translates to:
  /// **'لا رقم مكتمل في ملف {name}. اختر المحادثة بنفسك.'**
  String sendNoNumber(String name);

  /// No description provided for @sendAsMessage.
  ///
  /// In ar, this message translates to:
  /// **'رسالة نصية'**
  String get sendAsMessage;

  /// No description provided for @sendAsPdf.
  ///
  /// In ar, this message translates to:
  /// **'ملف PDF'**
  String get sendAsPdf;

  /// No description provided for @sendWhatsApp.
  ///
  /// In ar, this message translates to:
  /// **'إرسال عبر واتساب'**
  String get sendWhatsApp;

  /// No description provided for @sendCopy.
  ///
  /// In ar, this message translates to:
  /// **'نسخ النص'**
  String get sendCopy;

  /// No description provided for @sendCopied.
  ///
  /// In ar, this message translates to:
  /// **'نُسخ النص'**
  String get sendCopied;

  /// No description provided for @sendOpen.
  ///
  /// In ar, this message translates to:
  /// **'فتح أو طباعة'**
  String get sendOpen;

  /// No description provided for @sendPasteIt.
  ///
  /// In ar, this message translates to:
  /// **'نُسخت الرسالة. الصقها في المحادثة ثم أرسلها.'**
  String get sendPasteIt;

  /// No description provided for @sendAttachIt.
  ///
  /// In ar, this message translates to:
  /// **'نُزّل الملف. أرفقه في المحادثة ثم أرسله.'**
  String get sendAttachIt;

  /// No description provided for @sendFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فتح واتساب على هذا الجهاز.'**
  String get sendFailed;

  /// No description provided for @sendOpenFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فتح الملف على هذا الجهاز.'**
  String get sendOpenFailed;

  /// No description provided for @sendPdfFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تجهيز الملف. أرسلها رسالةً نصية.'**
  String get sendPdfFailed;

  /// No description provided for @nextVisitTitle.
  ///
  /// In ar, this message translates to:
  /// **'الموعد القادم'**
  String get nextVisitTitle;

  /// No description provided for @nextVisitWeek.
  ///
  /// In ar, this message translates to:
  /// **'بعد أسبوع'**
  String get nextVisitWeek;

  /// No description provided for @nextVisitMonth.
  ///
  /// In ar, this message translates to:
  /// **'بعد شهر'**
  String get nextVisitMonth;

  /// No description provided for @nextVisitChoose.
  ///
  /// In ar, this message translates to:
  /// **'اختر اليوم'**
  String get nextVisitChoose;

  /// No description provided for @nextVisitNone.
  ///
  /// In ar, this message translates to:
  /// **'بلا موعد الآن'**
  String get nextVisitNone;

  /// No description provided for @nextVisitDone.
  ///
  /// In ar, this message translates to:
  /// **'تم'**
  String get nextVisitDone;

  /// No description provided for @nextVisitAnother.
  ///
  /// In ar, this message translates to:
  /// **'إضافة موعد آخر'**
  String get nextVisitAnother;

  /// No description provided for @nextVisitAlready.
  ///
  /// In ar, this message translates to:
  /// **'محجوز: {when}'**
  String nextVisitAlready(String when);

  /// No description provided for @nextVisitBooked.
  ///
  /// In ar, this message translates to:
  /// **'حُجز الموعد: {when}'**
  String nextVisitBooked(String when);

  /// No description provided for @nextVisitDayCount.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =0{لا مواعيد في هذا اليوم بعد} =1{موعد واحد في هذا اليوم} =2{موعدان في هذا اليوم} few{{count} مواعيد في هذا اليوم} other{{count} موعدًا في هذا اليوم}}'**
  String nextVisitDayCount(int count);

  /// No description provided for @afterVisitPaid.
  ///
  /// In ar, this message translates to:
  /// **'دفع {amount}'**
  String afterVisitPaid(String amount);

  /// No description provided for @afterVisitSession.
  ///
  /// In ar, this message translates to:
  /// **'{treatment}: المراجعة {number} من {total}'**
  String afterVisitSession(String treatment, int number, int total);

  /// No description provided for @entryActions.
  ///
  /// In ar, this message translates to:
  /// **'خيارات القيد'**
  String get entryActions;

  /// No description provided for @afterVisitPrescribe.
  ///
  /// In ar, this message translates to:
  /// **'كتابة وصفة'**
  String get afterVisitPrescribe;

  /// No description provided for @docPhone.
  ///
  /// In ar, this message translates to:
  /// **'هاتف'**
  String get docPhone;

  /// No description provided for @docLicense.
  ///
  /// In ar, this message translates to:
  /// **'رقم الترخيص'**
  String get docLicense;

  /// No description provided for @headTitle.
  ///
  /// In ar, this message translates to:
  /// **'معلومات الوصفة'**
  String get headTitle;

  /// No description provided for @headRowHint.
  ///
  /// In ar, this message translates to:
  /// **'الشعار وبيانات الطبيب والعيادة على ما ترسله'**
  String get headRowHint;

  /// No description provided for @headExplain.
  ///
  /// In ar, this message translates to:
  /// **'تظهر هذه المعلومات على الوصفة والإيصال وكشف الحساب. الحقل الفارغ لا يظهر.'**
  String get headExplain;

  /// No description provided for @headLogo.
  ///
  /// In ar, this message translates to:
  /// **'شعار العيادة'**
  String get headLogo;

  /// No description provided for @headLogoHint.
  ///
  /// In ar, this message translates to:
  /// **'صورة واضحة، ويفضَّل أن تكون خلفيتها بيضاء أو شفافة.'**
  String get headLogoHint;

  /// No description provided for @headLogoAdd.
  ///
  /// In ar, this message translates to:
  /// **'إضافة الشعار'**
  String get headLogoAdd;

  /// No description provided for @headLogoChange.
  ///
  /// In ar, this message translates to:
  /// **'تغيير الشعار'**
  String get headLogoChange;

  /// No description provided for @headLogoRemove.
  ///
  /// In ar, this message translates to:
  /// **'حذف الشعار'**
  String get headLogoRemove;

  /// No description provided for @headLogoSaved.
  ///
  /// In ar, this message translates to:
  /// **'حُفظ الشعار'**
  String get headLogoSaved;

  /// No description provided for @headLogoRemoved.
  ///
  /// In ar, this message translates to:
  /// **'حُذف الشعار'**
  String get headLogoRemoved;

  /// No description provided for @headLogoFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ الشعار. حاول مرة أخرى.'**
  String get headLogoFailed;

  /// No description provided for @headDoctor.
  ///
  /// In ar, this message translates to:
  /// **'الطبيب'**
  String get headDoctor;

  /// No description provided for @headDoctorName.
  ///
  /// In ar, this message translates to:
  /// **'اسم الطبيب'**
  String get headDoctorName;

  /// No description provided for @headDoctorNameHint.
  ///
  /// In ar, this message translates to:
  /// **'د. …'**
  String get headDoctorNameHint;

  /// No description provided for @headCredentials.
  ///
  /// In ar, this message translates to:
  /// **'الاختصاص والشهادات'**
  String get headCredentials;

  /// No description provided for @headLicense.
  ///
  /// In ar, this message translates to:
  /// **'رقم الترخيص أو النقابة'**
  String get headLicense;

  /// No description provided for @headClinic.
  ///
  /// In ar, this message translates to:
  /// **'العيادة'**
  String get headClinic;

  /// No description provided for @headPhone.
  ///
  /// In ar, this message translates to:
  /// **'هاتف العيادة'**
  String get headPhone;

  /// No description provided for @headAddress.
  ///
  /// In ar, this message translates to:
  /// **'العنوان'**
  String get headAddress;

  /// No description provided for @headHours.
  ///
  /// In ar, this message translates to:
  /// **'أوقات الدوام'**
  String get headHours;

  /// No description provided for @headFooter.
  ///
  /// In ar, this message translates to:
  /// **'عبارة أسفل الوصفة'**
  String get headFooter;

  /// No description provided for @headFooterHint.
  ///
  /// In ar, this message translates to:
  /// **'مثل: يُرجى إحضار الوصفة في المراجعة القادمة'**
  String get headFooterHint;

  /// No description provided for @headPreview.
  ///
  /// In ar, this message translates to:
  /// **'هكذا تظهر الوصفة'**
  String get headPreview;

  /// No description provided for @headPreviewPatient.
  ///
  /// In ar, this message translates to:
  /// **'اسم المريض'**
  String get headPreviewPatient;

  /// No description provided for @headPreviewMedicine.
  ///
  /// In ar, this message translates to:
  /// **'اسم الدواء'**
  String get headPreviewMedicine;

  /// No description provided for @headSave.
  ///
  /// In ar, this message translates to:
  /// **'حفظ المعلومات'**
  String get headSave;

  /// No description provided for @headSaved.
  ///
  /// In ar, this message translates to:
  /// **'حُفظت معلومات الوصفة'**
  String get headSaved;

  /// No description provided for @headSaveFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ المعلومات. حاول مرة أخرى.'**
  String get headSaveFailed;

  /// No description provided for @headLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل معلومات الوصفة.'**
  String get headLoadFailed;

  /// No description provided for @headNotSaved.
  ///
  /// In ar, this message translates to:
  /// **'لم تُحفظ المعلومات التي كتبتها.'**
  String get headNotSaved;

  /// No description provided for @notNow.
  ///
  /// In ar, this message translates to:
  /// **'ليس الآن'**
  String get notNow;

  /// No description provided for @offlineLine.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد اتصال. ترى نسخة هاتفك، آخر تحديث {when}'**
  String offlineLine(String when);

  /// No description provided for @phoneWelcome.
  ///
  /// In ar, this message translates to:
  /// **'أهلًا {name}'**
  String phoneWelcome(String name);

  /// No description provided for @phonePreparing.
  ///
  /// In ar, this message translates to:
  /// **'نجهّز بيانات عيادتك للعمل دون إنترنت'**
  String get phonePreparing;

  /// No description provided for @phonePreparingHint.
  ///
  /// In ar, this message translates to:
  /// **'تستطيع بدء العمل الآن.'**
  String get phonePreparingHint;

  /// No description provided for @phoneReady.
  ///
  /// In ar, this message translates to:
  /// **'بيانات عيادتك جاهزة للعمل دون إنترنت'**
  String get phoneReady;

  /// No description provided for @fingerprintOffer.
  ///
  /// In ar, this message translates to:
  /// **'افتح التطبيق ببصمتك'**
  String get fingerprintOffer;

  /// No description provided for @fingerprintOfferHint.
  ///
  /// In ar, this message translates to:
  /// **'أسرع من كتابة الرمز، ويعمل دون إنترنت. يبقى رمزك صالحًا دائمًا.'**
  String get fingerprintOfferHint;

  /// No description provided for @fingerprintTurnOn.
  ///
  /// In ar, this message translates to:
  /// **'تفعيل البصمة'**
  String get fingerprintTurnOn;

  /// No description provided for @fingerprintPrompt.
  ///
  /// In ar, this message translates to:
  /// **'افتح مينا ببصمتك'**
  String get fingerprintPrompt;

  /// No description provided for @fingerprintTouch.
  ///
  /// In ar, this message translates to:
  /// **'المس مستشعر البصمة'**
  String get fingerprintTouch;

  /// No description provided for @fingerprintUse.
  ///
  /// In ar, this message translates to:
  /// **'استخدام البصمة'**
  String get fingerprintUse;

  /// No description provided for @fingerprintChanged.
  ///
  /// In ar, this message translates to:
  /// **'تغيّرت بصمات هذا الهاتف. ادخل بالرمز، ثم فعّل البصمة من «المزيد».'**
  String get fingerprintChanged;

  /// No description provided for @fingerprintLocked.
  ///
  /// In ar, this message translates to:
  /// **'أوقف الهاتف البصمة بعد محاولات كثيرة. ادخل بالرمز.'**
  String get fingerprintLocked;

  /// No description provided for @fingerprintUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر استخدام البصمة. ادخل بالرمز.'**
  String get fingerprintUnavailable;

  /// No description provided for @fingerprintRow.
  ///
  /// In ar, this message translates to:
  /// **'الدخول بالبصمة'**
  String get fingerprintRow;

  /// No description provided for @fingerprintRowHint.
  ///
  /// In ar, this message translates to:
  /// **'بصمة هذا الهاتف أو الوجه، ويبقى الرمز صالحًا'**
  String get fingerprintRowHint;

  /// No description provided for @enterWithPin.
  ///
  /// In ar, this message translates to:
  /// **'الدخول بالرمز'**
  String get enterWithPin;

  /// No description provided for @enterAfter.
  ///
  /// In ar, this message translates to:
  /// **'الدخول بعد {time}'**
  String enterAfter(String time);

  /// No description provided for @otherAccount.
  ///
  /// In ar, this message translates to:
  /// **'حساب آخر'**
  String get otherAccount;

  /// No description provided for @backToAccount.
  ///
  /// In ar, this message translates to:
  /// **'العودة إلى حساب {name}'**
  String backToAccount(String name);

  /// No description provided for @pinWrong.
  ///
  /// In ar, this message translates to:
  /// **'الرمز غير صحيح. حاول مجددًا.'**
  String get pinWrong;

  /// No description provided for @pinWrongWait.
  ///
  /// In ar, this message translates to:
  /// **'الرمز غير صحيح. حاول مجددًا بعد {wait}.'**
  String pinWrongWait(String wait);

  /// No description provided for @waitSeconds.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, one{ثانية} two{ثانيتين} few{{count} ثوانٍ} other{{count} ثانية}}'**
  String waitSeconds(int count);

  /// No description provided for @waitMinutes.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, one{دقيقة} two{دقيقتين} few{{count} دقائق} other{{count} دقيقة}}'**
  String waitMinutes(int count);

  /// No description provided for @pinWrongNote.
  ///
  /// In ar, this message translates to:
  /// **'بعد 10 محاولات خاطئة تُمسح نسخة هذا الهاتف، وتبقى بياناتك على الخادم.'**
  String get pinWrongNote;

  /// No description provided for @pinWrongUnsentNote.
  ///
  /// In ar, this message translates to:
  /// **'بعد 10 محاولات خاطئة تُمسح نسخة هذا الهاتف، ومعها التغييرات التي لم تُرسل بعد.'**
  String get pinWrongUnsentNote;

  /// No description provided for @phoneCopyErased.
  ///
  /// In ar, this message translates to:
  /// **'مُسحت نسخة هذا الهاتف بعد محاولات خاطئة كثيرة. بياناتك محفوظة على الخادم؛ سجّل الدخول من جديد.'**
  String get phoneCopyErased;

  /// No description provided for @phoneCopyGone.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فتح نسخة هذا الهاتف. بياناتك محفوظة على الخادم؛ سجّل الدخول من جديد.'**
  String get phoneCopyGone;

  /// No description provided for @pinChangedElsewhere.
  ///
  /// In ar, this message translates to:
  /// **'تغيّر رمز هذا الحساب أو توقّف الحساب. سجّل الدخول من جديد.'**
  String get pinChangedElsewhere;

  /// No description provided for @sessionNeedsPin.
  ///
  /// In ar, this message translates to:
  /// **'انتهت الجلسة. اكتب رمزك مرة واحدة للمتابعة.'**
  String get sessionNeedsPin;

  /// No description provided for @connectToContinue.
  ///
  /// In ar, this message translates to:
  /// **'اتصل بالإنترنت للمتابعة'**
  String get connectToContinue;

  /// No description provided for @connectToContinueHint.
  ///
  /// In ar, this message translates to:
  /// **'لم يتصل هذا الهاتف منذ 7 أيام. اتصال واحد يكفي لفتح التطبيق، وهو يحمي بيانات المرضى إذا ضاع الهاتف.'**
  String get connectToContinueHint;

  /// No description provided for @syncTitle.
  ///
  /// In ar, this message translates to:
  /// **'المزامنة'**
  String get syncTitle;

  /// No description provided for @syncRowHint.
  ///
  /// In ar, this message translates to:
  /// **'ما لم يُرسل بعد، وآخر تحديث'**
  String get syncRowHint;

  /// No description provided for @syncAllSaved.
  ///
  /// In ar, this message translates to:
  /// **'كل شيء محفوظ على الخادم'**
  String get syncAllSaved;

  /// No description provided for @syncWaiting.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, one{تغيير واحد على هذا الهاتف فقط} two{تغييران على هذا الهاتف فقط} few{{count} تغييرات على هذا الهاتف فقط} other{{count} تغييرًا على هذا الهاتف فقط}}'**
  String syncWaiting(int count);

  /// No description provided for @syncLast.
  ///
  /// In ar, this message translates to:
  /// **'آخر مزامنة: {when}'**
  String syncLast(String when);

  /// No description provided for @syncNow.
  ///
  /// In ar, this message translates to:
  /// **'مزامنة الآن'**
  String get syncNow;

  /// No description provided for @refusedTitle.
  ///
  /// In ar, this message translates to:
  /// **'تغييرات تحتاج مراجعتك'**
  String get refusedTitle;

  /// No description provided for @refusedLine.
  ///
  /// In ar, this message translates to:
  /// **'تغييرات تحتاج مراجعتك. افتح المزيد ثم المزامنة.'**
  String get refusedLine;

  /// No description provided for @refusedStale.
  ///
  /// In ar, this message translates to:
  /// **'عدّله شخص آخر قبل وصول تعديلك. افتحه وعدّله من جديد إن لزم.'**
  String get refusedStale;

  /// No description provided for @refusedBlocked.
  ///
  /// In ar, this message translates to:
  /// **'يعتمد على تغيير سابق لم يُقبل.'**
  String get refusedBlocked;

  /// No description provided for @refusedAccess.
  ///
  /// In ar, this message translates to:
  /// **'لم تعد لديك صلاحية هذا التغيير.'**
  String get refusedAccess;

  /// No description provided for @refusedOther.
  ///
  /// In ar, this message translates to:
  /// **'رفضه الخادم. أدخله من جديد.'**
  String get refusedOther;

  /// No description provided for @discardQueued.
  ///
  /// In ar, this message translates to:
  /// **'حذف'**
  String get discardQueued;

  /// No description provided for @discardChange.
  ///
  /// In ar, this message translates to:
  /// **'حذف هذا التغيير؟'**
  String get discardChange;

  /// No description provided for @discardChangeHint.
  ///
  /// In ar, this message translates to:
  /// **'لن يُرسل إلى الخادم، ولا يمكن استرجاعه.'**
  String get discardChangeHint;

  /// No description provided for @changePatient.
  ///
  /// In ar, this message translates to:
  /// **'مريض جديد'**
  String get changePatient;

  /// No description provided for @changePatientEdit.
  ///
  /// In ar, this message translates to:
  /// **'تعديل مريض'**
  String get changePatientEdit;

  /// No description provided for @changeBooking.
  ///
  /// In ar, this message translates to:
  /// **'موعد جديد'**
  String get changeBooking;

  /// No description provided for @changeStatus.
  ///
  /// In ar, this message translates to:
  /// **'حالة موعد'**
  String get changeStatus;

  /// No description provided for @changeSchedule.
  ///
  /// In ar, this message translates to:
  /// **'وقت موعد'**
  String get changeSchedule;

  /// No description provided for @changePayment.
  ///
  /// In ar, this message translates to:
  /// **'دفعة'**
  String get changePayment;

  /// No description provided for @changeCharge.
  ///
  /// In ar, this message translates to:
  /// **'رسم'**
  String get changeCharge;

  /// No description provided for @changeVisit.
  ///
  /// In ar, this message translates to:
  /// **'مراجعة'**
  String get changeVisit;

  /// No description provided for @changeMedical.
  ///
  /// In ar, this message translates to:
  /// **'التاريخ المرضي'**
  String get changeMedical;

  /// No description provided for @changeTooth.
  ///
  /// In ar, this message translates to:
  /// **'مخطط الأسنان'**
  String get changeTooth;

  /// No description provided for @changePlan.
  ///
  /// In ar, this message translates to:
  /// **'خطة العلاج'**
  String get changePlan;

  /// No description provided for @changePrescription.
  ///
  /// In ar, this message translates to:
  /// **'وصفة'**
  String get changePrescription;

  /// No description provided for @refusedNewWarning.
  ///
  /// In ar, this message translates to:
  /// **'أُرسلت، لكن ظهر عليها تنبيه حساسية لم تره عند كتابتها. افتح الوصفة وراجعها.'**
  String get refusedNewWarning;

  /// No description provided for @markSeen.
  ///
  /// In ar, this message translates to:
  /// **'راجعتها'**
  String get markSeen;

  /// No description provided for @rxCheckedHere.
  ///
  /// In ar, this message translates to:
  /// **'فُحصت الحساسية بمعلومات هذا الهاتف، آخر تحديث {when}. ما سُجّل بعده على جهاز آخر لا يظهر هنا.'**
  String rxCheckedHere(String when);

  /// No description provided for @signOutUnsent.
  ///
  /// In ar, this message translates to:
  /// **'لا يمكن تسجيل الخروج: لديك تغييرات لم تُرسل. اتصل بالإنترنت، أو راجعها في صفحة المزامنة.'**
  String get signOutUnsent;

  /// No description provided for @otherAccountUnsent.
  ///
  /// In ar, this message translates to:
  /// **'على هذا الهاتف تغييرات لم تُرسل لحساب آخر. ادخل بذلك الحساب أولًا ليرسلها.'**
  String get otherAccountUnsent;

  /// No description provided for @oldPinNeeded.
  ///
  /// In ar, this message translates to:
  /// **'تغيّر رمزك. اكتب رمزك القديم مرة واحدة لإرسال ما حفظه هذا الهاتف.'**
  String get oldPinNeeded;

  /// No description provided for @unsentKept.
  ///
  /// In ar, this message translates to:
  /// **'تغيّر رمز هذا الحساب أو توقّف. ادخل بالرمز الجديد كي لا تضيع التغييرات المحفوظة.'**
  String get unsentKept;
}

class _StringsDelegate extends LocalizationsDelegate<Strings> {
  const _StringsDelegate();

  @override
  Future<Strings> load(Locale locale) {
    return SynchronousFuture<Strings>(lookupStrings(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar'].contains(locale.languageCode);

  @override
  bool shouldReload(_StringsDelegate old) => false;
}

Strings lookupStrings(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return StringsAr();
  }

  throw FlutterError(
    'Strings.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
