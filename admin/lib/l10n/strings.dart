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
  /// **'إدارة مينا'**
  String get appName;

  /// No description provided for @loading.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التحميل'**
  String get loading;

  /// No description provided for @failed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر التحميل.'**
  String get failed;

  /// No description provided for @retry.
  ///
  /// In ar, this message translates to:
  /// **'إعادة المحاولة'**
  String get retry;

  /// No description provided for @copy.
  ///
  /// In ar, this message translates to:
  /// **'نسخ'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In ar, this message translates to:
  /// **'تم النسخ.'**
  String get copied;

  /// No description provided for @required.
  ///
  /// In ar, this message translates to:
  /// **'هذا الحقل مطلوب.'**
  String get required;

  /// No description provided for @wait.
  ///
  /// In ar, this message translates to:
  /// **'لحظة…'**
  String get wait;

  /// No description provided for @save.
  ///
  /// In ar, this message translates to:
  /// **'حفظ'**
  String get save;

  /// No description provided for @saved.
  ///
  /// In ar, this message translates to:
  /// **'تم الحفظ.'**
  String get saved;

  /// No description provided for @cancel.
  ///
  /// In ar, this message translates to:
  /// **'تراجع'**
  String get cancel;

  /// No description provided for @done.
  ///
  /// In ar, this message translates to:
  /// **'تم'**
  String get done;

  /// No description provided for @next.
  ///
  /// In ar, this message translates to:
  /// **'التالي'**
  String get next;

  /// No description provided for @enter.
  ///
  /// In ar, this message translates to:
  /// **'دخول'**
  String get enter;

  /// No description provided for @confirm.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد'**
  String get confirm;

  /// No description provided for @usd.
  ///
  /// In ar, this message translates to:
  /// **'دولار'**
  String get usd;

  /// No description provided for @syp.
  ///
  /// In ar, this message translates to:
  /// **'ليرة سورية'**
  String get syp;

  /// No description provided for @signIn.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الدخول'**
  String get signIn;

  /// No description provided for @username.
  ///
  /// In ar, this message translates to:
  /// **'اسم المستخدم'**
  String get username;

  /// No description provided for @password.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور'**
  String get password;

  /// No description provided for @secondStep.
  ///
  /// In ar, this message translates to:
  /// **'الخطوة الثانية'**
  String get secondStep;

  /// No description provided for @code.
  ///
  /// In ar, this message translates to:
  /// **'الرمز'**
  String get code;

  /// No description provided for @codeHint.
  ///
  /// In ar, this message translates to:
  /// **'أدخل الرمز المكوّن من ستة أرقام من تطبيق المصادقة.'**
  String get codeHint;

  /// No description provided for @codeHelper.
  ///
  /// In ar, this message translates to:
  /// **'أو أحد رموز الاسترجاع إن لم يكن الهاتف معك. كل رمز يُستعمل مرة واحدة.'**
  String get codeHelper;

  /// No description provided for @enrolTitle.
  ///
  /// In ar, this message translates to:
  /// **'إعداد تطبيق المصادقة'**
  String get enrolTitle;

  /// No description provided for @enrolHint.
  ///
  /// In ar, this message translates to:
  /// **'هذه أول مرة تدخل فيها. أضف هذا المفتاح إلى تطبيق مصادقة (مثل Google Authenticator) باختيار «إدخال مفتاح الإعداد»، ثم أدخل الرمز الذي يعرضه.'**
  String get enrolHint;

  /// No description provided for @recoveryTitle.
  ///
  /// In ar, this message translates to:
  /// **'رموز الاسترجاع'**
  String get recoveryTitle;

  /// No description provided for @recoveryHint.
  ///
  /// In ar, this message translates to:
  /// **'احفظ هذه الرموز في مكان آمن خارج هذا الهاتف. تُعرض الآن فقط، وكل رمز يدخلك مرة واحدة إن فقدت تطبيق المصادقة.'**
  String get recoveryHint;

  /// No description provided for @savedThem.
  ///
  /// In ar, this message translates to:
  /// **'حفظتها، متابعة'**
  String get savedThem;

  /// No description provided for @enrolledSignIn.
  ///
  /// In ar, this message translates to:
  /// **'تم إعداد تطبيق المصادقة. سجّل الدخول الآن.'**
  String get enrolledSignIn;

  /// No description provided for @signInAgain.
  ///
  /// In ar, this message translates to:
  /// **'انتهت مهلة هذه الخطوة. ابدأ من جديد.'**
  String get signInAgain;

  /// No description provided for @startOver.
  ///
  /// In ar, this message translates to:
  /// **'البدء من جديد'**
  String get startOver;

  /// No description provided for @sessionEnded.
  ///
  /// In ar, this message translates to:
  /// **'انتهت الجلسة. سجّل الدخول من جديد.'**
  String get sessionEnded;

  /// No description provided for @signOut.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الخروج'**
  String get signOut;

  /// No description provided for @overview.
  ///
  /// In ar, this message translates to:
  /// **'الرئيسية'**
  String get overview;

  /// No description provided for @clinics.
  ///
  /// In ar, this message translates to:
  /// **'العيادات'**
  String get clinics;

  /// No description provided for @plans.
  ///
  /// In ar, this message translates to:
  /// **'الخطط'**
  String get plans;

  /// No description provided for @more.
  ///
  /// In ar, this message translates to:
  /// **'المزيد'**
  String get more;

  /// No description provided for @clinic.
  ///
  /// In ar, this message translates to:
  /// **'العيادة'**
  String get clinic;

  /// No description provided for @statusTrial.
  ///
  /// In ar, this message translates to:
  /// **'تجريبية'**
  String get statusTrial;

  /// No description provided for @statusActive.
  ///
  /// In ar, this message translates to:
  /// **'فعّالة'**
  String get statusActive;

  /// No description provided for @statusExpired.
  ///
  /// In ar, this message translates to:
  /// **'منتهية'**
  String get statusExpired;

  /// No description provided for @statusSuspended.
  ///
  /// In ar, this message translates to:
  /// **'موقوفة'**
  String get statusSuspended;

  /// No description provided for @statusRevoked.
  ///
  /// In ar, this message translates to:
  /// **'ملغاة'**
  String get statusRevoked;

  /// No description provided for @stopped.
  ///
  /// In ar, this message translates to:
  /// **'موقوفة'**
  String get stopped;

  /// No description provided for @allClinics.
  ///
  /// In ar, this message translates to:
  /// **'كل العيادات'**
  String get allClinics;

  /// No description provided for @newLast30Days.
  ///
  /// In ar, this message translates to:
  /// **'جديدة في آخر 30 يومًا'**
  String get newLast30Days;

  /// No description provided for @activeAccounts.
  ///
  /// In ar, this message translates to:
  /// **'حسابات تعمل الآن (أطباء وموظفون)'**
  String get activeAccounts;

  /// No description provided for @revenue.
  ///
  /// In ar, this message translates to:
  /// **'الإيرادات'**
  String get revenue;

  /// No description provided for @thisMonth.
  ///
  /// In ar, this message translates to:
  /// **'هذا الشهر'**
  String get thisMonth;

  /// No description provided for @lastMonth.
  ///
  /// In ar, this message translates to:
  /// **'الشهر الماضي'**
  String get lastMonth;

  /// No description provided for @allTime.
  ///
  /// In ar, this message translates to:
  /// **'الإجمالي'**
  String get allTime;

  /// No description provided for @nothing.
  ///
  /// In ar, this message translates to:
  /// **'لا شيء'**
  String get nothing;

  /// No description provided for @endingWithin.
  ///
  /// In ar, this message translates to:
  /// **'تنتهي خلال {days} يومًا'**
  String endingWithin(int days);

  /// No description provided for @noneEnding.
  ///
  /// In ar, this message translates to:
  /// **'لا عيادة تنتهي مدتها قريبًا.'**
  String get noneEnding;

  /// No description provided for @daysLeft.
  ///
  /// In ar, this message translates to:
  /// **'بقي {days} يومًا'**
  String daysLeft(int days);

  /// No description provided for @days.
  ///
  /// In ar, this message translates to:
  /// **'{days} يومًا'**
  String days(int days);

  /// No description provided for @revenueByPlan.
  ///
  /// In ar, this message translates to:
  /// **'الإيرادات حسب الخطة'**
  String get revenueByPlan;

  /// No description provided for @revenueByMonth.
  ///
  /// In ar, this message translates to:
  /// **'الإيرادات حسب الشهر'**
  String get revenueByMonth;

  /// No description provided for @searchClinics.
  ///
  /// In ar, this message translates to:
  /// **'ابحث باسم العيادة أو الطبيب أو الهاتف'**
  String get searchClinics;

  /// No description provided for @all.
  ///
  /// In ar, this message translates to:
  /// **'الكل'**
  String get all;

  /// No description provided for @noClinics.
  ///
  /// In ar, this message translates to:
  /// **'لا عيادات مسجّلة بعد.'**
  String get noClinics;

  /// No description provided for @noMatch.
  ///
  /// In ar, this message translates to:
  /// **'لا عيادة تطابق البحث.'**
  String get noMatch;

  /// No description provided for @remaining.
  ///
  /// In ar, this message translates to:
  /// **'المدة الباقية'**
  String get remaining;

  /// No description provided for @endsOn.
  ///
  /// In ar, this message translates to:
  /// **'تنتهي في'**
  String get endsOn;

  /// No description provided for @endedOn.
  ///
  /// In ar, this message translates to:
  /// **'انتهت في'**
  String get endedOn;

  /// No description provided for @noEndDate.
  ///
  /// In ar, this message translates to:
  /// **'بلا تاريخ انتهاء'**
  String get noEndDate;

  /// No description provided for @doctor.
  ///
  /// In ar, this message translates to:
  /// **'الطبيب'**
  String get doctor;

  /// No description provided for @phone.
  ///
  /// In ar, this message translates to:
  /// **'الهاتف'**
  String get phone;

  /// No description provided for @email.
  ///
  /// In ar, this message translates to:
  /// **'البريد'**
  String get email;

  /// No description provided for @accounts.
  ///
  /// In ar, this message translates to:
  /// **'الحسابات الفعّالة'**
  String get accounts;

  /// No description provided for @registeredOn.
  ///
  /// In ar, this message translates to:
  /// **'تاريخ التسجيل'**
  String get registeredOn;

  /// No description provided for @createdBy.
  ///
  /// In ar, this message translates to:
  /// **'أنشأها'**
  String get createdBy;

  /// No description provided for @byDoctor.
  ///
  /// In ar, this message translates to:
  /// **'الطبيب نفسه'**
  String get byDoctor;

  /// No description provided for @byOwner.
  ///
  /// In ar, this message translates to:
  /// **'الإدارة'**
  String get byOwner;

  /// No description provided for @activateOrCode.
  ///
  /// In ar, this message translates to:
  /// **'تفعيل أو رمز تنشيط'**
  String get activateOrCode;

  /// No description provided for @renew.
  ///
  /// In ar, this message translates to:
  /// **'تجديد الاشتراك'**
  String get renew;

  /// No description provided for @suspend.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف الحساب'**
  String get suspend;

  /// No description provided for @resume.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الإيقاف'**
  String get resume;

  /// No description provided for @revoke.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء نهائي'**
  String get revoke;

  /// No description provided for @suspendQuestion.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف هذه العيادة؟'**
  String get suspendQuestion;

  /// No description provided for @suspendHint.
  ///
  /// In ar, this message translates to:
  /// **'سيرى مستخدموها فورًا أن التطبيق بحاجة للتنشيط ولن يستطيعوا القراءة أو الكتابة. لا تُحذف أي بيانات، وتُلغى رموز التنشيط غير المستعملة.'**
  String get suspendHint;

  /// No description provided for @suspended.
  ///
  /// In ar, this message translates to:
  /// **'أُوقفت العيادة.'**
  String get suspended;

  /// No description provided for @resumed.
  ///
  /// In ar, this message translates to:
  /// **'أُلغي الإيقاف وعادت المدة الباقية.'**
  String get resumed;

  /// No description provided for @resumedExpired.
  ///
  /// In ar, this message translates to:
  /// **'أُلغي الإيقاف، لكن مدتها انتهت: تحتاج إلى تفعيل.'**
  String get resumedExpired;

  /// No description provided for @revokeQuestion.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء نهائي لهذه العيادة؟'**
  String get revokeQuestion;

  /// No description provided for @revokeHint.
  ///
  /// In ar, this message translates to:
  /// **'الإلغاء يحجب العيادة تمامًا ولا يُرفع من هذا التطبيق. للتأكيد أدخل رمزًا جديدًا من تطبيق المصادقة.'**
  String get revokeHint;

  /// No description provided for @revoked.
  ///
  /// In ar, this message translates to:
  /// **'أُلغيت العيادة.'**
  String get revoked;

  /// No description provided for @reasonOptional.
  ///
  /// In ar, this message translates to:
  /// **'السبب (اختياري)'**
  String get reasonOptional;

  /// No description provided for @payments.
  ///
  /// In ar, this message translates to:
  /// **'الدفعات'**
  String get payments;

  /// No description provided for @noPayments.
  ///
  /// In ar, this message translates to:
  /// **'لا دفعات مسجّلة.'**
  String get noPayments;

  /// No description provided for @history.
  ///
  /// In ar, this message translates to:
  /// **'سجل الترخيص'**
  String get history;

  /// No description provided for @byCode.
  ///
  /// In ar, this message translates to:
  /// **'برمز'**
  String get byCode;

  /// No description provided for @direct.
  ///
  /// In ar, this message translates to:
  /// **'مباشر'**
  String get direct;

  /// No description provided for @choosePlan.
  ///
  /// In ar, this message translates to:
  /// **'اختر الخطة'**
  String get choosePlan;

  /// No description provided for @amountTaken.
  ///
  /// In ar, this message translates to:
  /// **'المبلغ المقبوض (اختياري)'**
  String get amountTaken;

  /// No description provided for @amountHelper.
  ///
  /// In ar, this message translates to:
  /// **'اتركه فارغًا ليُسجَّل سعر الخطة. اكتب مبلغًا آخر إن قبضت غيره.'**
  String get amountHelper;

  /// No description provided for @amountInvalid.
  ///
  /// In ar, this message translates to:
  /// **'اكتب مبلغًا صحيحًا، بخانتين عشريتين على الأكثر.'**
  String get amountInvalid;

  /// No description provided for @noteOptional.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة (اختياري)'**
  String get noteOptional;

  /// No description provided for @activateNow.
  ///
  /// In ar, this message translates to:
  /// **'تفعيل الآن'**
  String get activateNow;

  /// No description provided for @makeCode.
  ///
  /// In ar, this message translates to:
  /// **'توليد رمز تنشيط'**
  String get makeCode;

  /// No description provided for @activationExplained.
  ///
  /// In ar, this message translates to:
  /// **'«تفعيل الآن» يفعّل العيادة فورًا ويسجّل الدفعة. «توليد رمز» يعطيك رمزًا لهذه العيادة وحدها، صالحًا سبعة أيام ولمرة واحدة، يدخله الطبيب في تطبيقه؛ وتُسجَّل الدفعة عند إدخاله. التجديد قبل انتهاء المدة يُضاف إلى الأيام الباقية.'**
  String get activationExplained;

  /// No description provided for @activated.
  ///
  /// In ar, this message translates to:
  /// **'تم تفعيل العيادة.'**
  String get activated;

  /// No description provided for @codeReady.
  ///
  /// In ar, this message translates to:
  /// **'رمز التنشيط'**
  String get codeReady;

  /// No description provided for @codeReadyHint.
  ///
  /// In ar, this message translates to:
  /// **'أرسله إلى طبيب العيادة. يُعرض الآن فقط. صالح حتى {date}، والمبلغ الذي سيُسجَّل: {amount}.'**
  String codeReadyHint(String date, String amount);

  /// No description provided for @noPlansYet.
  ///
  /// In ar, this message translates to:
  /// **'لا خطط فعّالة بعد. أضف خطة من قسم «الخطط» أولًا.'**
  String get noPlansYet;

  /// No description provided for @newPlan.
  ///
  /// In ar, this message translates to:
  /// **'خطة جديدة'**
  String get newPlan;

  /// No description provided for @editPlan.
  ///
  /// In ar, this message translates to:
  /// **'تعديل الخطة'**
  String get editPlan;

  /// No description provided for @planName.
  ///
  /// In ar, this message translates to:
  /// **'اسم الخطة'**
  String get planName;

  /// No description provided for @planNameHint.
  ///
  /// In ar, this message translates to:
  /// **'مثل: شهري'**
  String get planNameHint;

  /// No description provided for @planDays.
  ///
  /// In ar, this message translates to:
  /// **'المدة بالأيام'**
  String get planDays;

  /// No description provided for @planDaysInvalid.
  ///
  /// In ar, this message translates to:
  /// **'المدة من 1 إلى 3660 يومًا.'**
  String get planDaysInvalid;

  /// No description provided for @planPrice.
  ///
  /// In ar, this message translates to:
  /// **'السعر'**
  String get planPrice;

  /// No description provided for @planActive.
  ///
  /// In ar, this message translates to:
  /// **'متاحة للتفعيل'**
  String get planActive;

  /// No description provided for @planActiveHint.
  ///
  /// In ar, this message translates to:
  /// **'إيقافها يخفيها من التفعيلات الجديدة ولا يغيّر ما سبق.'**
  String get planActiveHint;

  /// No description provided for @planOff.
  ///
  /// In ar, this message translates to:
  /// **'موقوفة'**
  String get planOff;

  /// No description provided for @settings.
  ///
  /// In ar, this message translates to:
  /// **'الإعدادات'**
  String get settings;

  /// No description provided for @settingsHint.
  ///
  /// In ar, this message translates to:
  /// **'المدة التجريبية ورقم الدعم'**
  String get settingsHint;

  /// No description provided for @paymentsHint.
  ///
  /// In ar, this message translates to:
  /// **'كل التفعيلات المسجّلة'**
  String get paymentsHint;

  /// No description provided for @audit.
  ///
  /// In ar, this message translates to:
  /// **'سجل الإدارة'**
  String get audit;

  /// No description provided for @auditHint.
  ///
  /// In ar, this message translates to:
  /// **'ما فعلته من هذا التطبيق'**
  String get auditHint;

  /// No description provided for @trialDays.
  ///
  /// In ar, this message translates to:
  /// **'المدة التجريبية بالأيام'**
  String get trialDays;

  /// No description provided for @trialDaysHelper.
  ///
  /// In ar, this message translates to:
  /// **'لكل عيادة تسجّل من الآن. صفر يعني أن العيادة الجديدة تحتاج إلى تفعيل قبل أن تعمل. العيادات المسجّلة تبقى على تواريخها.'**
  String get trialDaysHelper;

  /// No description provided for @trialDaysInvalid.
  ///
  /// In ar, this message translates to:
  /// **'المدة من 0 إلى 365 يومًا.'**
  String get trialDaysInvalid;

  /// No description provided for @supportWhatsapp.
  ///
  /// In ar, this message translates to:
  /// **'رقم واتساب الدعم'**
  String get supportWhatsapp;

  /// No description provided for @supportWhatsappHelper.
  ///
  /// In ar, this message translates to:
  /// **'يظهر للعيادة التي تحتاج إلى تنشيط.'**
  String get supportWhatsappHelper;

  /// No description provided for @supportWhatsappInvalid.
  ///
  /// In ar, this message translates to:
  /// **'اكتب الرقم بالصيغة الدولية، مثل ‎+963935200536.'**
  String get supportWhatsappInvalid;

  /// No description provided for @auditLogin.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل دخول'**
  String get auditLogin;

  /// No description provided for @auditLogout.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل خروج'**
  String get auditLogout;

  /// No description provided for @auditAdminCreated.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء حساب الإدارة'**
  String get auditAdminCreated;

  /// No description provided for @auditEnrolled.
  ///
  /// In ar, this message translates to:
  /// **'إعداد تطبيق المصادقة'**
  String get auditEnrolled;

  /// No description provided for @auditStepUp.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد بالرمز'**
  String get auditStepUp;

  /// No description provided for @auditRecoveryUsed.
  ///
  /// In ar, this message translates to:
  /// **'استعمال رمز استرجاع'**
  String get auditRecoveryUsed;

  /// No description provided for @auditClinicCreated.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء عيادة'**
  String get auditClinicCreated;

  /// No description provided for @auditLicenseChanged.
  ///
  /// In ar, this message translates to:
  /// **'تغيير ترخيص'**
  String get auditLicenseChanged;

  /// No description provided for @auditSettingsChanged.
  ///
  /// In ar, this message translates to:
  /// **'تغيير الإعدادات'**
  String get auditSettingsChanged;

  /// No description provided for @auditPlanCreated.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء خطة'**
  String get auditPlanCreated;

  /// No description provided for @auditPlanUpdated.
  ///
  /// In ar, this message translates to:
  /// **'تعديل خطة'**
  String get auditPlanUpdated;

  /// No description provided for @auditClinicActivated.
  ///
  /// In ar, this message translates to:
  /// **'تفعيل عيادة'**
  String get auditClinicActivated;

  /// No description provided for @auditCodeCreated.
  ///
  /// In ar, this message translates to:
  /// **'توليد رمز تنشيط'**
  String get auditCodeCreated;

  /// No description provided for @demoHint.
  ///
  /// In ar, this message translates to:
  /// **'نسخة للمراجعة ببيانات وهمية، لا تتصل بأي خادم. اكتب أي اسم وأي كلمة مرور، والرمز 123456. المدير الذي تضيفه من التطبيق يدخل باسمه وكلمة المرور المؤقتة التي ظهرت.'**
  String get demoHint;

  /// No description provided for @extend.
  ///
  /// In ar, this message translates to:
  /// **'تمديد مجاني'**
  String get extend;

  /// No description provided for @extendQuestion.
  ///
  /// In ar, this message translates to:
  /// **'تمديد مدة العيادة'**
  String get extendQuestion;

  /// No description provided for @extendHint.
  ///
  /// In ar, this message translates to:
  /// **'تُضاف الأيام إلى المدة الباقية دون تسجيل دفعة. إن كانت المدة منتهية فتبدأ من اليوم.'**
  String get extendHint;

  /// No description provided for @daysToAdd.
  ///
  /// In ar, this message translates to:
  /// **'عدد الأيام'**
  String get daysToAdd;

  /// No description provided for @extended.
  ///
  /// In ar, this message translates to:
  /// **'أُضيف {days} يومًا.'**
  String extended(int days);

  /// No description provided for @unrevoke.
  ///
  /// In ar, this message translates to:
  /// **'رفع الإلغاء النهائي'**
  String get unrevoke;

  /// No description provided for @unrevokeQuestion.
  ///
  /// In ar, this message translates to:
  /// **'رفع الإلغاء النهائي؟'**
  String get unrevokeQuestion;

  /// No description provided for @unrevokeHint.
  ///
  /// In ar, this message translates to:
  /// **'تعود العيادة إلى حالة «منتهية»: تقرأ بياناتها ولا تكتب حتى تفعّلها على خطة.'**
  String get unrevokeHint;

  /// No description provided for @unrevoked.
  ///
  /// In ar, this message translates to:
  /// **'رُفع الإلغاء. العيادة الآن منتهية وتحتاج إلى تفعيل.'**
  String get unrevoked;

  /// No description provided for @doctorPin.
  ///
  /// In ar, this message translates to:
  /// **'رمز دخول جديد للطبيب'**
  String get doctorPin;

  /// No description provided for @doctorPinHint.
  ///
  /// In ar, this message translates to:
  /// **'للطبيب الذي نسي رمزه. اكتب رمزًا جديدًا من ثمانية أرقام وأرسله له، واطلب منه تغييره بعد الدخول. تنتهي جلساته المفتوحة فورًا.'**
  String get doctorPinHint;

  /// No description provided for @newPin.
  ///
  /// In ar, this message translates to:
  /// **'الرمز الجديد (8 أرقام)'**
  String get newPin;

  /// No description provided for @pinInvalid.
  ///
  /// In ar, this message translates to:
  /// **'الرمز ثمانية أرقام.'**
  String get pinInvalid;

  /// No description provided for @authCode.
  ///
  /// In ar, this message translates to:
  /// **'رمز من تطبيق المصادقة'**
  String get authCode;

  /// No description provided for @doctorPinDone.
  ///
  /// In ar, this message translates to:
  /// **'تم وضع الرمز الجديد للطبيب.'**
  String get doctorPinDone;

  /// No description provided for @pendingCodes.
  ///
  /// In ar, this message translates to:
  /// **'رموز تنشيط لم تُستعمل'**
  String get pendingCodes;

  /// No description provided for @validUntil.
  ///
  /// In ar, this message translates to:
  /// **'صالح حتى {date}'**
  String validUntil(String date);

  /// No description provided for @cancelCode.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الرمز'**
  String get cancelCode;

  /// No description provided for @cancelCodeQuestion.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء هذا الرمز؟'**
  String get cancelCodeQuestion;

  /// No description provided for @cancelCodeHint.
  ///
  /// In ar, this message translates to:
  /// **'لن يستطيع الطبيب استعماله بعد الآن. الرموز الأخرى تبقى صالحة.'**
  String get cancelCodeHint;

  /// No description provided for @codeCancelled.
  ///
  /// In ar, this message translates to:
  /// **'أُلغي الرمز.'**
  String get codeCancelled;

  /// No description provided for @voidPayment.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الدفعة'**
  String get voidPayment;

  /// No description provided for @voidQuestion.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء هذه الدفعة؟'**
  String get voidQuestion;

  /// No description provided for @voidHint.
  ///
  /// In ar, this message translates to:
  /// **'للدفعة المسجّلة خطأً. تبقى ظاهرة ومشطوبة ولا تُحسب في الإيرادات. مدة العيادة لا تتغير: عدّلها بالإيقاف أو التمديد إن لزم.'**
  String get voidHint;

  /// No description provided for @voided.
  ///
  /// In ar, this message translates to:
  /// **'ملغاة'**
  String get voided;

  /// No description provided for @paymentVoided.
  ///
  /// In ar, this message translates to:
  /// **'أُلغيت الدفعة ولم تعد تُحسب في الإيرادات.'**
  String get paymentVoided;

  /// No description provided for @account.
  ///
  /// In ar, this message translates to:
  /// **'حسابي'**
  String get account;

  /// No description provided for @accountHint.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور ورموز الاسترجاع'**
  String get accountHint;

  /// No description provided for @changePassword.
  ///
  /// In ar, this message translates to:
  /// **'تغيير كلمة المرور'**
  String get changePassword;

  /// No description provided for @currentPassword.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور الحالية'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور الجديدة'**
  String get newPassword;

  /// No description provided for @repeatPassword.
  ///
  /// In ar, this message translates to:
  /// **'أعد كتابة الجديدة'**
  String get repeatPassword;

  /// No description provided for @passwordsDiffer.
  ///
  /// In ar, this message translates to:
  /// **'الكلمتان غير متطابقتين.'**
  String get passwordsDiffer;

  /// No description provided for @passwordRule.
  ///
  /// In ar, this message translates to:
  /// **'12 حرفًا على الأقل.'**
  String get passwordRule;

  /// No description provided for @passwordChangedHint.
  ///
  /// In ar, this message translates to:
  /// **'بعد التغيير تنتهي كل الجلسات وتسجّل الدخول من جديد.'**
  String get passwordChangedHint;

  /// No description provided for @renewCodes.
  ///
  /// In ar, this message translates to:
  /// **'رموز استرجاع جديدة'**
  String get renewCodes;

  /// No description provided for @renewCodesHint.
  ///
  /// In ar, this message translates to:
  /// **'أدخل رمزًا من تطبيق المصادقة. الرموز القديمة تتوقف عن العمل.'**
  String get renewCodesHint;

  /// No description provided for @renewCodesAbout.
  ///
  /// In ar, this message translates to:
  /// **'رموز الاسترجاع تدخلك إن فقدت تطبيق المصادقة. جدّدها إن استعملت بعضها أو شككت أن أحدًا رآها.'**
  String get renewCodesAbout;

  /// No description provided for @auditPaymentVoided.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء دفعة'**
  String get auditPaymentVoided;

  /// No description provided for @auditCodeCancelled.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء رمز تنشيط'**
  String get auditCodeCancelled;

  /// No description provided for @auditPinReset.
  ///
  /// In ar, this message translates to:
  /// **'رمز جديد لطبيب'**
  String get auditPinReset;

  /// No description provided for @auditPasswordChanged.
  ///
  /// In ar, this message translates to:
  /// **'تغيير كلمة مرور الإدارة'**
  String get auditPasswordChanged;

  /// No description provided for @auditCodesRenewed.
  ///
  /// In ar, this message translates to:
  /// **'تجديد رموز الاسترجاع'**
  String get auditCodesRenewed;

  /// No description provided for @releases.
  ///
  /// In ar, this message translates to:
  /// **'الإصدارات'**
  String get releases;

  /// No description provided for @releasesAbout.
  ///
  /// In ar, this message translates to:
  /// **'نسخ تطبيق الطبيب: متى تُعرض للأطباء، ومتى يصبح التحديث إلزاميًا.'**
  String get releasesAbout;

  /// No description provided for @releaseClinicsTotal.
  ///
  /// In ar, this message translates to:
  /// **'عدد العيادات'**
  String get releaseClinicsTotal;

  /// No description provided for @releaseClinicsUnknown.
  ///
  /// In ar, this message translates to:
  /// **'عيادات لم تُبلغ نسخة'**
  String get releaseClinicsUnknown;

  /// No description provided for @releaseClinicsUnknownHint.
  ///
  /// In ar, this message translates to:
  /// **'لم يتصل تطبيق طبيبها بعد بنسخة تُرسل رقمها، فلا تدخل في أعداد العيادات على كل نسخة أدناه.'**
  String get releaseClinicsUnknownHint;

  /// No description provided for @registerRelease.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل إصدار جديد'**
  String get registerRelease;

  /// No description provided for @noReleases.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد إصدارات مسجّلة بعد.'**
  String get noReleases;

  /// No description provided for @policyEntry.
  ///
  /// In ar, this message translates to:
  /// **'الحد الأدنى والصيانة'**
  String get policyEntry;

  /// No description provided for @buildNumber.
  ///
  /// In ar, this message translates to:
  /// **'البناء {build}'**
  String buildNumber(int build);

  /// No description provided for @relStaged.
  ///
  /// In ar, this message translates to:
  /// **'مجهّز (غير منشور)'**
  String get relStaged;

  /// No description provided for @relPublished.
  ///
  /// In ar, this message translates to:
  /// **'منشور'**
  String get relPublished;

  /// No description provided for @relPaused.
  ///
  /// In ar, this message translates to:
  /// **'موقوف مؤقتًا'**
  String get relPaused;

  /// No description provided for @relRevoked.
  ///
  /// In ar, this message translates to:
  /// **'مسحوب'**
  String get relRevoked;

  /// No description provided for @reqOptional.
  ///
  /// In ar, this message translates to:
  /// **'اختياري'**
  String get reqOptional;

  /// No description provided for @reqMandatory.
  ///
  /// In ar, this message translates to:
  /// **'إلزامي'**
  String get reqMandatory;

  /// No description provided for @mandatoryNowTag.
  ///
  /// In ar, this message translates to:
  /// **'ملزِم الآن'**
  String get mandatoryNowTag;

  /// No description provided for @fromDateLine.
  ///
  /// In ar, this message translates to:
  /// **'من تاريخ {date}'**
  String fromDateLine(String date);

  /// No description provided for @rolloutLine.
  ///
  /// In ar, this message translates to:
  /// **'نسبة الطرح {percent}%'**
  String rolloutLine(int percent);

  /// No description provided for @adoptionLine.
  ///
  /// In ar, this message translates to:
  /// **'عيادات على هذه النسخة: {count}'**
  String adoptionLine(int count);

  /// No description provided for @release.
  ///
  /// In ar, this message translates to:
  /// **'الإصدار'**
  String get release;

  /// No description provided for @versionNameLabel.
  ///
  /// In ar, this message translates to:
  /// **'اسم النسخة'**
  String get versionNameLabel;

  /// No description provided for @buildLabel.
  ///
  /// In ar, this message translates to:
  /// **'رقم البناء'**
  String get buildLabel;

  /// No description provided for @sizeLabel.
  ///
  /// In ar, this message translates to:
  /// **'الحجم'**
  String get sizeLabel;

  /// No description provided for @sizeMb.
  ///
  /// In ar, this message translates to:
  /// **'{size} ميغابايت'**
  String sizeMb(String size);

  /// No description provided for @sha256Label.
  ///
  /// In ar, this message translates to:
  /// **'بصمة الملف (SHA-256)'**
  String get sha256Label;

  /// No description provided for @apkUrlLabel.
  ///
  /// In ar, this message translates to:
  /// **'رابط التنزيل'**
  String get apkUrlLabel;

  /// No description provided for @notesLabel.
  ///
  /// In ar, this message translates to:
  /// **'ما الجديد'**
  String get notesLabel;

  /// No description provided for @publishedOn.
  ///
  /// In ar, this message translates to:
  /// **'نُشر في'**
  String get publishedOn;

  /// No description provided for @revokeReasonLabel.
  ///
  /// In ar, this message translates to:
  /// **'سبب السحب'**
  String get revokeReasonLabel;

  /// No description provided for @rolloutLabel.
  ///
  /// In ar, this message translates to:
  /// **'نسبة الطرح'**
  String get rolloutLabel;

  /// No description provided for @requirementLabel.
  ///
  /// In ar, this message translates to:
  /// **'نوع التحديث'**
  String get requirementLabel;

  /// No description provided for @mandatoryFromLabel.
  ///
  /// In ar, this message translates to:
  /// **'إلزامي من'**
  String get mandatoryFromLabel;

  /// No description provided for @adoptionLabel.
  ///
  /// In ar, this message translates to:
  /// **'عيادات على هذه النسخة'**
  String get adoptionLabel;

  /// No description provided for @mandatoryAtOnce.
  ///
  /// In ar, this message translates to:
  /// **'فورًا من نشره'**
  String get mandatoryAtOnce;

  /// No description provided for @releaseGone.
  ///
  /// In ar, this message translates to:
  /// **'لم يعد هذا الإصدار في القائمة.'**
  String get releaseGone;

  /// No description provided for @publish.
  ///
  /// In ar, this message translates to:
  /// **'نشر'**
  String get publish;

  /// No description provided for @publishQuestion.
  ///
  /// In ar, this message translates to:
  /// **'نشر هذا الإصدار؟'**
  String get publishQuestion;

  /// No description provided for @publishHint.
  ///
  /// In ar, this message translates to:
  /// **'سيُعرض على أطباء عياداتك كتحديث اختياري بحسب نسبة الطرح الحالية. لا يُجبر أحد على التحديث ما لم تجعله إلزاميًا.'**
  String get publishHint;

  /// No description provided for @publishDone.
  ///
  /// In ar, this message translates to:
  /// **'نُشر الإصدار.'**
  String get publishDone;

  /// No description provided for @pause.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف مؤقت'**
  String get pause;

  /// No description provided for @pauseQuestion.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف هذا الإصدار مؤقتًا؟'**
  String get pauseQuestion;

  /// No description provided for @pauseHint.
  ///
  /// In ar, this message translates to:
  /// **'لن يُعرض الإصدار لأحد بعد الآن. من ثبّته يبقى يعمل، ويمكنك استئنافه لاحقًا.'**
  String get pauseHint;

  /// No description provided for @pauseDone.
  ///
  /// In ar, this message translates to:
  /// **'أُوقف الإصدار مؤقتًا.'**
  String get pauseDone;

  /// No description provided for @resumeQuestion.
  ///
  /// In ar, this message translates to:
  /// **'استئناف هذا الإصدار؟'**
  String get resumeQuestion;

  /// No description provided for @resumeHint.
  ///
  /// In ar, this message translates to:
  /// **'سيعود الإصدار يُعرض على الأطباء كتحديث اختياري.'**
  String get resumeHint;

  /// No description provided for @resumeDone.
  ///
  /// In ar, this message translates to:
  /// **'استُؤنف الإصدار.'**
  String get resumeDone;

  /// No description provided for @revokeReleaseButton.
  ///
  /// In ar, this message translates to:
  /// **'سحب الإصدار'**
  String get revokeReleaseButton;

  /// No description provided for @revokeReleaseQuestion.
  ///
  /// In ar, this message translates to:
  /// **'سحب هذا الإصدار؟'**
  String get revokeReleaseQuestion;

  /// No description provided for @revokeReleaseHint.
  ///
  /// In ar, this message translates to:
  /// **'يُطلب ممن يستعمله أن ينتقل إلى إصدار أحدث منشور إن وُجد. لا يمكن التراجع عن السحب. اكتب سببه ليبقى في السجل.'**
  String get revokeReleaseHint;

  /// No description provided for @revokeReleaseEffect.
  ///
  /// In ar, this message translates to:
  /// **'من يستعمل هذه النسخة سيُجبر على التحديث إلى أحدث إصدار منشور ولن يعمل التطبيق عنده قبل ذلك. إن لم يوجد إصدار أحدث منشور يبقى يعمل. لا يمكن التراجع عن السحب.'**
  String get revokeReleaseEffect;

  /// No description provided for @releaseRevoked.
  ///
  /// In ar, this message translates to:
  /// **'سُحب الإصدار.'**
  String get releaseRevoked;

  /// No description provided for @requirementButton.
  ///
  /// In ar, this message translates to:
  /// **'النوع ونسبة الطرح'**
  String get requirementButton;

  /// No description provided for @requirementTitle.
  ///
  /// In ar, this message translates to:
  /// **'نوع التحديث ونسبة الطرح'**
  String get requirementTitle;

  /// No description provided for @requirementAbout.
  ///
  /// In ar, this message translates to:
  /// **'الاختياري يظهر للطبيب كعرض يستطيع تأجيله. الإلزامي يمنع النسخ الأقدم من العمل حتى تُحدَّث.'**
  String get requirementAbout;

  /// No description provided for @mandatoryNeedsPublished.
  ///
  /// In ar, this message translates to:
  /// **'يمكن جعل الإصدار إلزاميًا بعد نشره فقط.'**
  String get mandatoryNeedsPublished;

  /// No description provided for @mandatoryWhen.
  ///
  /// In ar, this message translates to:
  /// **'متى يبدأ الإلزام'**
  String get mandatoryWhen;

  /// No description provided for @mandatoryAtTime.
  ///
  /// In ar, this message translates to:
  /// **'في وقت محدد'**
  String get mandatoryAtTime;

  /// No description provided for @pickDateTime.
  ///
  /// In ar, this message translates to:
  /// **'اختر اليوم والوقت'**
  String get pickDateTime;

  /// No description provided for @rolloutField.
  ///
  /// In ar, this message translates to:
  /// **'نسبة الطرح (%)'**
  String get rolloutField;

  /// No description provided for @rolloutHelper.
  ///
  /// In ar, this message translates to:
  /// **'نسبة التثبيتات التي يُعرض عليها الإصدار. ابدأ بنسبة صغيرة لتجربته ثم ارفعها.'**
  String get rolloutHelper;

  /// No description provided for @rolloutInvalid.
  ///
  /// In ar, this message translates to:
  /// **'النسبة عدد صحيح من 0 إلى 100.'**
  String get rolloutInvalid;

  /// No description provided for @requirementSaved.
  ///
  /// In ar, this message translates to:
  /// **'حُفظ نوع التحديث.'**
  String get requirementSaved;

  /// No description provided for @mandatoryEffect.
  ///
  /// In ar, this message translates to:
  /// **'الأطباء الذين يستعملون نسخة أقدم لن يستطيعوا استعمال التطبيق حتى يحدّثوه، ويرفض الخادم طلباتهم. تأكد أن ملف التحديث سليم وأن رابطه يعمل قبل المتابعة.'**
  String get mandatoryEffect;

  /// No description provided for @mandatoryScheduledEffect.
  ///
  /// In ar, this message translates to:
  /// **'يبدأ الإلزام في {date}. بعدها لن يستطيع من يستعمل نسخة أقدم أن يعمل حتى يحدّث.'**
  String mandatoryScheduledEffect(String date);

  /// No description provided for @optionalEffect.
  ///
  /// In ar, this message translates to:
  /// **'يصبح التحديث اختياريًا من جديد: من لم يحدّث يعمل بنسخته إلى أن يختار.'**
  String get optionalEffect;

  /// No description provided for @resumeMandatoryEffect.
  ///
  /// In ar, this message translates to:
  /// **'هذا الإصدار إلزامي، فاستئنافه يُجبر الأطباء على التحديث ولا يعمل التطبيق عندهم قبل ذلك.'**
  String get resumeMandatoryEffect;

  /// No description provided for @impactLine.
  ///
  /// In ar, this message translates to:
  /// **'يؤثر على {affected} عيادة (+{unknown} لم تُبلغ نسخة)'**
  String impactLine(int affected, int unknown);

  /// No description provided for @impactHint.
  ///
  /// In ar, this message translates to:
  /// **'العدد حدّ أعلى، فالخادم لا يعرف أي التثبيتات تقع في نسبة الطرح.'**
  String get impactHint;

  /// No description provided for @confirmCodeHint.
  ///
  /// In ar, this message translates to:
  /// **'للتأكيد أدخل رمزًا جديدًا من تطبيق المصادقة.'**
  String get confirmCodeHint;

  /// No description provided for @confirmChange.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد التغيير'**
  String get confirmChange;

  /// No description provided for @checkingImpact.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ حساب الأثر…'**
  String get checkingImpact;

  /// No description provided for @newRelease.
  ///
  /// In ar, this message translates to:
  /// **'إصدار جديد'**
  String get newRelease;

  /// No description provided for @newReleaseHint.
  ///
  /// In ar, this message translates to:
  /// **'يُسجَّل الإصدار «مجهّزًا» ولا يراه أحد حتى تنشره. ارفع ملف APK إلى الرابط الثابت أولًا ثم أدخل بياناته هنا.'**
  String get newReleaseHint;

  /// No description provided for @buildField.
  ///
  /// In ar, this message translates to:
  /// **'رقم البناء (versionCode)'**
  String get buildField;

  /// No description provided for @buildInvalid.
  ///
  /// In ar, this message translates to:
  /// **'رقم البناء عدد صحيح من 1.'**
  String get buildInvalid;

  /// No description provided for @versionNameField.
  ///
  /// In ar, this message translates to:
  /// **'اسم النسخة'**
  String get versionNameField;

  /// No description provided for @versionNameInvalid.
  ///
  /// In ar, this message translates to:
  /// **'حتى 40 حرفًا: أحرف إنكليزية وأرقام ونقاط وشرطات، وتبدأ بحرف أو رقم.'**
  String get versionNameInvalid;

  /// No description provided for @apkUrlField.
  ///
  /// In ar, this message translates to:
  /// **'رابط تنزيل APK (https)'**
  String get apkUrlField;

  /// No description provided for @apkUrlInvalid.
  ///
  /// In ar, this message translates to:
  /// **'أدخل رابطًا يبدأ بـ https وبه اسم موقع، حتى 500 حرف.'**
  String get apkUrlInvalid;

  /// No description provided for @shaField.
  ///
  /// In ar, this message translates to:
  /// **'بصمة الملف SHA-256'**
  String get shaField;

  /// No description provided for @shaInvalid.
  ///
  /// In ar, this message translates to:
  /// **'64 خانة سداسية عشرية (الأرقام 0-9 والحروف a-f).'**
  String get shaInvalid;

  /// No description provided for @sizeField.
  ///
  /// In ar, this message translates to:
  /// **'الحجم بالبايت'**
  String get sizeField;

  /// No description provided for @sizeInvalid.
  ///
  /// In ar, this message translates to:
  /// **'الحجم من 1 بايت إلى 2 غيغابايت.'**
  String get sizeInvalid;

  /// No description provided for @notesField.
  ///
  /// In ar, this message translates to:
  /// **'ما الجديد (بالعربية)'**
  String get notesField;

  /// No description provided for @notesInvalid.
  ///
  /// In ar, this message translates to:
  /// **'اكتب ما الجديد في هذا الإصدار، حتى 1000 حرف.'**
  String get notesInvalid;

  /// No description provided for @releaseRegistered.
  ///
  /// In ar, this message translates to:
  /// **'سُجّل الإصدار ولم يُنشر بعد.'**
  String get releaseRegistered;

  /// No description provided for @policyTitle.
  ///
  /// In ar, this message translates to:
  /// **'الحد الأدنى والصيانة'**
  String get policyTitle;

  /// No description provided for @minBuildField.
  ///
  /// In ar, this message translates to:
  /// **'الحد الأدنى للبناء'**
  String get minBuildField;

  /// No description provided for @minBuildAbout.
  ///
  /// In ar, this message translates to:
  /// **'الحد الأدنى: كل نسخة رقم بنائها أقل منه تُجبر على التحديث ولا تعمل قبله. اتركه 0 لعدم إجبار أحد.'**
  String get minBuildAbout;

  /// No description provided for @minBuildInvalid.
  ///
  /// In ar, this message translates to:
  /// **'عدد صحيح من 0.'**
  String get minBuildInvalid;

  /// No description provided for @maintenanceAbout.
  ///
  /// In ar, this message translates to:
  /// **'الصيانة: توقف التطبيق مؤقتًا عند كل الأطباء وتعرض لهم رسالتك حتى الوقت الذي تحدده، بحد أقصى سبعة أيام.'**
  String get maintenanceAbout;

  /// No description provided for @maintenanceOn.
  ///
  /// In ar, this message translates to:
  /// **'صيانة مؤقتة'**
  String get maintenanceOn;

  /// No description provided for @maintenanceMessageField.
  ///
  /// In ar, this message translates to:
  /// **'رسالة الصيانة للأطباء'**
  String get maintenanceMessageField;

  /// No description provided for @maintenanceMessageInvalid.
  ///
  /// In ar, this message translates to:
  /// **'اكتب رسالة للأطباء، حتى 300 حرف.'**
  String get maintenanceMessageInvalid;

  /// No description provided for @maintenanceUntilLabel.
  ///
  /// In ar, this message translates to:
  /// **'تنتهي الصيانة'**
  String get maintenanceUntilLabel;

  /// No description provided for @maintenanceTimeInvalid.
  ///
  /// In ar, this message translates to:
  /// **'اختر وقت انتهاء يقع في المستقبل وخلال سبعة أيام.'**
  String get maintenanceTimeInvalid;

  /// No description provided for @maintenanceRunning.
  ///
  /// In ar, this message translates to:
  /// **'الصيانة قائمة الآن حتى {until}'**
  String maintenanceRunning(String until);

  /// No description provided for @maintenanceNone.
  ///
  /// In ar, this message translates to:
  /// **'لا صيانة حاليًا.'**
  String get maintenanceNone;

  /// No description provided for @endMaintenance.
  ///
  /// In ar, this message translates to:
  /// **'إنهاء الصيانة الآن'**
  String get endMaintenance;

  /// No description provided for @policyNoChange.
  ///
  /// In ar, this message translates to:
  /// **'لا تغيير لحفظه.'**
  String get policyNoChange;

  /// No description provided for @policySaved.
  ///
  /// In ar, this message translates to:
  /// **'حُفظ الحد الأدنى والصيانة.'**
  String get policySaved;

  /// No description provided for @maintenanceEnded.
  ///
  /// In ar, this message translates to:
  /// **'انتهت الصيانة.'**
  String get maintenanceEnded;

  /// No description provided for @minBuildRaiseEffect.
  ///
  /// In ar, this message translates to:
  /// **'كل من رقم بنائه أقل من {build} سيُجبر على التحديث ولن يعمل التطبيق عنده قبل ذلك.'**
  String minBuildRaiseEffect(int build);

  /// No description provided for @minBuildLowerEffect.
  ///
  /// In ar, this message translates to:
  /// **'يُخفَّض الحد الأدنى فتعمل النسخ الأقدم من جديد.'**
  String get minBuildLowerEffect;

  /// No description provided for @maintenanceStartEffect.
  ///
  /// In ar, this message translates to:
  /// **'سيتوقف التطبيق عند كل الأطباء ويعرض رسالتك حتى {until}. لن يستطيع أحد العمل في هذه الفترة.'**
  String maintenanceStartEffect(String until);

  /// No description provided for @maintenanceEndEffect.
  ///
  /// In ar, this message translates to:
  /// **'ستنتهي الصيانة الآن ويعود التطبيق للعمل عند الأطباء.'**
  String get maintenanceEndEffect;

  /// No description provided for @pickerTitle.
  ///
  /// In ar, this message translates to:
  /// **'اليوم والوقت'**
  String get pickerTitle;

  /// No description provided for @pickerHour.
  ///
  /// In ar, this message translates to:
  /// **'الساعة'**
  String get pickerHour;

  /// No description provided for @pickerMinute.
  ///
  /// In ar, this message translates to:
  /// **'الدقيقة'**
  String get pickerMinute;

  /// No description provided for @pickerAm.
  ///
  /// In ar, this message translates to:
  /// **'صباحًا'**
  String get pickerAm;

  /// No description provided for @pickerPm.
  ///
  /// In ar, this message translates to:
  /// **'مساءً'**
  String get pickerPm;

  /// No description provided for @amShort.
  ///
  /// In ar, this message translates to:
  /// **'ص'**
  String get amShort;

  /// No description provided for @pmShort.
  ///
  /// In ar, this message translates to:
  /// **'م'**
  String get pmShort;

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

  /// No description provided for @pickerChoose.
  ///
  /// In ar, this message translates to:
  /// **'اختيار'**
  String get pickerChoose;

  /// No description provided for @auditReleaseRegistered.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل إصدار'**
  String get auditReleaseRegistered;

  /// No description provided for @auditReleasePublished.
  ///
  /// In ar, this message translates to:
  /// **'نشر إصدار'**
  String get auditReleasePublished;

  /// No description provided for @auditReleasePaused.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف إصدار مؤقتًا'**
  String get auditReleasePaused;

  /// No description provided for @auditReleaseResumed.
  ///
  /// In ar, this message translates to:
  /// **'استئناف إصدار'**
  String get auditReleaseResumed;

  /// No description provided for @auditReleaseRevoked.
  ///
  /// In ar, this message translates to:
  /// **'سحب إصدار'**
  String get auditReleaseRevoked;

  /// No description provided for @auditReleaseRequirement.
  ///
  /// In ar, this message translates to:
  /// **'تغيير نوع تحديث إصدار'**
  String get auditReleaseRequirement;

  /// No description provided for @auditPolicyChanged.
  ///
  /// In ar, this message translates to:
  /// **'تغيير الحد الأدنى أو الصيانة'**
  String get auditPolicyChanged;

  /// No description provided for @resumeRelease.
  ///
  /// In ar, this message translates to:
  /// **'استئناف'**
  String get resumeRelease;

  /// No description provided for @reasonRequired.
  ///
  /// In ar, this message translates to:
  /// **'السبب (مطلوب)'**
  String get reasonRequired;

  /// No description provided for @reasonRequiredHint.
  ///
  /// In ar, this message translates to:
  /// **'اكتب سبب السحب أولًا.'**
  String get reasonRequiredHint;

  /// No description provided for @makeMandatoryQuestion.
  ///
  /// In ar, this message translates to:
  /// **'جعل التحديث إلزاميًا؟'**
  String get makeMandatoryQuestion;

  /// No description provided for @makeOptionalQuestion.
  ///
  /// In ar, this message translates to:
  /// **'جعل التحديث اختياريًا؟'**
  String get makeOptionalQuestion;

  /// No description provided for @newClinic.
  ///
  /// In ar, this message translates to:
  /// **'عيادة جديدة'**
  String get newClinic;

  /// No description provided for @newClinicAbout.
  ///
  /// In ar, this message translates to:
  /// **'لطبيب لم يسجّل بنفسه. يدخل الطبيب برقم هاتفه والرمز الذي تكتبه هنا، وتبدأ عيادته بفترة تجريبية.'**
  String get newClinicAbout;

  /// No description provided for @clinicNameField.
  ///
  /// In ar, this message translates to:
  /// **'اسم العيادة'**
  String get clinicNameField;

  /// No description provided for @doctorNameField.
  ///
  /// In ar, this message translates to:
  /// **'اسم الطبيب'**
  String get doctorNameField;

  /// No description provided for @doctorPhoneField.
  ///
  /// In ar, this message translates to:
  /// **'هاتف الطبيب'**
  String get doctorPhoneField;

  /// No description provided for @doctorPhoneHint.
  ///
  /// In ar, this message translates to:
  /// **'يسجّل الطبيب الدخول بهذا الرقم.'**
  String get doctorPhoneHint;

  /// No description provided for @phoneInvalid.
  ///
  /// In ar, this message translates to:
  /// **'اكتب رقم هاتف صحيحًا.'**
  String get phoneInvalid;

  /// No description provided for @firstPin.
  ///
  /// In ar, this message translates to:
  /// **'رمز الدخول الأول (8 أرقام)'**
  String get firstPin;

  /// No description provided for @firstPinHint.
  ///
  /// In ar, this message translates to:
  /// **'أرسله للطبيب، ويغيّره بعد أول دخول.'**
  String get firstPinHint;

  /// No description provided for @trialDaysNew.
  ///
  /// In ar, this message translates to:
  /// **'أيام التجربة'**
  String get trialDaysNew;

  /// No description provided for @newTrialDaysInvalid.
  ///
  /// In ar, this message translates to:
  /// **'من يوم واحد إلى 3660 يومًا.'**
  String get newTrialDaysInvalid;

  /// No description provided for @createClinic.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء العيادة'**
  String get createClinic;

  /// No description provided for @clinicCreated.
  ///
  /// In ar, this message translates to:
  /// **'أُنشئت العيادة. أرسل للطبيب رقم هاتفه ورمز الدخول.'**
  String get clinicCreated;

  /// No description provided for @whatsappDoctor.
  ///
  /// In ar, this message translates to:
  /// **'مراسلة الطبيب على واتساب'**
  String get whatsappDoctor;

  /// No description provided for @cannotOpenWhatsapp.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فتح واتساب على هذا الجهاز.'**
  String get cannotOpenWhatsapp;

  /// No description provided for @legal.
  ///
  /// In ar, this message translates to:
  /// **'الشروط والخصوصية'**
  String get legal;

  /// No description provided for @legalHint.
  ///
  /// In ar, this message translates to:
  /// **'شروط الاستخدام وسياسة الخصوصية التي يوافق عليها المستخدمون'**
  String get legalHint;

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

  /// No description provided for @legalVersionLine.
  ///
  /// In ar, this message translates to:
  /// **'النسخة {version}، نُشرت في {date}'**
  String legalVersionLine(int version, String date);

  /// No description provided for @legalNeverPublished.
  ///
  /// In ar, this message translates to:
  /// **'لم تُنشر بعد'**
  String get legalNeverPublished;

  /// No description provided for @legalDraftNote.
  ///
  /// In ar, this message translates to:
  /// **'هذه مسودة غير منشورة ولا يراها أحد بعد. املأ ما بين القوسين [ ] قبل النشر، واعرض النص على محامٍ ليراجعه.'**
  String get legalDraftNote;

  /// No description provided for @legalBody.
  ///
  /// In ar, this message translates to:
  /// **'نص الوثيقة'**
  String get legalBody;

  /// No description provided for @legalCount.
  ///
  /// In ar, this message translates to:
  /// **'{count} / {limit}'**
  String legalCount(int count, int limit);

  /// No description provided for @legalTooLong.
  ///
  /// In ar, this message translates to:
  /// **'النص أطول من الحد المسموح.'**
  String get legalTooLong;

  /// No description provided for @legalPublish.
  ///
  /// In ar, this message translates to:
  /// **'نشر نسخة جديدة'**
  String get legalPublish;

  /// No description provided for @legalPublishQuestion.
  ///
  /// In ar, this message translates to:
  /// **'نشر نسخة جديدة من «{name}»؟'**
  String legalPublishQuestion(String name);

  /// No description provided for @legalPublishEffect.
  ///
  /// In ar, this message translates to:
  /// **'سيُطلب من كل مستخدم أن يوافق على النسخة الجديدة عند دخوله القادم إلى التطبيق. النسخة المنشورة لا تُعدَّل ولا تُحذف، وأي تصحيح بعدها نسخة جديدة.'**
  String get legalPublishEffect;

  /// No description provided for @legalPublished.
  ///
  /// In ar, this message translates to:
  /// **'نُشرت النسخة {version}.'**
  String legalPublished(int version);

  /// No description provided for @legalUnchanged.
  ///
  /// In ar, this message translates to:
  /// **'لم يتغيّر النص.'**
  String get legalUnchanged;

  /// No description provided for @legalLeaveQuestion.
  ///
  /// In ar, this message translates to:
  /// **'الخروج دون نشر؟'**
  String get legalLeaveQuestion;

  /// No description provided for @legalLeaveHint.
  ///
  /// In ar, this message translates to:
  /// **'في النص تعديلات لم تُنشر، وستضيع إن خرجت الآن.'**
  String get legalLeaveHint;

  /// No description provided for @legalLeave.
  ///
  /// In ar, this message translates to:
  /// **'خروج'**
  String get legalLeave;

  /// No description provided for @auditLegalPublished.
  ///
  /// In ar, this message translates to:
  /// **'نشر نسخة من الشروط أو الخصوصية'**
  String get auditLegalPublished;

  /// No description provided for @administrators.
  ///
  /// In ar, this message translates to:
  /// **'المديرون'**
  String get administrators;

  /// No description provided for @administratorsHint.
  ///
  /// In ar, this message translates to:
  /// **'إضافة مدير وتعطيله'**
  String get administratorsHint;

  /// No description provided for @adminsAbout.
  ///
  /// In ar, this message translates to:
  /// **'لكل مدير الصلاحيات نفسها. يُعطَّل المدير ولا يُحذف، فيبقى اسمه في السجل.'**
  String get adminsAbout;

  /// No description provided for @addAdmin.
  ///
  /// In ar, this message translates to:
  /// **'إضافة مدير'**
  String get addAdmin;

  /// No description provided for @addAdminAction.
  ///
  /// In ar, this message translates to:
  /// **'إضافة'**
  String get addAdminAction;

  /// No description provided for @adminActive.
  ///
  /// In ar, this message translates to:
  /// **'فعّال'**
  String get adminActive;

  /// No description provided for @adminDisabled.
  ///
  /// In ar, this message translates to:
  /// **'معطّل'**
  String get adminDisabled;

  /// No description provided for @adminEnrolled.
  ///
  /// In ar, this message translates to:
  /// **'أكمل إعداد المصادقة'**
  String get adminEnrolled;

  /// No description provided for @adminNotEnrolled.
  ///
  /// In ar, this message translates to:
  /// **'لم يكمل إعداد المصادقة'**
  String get adminNotEnrolled;

  /// No description provided for @thisIsYou.
  ///
  /// In ar, this message translates to:
  /// **'أنت'**
  String get thisIsYou;

  /// No description provided for @trustedPhonesCount.
  ///
  /// In ar, this message translates to:
  /// **'الهواتف الموثوقة: {count}'**
  String trustedPhonesCount(int count);

  /// No description provided for @addedOnLine.
  ///
  /// In ar, this message translates to:
  /// **'أُضيف في {date}'**
  String addedOnLine(String date);

  /// No description provided for @disableAdmin.
  ///
  /// In ar, this message translates to:
  /// **'تعطيل'**
  String get disableAdmin;

  /// No description provided for @enableAdmin.
  ///
  /// In ar, this message translates to:
  /// **'إعادة التفعيل'**
  String get enableAdmin;

  /// No description provided for @disableAdminQuestion.
  ///
  /// In ar, this message translates to:
  /// **'تعطيل {name}؟'**
  String disableAdminQuestion(String name);

  /// No description provided for @disableAdminEffect.
  ///
  /// In ar, this message translates to:
  /// **'لن يستطيع {name} الدخول، وتنتهي كل جلساته ويُلغى ما وثق به من هواتف. لا يُحذف حسابه ويبقى اسمه في السجل، ويمكنك إعادة تفعيله لاحقًا.'**
  String disableAdminEffect(String name);

  /// No description provided for @enableAdminQuestion.
  ///
  /// In ar, this message translates to:
  /// **'إعادة تفعيل {name}؟'**
  String enableAdminQuestion(String name);

  /// No description provided for @enableAdminEffect.
  ///
  /// In ar, this message translates to:
  /// **'سيستطيع {name} الدخول من جديد بكلمة المرور والرمز. هواتفه الموثوقة السابقة تبقى ملغاة، وعليه تفعيل البصمة من جديد.'**
  String enableAdminEffect(String name);

  /// No description provided for @adminDisabledDone.
  ///
  /// In ar, this message translates to:
  /// **'عُطّل المدير.'**
  String get adminDisabledDone;

  /// No description provided for @adminEnabledDone.
  ///
  /// In ar, this message translates to:
  /// **'أُعيد تفعيل المدير.'**
  String get adminEnabledDone;

  /// No description provided for @newAdminAbout.
  ///
  /// In ar, this message translates to:
  /// **'اكتب اسم مستخدم للمدير الجديد. يولّد الخادم كلمة مرور مؤقتة تظهر لك مرة واحدة، ويغيّرها المدير الجديد عند أول دخول ثم يربط تطبيق المصادقة.'**
  String get newAdminAbout;

  /// No description provided for @adminUsernameHelper.
  ///
  /// In ar, this message translates to:
  /// **'من 3 إلى 40 خانة: أحرف إنكليزية صغيرة وأرقام ونقاط وشرطات.'**
  String get adminUsernameHelper;

  /// No description provided for @adminNameInvalid.
  ///
  /// In ar, this message translates to:
  /// **'اسم المستخدم من 3 إلى 40 خانة: أحرف إنكليزية صغيرة وأرقام ونقاط وشرطات.'**
  String get adminNameInvalid;

  /// No description provided for @adminNameTaken.
  ///
  /// In ar, this message translates to:
  /// **'اسم المستخدم هذا مستعمل. اختر اسمًا آخر.'**
  String get adminNameTaken;

  /// No description provided for @addAdminEffect.
  ///
  /// In ar, this message translates to:
  /// **'سيُضاف المدير {name} بالصلاحيات نفسها التي لديك، وتظهر لك كلمة مرور مؤقتة مرة واحدة فقط.'**
  String addAdminEffect(String name);

  /// No description provided for @tempPasswordTitle.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور المؤقتة'**
  String get tempPasswordTitle;

  /// No description provided for @tempPasswordHint.
  ///
  /// In ar, this message translates to:
  /// **'تمّت إضافة {name}. سلّم له هذه الكلمة مباشرة وبسرّية. يغيّرها عند أول دخول، ثم يربط تطبيق المصادقة ويحفظ رموز الاسترجاع.'**
  String tempPasswordHint(String name);

  /// No description provided for @tempPasswordWarning.
  ///
  /// In ar, this message translates to:
  /// **'تظهر هذه الكلمة الآن مرة واحدة فقط ولا يمكن عرضها لاحقًا. لا تتركها في رسالة عامة أو لقطة شاشة.'**
  String get tempPasswordWarning;

  /// No description provided for @tempPasswordHanded.
  ///
  /// In ar, this message translates to:
  /// **'سلّمتها، تم'**
  String get tempPasswordHanded;

  /// No description provided for @trustedDevices.
  ///
  /// In ar, this message translates to:
  /// **'الأجهزة الموثوقة'**
  String get trustedDevices;

  /// No description provided for @trustedDevicesHint.
  ///
  /// In ar, this message translates to:
  /// **'الهواتف التي تدخل بالبصمة'**
  String get trustedDevicesHint;

  /// No description provided for @trustedDevicesAbout.
  ///
  /// In ar, this message translates to:
  /// **'الهاتف الموثوق يدخل بالبصمة وحدها دون كلمة مرور ولا رمز، وتؤكد به الإجراءات الحساسة. تنتهي الثقة بالهاتف إن لم يُستعمل 90 يومًا، وعند تغيير كلمة المرور أو تجديد رموز الاسترجاع أو تعطيل المدير. الحد الأقصى خمسة هواتف. ألغِ الثقة بأي هاتف ضاع فورًا.'**
  String get trustedDevicesAbout;

  /// No description provided for @noTrustedDevices.
  ///
  /// In ar, this message translates to:
  /// **'لا هواتف موثوقة بعد.'**
  String get noTrustedDevices;

  /// No description provided for @thisPhoneTag.
  ///
  /// In ar, this message translates to:
  /// **'هذا الهاتف'**
  String get thisPhoneTag;

  /// No description provided for @deviceLastUsed.
  ///
  /// In ar, this message translates to:
  /// **'آخر استعمال: {date}'**
  String deviceLastUsed(String date);

  /// No description provided for @deviceNeverUsed.
  ///
  /// In ar, this message translates to:
  /// **'لم يُستعمل بعد'**
  String get deviceNeverUsed;

  /// No description provided for @deviceIdle.
  ///
  /// In ar, this message translates to:
  /// **'انتهت الثقة: لم يُستعمل منذ 90 يومًا. ألغِ الثقة به لإزالته من القائمة.'**
  String get deviceIdle;

  /// No description provided for @revokeDevice.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الثقة'**
  String get revokeDevice;

  /// No description provided for @revokeDeviceQuestion.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الثقة بهذا الهاتف؟'**
  String get revokeDeviceQuestion;

  /// No description provided for @revokeDeviceHint.
  ///
  /// In ar, this message translates to:
  /// **'لن يستطيع {label} الدخول بالبصمة بعد الآن. يمكن تفعيلها عليه من جديد لاحقًا.'**
  String revokeDeviceHint(String label);

  /// No description provided for @deviceRevoked.
  ///
  /// In ar, this message translates to:
  /// **'أُلغيت الثقة بالهاتف.'**
  String get deviceRevoked;

  /// No description provided for @fingerprintSwitch.
  ///
  /// In ar, this message translates to:
  /// **'الدخول بالبصمة على هذا الهاتف'**
  String get fingerprintSwitch;

  /// No description provided for @fingerprintSwitchHint.
  ///
  /// In ar, this message translates to:
  /// **'يدخل هذا الهاتف ويؤكد الإجراءات الحساسة بالبصمة.'**
  String get fingerprintSwitchHint;

  /// No description provided for @fingerprintUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'هذا الهاتف لا يوفّر البصمة لهذا التطبيق، فالدخول بكلمة المرور والرمز.'**
  String get fingerprintUnavailable;

  /// No description provided for @phoneTakenByOther.
  ///
  /// In ar, this message translates to:
  /// **'هذا الهاتف موثوق لمدير آخر ({name}) ولا يحمل أكثر من حساب.'**
  String phoneTakenByOther(String name);

  /// No description provided for @accountEndsTrustedPhones.
  ///
  /// In ar, this message translates to:
  /// **'تغيير كلمة المرور أو تجديد الرموز يُلغي الثقة بكل الهواتف الموثوقة.'**
  String get accountEndsTrustedPhones;

  /// No description provided for @offerTitle.
  ///
  /// In ar, this message translates to:
  /// **'تفعيل البصمة على هذا الهاتف؟'**
  String get offerTitle;

  /// No description provided for @offerBody.
  ///
  /// In ar, this message translates to:
  /// **'تدخل بعدها بالبصمة وحدها دون كلمة مرور ولا رمز، وتؤكد بها الإجراءات الحساسة. يُنشأ مفتاح داخل الهاتف لا يخرج منه، ويتوقف إن أضفت بصمة جديدة إلى الهاتف. يمكنك إلغاؤها في أي وقت من «الأجهزة الموثوقة».'**
  String get offerBody;

  /// No description provided for @offerEnable.
  ///
  /// In ar, this message translates to:
  /// **'تفعيل'**
  String get offerEnable;

  /// No description provided for @offerLater.
  ///
  /// In ar, this message translates to:
  /// **'ليس الآن'**
  String get offerLater;

  /// No description provided for @phoneNameField.
  ///
  /// In ar, this message translates to:
  /// **'اسم الهاتف'**
  String get phoneNameField;

  /// No description provided for @phoneNameHelper.
  ///
  /// In ar, this message translates to:
  /// **'اسم تتعرف عليه في قائمة الهواتف.'**
  String get phoneNameHelper;

  /// No description provided for @defaultPhoneName.
  ///
  /// In ar, this message translates to:
  /// **'هذا الهاتف'**
  String get defaultPhoneName;

  /// No description provided for @fingerprintEnabled.
  ///
  /// In ar, this message translates to:
  /// **'تم تفعيل البصمة على هذا الهاتف.'**
  String get fingerprintEnabled;

  /// No description provided for @enableFingerprintTitle.
  ///
  /// In ar, this message translates to:
  /// **'تفعيل البصمة'**
  String get enableFingerprintTitle;

  /// No description provided for @enableFingerprintEffect.
  ///
  /// In ar, this message translates to:
  /// **'تفعيل البصمة على هذا الهاتف يحتاج إلى تأكيد الهوية من جديد.'**
  String get enableFingerprintEffect;

  /// No description provided for @signInWithFingerprint.
  ///
  /// In ar, this message translates to:
  /// **'الدخول بالبصمة'**
  String get signInWithFingerprint;

  /// No description provided for @orPassword.
  ///
  /// In ar, this message translates to:
  /// **'أو بكلمة المرور'**
  String get orPassword;

  /// No description provided for @fingerprintRemoved.
  ///
  /// In ar, this message translates to:
  /// **'أُزيلت الثقة بهذا الهاتف. بعد الدخول بكلمة المرور والرمز يمكنك تفعيل البصمة من جديد.'**
  String get fingerprintRemoved;

  /// No description provided for @proveWithFingerprint.
  ///
  /// In ar, this message translates to:
  /// **'التأكيد بالبصمة'**
  String get proveWithFingerprint;

  /// No description provided for @orTypeCode.
  ///
  /// In ar, this message translates to:
  /// **'أو أدخل رمزًا من تطبيق المصادقة.'**
  String get orTypeCode;

  /// No description provided for @newPasswordTitle.
  ///
  /// In ar, this message translates to:
  /// **'كلمة مرور جديدة'**
  String get newPasswordTitle;

  /// No description provided for @newPasswordHint.
  ///
  /// In ar, this message translates to:
  /// **'دخلت بكلمة مرور مؤقتة. اختر كلمة مرور خاصة بك لا يعرفها غيرك، ثم تُعدّ تطبيق المصادقة.'**
  String get newPasswordHint;

  /// No description provided for @passwordSameAsTemporary.
  ///
  /// In ar, this message translates to:
  /// **'اختر كلمة مختلفة عن المؤقتة.'**
  String get passwordSameAsTemporary;

  /// No description provided for @savePasswordNext.
  ///
  /// In ar, this message translates to:
  /// **'حفظ ومتابعة'**
  String get savePasswordNext;

  /// No description provided for @auditAdminDisabled.
  ///
  /// In ar, this message translates to:
  /// **'تعطيل مدير'**
  String get auditAdminDisabled;

  /// No description provided for @auditAdminEnabled.
  ///
  /// In ar, this message translates to:
  /// **'إعادة تفعيل مدير'**
  String get auditAdminEnabled;

  /// No description provided for @auditDeviceEnrolled.
  ///
  /// In ar, this message translates to:
  /// **'تفعيل البصمة على هاتف'**
  String get auditDeviceEnrolled;

  /// No description provided for @auditDeviceRevoked.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الثقة بهاتف'**
  String get auditDeviceRevoked;

  /// No description provided for @auditDeviceLogin.
  ///
  /// In ar, this message translates to:
  /// **'دخول بالبصمة'**
  String get auditDeviceLogin;

  /// No description provided for @auditDeviceStepUp.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد بالبصمة'**
  String get auditDeviceStepUp;

  /// No description provided for @demoFingerprintTitle.
  ///
  /// In ar, this message translates to:
  /// **'البصمة (محاكاة)'**
  String get demoFingerprintTitle;

  /// No description provided for @demoFingerprintBody.
  ///
  /// In ar, this message translates to:
  /// **'في الهاتف الحقيقي يظهر هنا نظام البصمة. هذه نسخة للمراجعة: اضغط «بصمتي مطابقة» لمحاكاة بصمة صحيحة.'**
  String get demoFingerprintBody;

  /// No description provided for @demoFingerprintMatch.
  ///
  /// In ar, this message translates to:
  /// **'بصمتي مطابقة'**
  String get demoFingerprintMatch;

  /// No description provided for @updateTitle.
  ///
  /// In ar, this message translates to:
  /// **'يتوفر تحديث'**
  String get updateTitle;

  /// No description provided for @updateAbout.
  ///
  /// In ar, this message translates to:
  /// **'صدرت نسخة أحدث من تطبيق الإدارة. حدّث الآن من هنا، وسيطلب منك أندرويد تأكيد التثبيت.'**
  String get updateAbout;

  /// No description provided for @updateAllow.
  ///
  /// In ar, this message translates to:
  /// **'اسمح لتطبيق الإدارة بتثبيت التطبيقات من الإعدادات التي فُتحت، ثم ارجع واضغط «تحديث».'**
  String get updateAllow;

  /// No description provided for @updateFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تنزيل التحديث. تحقق من الاتصال وحاول مجددًا.'**
  String get updateFailed;

  /// No description provided for @updateLater.
  ///
  /// In ar, this message translates to:
  /// **'لاحقًا'**
  String get updateLater;

  /// No description provided for @updateNow.
  ///
  /// In ar, this message translates to:
  /// **'تحديث'**
  String get updateNow;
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
