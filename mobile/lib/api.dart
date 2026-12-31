import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:timezone/data/latest.dart' as data;
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';

import 'transport_native.dart'
    if (dart.library.js_interop) 'transport_web.dart';
import 'clinic.dart';
import 'legal.dart';
import 'letterhead.dart';
import 'codes.dart';
import 'diagnosis.dart';
import 'expenses.dart';
import 'prescriptions.dart';
import 'price_list.dart';
import 'update_policy.dart';
import 'l10n/app_strings.dart';

/// The doctor-facing message for a server error code, or null for a code without its own.
/// The demo store uses the same messages.
String? apiMessage(String code) => switch (code) {
  'INVALID_CREDENTIALS' => appStrings.apiInvalidCredentials,
  'WEAK_PASSWORD' => appStrings.apiWeakPassword,
  'INVALID_CURRENT_PASSWORD' => appStrings.apiInvalidCurrentPassword,
  'INVALID_PHONE' => appStrings.apiInvalidPhone,
  'PHONE_TAKEN' => appStrings.apiPhoneTaken,
  'TOO_MANY_ATTEMPTS' => appStrings.apiTooManyAttempts,
  'INVALID_ACTIVATION_CODE' => appStrings.apiInvalidActivationCode,
  'LICENSE_READ_ONLY' => appStrings.apiLicenseReadOnly,
  'LICENSE_BLOCKED' => appStrings.apiLicenseBlocked,
  'LEGAL_ACCEPTANCE_REQUIRED' => appStrings.apiLegalAcceptanceRequired,
  'LEGAL_VERSION_STALE' => appStrings.apiLegalVersionStale,
  'REGISTRATION_CLOSED' => appStrings.apiRegistrationClosed,
  'STALE_VERSION' => appStrings.apiStaleVersion,
  'FORM_COMPLETED' => appStrings.apiFormCompleted,
  'DATA_CONFLICT' => appStrings.apiDataConflict,
  'VALIDATION_FAILED' => appStrings.apiValidationFailed,
  'IDEMPOTENCY_CONFLICT' => appStrings.apiIdempotencyConflict,
  'ATTACHMENT_TOO_LARGE' => appStrings.apiAttachmentTooLarge,
  'PHOTO_TOO_LARGE' => appStrings.apiPhotoTooLarge,
  'UNSUPPORTED_PHOTO_TYPE' => appStrings.apiUnsupportedPhotoType,
  'ALREADY_CANCELLED' => appStrings.apiAlreadyCancelled,
  'ALREADY_REVERSED' => appStrings.apiAlreadyReversed,
  'INVALID_STATUS_TRANSITION' => appStrings.apiInvalidStatusTransition,
  'ASSISTANT_UNAVAILABLE' => appStrings.apiAssistantUnavailable,
  'ASSISTANT_TIMEOUT' => appStrings.apiAssistantTimeout,
  'ASSISTANT_PROVIDER_ERROR' => appStrings.apiAssistantProviderError,
  'ASSISTANT_RATE_LIMITED' => appStrings.apiAssistantRateLimited,
  'AUDIO_TOO_LARGE' => appStrings.apiAudioTooLarge,
  'UNSUPPORTED_AUDIO' => appStrings.apiUnsupportedAudio,
  'PERMISSION_NOT_GRANTABLE' => appStrings.apiPermissionNotGrantable,
  'UNKNOWN_PERMISSION' => appStrings.apiUnknownPermission,
  'UNKNOWN_TEMPLATE' => appStrings.apiUnknownTemplate,
  'CLINIC_DOCTOR_PROTECTED' => appStrings.apiClinicDoctorProtected,
  'UPGRADE_REQUIRED' => appStrings.apiUpgradeRequired,
  'MAINTENANCE' => appStrings.apiMaintenance,
  'HTTP_401' => appStrings.apiHttp401,
  'HTTP_403' => appStrings.apiHttp403,
  'HTTP_404' => appStrings.apiHttp404,
  _ => null,
};

class ApiFailure implements Exception {
  const ApiFailure(this.code, this.message, {this.uncertain = false, this.supportWhatsapp});
  final String code;

  /// Sent with REGISTRATION_CLOSED only (D101).
  final String? supportWhatsapp;
  final String message;
  final bool uncertain;
  @override
  String toString() => message;
}

class ClinicApi {
  /// [identity] is what the app tells the server about its build (X-Clinics-Build, -App and -Install on every
  /// request). Left out, it is the installed app's own, which is null on the web and in a local build: those send nothing.
  ClinicApi({http.Client? client, Uri? origin, ClientIdentity? identity})
      : client = client ?? platformTransport(),
        origin = origin ?? defaultOrigin(),
        identity = identity ?? ClientIdentity.device;

  final http.Client client;
  final ClientIdentity? identity;

  /// Null in a native build made without CLINICS_API_BASE.
  final Uri? origin;
  String? _csrf;
  String? _csrfHeader;
  void Function()? onExpired;

  /// Called with LICENSE_BLOCKED or LICENSE_READ_ONLY when the server refuses a request for the clinic's licence.
  void Function(String code)? onLicense;

  /// Called when the server answers 426 UPGRADE_REQUIRED, with the policy it sent (null if that was unreadable).
  void Function(UpdatePolicy? policy)? onUpgrade;

  /// Called when the server answers 503 MAINTENANCE.
  void Function(MaintenanceNotice notice)? onMaintenance;
  int _generation = 0;

  Future<dynamic> request(String method, String path,
      {Object? body, bool form = false, bool anonymous = false, bool raw = false,
      Map<String, String> headers = const {}, Duration timeout = const Duration(seconds: 20)}) =>
      _send(method, path, anonymous: anonymous, timeout: timeout, raw: raw, build: (url) {
        final request = http.Request(method, url)..headers.addAll(headers);
        if (body != null) {
          if (form) {
            request.bodyFields = Map<String, String>.from(body as Map);
          } else {
            request.headers['Content-Type'] = 'application/json';
            request.body = jsonEncode(body);
          }
        }
        return request;
      });

  /// POSTs multipart parts with the session's CSRF token.
  Future<dynamic> multipart(String path, List<http.MultipartFile> parts,
      {Duration timeout = const Duration(seconds: 20)}) =>
      _send('POST', path, timeout: timeout, build: (url) => http.MultipartRequest('POST', url)..files.addAll(parts));

  /// Set while this device is remembered (D106): a session that ended is then opened again without the code.
  bool resumable = false;
  Future<bool>? _resuming;

  /// One attempt for all the requests that found the session ended together.
  Future<bool> _resume() => _resuming ??= () async {
    try {
      _csrf = null;
      await request('POST', '/api/auth/resume', anonymous: true);
      _csrf = null;
      return true;
    } on ApiFailure {
      return false;
    } finally {
      _resuming = null;
    }
  }();

  /// Keeps this device signed in, to be asked for the code after [idleMinutes] unused.
  Future<void> remember(int idleMinutes) async {
    await request('POST', '/api/auth/remember', body: {'idleMinutes': idleMinutes});
    resumable = true;
  }

  Future<void> forget() async {
    resumable = false;
    await request('DELETE', '/api/auth/remember', anonymous: true);
  }

  Future<dynamic> _send(String method, String path,
      {required http.BaseRequest Function(Uri url) build, bool anonymous = false, bool raw = false,
      required Duration timeout, bool retried = false}) async {
    final generation = _generation;
    final base = origin;
    if (base == null) {
      throw ApiFailure('CONFIG', appStrings.apiNoServerAddress);
    }
    try {
      final requestHeaders = <String, String>{'Accept': 'application/json', ...?await identity?.headers()};
      if (method != 'GET') {
        if (_csrf == null) await refreshCsrf();
        if (generation != _generation) throw ApiFailure('SESSION_CHANGED', appStrings.apiSessionChanged);
        requestHeaders[_csrfHeader!] = _csrf!;
      }
      final request = build(base.resolve(path))..headers.addAll(requestHeaders);
      final response = await client.send(request).then(http.Response.fromStream).timeout(timeout);
      if (generation != _generation) throw ApiFailure('SESSION_CHANGED', appStrings.apiSessionChanged);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (raw) return response.bodyBytes;
        return response.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
      }
      var code = 'HTTP_${response.statusCode}';
      Map? problem;
      try {
        problem = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
        code = problem['code'] as String? ?? code;
      } on FormatException {
        // A reverse proxy can return HTML. Present a local message.
      } on TypeError {
        // An unexpected response shape must not expose its content.
      }
      if (response.statusCode == 403) _csrf = null;
      if (response.statusCode == 426 && code == 'UPGRADE_REQUIRED') {
        onUpgrade?.call(UpdatePolicy.parse(problem?['policy'], apiHost: base.host));
      } else if (response.statusCode == 503 && code == 'MAINTENANCE') {
        onMaintenance?.call(MaintenanceNotice.parse(problem?['maintenance']) ?? const MaintenanceNotice());
      }
      if (code == 'LICENSE_BLOCKED' || code == 'LICENSE_READ_ONLY') onLicense?.call(code);
      if (response.statusCode == 401 && !anonymous) {
        // Nothing was done for a refused request, so a remembered device may send it again.
        if (resumable && !retried && await _resume()) {
          return await _send(method, path, build: build, raw: raw, timeout: timeout, retried: true);
        }
        _generation++;
        _csrf = null;
        onExpired?.call();
      }
      throw ApiFailure(code, apiMessage(code) ?? apiMessage('HTTP_${response.statusCode}')
          ?? appStrings.apiRequestFailed, uncertain: response.statusCode >= 500,
          supportWhatsapp: problem?['supportWhatsapp'] is String ? problem!['supportWhatsapp'] as String : null);
    } on TimeoutException {
      throw ApiFailure('NETWORK', appStrings.apiNetworkTimeout, uncertain: true);
    } on http.ClientException {
      throw ApiFailure('NETWORK', appStrings.apiNoConnection, uncertain: true);
    } on FormatException {
      throw ApiFailure('RESPONSE', appStrings.apiUnexpectedResponse, uncertain: true);
    }
  }

  Future<void> refreshCsrf() async {
    final token = await request('GET', '/api/auth/csrf', anonymous: true) as Map;
    _csrf = token['token'] as String;
    _csrfHeader = token['headerName'] as String;
  }

  Future<Map<String, dynamic>> current() async =>
      Map<String, dynamic>.from(await request('GET', '/api/auth/me') as Map);

  /// Signs in with a phone number or an email (D60); the server tells them apart.
  Future<void> login(String identifier, String password) async {
    _csrf = null;
    await request('POST', '/api/auth/login',
        body: {'identifier': identifier.trim(), 'password': password}, form: true, anonymous: true);
    _generation++;
    _csrf = null;
    await refreshCsrf();
  }

  /// Registers a clinic's doctor. [identifier] is sent as the email when it holds an `@`, else as the
  /// phone; [pin] is the eight-digit PIN (D61). The doctor's [name] is required (D63).
  /// [acceptedTerms] and [acceptedPrivacy] are the versions of the documents the doctor agreed to (D103).
  Future<void> register(String identifier, String pin, String clinicName, String timezone,
      {required String name, int? acceptedTerms, int? acceptedPrivacy}) async {
    final id = identifier.trim();
    await request('POST', '/api/auth/register', anonymous: true, body: {
      id.contains('@') ? 'email' : 'phone': id,
      'password': pin, 'clinicName': clinicName.trim(), 'timezone': timezone, 'name': name.trim(),
      'acceptedTerms': ?acceptedTerms, 'acceptedPrivacy': ?acceptedPrivacy,
    });
  }

  /// The current terms of use and privacy policy (D103). Public: read before signing in.
  Future<LegalDocuments> legal() async =>
      LegalDocuments.parse(await request('GET', '/api/app/legal', anonymous: true));

  /// The documents this account has not accepted in their current version. A failure reads as none: the
  /// question comes back at the next sign-in rather than locking the person out.
  Future<LegalDocuments> pendingLegal() async {
    try {
      return LegalDocuments.parse(await request('GET', '/api/legal/pending', anonymous: true));
    } on Exception {
      return LegalDocuments.none;
    }
  }

  /// Records that this account accepts exactly these versions.
  Future<void> acceptLegal(LegalDocuments documents) async {
    await request('POST', '/api/legal/acceptances',
        body: {'terms': ?documents.terms?.version, 'privacy': ?documents.privacy?.version});
  }

  /// The clinic's doctor enters the activation code the owner gave him (D81).
  Future<void> activate(String code) async {
    await request('POST', '/api/auth/license/activate', body: {'code': code.trim()});
  }

  Future<void> logout() async {
    resumable = false;
    await request('POST', '/api/auth/logout');
    _generation++;
    _csrf = null;
  }

  void close() => client.close();
}

class ApiClinicStore implements ClinicStore {
  /// [clinic] is the answer of `/api/auth/me`, which also holds the caller's permissions.
  ApiClinicStore(this.api, Map<String, dynamic> clinic)
      : clinicName = clinic['name'] as String,
        timezone = clinic['timezone'] as String,
        me = Account(
          // A server older than the name in this answer gives the clinic's name instead.
          name: clinic['accountName'] as String? ?? clinic['name'] as String,
          clinicName: clinic['name'] as String,
          phone: clinic['accountPhone'] as String?,
          jobTitle: clinic['jobTitle'] as String?,
          isClinicDoctor: clinic['role'] == 'DOCTOR',
        ),
        _hasPhoto = clinic['hasPhoto'] == true,
        permissions = {for (final key in clinic['permissions'] as List? ?? const []) key as String} {
    data.initializeTimeZones();
    location = tz.getLocation(timezone);
  }

  final ClinicApi api;
  String clinicName;
  final String timezone;

  /// When the clinic's running trial ends, as `/api/auth/me` said at sign-in (D81); null otherwise.
  DateTime? trialEndsAt;

  @override
  Account me;

  @override
  Future<void> updateAccount({String? name, String? clinicName}) async {
    final answer = await api.request('PATCH', '/api/auth/me',
        body: {'name': ?name?.trim(), 'clinicName': ?clinicName?.trim()}) as Map<String, dynamic>;
    this.clinicName = answer['name'] as String? ?? this.clinicName;
    me = Account(name: answer['accountName'] as String? ?? name?.trim() ?? me.name, clinicName: this.clinicName,
        phone: me.phone, jobTitle: me.jobTitle, isClinicDoctor: me.isClinicDoctor);
  }
  bool _hasPhoto;

  @override
  final ValueNotifier<Uint8List?> photo = ValueNotifier(null);

  @override
  Future<void> loadPhoto() async {
    if (!_hasPhoto || photo.value != null) return;
    photo.value = await api.request('GET', '/api/auth/photo', raw: true) as Uint8List;
  }

  @override
  Future<void> setPhoto(Uint8List? bytes) async {
    if (bytes == null) {
      await api.request('DELETE', '/api/auth/photo');
    } else {
      // The server reads the type from the bytes; the name and the type here are only labels.
      await api.multipart('/api/auth/photo', [http.MultipartFile.fromBytes('file', bytes, filename: 'photo')],
          timeout: const Duration(seconds: 60));
    }
    _hasPhoto = bytes != null;
    photo.value = bytes;
  }

  /// The keys the account held at sign-in. A change by the doctor shows after the next sign-in.
  final Set<String> permissions;
  late final tz.Location location;
  final Map<String, String> _bookingKeys = {};

  DateTime now() => tz.TZDateTime.now(location);
  DateTime local(DateTime instant) => tz.TZDateTime.from(instant, location);

  DateTime arrival(DateTime day, int hour, int minute) {
    final at = tz.TZDateTime(location, day.year, day.month, day.day, hour, minute);
    if (at.day != day.day || at.hour != hour || at.minute != minute) {
      throw ApiFailure('TIME', appStrings.apiTimeMissing);
    }
    // Some timezone transitions repeat the same wall-clock time.
    for (final offset in location.zones.map((zone) => zone.offset).toSet()) {
      final alternative = DateTime.utc(day.year, day.month, day.day, hour, minute)
          .subtract(offset);
      if (alternative == at.toUtc()) continue;
      final wall = local(alternative);
      if (wall.year == day.year && wall.month == day.month && wall.day == day.day &&
          wall.hour == hour && wall.minute == minute) {
        throw ApiFailure('TIME', appStrings.apiTimeRepeated);
      }
    }
    return at.toUtc();
  }

  @override
  bool can(String permission) => permissions.contains(permission);

  @override
  Future<void> changeOwnPin(String current, String pin) async {
    await api.request('POST', '/api/auth/password', body: {'currentPassword': current, 'newPassword': pin});
  }

  @override
  Future<List<StaffMember>> staff() async =>
      [for (final row in await api.request('GET', '/api/staff') as List) StaffMember.fromJson(row as Map)];

  @override
  Future<List<PermissionTemplate>> staffTemplates() async => [
    for (final row in await api.request('GET', '/api/staff/templates') as List) PermissionTemplate.fromJson(row as Map),
  ];

  @override
  Future<StaffMember> addStaff({required String name, required String phone, required String pin, String? template,
      Set<String> permissions = const {}}) async =>
      StaffMember.fromJson(await api.request('POST', '/api/staff', body: {
        'name': name.trim(), 'phone': phone.trim(), 'pin': pin,
        if (template != null) 'template': template else 'permissions': orderedPermissions(permissions),
      }) as Map);

  @override
  Future<StaffMember> changeStaff(String id, {String? name, String? jobTitle, Set<String>? permissions,
      bool? active}) async =>
      StaffMember.fromJson(await api.request('PATCH', '/api/staff/$id', body: {
        if (name != null) 'name': name.trim(),
        if (jobTitle != null) 'jobTitle': jobTitle.trim(),
        if (permissions != null) 'permissions': orderedPermissions(permissions),
        if (active != null) 'status': active ? 'ACTIVE' : 'DISABLED',
      }) as Map);

  @override
  Future<void> setStaffPin(String id, String pin) async {
    await api.request('POST', '/api/staff/$id/password', body: {'pin': pin});
  }

  @override
  Future<List<Arrival>> today(DateTime day) async {
    final date = '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    final rows = await api.request('GET', '/api/appointments?date=$date') as List;
    return [for (final row in rows) Arrival.fromJson(row as Map, local)];
  }

  @override
  Future<Arrival> changeStatus(Arrival arrival, ArrivalStatus status, {String? statusNote}) async =>
      Arrival.fromJson(await api.request('PATCH', '/api/appointments/${arrival.id}/status', body: {
        'status': status.wire,
        'version': arrival.version,
        if (statusNote != null && statusNote.trim().isNotEmpty) 'statusNote': statusNote.trim(),
      }) as Map, local);

  @override
  Future<Arrival> reschedule(Arrival arrival, DateTime at) async =>
      Arrival.fromJson(await api.request('PUT', '/api/appointments/${arrival.id}/schedule', body: {
        'arrivalAt': at.toUtc().toIso8601String(),
        'version': arrival.version,
      }) as Map, local);

  @override
  Future<Arrival> getAppointment(String id) async =>
      Arrival.fromJson(await api.request('GET', '/api/appointments/$id') as Map, local);

  @override
  Future<List<Arrival>> patientAppointments(String patientId, {required bool upcoming}) async {
    final rows = await api.request('GET',
        '/api/patients/$patientId/appointments?when=${upcoming ? 'UPCOMING' : 'PAST'}') as List;
    return [for (final row in rows) Arrival.fromJson(row as Map, local)];
  }

  @override
  Future<List<Patient>> search(String query, {int page = 0}) async {
    final path = Uri(path: '/api/patients', queryParameters: {
      'q': query.trim(), 'page': '$page', 'size': '20',
    });
    final response = await api.request('GET', path.toString()) as Map;
    return (response['items'] as List).map((row) => Patient.fromJson(row as Map)).toList();
  }

  @override
  Future<Patient> getPatient(String id) async =>
      Patient.fromJson(await api.request('GET', '/api/patients/$id') as Map);

  @override
  Future<Patient> updatePatient(Patient patient, PatientDetails details) async =>
      Patient.fromJson(await api.request('PUT', '/api/patients/${patient.id}', body: {
        ...details.toJson(), 'version': patient.version,
      }) as Map);

  @override
  Future<Patient> createPatient(PatientDetails details) async =>
      Patient.fromJson(await api.request('POST', '/api/patients', body: details.toJson()) as Map);

  @override
  Future<MedicalHistory> medicalHistory(String patientId) async =>
      MedicalHistory.fromJson(await api.request('GET', '/api/patients/$patientId/medical-history') as Map);

  @override
  Future<MedicalHistory> saveMedicalHistory(String patientId, {required List<MedicalCondition> conditions,
      String? medications, String? details, required int version, List<String> otherConditions = const [],
      List<Map<String, dynamic>> allergies = const []}) async =>
      MedicalHistory.fromJson(await api.request('PUT', '/api/patients/$patientId/medical-history', body: {
        'conditions': [for (final condition in conditions) condition.wire],
        if (medications != null && medications.trim().isNotEmpty) 'medications': medications.trim(),
        if (details != null && details.trim().isNotEmpty) 'details': details.trim(),
        if (otherConditions.isNotEmpty) 'otherConditions': otherConditions,
        if (allergies.isNotEmpty) 'allergies': allergies,
        'version': version,
      }) as Map);

  @override
  Future<LegalDocuments> legalDocuments() => api.legal();

  @override
  Future<ClinicList> clinicList(ListKind kind) async =>
      ClinicList.fromJson(await api.request('GET', '/api/clinic-lists/${kind.path}') as Map);

  @override
  Future<ClinicList> addToClinicList(ListKind kind, String name) async => ClinicList.fromJson(
      await api.request('POST', '/api/clinic-lists/${kind.path}', body: {'name': name.trim()}) as Map);

  @override
  Future<ClinicList> removeFromClinicList(ListKind kind, String name) async => ClinicList.fromJson(await api.request(
      'DELETE', '/api/clinic-lists/${kind.path}?name=${Uri.encodeQueryComponent(name.trim())}') as Map);

  @override
  Future<ToothChart> toothChart(String patientId) async =>
      ToothChart.fromJson(await api.request('GET', '/api/patients/$patientId/tooth-chart') as Map, local);

  /// Sent again after a lost answer it returns the stored tooth, so a retry needs no key.
  @override
  Future<Tooth> saveTooth(String patientId, String tooth, {required ToothState state,
      List<ToothSurface> surfaces = const [], String? note, required int version}) async {
    final saved = Tooth.tryParse(await api.request('PUT', '/api/patients/$patientId/tooth-chart/$tooth', body: {
      'state': state.wire,
      'surfaces': [for (final surface in ToothSurface.values) if (surfaces.contains(surface)) surface.wire],
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      'version': version,
    }) as Map, local);
    if (saved == null) throw ApiFailure('RESPONSE', appStrings.apiUnexpectedResponse, uncertain: true);
    return saved;
  }

  @override
  Future<List<ToothChange>> toothHistory(String patientId, String tooth) async => [
    for (final row in await api.request('GET', '/api/patients/$patientId/tooth-chart/$tooth/history') as List)
      ?ToothChange.tryParse(row as Map, local),
  ];

  @override
  Future<List<DiagnosisTemplate>> diagnosisTemplates() async => [
    for (final row in await api.request('GET', '/api/diagnosis/templates') as List) ?DiagnosisTemplate.tryParse(row),
  ];

  @override
  Future<List<DiagnosisFormSummary>> diagnosisForms(String patientId) async => [
    for (final row in await api.request('GET', '/api/patients/$patientId/diagnosis-forms') as List)
      DiagnosisFormSummary.fromJson(row as Map, local),
  ];

  @override
  Future<DiagnosisForm> diagnosisForm(String patientId, String formId) async => DiagnosisForm.fromJson(
      await api.request('GET', '/api/patients/$patientId/diagnosis-forms/$formId') as Map, local);

  /// Sent again after a lost answer, with the same id, version and answers, it returns the stored form, so a retry needs
  /// no key of its own: the caller keeps [formId] and [version] until the server answers.
  @override
  Future<DiagnosisForm> saveDiagnosisForm(String patientId, String formId, {required String templateId,
      required Map<String, Object?> answers, String? visitId, required int version, bool complete = false}) async =>
      DiagnosisForm.fromJson(await api.request('PUT', '/api/patients/$patientId/diagnosis-forms/$formId', body: {
        'templateId': templateId,
        'answers': answers,
        if (visitId != null) 'visitId': visitId,
        'version': version,
        'complete': complete,
      }) as Map, local);

  @override
  Future<List<Prescription>> prescriptions(String patientId, {int page = 0}) async => [
    for (final row in await api.request('GET', '/api/patients/$patientId/prescriptions?page=$page&size=20') as List)
      Prescription.fromJson(row as Map, local),
  ];

  @override
  Future<Prescription> prescription(String patientId, String prescriptionId) async => Prescription.fromJson(
      await api.request('GET', '/api/patients/$patientId/prescriptions/$prescriptionId') as Map, local);

  /// The key is the prescription's id, so the same request sent again after a lost answer returns the stored one: the
  /// caller keeps [id] across retries.
  @override
  Future<Prescription> issuePrescription(String patientId, String id, {required List<PrescriptionLine> lines,
      String? note, String? visitId}) async =>
      Prescription.fromJson(await api.request('POST', '/api/patients/$patientId/prescriptions',
          headers: {'Idempotency-Key': id}, body: {
            if (visitId != null) 'visitId': visitId,
            'lines': [for (final line in lines) line.toJson()],
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          }) as Map, local);

  @override
  Future<List<PrescriptionWarning>> checkPrescription(String patientId, List<PrescriptionLine> lines) async {
    final answer = await api.request('POST', '/api/patients/$patientId/prescriptions/check', body: {
      'lines': [for (final line in lines) {'medicine': line.medicine.trim()}],
    }) as Map;
    final warnings = answer['warnings'];
    return [if (warnings is List) for (final warning in warnings) ?PrescriptionWarning.tryParse(warning)];
  }

  @override
  Future<Prescription> cancelPrescription(String patientId, String prescriptionId, {required String reason}) async =>
      Prescription.fromJson(await api.request('POST', '/api/patients/$patientId/prescriptions/$prescriptionId/cancel',
          body: {'reason': reason.trim()}) as Map, local);

  @override
  Future<List<String>> medicineSuggestions({String query = '', int limit = 20}) async {
    final typed = query.trim();
    final path = Uri(path: '/api/prescriptions/medicines', queryParameters: {
      if (typed.isNotEmpty) 'q': typed.length > 80 ? typed.substring(0, 80) : typed,
      'limit': '${limit < 1 ? 1 : limit > 50 ? 50 : limit}',
    });
    return [for (final name in await api.request('GET', path.toString()) as List) if (name is String) name];
  }

  @override
  Future<List<DentalVisit>> visits(String patientId, {int page = 0}) async {
    final rows = await api.request('GET', '/api/patients/$patientId/visits?page=$page&size=20') as List;
    return [for (final row in rows) DentalVisit.fromJson(row as Map, local)];
  }

  @override
  Future<DentalVisit> recordVisit(String patientId, {required DateTime occurredAt,
      List<VisitItem> procedures = const [], String? notes, Money? fee, String? planItemId}) async =>
      DentalVisit.fromJson(await api.request('POST', '/api/patients/$patientId/visits', body: {
        if (planItemId != null) 'planItemId': planItemId,
        'occurredAt': occurredAt.toUtc().toIso8601String(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        if (procedures.isNotEmpty) 'procedures': [for (final item in procedures) item.toJson()],
        if (fee != null) 'fee': fee.toJson(),
      }) as Map, local);

  @override
  Future<List<PlanItem>> treatmentPlan(String patientId) async {
    final plan = await api.request('GET', '/api/patients/$patientId/treatment-plan') as Map;
    return [for (final item in plan['items'] as List) PlanItem.fromJson(item as Map)];
  }

  @override
  Future<PlanItem> savePlanItem(String patientId, PlanItem item) async => PlanItem.fromJson(
      await api.request('PUT', '/api/patients/$patientId/treatment-plan/items/${item.id}', body: item.toJson()) as Map);

  @override
  Future<Map<Currency, String>> balances(String patientId) async {
    final rows = await api.request('GET', '/api/patients/$patientId/balance') as List;
    return {
      for (final currency in Currency.values) currency: '0.00',
      for (final row in rows)
        if (Currency.parse((row as Map)['currency']) case final currency?) currency: row['amount'] as String,
    };
  }

  @override
  Future<List<LedgerEntry>> ledger(String patientId, {int page = 0}) async {
    final rows = await api.request('GET', '/api/patients/$patientId/ledger?page=$page&size=20') as List;
    return [for (final row in rows) LedgerEntry.fromJson(row as Map)];
  }

  /// A retry of the same entry reuses its key, so an unanswered save cannot count twice. The key
  /// is dropped once the server answers, or when the session ends.
  final Map<String, String> _entryKeys = {};

  Future<LedgerEntry> _entry(String path, Map<String, Object> body) async =>
      LedgerEntry.fromJson(await _once(path, body));

  Future<Map> _once(String path, Map<String, Object> body) async {
    final fingerprint = '$path ${jsonEncode(body)}';
    final key = _entryKeys.putIfAbsent(fingerprint, () => const Uuid().v4());
    try {
      final saved = await api.request('POST', path, body: body, headers: {'Idempotency-Key': key}) as Map;
      _entryKeys.remove(fingerprint);
      return saved;
    } on ApiFailure catch (error) {
      if (!error.uncertain) _entryKeys.remove(fingerprint);
      rethrow;
    }
  }

  static String _day(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  @override
  Future<LedgerEntry> recordPayment(String patientId, {required String amount, required Currency currency,
      PaymentMethod method = PaymentMethod.cash, DateTime? date, String? note}) =>
      _entry('/api/patients/$patientId/payments', {
        'amount': amount, 'currency': currency.wire, 'method': method.wire,
        if (date != null) 'date': _day(date),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      });

  @override
  Future<LedgerEntry> addCharge(String patientId, {required String amount, required Currency currency,
      DateTime? date, String? note}) =>
      _entry('/api/patients/$patientId/charges', {
        'amount': amount, 'currency': currency.wire,
        if (date != null) 'date': _day(date),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      });

  @override
  Future<LedgerEntry> refundPatient(String patientId, {required String amount, required Currency currency,
      DateTime? date, required String reason}) =>
      _entry('/api/patients/$patientId/refunds', {
        'amount': amount, 'currency': currency.wire,
        if (date != null) 'date': _day(date),
        'reason': reason.trim(),
      });

  @override
  Future<Outstanding> outstanding({bool credit = false}) async {
    final body = await api.request('GET', '/api/finance/balances?side=${credit ? 'CREDIT' : 'OWES'}&size=100') as Map;
    return Outstanding(
      totals: {
        for (final currency in Currency.values) currency: '0.00',
        for (final row in body['totals'] as List)
          if (Currency.parse((row as Map)['currency']) case final currency?) currency: row['amount'] as String,
      },
      patients: [for (final row in body['patients'] as List) PatientBalance.fromJson(row as Map)],
    );
  }

  @override
  Future<ExpenseSummary> expenseSummary(DateTime from, DateTime to) async => ExpenseSummary.fromJson(
      await api.request('GET', '/api/expenses/summary?from=${_day(from)}&to=${_day(to)}') as Map);

  @override
  Future<List<Expense>> expenses(DateTime from, DateTime to, {int page = 0}) async {
    final rows = await api.request('GET', '/api/expenses?from=${_day(from)}&to=${_day(to)}'
        '&page=$page&size=${ClinicStore.listPage}') as List;
    return [for (final row in rows) Expense.fromJson(row as Map, local)];
  }

  @override
  Future<List<ReceivedPayment>> receivedPayments(DateTime from, DateTime to, {int page = 0}) async {
    final rows = await api.request('GET', '/api/finance/payments?from=${_day(from)}&to=${_day(to)}'
        '&page=$page&size=${ClinicStore.listPage}') as List;
    return [for (final row in rows) ReceivedPayment.fromJson(row as Map)];
  }

  @override
  Future<Expense> recordExpense({required String amount, required Currency currency, required String category,
      required DateTime date, String? note, String? corrects}) async =>
      Expense.fromJson(await _once(corrects == null ? '/api/expenses' : '/api/expenses/$corrects/correction', {
        'amount': amount, 'currency': currency.wire, 'category': category, 'date': _day(date),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      }), local);

  @override
  Future<Expense> cancelExpense(String id) async =>
      Expense.fromJson(await api.request('POST', '/api/expenses/$id/cancel') as Map, local);

  static List<ExpenseCategory> _categories(Object? answer) =>
      [for (final row in (answer as Map)['categories'] as List) ExpenseCategory.fromJson(row as Map)];

  @override
  Future<List<ExpenseCategory>> expenseCategories() async =>
      _categories(await api.request('GET', '/api/expenses/categories'));

  @override
  Future<List<ExpenseCategory>> addExpenseCategory(String name) async =>
      _categories(await api.request('POST', '/api/expenses/categories', body: {'name': name.trim()}));

  @override
  Future<List<ExpenseCategory>> removeExpenseCategory(String name) async => _categories(
      await api.request('DELETE', '/api/expenses/categories?name=${Uri.encodeQueryComponent(name)}'));

  @override
  Future<PriceList> priceList() async => PriceList.fromJson(await api.request('GET', '/api/price-list') as Map);

  @override
  Future<PriceList> savePriceList(PriceList list) async =>
      PriceList.fromJson(await api.request('PUT', '/api/price-list', body: list.toJson()) as Map);

  @override
  Future<Letterhead> letterhead() async => Letterhead.fromJson(await api.request('GET', '/api/letterhead') as Map);

  @override
  Future<Letterhead> saveLetterhead(Letterhead letterhead) async =>
      Letterhead.fromJson(await api.request('PUT', '/api/letterhead', body: letterhead.toJson()) as Map);

  /// The last logo read, kept while its id is the same.
  String? _logoId;
  Uint8List? _logo;

  @override
  Future<Uint8List?> clinicLogo(Letterhead letterhead) async {
    final id = letterhead.logoId;
    if (id == null) return null;
    if (id != _logoId) {
      _logo = await api.request('GET', '/api/letterhead/logo', raw: true) as Uint8List;
      _logoId = id;
    }
    return _logo;
  }

  @override
  Future<Letterhead> setClinicLogo(Uint8List? bytes) async {
    if (bytes == null) {
      await api.request('DELETE', '/api/letterhead/logo');
      return letterhead();
    }
    // The server reads the type from the bytes; the name and the type here are only labels.
    final saved = Letterhead.fromJson(await api.multipart('/api/letterhead/logo',
        [http.MultipartFile.fromBytes('file', bytes, filename: 'logo')], timeout: const Duration(seconds: 60)) as Map);
    _logoId = saved.logoId;
    _logo = bytes;
    return saved;
  }

  @override
  Future<LedgerEntry> reverseEntry(String patientId, String entryId, {String? reason}) async =>
      LedgerEntry.fromJson(await api.request('POST', '/api/patients/$patientId/ledger/$entryId/reversal', body: {
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      }) as Map);

  @override
  Future<ClinicActivity> activity(DateTime from, DateTime to) async => ClinicActivity.fromJson(
      await api.request('GET', '/api/statistics/activity?from=${_day(from)}&to=${_day(to)}') as Map);

  @override
  Future<List<Attachment>> attachments(String patientId, {int page = 0}) async {
    final rows = await api.request('GET', '/api/patients/$patientId/attachments?page=$page&size=20') as List;
    return [for (final row in rows) Attachment.fromJson(row as Map, local)];
  }

  @override
  Future<Attachment> uploadAttachment(String patientId, {required String filename, required Uint8List bytes}) async {
    final problem = attachmentProblem(bytes);
    if (problem != null) throw ApiFailure('VALIDATION_FAILED', problem);
    final saved = await api.multipart('/api/patients/$patientId/attachments', [
      http.MultipartFile.fromBytes('file', bytes, filename: filename, contentType: MediaType.parse(attachmentType(bytes)!)),
    ], timeout: const Duration(seconds: 60));
    return Attachment.fromJson(saved as Map, local);
  }

  @override
  Future<Uint8List> downloadAttachment(String patientId, Attachment attachment) async =>
      await api.request('GET', '/api/patients/$patientId/attachments/${attachment.id}', raw: true,
          timeout: const Duration(seconds: 60)) as Uint8List;

  /// Clinic timezones map to a calling code for WhatsApp links. Others need the number in full.
  String? get countryCode => switch (timezone) {
    'Asia/Damascus' => '963',
    'Asia/Baghdad' => '964',
    _ => null,
  };

  @override
  Future<Arrival> book(DateTime at, {Patient? patient, String? name, String? phone, String? reason,
      String? note}) async {
    final body = {
      if (patient != null) 'patientId': patient.id
      else 'newPatient': {
        'name': name!.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      },
      'arrivalAt': at.toUtc().toIso8601String(),
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    };
    final fingerprint = jsonEncode(body);
    final key = _bookingKeys.putIfAbsent(fingerprint, () => const Uuid().v4());
    try {
      final saved = await api.request('POST', '/api/appointments', body: body,
          headers: {'Idempotency-Key': key}) as Map;
      // Keep the key until the form confirms success or the session ends.
      return Arrival.fromJson(saved, local);
    } on ApiFailure catch (error) {
      if (!error.uncertain) _bookingKeys.remove(fingerprint);
      rethrow;
    }
  }

  @override
  Future<List<String>> appointmentReasons() async =>
      (await api.request('GET', '/api/appointments/reasons') as List).cast<String>();

  void bookingAccepted() => _bookingKeys.clear();
}
