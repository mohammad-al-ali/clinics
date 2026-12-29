/// What the administrator routes answer (backend/openapi.yaml, the Admin* schemas).
library;

DateTime? _time(Object? value) => value is String ? DateTime.parse(value).toLocal() : null;

/// An amount as the server sent it. Amounts are shown, never calculated with, so a double is enough.
double _amount(Object? value) => (value as num).toDouble();

class LoginStep {
  const LoginStep({required this.enrolment, required this.token, this.passwordChange = false});

  /// The first sign-in: the authenticator must be set up before anything else.
  final bool enrolment;
  final String token;

  /// An administrator added by another one signs in with a temporary password that opens only its replacement.
  final bool passwordChange;
}

/// The signed-in administrator (GET /admin/api/me).
class Me {
  const Me({required this.id, required this.username});
  factory Me.fromJson(Map input) => Me(id: input['id'] as String, username: input['username'] as String);
  final String id, username;
}

/// One administrator as the list shows them. Never a password or a secret.
class AdminAccount {
  const AdminAccount({required this.id, required this.username, required this.active, required this.enrolled,
    required this.createdAt, required this.deviceCount});

  factory AdminAccount.fromJson(Map input) => AdminAccount(
    id: input['id'] as String, username: input['username'] as String, active: input['status'] == 'ACTIVE',
    enrolled: input['enrolled'] == true, createdAt: _time(input['createdAt'])!, deviceCount: input['deviceCount'] as int? ?? 0);

  final String id, username;

  /// ACTIVE; a disabled administrator cannot sign in and is never deleted.
  final bool active;

  /// Whether the authenticator is set up.
  final bool enrolled;
  final DateTime createdAt;

  /// The trusted phones that can sign in now.
  final int deviceCount;
}

/// The answer to adding an administrator: the temporary password is in it once and is never returned again.
class CreatedAdmin {
  const CreatedAdmin(this.admin, this.temporaryPassword);
  factory CreatedAdmin.fromJson(Map input) =>
      CreatedAdmin(AdminAccount.fromJson(input), input['temporaryPassword'] as String);
  final AdminAccount admin;
  final String temporaryPassword;
}

/// One of the signed-in administrator's trusted phones. The key is never returned.
class TrustedDevice {
  const TrustedDevice({required this.id, required this.label, required this.createdAt, this.lastUsedAt});

  factory TrustedDevice.fromJson(Map input) => TrustedDevice(id: input['id'] as String, label: input['label'] as String,
      createdAt: _time(input['createdAt'])!, lastUsedAt: _time(input['lastUsedAt']));

  final String id, label;
  final DateTime createdAt;
  final DateTime? lastUsedAt;

  /// A phone unused for 90 days is still listed, so it can be removed, but the server no longer lets it sign in.
  bool idle(DateTime now) => now.difference(lastUsedAt ?? createdAt).inDays >= 90;
}

/// The answer to making a phone trusted. [id] and [adminId] are kept on the phone for the sign-in.
class DeviceEnrolled {
  const DeviceEnrolled({required this.id, required this.adminId, required this.label});
  factory DeviceEnrolled.fromJson(Map input) => DeviceEnrolled(
      id: (input['id'] as String).toLowerCase(), adminId: (input['adminId'] as String).toLowerCase(),
      label: input['label'] as String);
  final String id, adminId, label;
}

class Enrolment {
  const Enrolment(this.secret, this.uri);
  final String secret;
  final String uri;
}

class License {
  const License({required this.status, this.endsAt, this.enforcement});

  factory License.fromJson(Map input) => License(status: input['status'] as String,
      endsAt: _time(input['endsAt']), enforcement: input['enforcement'] as String?);

  /// TRIAL, ACTIVE, EXPIRED, SUSPENDED, or REVOKED, as it applies now.
  final String status;
  final DateTime? endsAt;

  /// Null while the clinic may work.
  final String? enforcement;

  bool get usable => enforcement == null;
}

class Clinic {
  const Clinic({required this.id, required this.name, required this.license, required this.activeMembers,
    required this.selfRegistered, this.storedEnd, this.doctorName, this.doctorPhone, this.doctorEmail, this.createdAt, this.daysLeft});

  factory Clinic.fromJson(Map input) {
    final doctor = input['doctor'] as Map? ?? const {};
    return Clinic(
      id: input['id'] as String, name: input['name'] as String,
      license: License.fromJson((input['license'] as Map)['effective'] as Map),
      storedEnd: _time(((input['license'] as Map)['stored'] as Map?)?['validUntil'])
          ?? _time(((input['license'] as Map)['stored'] as Map?)?['trialEndsAt']),
      activeMembers: input['activeMembers'] as int? ?? 0,
      selfRegistered: input['selfRegistered'] == true,
      doctorName: doctor['name'] as String?, doctorPhone: doctor['phone'] as String?,
      doctorEmail: doctor['email'] as String?,
      createdAt: _time(input['createdAt']), daysLeft: input['daysLeft'] as int?);
  }

  final String id;
  final String name;
  final License license;
  final int activeMembers;
  final bool selfRegistered;

  /// The end date the stored licence holds, whichever of the trial's or the paid period's it is.
  final DateTime? storedEnd;
  final String? doctorName, doctorPhone, doctorEmail;
  final DateTime? createdAt;

  /// Whole days until a usable clinic's period ends; null without an end date or when it may not work.
  final int? daysLeft;
}

class LicenseEvent {
  const LicenseEvent({required this.to, required this.occurredAt, this.from, this.reason});

  factory LicenseEvent.fromJson(Map input) => LicenseEvent(to: input['to'] as String,
      from: input['from'] as String?, reason: input['reason'] as String?, occurredAt: _time(input['occurredAt'])!);

  final String? from;
  final String to;
  final String? reason;
  final DateTime occurredAt;
}

class Payment {
  const Payment({required this.id, required this.planName, required this.amount, required this.currency,
    required this.periodStart, required this.periodEnd, required this.source, required this.createdAt, this.note,
    this.voidedAt, this.voidReason});

  factory Payment.fromJson(Map input) => Payment(
      id: input['id'] as String, planName: input['planName'] as String, amount: _amount(input['amount']),
      currency: input['currency'] as String, periodStart: _time(input['periodStart'])!,
      periodEnd: _time(input['periodEnd'])!, source: input['source'] as String,
      createdAt: _time(input['createdAt'])!, note: input['note'] as String?,
      voidedAt: _time(input['voidedAt']), voidReason: input['voidReason'] as String?);

  final String id;
  final String planName;
  final double amount;
  final String currency;
  final DateTime periodStart, periodEnd;

  /// DIRECT when the owner activated, CODE when the doctor entered a code.
  final String source;
  final DateTime createdAt;
  final String? note;

  /// Set when the owner voided the payment; revenue does not count it.
  final DateTime? voidedAt;
  final String? voidReason;

  bool get voided => voidedAt != null;
}

/// An activation code the doctor has not entered yet. Only its last characters are known.
class PendingCode {
  const PendingCode({required this.id, required this.planName, required this.amount, required this.currency,
    required this.expiresAt, this.hint});

  factory PendingCode.fromJson(Map input) => PendingCode(id: input['id'] as String, hint: input['hint'] as String?,
      planName: input['planName'] as String, amount: _amount(input['amount']), currency: input['currency'] as String,
      expiresAt: _time(input['expiresAt'])!);

  final String id;
  final String? hint;
  final String planName;
  final double amount;
  final String currency;
  final DateTime expiresAt;
}

class PaymentRow {
  const PaymentRow(this.payment, this.clinicName);
  factory PaymentRow.fromJson(Map input) =>
      PaymentRow(Payment.fromJson(input['payment'] as Map), input['clinicName'] as String);
  final Payment payment;
  final String clinicName;
}

class ClinicDetails {
  const ClinicDetails(this.clinic, this.events, this.payments, this.codes);

  factory ClinicDetails.fromJson(Map input) => ClinicDetails(
      Clinic.fromJson(input['clinic'] as Map),
      [for (final item in input['events'] as List? ?? const []) LicenseEvent.fromJson(item as Map)],
      [for (final item in input['payments'] as List? ?? const []) Payment.fromJson(item as Map)],
      [for (final item in input['codes'] as List? ?? const []) PendingCode.fromJson(item as Map)]);

  final Clinic clinic;
  final List<LicenseEvent> events;
  final List<Payment> payments;

  /// Codes that can still be entered.
  final List<PendingCode> codes;
}

class Plan {
  const Plan({required this.id, required this.name, required this.durationDays, required this.price,
    required this.currency, required this.active});

  factory Plan.fromJson(Map input) => Plan(id: input['id'] as String, name: input['name'] as String,
      durationDays: input['durationDays'] as int, price: _amount(input['price']),
      currency: input['currency'] as String, active: input['active'] == true);

  final String id;
  final String name;
  final int durationDays;
  final double price;
  final String currency;
  final bool active;
}

class PlanInput {
  const PlanInput({required this.name, required this.durationDays, required this.price, required this.currency,
    this.active = true});
  final String name;
  final int durationDays;

  /// As typed, so the server judges the decimals.
  final String price;
  final String currency;
  final bool active;

  Map<String, Object> toJson() => {'name': name.trim(), 'durationDays': durationDays, 'price': price.trim(),
    'currency': currency, 'active': active};
}

/// A plan and, when the owner took something else, the amount and its currency.
class ActivationTerms {
  const ActivationTerms({required this.planId, this.amount, this.currency, this.note});
  final String planId;
  final String? amount;
  final String? currency;
  final String? note;

  Map<String, Object> toJson() => {
    'planId': planId,
    if (amount != null && amount!.trim().isNotEmpty) 'amount': amount!.trim(),
    if (amount != null && amount!.trim().isNotEmpty && currency != null) 'currency': currency!,
    if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
  };
}

class IssuedCode {
  const IssuedCode(this.code, this.expiresAt, this.amount, this.currency);
  factory IssuedCode.fromJson(Map input) => IssuedCode(input['code'] as String, _time(input['expiresAt'])!,
      _amount(input['amount']), input['currency'] as String);
  final String code;
  final DateTime expiresAt;
  final double amount;
  final String currency;
}

class PlatformSettings {
  const PlatformSettings(this.trialDays, this.supportWhatsapp);
  factory PlatformSettings.fromJson(Map input) =>
      PlatformSettings(input['trialDays'] as int, input['supportWhatsapp'] as String);
  final int trialDays;
  final String supportWhatsapp;
  Map<String, Object> toJson() => {'trialDays': trialDays, 'supportWhatsapp': supportWhatsapp.trim()};
}

/// One published version of a legal document (D103). A version is never edited: a change is a new version.
class LegalDocument {
  const LegalDocument(this.version, this.publishedAt, this.body);
  factory LegalDocument.fromJson(Map input) =>
      LegalDocument(input['version'] as int, _time(input['publishedAt'])!, input['body'] as String);
  final int version;
  final DateTime publishedAt;
  final String body;
}

/// The current version of each legal document; null when it was never published.
class LegalDocuments {
  const LegalDocuments(this.terms, this.privacy);
  factory LegalDocuments.fromJson(Map input) => LegalDocuments(
      input['terms'] == null ? null : LegalDocument.fromJson(input['terms'] as Map),
      input['privacy'] == null ? null : LegalDocument.fromJson(input['privacy'] as Map));
  final LegalDocument? terms;
  final LegalDocument? privacy;

  /// [kind] is 'terms' or 'privacy', as in the server's paths.
  LegalDocument? of(String kind) => kind == 'terms' ? terms : privacy;
}

class Money {
  const Money(this.currency, this.amount, this.payments);
  factory Money.fromJson(Map input) =>
      Money(input['currency'] as String, _amount(input['amount']), input['payments'] as int);
  static List<Money> list(Object? input) => [for (final item in input as List? ?? const []) Money.fromJson(item as Map)];
  final String currency;
  final double amount;
  final int payments;
}

class MonthRevenue {
  const MonthRevenue(this.month, this.totals);

  /// yyyy-MM in the owner's calendar.
  final String month;
  final List<Money> totals;
}

class PlanRevenue {
  const PlanRevenue(this.planName, this.money);
  final String planName;
  final Money money;
}

class Ending {
  const Ending({required this.clinicId, required this.name, required this.status, required this.daysLeft,
    this.doctorName, this.doctorPhone});
  final String clinicId;
  final String name;
  final String status;
  final int daysLeft;
  final String? doctorName, doctorPhone;
}

class Dashboard {
  const Dashboard({required this.total, required this.trial, required this.active, required this.expired,
    required this.suspended, required this.revoked, required this.newLast30Days, required this.activeAccounts,
    required this.endingWithinDays, required this.endingSoon, required this.thisMonth, required this.lastMonth,
    required this.allTime, required this.months, required this.byPlan});

  factory Dashboard.fromJson(Map input) {
    final clinics = input['clinics'] as Map;
    final revenue = input['revenue'] as Map;
    return Dashboard(
      total: clinics['total'] as int, trial: clinics['trial'] as int, active: clinics['active'] as int,
      expired: clinics['expired'] as int, suspended: clinics['suspended'] as int, revoked: clinics['revoked'] as int,
      newLast30Days: clinics['newLast30Days'] as int, activeAccounts: clinics['activeAccounts'] as int,
      endingWithinDays: input['endingWithinDays'] as int,
      endingSoon: [
        for (final item in input['endingSoon'] as List? ?? const [])
          Ending(clinicId: item['clinicId'] as String, name: item['name'] as String, status: item['status'] as String,
              daysLeft: item['daysLeft'] as int, doctorName: item['doctorName'] as String?,
              doctorPhone: item['doctorPhone'] as String?),
      ],
      thisMonth: Money.list(revenue['thisMonth']), lastMonth: Money.list(revenue['lastMonth']),
      allTime: Money.list(revenue['allTime']),
      months: [
        for (final item in revenue['months'] as List? ?? const [])
          MonthRevenue(item['month'] as String, Money.list(item['totals'])),
      ],
      byPlan: [
        for (final item in revenue['byPlan'] as List? ?? const [])
          PlanRevenue(item['planName'] as String, Money.fromJson(item as Map)),
      ],
    );
  }

  final int total, trial, active, expired, suspended, revoked, newLast30Days, activeAccounts, endingWithinDays;
  final List<Ending> endingSoon;
  final List<Money> thisMonth, lastMonth, allTime;

  /// The last twelve months, oldest first.
  final List<MonthRevenue> months;
  final List<PlanRevenue> byPlan;
}

class AuditEntry {
  const AuditEntry(this.action, this.occurredAt, this.details);
  factory AuditEntry.fromJson(Map input) =>
      AuditEntry(input['action'] as String, _time(input['occurredAt'])!, input['details'] as String?);
  final String action;
  final DateTime occurredAt;
  final String? details;
}

/// A build of an app the owner has registered (backend/openapi.yaml, AdminRelease). Never edited: a fix is a new build.
class Release {
  const Release({required this.app, required this.build, required this.versionName, required this.apkUrl,
    required this.sha256, required this.sizeBytes, required this.status, required this.requirement,
    required this.rolloutPercent, required this.version, required this.mandatoryNow, required this.clinics,
    this.notesAr, this.mandatoryFrom, this.revokeReason, this.publishedAt});

  factory Release.fromJson(Map input) => Release(
    app: input['app'] as String, build: input['build'] as int, versionName: input['versionName'] as String,
    apkUrl: input['apkUrl'] as String, sha256: input['sha256'] as String, sizeBytes: (input['sizeBytes'] as num).toInt(),
    notesAr: input['notesAr'] as String?, status: input['status'] as String, requirement: input['requirement'] as String,
    mandatoryFrom: _time(input['mandatoryFrom']), rolloutPercent: input['rolloutPercent'] as int? ?? 100,
    revokeReason: input['revokeReason'] as String?, publishedAt: _time(input['publishedAt']),
    version: input['version'] as int, mandatoryNow: input['mandatoryNow'] == true,
    clinics: (input['clinics'] as num? ?? 0).toInt());

  final String app;
  final int build;
  final String versionName, apkUrl, sha256;
  final int sizeBytes;
  final String? notesAr;

  /// STAGED, PUBLISHED, PAUSED, or REVOKED.
  final String status;

  /// OPTIONAL or MANDATORY.
  final String requirement;
  final DateTime? mandatoryFrom;
  final int rolloutPercent;
  final String? revokeReason;
  final DateTime? publishedAt;

  /// Sent back with every change so that a screen that is out of date cannot overwrite a newer decision.
  final int version;

  /// Published, mandatory, and its start time has come.
  final bool mandatoryNow;

  /// How many clinics last reported this build.
  final int clinics;

  bool get mandatory => requirement == 'MANDATORY';
}

class ReleaseListing {
  const ReleaseListing({required this.totalClinics, required this.unknownClinics, required this.releases});

  factory ReleaseListing.fromJson(Map input) => ReleaseListing(
    totalClinics: (input['totalClinics'] as num).toInt(), unknownClinics: (input['unknownClinics'] as num).toInt(),
    releases: [for (final item in input['releases'] as List) Release.fromJson(item as Map)]);

  final int totalClinics, unknownClinics;

  /// Newest build first.
  final List<Release> releases;
}

/// How many clinics a change would force to update (an upper bound while the rollout is below 100), and how many never
/// reported a build, so the server cannot say.
class Impact {
  const Impact(this.affectedClinics, this.unknownClinics);
  factory Impact.fromJson(Map input) =>
      Impact((input['affectedClinics'] as num).toInt(), (input['unknownClinics'] as num).toInt());
  final int affectedClinics, unknownClinics;
}

class ReleaseResult {
  const ReleaseResult(this.release, this.impact, this.dryRun);
  factory ReleaseResult.fromJson(Map input) => ReleaseResult(Release.fromJson(input['release'] as Map),
      Impact.fromJson(input['impact'] as Map), input['dryRun'] == true);
  final Release release;
  final Impact impact;
  final bool dryRun;
}

class NewRelease {
  const NewRelease({required this.build, required this.versionName, required this.apkUrl, required this.sha256,
    required this.sizeBytes, required this.notesAr});
  final int build, sizeBytes;
  final String versionName, apkUrl, sha256, notesAr;
}

/// The minimum build and the maintenance window of one app.
class AppPolicy {
  const AppPolicy({required this.minBuild, required this.maintenanceActive, required this.version,
    this.maintenanceMessage, this.maintenanceUntil});

  factory AppPolicy.fromJson(Map input) => AppPolicy(
    minBuild: input['minBuild'] as int, maintenanceMessage: input['maintenanceMessage'] as String?,
    maintenanceUntil: _time(input['maintenanceUntil']), maintenanceActive: input['maintenanceActive'] == true,
    version: input['version'] as int);

  final int minBuild;
  final String? maintenanceMessage;
  final DateTime? maintenanceUntil;

  /// The window has an end that is still ahead.
  final bool maintenanceActive;
  final int version;
}

class PolicyResult {
  const PolicyResult(this.policy, this.impact, this.dryRun);
  factory PolicyResult.fromJson(Map input) => PolicyResult(AppPolicy.fromJson(input['policy'] as Map),
      Impact.fromJson(input['impact'] as Map), input['dryRun'] == true);
  final AppPolicy policy;
  final Impact impact;
  final bool dryRun;
}
