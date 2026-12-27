import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// The owner-facing message for a server error code, or null for a code without its own.
String? adminMessage(String code) => switch (code) {
  'INVALID_CREDENTIALS' => 'اسم المستخدم أو كلمة المرور غير صحيحة.',
  'INVALID_CODE' => 'الرمز غير صحيح. انتظر رمزًا جديدًا من تطبيق المصادقة ثم حاول.',
  'TOO_MANY_ATTEMPTS' => 'محاولات كثيرة. انتظر ربع ساعة ثم حاول.',
  'STEP_UP_REQUIRED' => 'هذا الإجراء يحتاج رمزًا جديدًا من تطبيق المصادقة.',
  'AUTHENTICATION_REQUIRED' => 'انتهت الجلسة. سجّل الدخول من جديد.',
  'ADMIN_NOT_CONFIGURED' => 'الخادم غير مجهّز لتطبيق الإدارة بعد (مفتاح الخادم غير مضبوط).',
  'ALREADY_ENROLLED' => 'تطبيق المصادقة مُعدّ من قبل. سجّل الدخول من جديد.',
  'ENROLMENT_NOT_STARTED' => 'ابدأ إعداد تطبيق المصادقة من جديد.',
  'ALREADY_VOIDED' => 'هذه الدفعة ملغاة من قبل.',
  'INVALID_CURRENT_PASSWORD' => 'كلمة المرور الحالية غير صحيحة.',
  'WEAK_PASSWORD' => 'اختر رمزًا أو كلمة مرور أقوى: رمز الطبيب ثمانية أرقام غير متكررة ولا متتابعة، وكلمة مرور الإدارة 12 حرفًا على الأقل.',
  'VALIDATION_FAILED' => 'راجع القيم المدخلة.',
  'DATA_CONFLICT' => 'تعارضت البيانات مع سجل موجود.',
  'NOT_FOUND' => 'السجل غير موجود.',
  'RELEASE_EXISTS' => 'رقم البناء هذا مسجّل من قبل. كل إصدار برقم بناء جديد.',
  'INVALID_RELEASE_STATE' => 'هذا الإجراء لا يناسب حالة الإصدار الآن. أعدنا تحميله، راجع حالته ثم أعد المحاولة.',
  'MIN_BUILD_ABOVE_PUBLISHED' => 'الحد الأدنى أعلى من أحدث إصدار منشور، فيُجبر الأطباء على نسخة غير موجودة. انشر الإصدار أولًا أو اخفض الحد.',
  'STALE_VERSION' => 'تغيّر هذا السجل منذ فتحته (من جهاز آخر أو بإجراء سابق). أعدنا تحميله، راجعه ثم أعد المحاولة.',
  _ => null,
};

class AdminFailure implements Exception {
  const AdminFailure(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => message;
}

/// The administrator's routes (`/admin/api`, D79). The token lives in this object only: it is never written
/// to the device, so closing the app signs out.
class AdminApi {
  AdminApi({http.Client? client, Uri? origin})
      : client = client ?? http.Client(),
        origin = origin ?? _buildOrigin();

  /// Set at build time with --dart-define=CLINICS_API_BASE=https://host[:port].
  static Uri? _buildOrigin() {
    const base = String.fromEnvironment('CLINICS_API_BASE');
    return base.isEmpty ? null : Uri.parse(base).resolve('/');
  }

  final http.Client client;
  final Uri? origin;
  String? _token;

  /// Called when the server no longer accepts the full token.
  void Function()? onExpired;

  bool get signedIn => _token != null;

  Future<dynamic> _send(String method, String path, {Object? body, String? token, Map<String, String>? query}) async {
    final base = origin;
    if (base == null) throw const AdminFailure('CONFIG', 'لم يُضبط عنوان الخادم في هذه النسخة من التطبيق.');
    final bearer = token ?? _token;
    final own = token == null;
    try {
      var url = base.resolve(path);
      if (query != null) url = url.replace(queryParameters: query);
      final request = http.Request(method, url)..headers['Accept'] = 'application/json';
      if (bearer != null && bearer.isNotEmpty) request.headers['Authorization'] = 'Bearer $bearer';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await client.send(request).then(http.Response.fromStream).timeout(const Duration(seconds: 20));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
      }
      var code = 'HTTP_${response.statusCode}';
      try {
        code = (jsonDecode(utf8.decode(response.bodyBytes)) as Map)['code'] as String? ?? code;
      } on FormatException {
        // A proxy can answer HTML.
      } on TypeError {
        // An unexpected shape is not shown.
      }
      // The full token ended: back to sign-in. A step of sign-in itself (token given) reports its own failure.
      if (response.statusCode == 401 && own && _token != null && code == 'AUTHENTICATION_REQUIRED') {
        _token = null;
        onExpired?.call();
      }
      throw AdminFailure(code, adminMessage(code) ?? 'تعذّر تنفيذ الطلب. حاول مجددًا.');
    } on TimeoutException {
      throw const AdminFailure('NETWORK', 'تأخر الرد. تحقق من النتيجة قبل إعادة المحاولة.');
    } on http.ClientException {
      throw const AdminFailure('NETWORK', 'تعذّر الاتصال بالخادم. تحقق من الاتصال وحاول مجددًا.');
    } on FormatException {
      throw const AdminFailure('RESPONSE', 'استجابة الخادم غير متوقعة.');
    }
  }

  // ---- sign-in ----

  /// The password step. The answer's token allows only the next step.
  Future<LoginStep> login(String username, String password) async {
    final answer = await _send('POST', '/admin/api/auth/login',
        body: {'username': username.trim(), 'password': password}, token: '') as Map;
    return LoginStep(enrolment: answer['state'] == 'ENROLMENT_REQUIRED', token: answer['token'] as String);
  }

  /// The authenticator's code, or a recovery code. Signs in.
  Future<void> secondFactor(LoginStep step, String code) async {
    final answer = await _send('POST', '/admin/api/auth/mfa', body: {'code': code.trim()}, token: step.token) as Map;
    _token = answer['token'] as String;
  }

  Future<Enrolment> startEnrolment(LoginStep step) async {
    final answer = await _send('POST', '/admin/api/auth/enrol/start', token: step.token) as Map;
    return Enrolment(answer['secret'] as String, answer['uri'] as String);
  }

  /// Turns the second factor on and returns the recovery codes, shown once.
  Future<List<String>> confirmEnrolment(LoginStep step, String code) async => [
    for (final item in await _send('POST', '/admin/api/auth/enrol/confirm', body: {'code': code.trim()},
        token: step.token) as List) item as String,
  ];

  Future<void> stepUp(String code) => _send('POST', '/admin/api/auth/step-up', body: {'code': code.trim()});

  /// Needs [stepUp] first. Every token ends with it, so the app goes back to sign-in.
  Future<void> changePassword(String current, String next) async {
    await _send('POST', '/admin/api/auth/password', body: {'currentPassword': current, 'newPassword': next});
    _token = null;
  }

  /// Needs [stepUp] first. The old codes stop working.
  Future<List<String>> renewRecoveryCodes() async =>
      [for (final item in await _send('POST', '/admin/api/auth/recovery-codes') as List) item as String];

  Future<void> logout() async {
    try {
      await _send('POST', '/admin/api/auth/logout');
    } finally {
      _token = null;
    }
  }

  // ---- overview ----

  Future<Dashboard> dashboard({int endingWithinDays = 14}) async => Dashboard.fromJson(
      await _send('GET', '/admin/api/dashboard', query: {'endingWithinDays': '$endingWithinDays'}) as Map);

  Future<List<PaymentRow>> payments() async =>
      [for (final item in await _send('GET', '/admin/api/payments') as List) PaymentRow.fromJson(item as Map)];

  Future<List<AuditEntry>> audit() async => [
    for (final item in await _send('GET', '/admin/api/audit', query: {'limit': '100'}) as List)
      AuditEntry.fromJson(item as Map),
  ];

  // ---- clinics ----

  Future<List<Clinic>> clinics() async =>
      [for (final item in await _send('GET', '/admin/api/clinics') as List) Clinic.fromJson(item as Map)];

  /// Creates a clinic with its doctor, who signs in with [phone] and [pin], on a trial of [trialDays].
  Future<ClinicDetails> createClinic({required String clinicName, required String doctorName, required String phone,
    required String pin, required int trialDays}) async => ClinicDetails.fromJson(await _send('POST', '/admin/api/clinics',
      body: {
        'clinicName': clinicName, 'timezone': 'Asia/Damascus', 'doctorName': doctorName, 'phone': phone, 'pin': pin,
        'license': {'status': 'TRIAL',
          'trialEndsAt': DateTime.now().toUtc().add(Duration(days: trialDays)).toIso8601String()},
      }) as Map);

  Future<ClinicDetails> clinic(String id) async =>
      ClinicDetails.fromJson(await _send('GET', '/admin/api/clinics/$id') as Map);

  /// Sets the stored licence: SUSPENDED stops the clinic, REVOKED needs the second factor proven again.
  /// [trialEndsAt] is for TRIAL and [validUntil] for the other statuses; the server replaces what was stored.
  Future<ClinicDetails> setLicense(String id, String status, {DateTime? trialEndsAt, DateTime? validUntil,
    String? reason}) async => ClinicDetails.fromJson(await _send('PUT', '/admin/api/clinics/$id/license', body: {
      'status': status,
      if (trialEndsAt != null) 'trialEndsAt': trialEndsAt.toUtc().toIso8601String(),
      if (validUntil != null) 'validUntil': validUntil.toUtc().toIso8601String(),
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    }) as Map);

  Future<ClinicDetails> activate(String id, ActivationTerms terms) async => ClinicDetails.fromJson(
      await _send('POST', '/admin/api/clinics/$id/activation', body: terms.toJson()) as Map);

  Future<IssuedCode> issueCode(String id, ActivationTerms terms) async => IssuedCode.fromJson(
      await _send('POST', '/admin/api/clinics/$id/activation-codes', body: terms.toJson()) as Map);

  /// Adds days to the trial or the paid period, with no payment.
  Future<ClinicDetails> extend(String id, int days, {String? reason}) async => ClinicDetails.fromJson(
      await _send('POST', '/admin/api/clinics/$id/extension',
          body: {'days': days, if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim()}) as Map);

  /// Needs [stepUp] first.
  Future<void> resetDoctorPin(String id, String pin) => _send('PUT', '/admin/api/clinics/$id/doctor-pin', body: {'pin': pin});

  Future<void> cancelCode(String clinicId, String codeId) =>
      _send('DELETE', '/admin/api/clinics/$clinicId/activation-codes/$codeId');

  /// Takes a payment recorded by mistake out of revenue. The licence is not changed.
  Future<void> voidPayment(String paymentId, {String? reason}) => _send('POST', '/admin/api/payments/$paymentId/void',
      body: {if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim()});

  // ---- plans and settings ----

  Future<List<Plan>> plans() async =>
      [for (final item in await _send('GET', '/admin/api/plans') as List) Plan.fromJson(item as Map)];

  Future<Plan> savePlan(PlanInput input, {String? id}) async => Plan.fromJson(await _send(
      id == null ? 'POST' : 'PUT', id == null ? '/admin/api/plans' : '/admin/api/plans/$id', body: input.toJson()) as Map);

  Future<PlatformSettings> settings() async =>
      PlatformSettings.fromJson(await _send('GET', '/admin/api/settings') as Map);

  Future<PlatformSettings> saveSettings(PlatformSettings wanted) async =>
      PlatformSettings.fromJson(await _send('PUT', '/admin/api/settings', body: wanted.toJson()) as Map);

  // ---- terms of use and privacy policy (D103) ----

  Future<LegalDocuments> legal() async => LegalDocuments.fromJson(await _send('GET', '/admin/api/legal') as Map);

  /// Publishes [body] as the next version of [kind] ('terms' or 'privacy'). Every user is asked to accept it at the
  /// next sign-in. The same text as the current version is refused (DATA_CONFLICT).
  Future<LegalDocument> publishLegal(String kind, String body) async =>
      LegalDocument.fromJson(await _send('PUT', '/admin/api/legal/$kind', body: {'body': body}) as Map);

  // ---- releases and the update policy (stage B3) ----

  /// The builds of [app] (DOCTOR), newest first, with how many clinics last reported each.
  Future<ReleaseListing> releases({String app = 'DOCTOR'}) async =>
      ReleaseListing.fromJson(await _send('GET', '/admin/api/releases', query: {'app': app}) as Map);

  /// Registers a build as STAGED: nobody is offered it until it is published.
  Future<Release> registerRelease(NewRelease release, {String app = 'DOCTOR'}) async =>
      Release.fromJson(await _send('POST', '/admin/api/releases', body: {
        'app': app, 'build': release.build, 'versionName': release.versionName.trim(), 'apkUrl': release.apkUrl.trim(),
        'sha256': release.sha256.trim(), 'sizeBytes': release.sizeBytes, 'notesAr': release.notesAr.trim(),
      }) as Map);

  Future<ReleaseResult> publish(int build, {int? version, String app = 'DOCTOR'}) async => ReleaseResult.fromJson(
      await _send('POST', '/admin/api/releases/$app/$build/publish', body: {'version': ?version}) as Map);

  Future<ReleaseResult> pause(int build, {int? version, String app = 'DOCTOR'}) async => ReleaseResult.fromJson(
      await _send('POST', '/admin/api/releases/$app/$build/pause', body: {'version': ?version}) as Map);

  /// A [dryRun] writes nothing, needs no step-up, and says how many clinics the change would reach.
  /// Resuming a mandatory release needs [stepUp] first.
  Future<ReleaseResult> resume(int build, {int? version, bool dryRun = false, String app = 'DOCTOR'}) async =>
      ReleaseResult.fromJson(await _send('POST', '/admin/api/releases/$app/$build/resume',
          body: {'version': ?version}, query: dryRun ? {'dryRun': 'true'} : null) as Map);

  /// Needs [stepUp] first, unless [dryRun].
  Future<ReleaseResult> revoke(int build, String reason, {int? version, bool dryRun = false, String app = 'DOCTOR'}) async =>
      ReleaseResult.fromJson(await _send('POST', '/admin/api/releases/$app/$build/revoke',
          body: {'reason': reason.trim(), 'version': ?version}, query: dryRun ? {'dryRun': 'true'} : null) as Map);

  /// OPTIONAL or MANDATORY (from [mandatoryFrom], or at once), and the share of installs offered it. Needs [stepUp]
  /// first when the release is or becomes mandatory, unless [dryRun].
  Future<ReleaseResult> setRequirement(int build, String requirement, {required int version, DateTime? mandatoryFrom,
    int? rolloutPercent, bool dryRun = false, String app = 'DOCTOR'}) async =>
      ReleaseResult.fromJson(await _send('PUT', '/admin/api/releases/$app/$build/requirement', body: {
        'requirement': requirement, 'version': version,
        if (mandatoryFrom != null) 'mandatoryFrom': mandatoryFrom.toUtc().toIso8601String(),
        'rolloutPercent': ?rolloutPercent,
      }, query: dryRun ? {'dryRun': 'true'} : null) as Map);

  Future<AppPolicy> policy({String app = 'DOCTOR'}) async =>
      AppPolicy.fromJson(await _send('GET', '/admin/api/policy/$app') as Map);

  /// The minimum build and the maintenance window as a whole: no [maintenanceUntil] clears the window. A change needs
  /// [stepUp] first, unless [dryRun].
  Future<PolicyResult> setPolicy({required int minBuild, required int version, String? maintenanceMessage,
    DateTime? maintenanceUntil, bool dryRun = false, String app = 'DOCTOR'}) async => PolicyResult.fromJson(
      await _send('PUT', '/admin/api/policy/$app', body: {
        'minBuild': minBuild, 'version': version,
        if (maintenanceUntil != null) ...{
          'maintenanceMessage': maintenanceMessage?.trim(),
          'maintenanceUntil': maintenanceUntil.toUtc().toIso8601String(),
        },
      }, query: dryRun ? {'dryRun': 'true'} : null) as Map);

  void close() => client.close();
}
