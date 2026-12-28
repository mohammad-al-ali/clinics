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
  /// **'زيارة'**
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
  /// **'سبب الزيارة (اختياري)'**
  String get visitReason;

  /// No description provided for @visitReasonPlaceholder.
  ///
  /// In ar, this message translates to:
  /// **'اكتب أو اختر من القائمة'**
  String get visitReasonPlaceholder;

  /// No description provided for @visitReasons.
  ///
  /// In ar, this message translates to:
  /// **'أسباب الزيارة'**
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
  /// **'تسجيل زيارة'**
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
  /// **'الزيارات'**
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
  /// **'آخر مراجعة: {date}'**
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
  /// **'سُجّلت مراجعة التاريخ الطبي اليوم'**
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
  /// **'أجر الزيارة (اختياري)'**
  String get visitFee;

  /// No description provided for @saveVisit.
  ///
  /// In ar, this message translates to:
  /// **'حفظ الزيارة'**
  String get saveVisit;

  /// No description provided for @visitSaved.
  ///
  /// In ar, this message translates to:
  /// **'تم حفظ الزيارة'**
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
  /// **'حفظ الزيارة؟'**
  String get confirmVisitTitle;

  /// No description provided for @confirmVisitBody.
  ///
  /// In ar, this message translates to:
  /// **'راجِع الإجراءات وأرقام الأسنان. إن ظهر خطأ لاحقًا فأضِف زيارة جديدة تصحّحه.'**
  String get confirmVisitBody;

  /// No description provided for @confirmVisitFee.
  ///
  /// In ar, this message translates to:
  /// **'سيُضاف أجر {amount} إلى حساب المريض.'**
  String confirmVisitFee(String amount);

  /// No description provided for @reviewAction.
  ///
  /// In ar, this message translates to:
  /// **'مراجعة'**
  String get reviewAction;

  /// No description provided for @visitMaybeSaved.
  ///
  /// In ar, this message translates to:
  /// **'قد تكون الزيارة حُفظت. افتح قائمة زيارات المريض وتحقق قبل أن تسجّلها مرة أخرى.'**
  String get visitMaybeSaved;

  /// No description provided for @visitSaveFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ الزيارة. حاول مجددًا.'**
  String get visitSaveFailed;

  /// No description provided for @visitsLoadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل الزيارات.'**
  String get visitsLoadFailed;

  /// No description provided for @noVisitsYet.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد زيارات مسجّلة بعد.'**
  String get noVisitsYet;

  /// No description provided for @noVisitsHint.
  ///
  /// In ar, this message translates to:
  /// **'سجّل أول زيارة بعد المعاينة.'**
  String get noVisitsHint;

  /// No description provided for @showAllVisits.
  ///
  /// In ar, this message translates to:
  /// **'عرض كل الزيارات'**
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
  /// **'مراجعة وحفظ'**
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
  /// **'حُفظت الزيارة، لكن تعذّر تسجيل الدفعة. سجّلها من ملف المريض.'**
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
  /// **'أجر زيارة'**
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
  /// **'الزيارات'**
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
  /// **'المواعيد والزيارات والمرضى والمقبوض'**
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
  /// **'للعرض فقط: لا تملك صلاحية تسجيل الزيارات.'**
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
  /// **'للعرض فقط: لا تملك صلاحية تسجيل الزيارات.'**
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
  /// **'مرتبطة بزيارة'**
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
  /// **'ربط بزيارة (اختياري)'**
  String get rxLinkVisit;

  /// No description provided for @rxLinkedTo.
  ///
  /// In ar, this message translates to:
  /// **'مرتبطة بزيارة {when}'**
  String rxLinkedTo(String when);

  /// No description provided for @rxLinkClear.
  ///
  /// In ar, this message translates to:
  /// **'إزالة الربط بالزيارة'**
  String get rxLinkClear;

  /// No description provided for @rxChooseVisit.
  ///
  /// In ar, this message translates to:
  /// **'اختر الزيارة'**
  String get rxChooseVisit;

  /// No description provided for @rxNoLink.
  ///
  /// In ar, this message translates to:
  /// **'بدون ربط بزيارة'**
  String get rxNoLink;

  /// No description provided for @rxNoVisits.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد زيارات مسجّلة لهذا المريض.'**
  String get rxNoVisits;

  /// No description provided for @rxVisitsFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تحميل الزيارات.'**
  String get rxVisitsFailed;

  /// No description provided for @rxReview.
  ///
  /// In ar, this message translates to:
  /// **'مراجعة وإصدار'**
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
  /// **'مراجعة الوصفة'**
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
