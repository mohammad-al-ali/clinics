import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'device_keys.dart';

/// True only in a build made with --dart-define=ADMIN_DEMO=true: the app then talks to [demoClient] instead of a
/// server, so its screens can be reviewed without one. A normal build contains no way to switch it on.
const demoMode = bool.fromEnvironment('ADMIN_DEMO');

final demoOrigin = Uri.parse('https://demo.invalid/');

/// A stand-in for `/admin/api` with invented clinics and administrators, kept in memory. Any password is accepted and the
/// code is 123456; an administrator added from the app signs in with the temporary password it showed. It follows the
/// server's rules closely enough to try every screen; it is not the server.
http.Client demoClient() => MockClient(_Demo().answer);

class _Demo {
  _Demo() {
    final now = DateTime.now().toUtc();
    void clinic(String name, String doctor, String phone, String status, {int? endsIn, int members = 1,
      int age = 20, bool self = true}) {
      final end = endsIn == null ? null : now.add(Duration(days: endsIn, hours: -2)).toIso8601String();
      clinics.add({
        'id': 'c${clinics.length + 1}', 'name': name, 'doctor': doctor, 'phone': phone, 'members': members,
        'self': self, 'createdAt': now.subtract(Duration(days: age)).toIso8601String(),
        'stored': {'status': status, 'trialEndsAt': ?(status == 'TRIAL' ? end : null),
          'validUntil': ?(status == 'TRIAL' ? null : end), 'updatedAt': now.toIso8601String()},
        'events': [{'to': status == 'TRIAL' || age < 15 ? 'TRIAL' : status, 'changedBy': 'system',
          'occurredAt': now.subtract(Duration(days: age)).toIso8601String()}],
      });
    }
    clinic('عيادة الشام لطب الأسنان', 'د. سامر الخطيب', '0944000111', 'ACTIVE', endsIn: 5, members: 3, age: 120);
    clinic('عيادة الياسمين', 'د. ريم حداد', '0933000222', 'ACTIVE', endsIn: 210, members: 2, age: 160);
    clinic('مركز ابتسامة حلب', 'د. أحمد نجار', '0955000333', 'ACTIVE', endsIn: 24, members: 4, age: 75);
    clinic('عيادة النور', 'د. لينا عيسى', '0966000444', 'TRIAL', endsIn: 2, age: 12);
    clinic('عيادة الفرات', 'د. خالد درويش', '0999000555', 'TRIAL', endsIn: 11, age: 3);
    clinic('عيادة الأمل', 'د. هبة سليمان', '0988000666', 'TRIAL', endsIn: -6, age: 20);
    clinic('عيادة قاسيون', 'د. مازن العلي', '0944000777', 'SUSPENDED', endsIn: 40, members: 2, age: 90);
    clinic('عيادة بغداد الحديثة', 'د. علي الجبوري', '07700000888', 'ACTIVE', members: 5, age: 200, self: false);
    void paid(String clinicId, String planId, num amount, String currency, int daysAgo, {String source = 'DIRECT',
      String? note}) {
      final plan = plans.firstWhere((plan) => plan['id'] == planId);
      final at = now.subtract(Duration(days: daysAgo));
      payments.add({
        'id': 'pay${payments.length + 1}', 'clinicId': clinicId, 'planId': planId, 'planName': plan['name'],
        'amount': amount, 'currency': currency, 'periodStart': at.toIso8601String(),
        'periodEnd': at.add(Duration(days: plan['durationDays'] as int)).toIso8601String(), 'source': source,
        'note': ?note, 'createdAt': at.toIso8601String(),
      });
    }
    paid('c2', 'p2', 250, 'USD', 155);
    paid('c1', 'p1', 25, 'USD', 85);
    paid('c3', 'p3', 350000, 'SYP', 66, source: 'CODE');
    paid('c1', 'p1', 25, 'USD', 55);
    paid('c7', 'p1', 20, 'USD', 50, note: 'خصم أول شهر');
    paid('c3', 'p3', 350000, 'SYP', 36, source: 'CODE');
    paid('c1', 'p1', 25, 'USD', 25);
    paid('c3', 'p3', 350000, 'SYP', 6, source: 'CODE');
    audit('ADMIN_LOGIN', null);
    // Three administrators, one of them disabled, and phones for the first two. Invented.
    void admin(String number, String username, String status, int age, {bool enrolled = true}) => admins.add({
      'id': _fixedId(number), 'username': username, 'status': status, 'enrolled': enrolled,
      'createdAt': now.subtract(Duration(days: age)).toIso8601String(), 'mustChange': false,
    });
    admin('1', 'owner', 'ACTIVE', 210);
    admin('2', 'rana', 'ACTIVE', 45);
    admin('3', 'karim', 'DISABLED', 80);
    meId = admins.first['id'] as String;
    void trustedPhone(String number, String adminNumber, String label, int added, int? used) => devices.add({
      'id': _fixedId(number), 'adminId': _fixedId(adminNumber), 'label': label, 'publicKey': 'seed-$number',
      'createdAt': now.subtract(Duration(days: added)).toIso8601String(),
      'lastUsedAt': used == null ? null : now.subtract(Duration(days: used)).toIso8601String(), 'revoked': false,
    });
    trustedPhone('a1', '1', 'هاتف المكتب', 30, 2);
    trustedPhone('a2', '1', 'هاتف قديم', 160, 120);
    trustedPhone('a3', '2', 'هاتف رنا', 12, 1);
  }

  static String _fixedId(String number) => '00000000-0000-4000-8000-${number.padLeft(12, '0')}';

  final admins = <Map<String, dynamic>>[];
  final devices = <Map<String, dynamic>>[];
  final challenges = <String, Map<String, dynamic>>{};
  final _random = Random();

  /// The administrator the current session belongs to, and the one whose sign-in is half done.
  late String meId;
  String? pendingId;

  /// When the second factor was last proven, by a code or a fingerprint: the server accepts it for five minutes.
  DateTime? provenAt;

  final clinics = <Map<String, dynamic>>[];
  final payments = <Map<String, dynamic>>[];
  final audits = <Map<String, dynamic>>[];
  final pending = <Map<String, dynamic>>[];
  final plans = <Map<String, dynamic>>[
    {'id': 'p1', 'name': 'شهري', 'durationDays': 30, 'price': 25, 'currency': 'USD', 'active': true},
    {'id': 'p2', 'name': 'سنوي', 'durationDays': 365, 'price': 250, 'currency': 'USD', 'active': true},
    {'id': 'p3', 'name': 'شهري بالليرة', 'durationDays': 30, 'price': 350000, 'currency': 'SYP', 'active': true},
  ];
  Map<String, dynamic> settings = {'trialDays': 14, 'supportWhatsapp': '+963935200536'};
  /// The current version of each legal document; none is published at the start, so the editor shows its draft.
  final legal = <String, Map<String, dynamic>?>{'terms': null, 'privacy': null};
  var steppedUp = false;
  var codes = 0;

  // The doctors' app builds, and how many of the eight clinics last reported each. Invented.
  final releases = <Map<String, dynamic>>[
    _release(62, '1.5.0', 'STAGED', 'OPTIONAL', 100, 'تحسين سرعة فتح ملف المريض وإصلاح خطأ في الطباعة.'),
    _release(60, '1.4.0', 'PUBLISHED', 'OPTIONAL', 100, 'شاشة جديدة للمواعيد وإصلاحات عامة.', publishedDaysAgo: 9),
    _release(57, '1.3.2', 'PUBLISHED', 'OPTIONAL', 100, 'تحسينات صغيرة.', publishedDaysAgo: 40),
    _release(52, '1.2.0', 'REVOKED', 'OPTIONAL', 100, 'نسخة قديمة.', publishedDaysAgo: 90, revokeReason: 'خطأ في حفظ الدفعات'),
  ];
  static const _adoption = {60: 4, 57: 2, 52: 1};
  var minBuild = 0;
  String? maintenanceMessage;
  DateTime? maintenanceUntil;
  var policyVersion = 0;

  static Map<String, dynamic> _release(int build, String name, String status, String requirement, int rollout, String notes,
      {int? publishedDaysAgo, String? revokeReason}) => {
    'app': 'DOCTOR', 'build': build, 'versionName': name, 'apkUrl': 'https://example.invalid/downloads/clinics-$name.apk',
    'sha256': (build.toRadixString(16).padLeft(2, '0') * 32).substring(0, 64), 'sizeBytes': 24 * 1048576 + build * 1000,
    'notesAr': notes, 'status': status, 'requirement': requirement, 'rolloutPercent': rollout,
    'revokeReason': revokeReason, 'createdAt': DateTime.now().toUtc().toIso8601String(),
    'publishedAt': publishedDaysAgo == null ? null : DateTime.now().toUtc().subtract(Duration(days: publishedDaysAgo)).toIso8601String(),
    'updatedAt': DateTime.now().toUtc().toIso8601String(), 'version': 0,
  };

  Map<String, dynamic> _releaseView(Map<String, dynamic> row) {
    final from = row['mandatoryFrom'] as String?;
    return {
      ...row, 'clinics': _adoption[row['build']] ?? 0,
      'mandatoryNow': row['status'] == 'PUBLISHED' && row['requirement'] == 'MANDATORY' &&
          (from == null || !DateTime.parse(from).isAfter(DateTime.now())),
    };
  }

  /// How many clinics a change would force (those on a lower build than the lowest the change leaves unforced).
  Map<String, dynamic> _impact({int? forcedBelow}) => {
    'affectedClinics': forcedBelow == null ? 0 : _adoption.entries.where((entry) => entry.key < forcedBelow).fold<int>(0, (sum, entry) => sum + entry.value),
    'unknownClinics': clinics.length - _adoption.values.fold<int>(0, (sum, count) => sum + count),
  };

  Map<String, dynamic> _policyView() => {
    'app': 'DOCTOR', 'minBuild': minBuild, 'maintenanceMessage': maintenanceMessage,
    'maintenanceUntil': maintenanceUntil?.toUtc().toIso8601String(),
    'maintenanceActive': maintenanceUntil != null && maintenanceUntil!.isAfter(DateTime.now()),
    'version': policyVersion, 'updatedAt': DateTime.now().toUtc().toIso8601String(),
  };

  /// A guarded move needs the code proven a moment ago, as the server asks; a dry run needs nothing.
  http.Response? _needStepUp(bool dryRun) {
    if (dryRun) return null;
    if (!steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
    steppedUp = false;
    return null;
  }

  http.Response _releaseRoute(http.Request request, List<String> parts, Map<String, dynamic> body) {
    final dryRun = request.url.queryParameters['dryRun'] == 'true';
    final row = releases.where((release) => '${release['build']}' == parts[2]).firstOrNull;
    if (row == null) return _problem(404, 'NOT_FOUND');
    final version = body['version'] as int?;
    if (version != null && version != row['version']) return _problem(409, 'STALE_VERSION');
    final status = row['status'] as String;
    Map<String, dynamic> done(String action, Map<String, dynamic> impact) {
      row['version'] = (row['version'] as int) + 1;
      audit(action, 'build=${row['build']}');
      return {'release': _releaseView(row), 'impact': impact, 'dryRun': false};
    }
    switch (parts[3]) {
      case 'publish':
        if (status != 'STAGED') return _problem(409, 'INVALID_RELEASE_STATE');
        row..['status'] = 'PUBLISHED'..['publishedAt'] = DateTime.now().toUtc().toIso8601String();
        return _json(done('RELEASE_PUBLISHED', _impact()));
      case 'pause':
        if (status != 'PUBLISHED') return _problem(409, 'INVALID_RELEASE_STATE');
        row['status'] = 'PAUSED';
        return _json(done('RELEASE_PAUSED', _impact()));
      case 'resume':
        if (status != 'PAUSED') return _problem(409, 'INVALID_RELEASE_STATE');
        final mandatory = row['requirement'] == 'MANDATORY';
        final impact = _impact(forcedBelow: mandatory ? row['build'] as int : null);
        if (dryRun) return _json({'release': _releaseView(row), 'impact': impact, 'dryRun': true});
        if (mandatory) {
          final refused = _needStepUp(false);
          if (refused != null) return refused;
        }
        row['status'] = 'PUBLISHED';
        return _json(done('RELEASE_RESUMED', impact));
      case 'revoke':
        if (status == 'REVOKED') return _problem(409, 'INVALID_RELEASE_STATE');
        final reason = (body['reason'] as String? ?? '').trim();
        if (reason.isEmpty) return _problem(400, 'VALIDATION_FAILED');
        final impact = _impact(forcedBelow: row['build'] as int);
        if (dryRun) return _json({'release': _releaseView(row), 'impact': impact, 'dryRun': true});
        final refused = _needStepUp(false);
        if (refused != null) return refused;
        row..['status'] = 'REVOKED'..['revokeReason'] = reason;
        return _json(done('RELEASE_REVOKED', impact));
    }
    return _problem(404, 'NOT_FOUND');
  }

  http.Response _requirement(http.Request request, Map<String, dynamic> row, Map<String, dynamic> body) {
    final dryRun = request.url.queryParameters['dryRun'] == 'true';
    if (body['version'] != row['version']) return _problem(409, 'STALE_VERSION');
    if (row['status'] == 'REVOKED') return _problem(409, 'INVALID_RELEASE_STATE');
    final mandatory = body['requirement'] == 'MANDATORY';
    if (mandatory && row['status'] != 'PUBLISHED') return _problem(409, 'INVALID_RELEASE_STATE');
    final percent = body['rolloutPercent'] as int? ?? row['rolloutPercent'] as int;
    if (percent < 0 || percent > 100) return _problem(400, 'VALIDATION_FAILED');
    final impact = _impact(forcedBelow: mandatory ? row['build'] as int : null);
    if (dryRun) return _json({'release': _releaseView(row), 'impact': impact, 'dryRun': true});
    if (row['requirement'] == 'MANDATORY' || mandatory) {
      final refused = _needStepUp(false);
      if (refused != null) return refused;
    }
    row..['requirement'] = body['requirement']..['mandatoryFrom'] = mandatory ? body['mandatoryFrom'] : null
      ..['rolloutPercent'] = percent..['version'] = (row['version'] as int) + 1;
    audit('RELEASE_REQUIREMENT_SET', 'build=${row['build']}');
    return _json({'release': _releaseView(row), 'impact': impact, 'dryRun': false});
  }

  http.Response _setPolicy(http.Request request, Map<String, dynamic> body) {
    final dryRun = request.url.queryParameters['dryRun'] == 'true';
    if (body['version'] != policyVersion) return _problem(409, 'STALE_VERSION');
    final wanted = body['minBuild'] as int;
    final highest = releases.where((release) => release['status'] == 'PUBLISHED').fold<int>(0, (top, release) => top > (release['build'] as int) ? top : release['build'] as int);
    if (wanted > highest && wanted != minBuild) return _problem(409, 'MIN_BUILD_ABOVE_PUBLISHED');
    final until = body['maintenanceUntil'] == null ? null : DateTime.parse(body['maintenanceUntil'] as String);
    final now = DateTime.now().toUtc();
    if (until != null && (body['maintenanceMessage'] == null || !until.isAfter(now) || until.isAfter(now.add(const Duration(days: 7))))) {
      return _problem(400, 'VALIDATION_FAILED');
    }
    final impact = _impact(forcedBelow: wanted > minBuild ? wanted : null);
    if (dryRun) return _json({'policy': _policyView(), 'impact': impact, 'dryRun': true});
    final refused = _needStepUp(false);
    if (refused != null) return refused;
    minBuild = wanted;
    maintenanceUntil = until;
    maintenanceMessage = until == null ? null : body['maintenanceMessage'] as String;
    policyVersion++;
    audit('APP_POLICY_CHANGED', 'minBuild=$wanted');
    return _json({'policy': _policyView(), 'impact': impact, 'dryRun': false});
  }

  Map<String, dynamic>? _adminById(String? id) => admins.where((row) => row['id'] == id).firstOrNull;

  /// A phone counts while it is not revoked and was used (or enrolled) within the last 90 days.
  bool _usable(Map<String, dynamic> device) {
    if (device['revoked'] == true) return false;
    final last = DateTime.parse((device['lastUsedAt'] ?? device['createdAt']) as String);
    return DateTime.now().toUtc().difference(last).inDays < 90;
  }

  /// A new password, new recovery codes, and a disabled administrator all end every trusted phone of that person.
  void _revokeAllPhones(String adminId) {
    for (final device in devices.where((device) => device['adminId'] == adminId)) {
      device['revoked'] = true;
    }
  }

  Map<String, dynamic> _adminView(Map<String, dynamic> row) => {
    'id': row['id'], 'username': row['username'], 'status': row['status'], 'enrolled': row['enrolled'],
    'createdAt': row['createdAt'],
    'deviceCount': devices.where((device) => device['adminId'] == row['id'] && _usable(device)).length,
  };

  bool get _recentlyProven => provenAt != null && DateTime.now().difference(provenAt!) < const Duration(minutes: 5);

  String _uuid() {
    String hex(int count) => [for (var i = 0; i < count; i++) _random.nextInt(16).toRadixString(16)].join();
    return '${hex(8)}-${hex(4)}-4${hex(3)}-8${hex(3)}-${hex(12)}';
  }

  String _temporaryPassword() {
    const letters = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return [for (var i = 0; i < 16; i++) letters[_random.nextInt(letters.length)]].join();
  }

  /// The phone's signature over the canonical message, as the server checks it: the challenge is spent by the first
  /// attempt, and one answer covers every reason to refuse. Returns the phone, or null.
  Map<String, dynamic>? _proof(String purpose, Map<String, dynamic> body, {String? onlyAdmin}) {
    final challenge = body['challenge'] as String? ?? '';
    final issued = challenges.remove(challenge);
    final deviceId = (body['deviceId'] as String? ?? '').toLowerCase();
    if (issued == null || issued['deviceId'] != deviceId || (issued['expires'] as DateTime).isBefore(DateTime.now())) return null;
    final device = devices.where((row) => row['id'] == deviceId).firstOrNull;
    if (device == null || !_usable(device)) return null;
    final admin = _adminById(device['adminId'] as String?);
    if (admin == null || admin['status'] != 'ACTIVE' || admin['mustChange'] == true) return null;
    if (onlyAdmin != null && admin['id'] != onlyAdmin) return null;
    final message = deviceProofMessage(purpose: purpose, deviceId: deviceId, adminId: admin['id'] as String, challenge: challenge);
    return body['signature'] == DemoDeviceKeys.signatureFor(device['publicKey'] as String, message) ? device : null;
  }

  http.Response _adminRoute(http.Request request, List<String> parts, Map<String, dynamic> body) {
    if (parts.length == 1) {
      if (request.method == 'GET') return _json([for (final row in admins) _adminView(row)]);
      if (!_recentlyProven) return _problem(401, 'STEP_UP_REQUIRED');
      final name = (body['username'] as String? ?? '').trim().toLowerCase();
      if (!RegExp(r'^[a-z0-9._-]{3,40}$').hasMatch(name)) return _problem(400, 'VALIDATION_FAILED');
      if (admins.any((row) => row['username'] == name)) return _problem(409, 'DATA_CONFLICT');
      final temporary = _temporaryPassword();
      admins.add({'id': _uuid(), 'username': name, 'status': 'ACTIVE', 'enrolled': false,
        'createdAt': DateTime.now().toUtc().toIso8601String(), 'mustChange': true, 'temporary': temporary});
      audit('ADMIN_CREATED', 'admin=$name');
      return _json({..._adminView(admins.last), 'temporaryPassword': temporary}, 201);
    }
    if (!_recentlyProven) return _problem(401, 'STEP_UP_REQUIRED');
    final target = _adminById(parts[1].toLowerCase());
    if (target == null) return _problem(404, 'NOT_FOUND');
    if (parts[2] == 'disable') {
      if (target['id'] == meId) return _problem(409, 'CANNOT_DISABLE_SELF');
      if (target['status'] != 'DISABLED') {
        if (admins.where((row) => row['status'] == 'ACTIVE').length <= 1) return _problem(409, 'LAST_ADMINISTRATOR');
        target['status'] = 'DISABLED';
        _revokeAllPhones(target['id'] as String);
        audit('ADMIN_DISABLED', 'admin=${target['username']}');
      }
    } else if (target['status'] != 'ACTIVE') {
      target['status'] = 'ACTIVE';
      audit('ADMIN_ENABLED', 'admin=${target['username']}');
    }
    return _json(_adminView(target));
  }

  http.Response _deviceRoute(http.Request request, List<String> parts, Map<String, dynamic> body) {
    if (request.method == 'DELETE') {
      final device = devices.where((row) => row['id'] == parts[1].toLowerCase() && row['adminId'] == meId).firstOrNull;
      if (device == null) return _problem(404, 'NOT_FOUND');
      if (device['revoked'] != true) {
        device['revoked'] = true;
        audit('ADMIN_DEVICE_REVOKED', 'device=${device['label']}');
      }
      return http.Response('', 204);
    }
    if (request.method == 'GET') {
      final mine = devices.where((row) => row['adminId'] == meId && row['revoked'] != true).toList();
      return _json([
        for (final device in mine.reversed)
          {'id': device['id'], 'label': device['label'], 'createdAt': device['createdAt'], 'lastUsedAt': device['lastUsedAt']},
      ]);
    }
    if (!_recentlyProven) return _problem(401, 'STEP_UP_REQUIRED');
    final label = (body['label'] as String? ?? '').trim();
    final key = body['publicKey'] as String? ?? '';
    if (label.isEmpty || label.length > 60 || key.isEmpty || key.length > 200) return _problem(400, 'VALIDATION_FAILED');
    if (devices.where((row) => row['adminId'] == meId && _usable(row)).length >= 5) return _problem(409, 'DEVICE_LIMIT_REACHED');
    final now = DateTime.now().toUtc().toIso8601String();
    final made = {'id': _uuid(), 'adminId': meId, 'label': label, 'publicKey': key, 'createdAt': now, 'lastUsedAt': null,
      'revoked': false};
    devices.add(made);
    audit('ADMIN_DEVICE_ENROLLED', 'device=$label');
    return _json({'id': made['id'], 'adminId': meId, 'label': label, 'createdAt': now}, 201);
  }

  void audit(String action, String? details) => audits.insert(0, {'seq': audits.length + 1, 'action': action,
    'details': ?details, 'occurredAt': DateTime.now().toUtc().toIso8601String()});

  http.Response _json(Object? body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status,
      headers: {'content-type': 'application/json'});
  http.Response _problem(int status, String code) => _json({'code': code}, status);

  /// What applies now, as LicenseService.effective computes it.
  Map<String, dynamic> _effective(Map stored) {
    final now = DateTime.now().toUtc();
    final status = stored['status'] as String;
    final end = (status == 'TRIAL' ? stored['trialEndsAt'] : stored['validUntil']) as String?;
    final ended = end != null && !DateTime.parse(end).isAfter(now);
    return switch (status) {
      'TRIAL' || 'ACTIVE' when !ended => {'status': status, 'endsAt': ?end},
      'TRIAL' || 'ACTIVE' || 'EXPIRED' => {'status': 'EXPIRED', 'endsAt': ?end, 'enforcement': 'READ_ONLY'},
      _ => {'status': status, 'endsAt': ?end, 'enforcement': 'BLOCK'},
    };
  }

  Map<String, dynamic> _clinic(Map<String, dynamic> row) {
    final effective = _effective(row['stored'] as Map);
    final end = effective['endsAt'] as String?;
    final usable = effective['enforcement'] == null;
    return {
      'id': row['id'], 'name': row['name'], 'timezone': 'Asia/Damascus', 'activeMembers': row['members'],
      'selfRegistered': row['self'], 'createdAt': row['createdAt'],
      'doctor': {'name': row['doctor'], 'phone': row['phone']},
      'daysLeft': ?(usable && end != null
          ? (DateTime.parse(end).difference(DateTime.now().toUtc()).inSeconds / 86400).ceil() : null),
      'license': {'effective': effective, 'stored': row['stored']},
    };
  }

  Map<String, dynamic> _details(Map<String, dynamic> row) => {
    'clinic': _clinic(row), 'events': (row['events'] as List).reversed.toList(),
    'payments': payments.where((payment) => payment['clinicId'] == row['id']).toList().reversed.toList(),
    'codes': pending.where((code) => code['clinicId'] == row['id']).toList().reversed.toList(),
  };

  void _change(Map<String, dynamic> row, Map<String, dynamic> stored, {String? reason}) {
    final from = (row['stored'] as Map)['status'];
    row['stored'] = {...stored, 'updatedAt': DateTime.now().toUtc().toIso8601String()};
    (row['events'] as List).add({'from': from, 'to': stored['status'], 'reason': ?reason, 'changedBy': 'owner',
      'occurredAt': DateTime.now().toUtc().toIso8601String()});
  }

  List<Map<String, dynamic>> _totals(Iterable<Map<String, dynamic>> rows) {
    final totals = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      if (row['voidedAt'] != null) continue;
      final total = totals.putIfAbsent(row['currency'] as String,
          () => {'currency': row['currency'], 'amount': 0, 'payments': 0});
      total['amount'] = (total['amount'] as num) + (row['amount'] as num);
      total['payments'] = (total['payments'] as int) + 1;
    }
    return totals.values.toList();
  }

  String _month(DateTime time) => '${time.year}-${time.month.toString().padLeft(2, '0')}';

  Map<String, dynamic> _dashboard(int within) {
    final now = DateTime.now();
    final all = clinics.map(_clinic).toList();
    int count(String status) => all.where((clinic) => clinic['license']['effective']['status'] == status).length;
    final months = [for (var back = 11; back >= 0; back--) _month(DateTime(now.year, now.month - back))];
    Iterable<Map<String, dynamic>> inMonth(String month) =>
        payments.where((payment) => _month(DateTime.parse(payment['createdAt'] as String).toLocal()) == month);
    final ending = [
      for (final clinic in all)
        if (clinic['daysLeft'] != null && (clinic['daysLeft'] as int) <= within) {
          'clinicId': clinic['id'], 'name': clinic['name'], 'doctorName': clinic['doctor']['name'],
          'doctorPhone': clinic['doctor']['phone'], 'status': clinic['license']['effective']['status'],
          'endsAt': clinic['license']['effective']['endsAt'], 'daysLeft': clinic['daysLeft'],
        },
    ]..sort((a, b) => (a['daysLeft'] as int).compareTo(b['daysLeft'] as int));
    return {
      'generatedAt': now.toUtc().toIso8601String(), 'endingWithinDays': within, 'endingSoon': ending,
      'clinics': {
        'total': all.length, 'trial': count('TRIAL'), 'active': count('ACTIVE'), 'expired': count('EXPIRED'),
        'suspended': count('SUSPENDED'), 'revoked': count('REVOKED'),
        'newLast30Days': clinics.where((row) => DateTime.parse(row['createdAt'] as String)
            .isAfter(now.toUtc().subtract(const Duration(days: 30)))).length,
        'activeAccounts': all.where((clinic) => clinic['license']['effective']['enforcement'] == null)
            .fold<int>(0, (sum, clinic) => sum + (clinic['activeMembers'] as int)),
      },
      'revenue': {
        'thisMonth': _totals(inMonth(months[11])), 'lastMonth': _totals(inMonth(months[10])),
        'allTime': _totals(payments),
        'months': [for (final month in months) {'month': month, 'totals': _totals(inMonth(month))}],
        'byPlan': [
          for (final plan in plans)
            for (final total in _totals(payments.where((payment) => payment['planId'] == plan['id'])))
              {'planId': plan['id'], 'planName': plan['name'], ...total},
        ],
      },
    };
  }

  /// Activates on a plan as Subscriptions.activate does: the period starts where a running paid one ends.
  http.Response _activate(Map<String, dynamic> row, Map<String, dynamic> body, {required bool code}) {
    final plan = plans.where((plan) => plan['id'] == body['planId'] && plan['active'] == true).firstOrNull;
    if (plan == null) return _problem(400, 'VALIDATION_FAILED');
    final amount = body['amount'] == null ? plan['price'] as num : num.parse(body['amount'] as String);
    final currency = body['currency'] as String? ?? plan['currency'] as String;
    final now = DateTime.now().toUtc();
    if (code) {
      const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
      final seed = now.microsecondsSinceEpoch + codes++;
      final text = [for (var i = 0; i < 12; i++) letters[(seed ~/ (i + 1) + i * 7) % letters.length]].join();
      pending.add({'id': 'code${codes}', 'clinicId': row['id'], 'hint': text.substring(8), 'planName': plan['name'],
        'amount': amount, 'currency': currency, 'createdAt': now.toIso8601String(),
        'expiresAt': now.add(const Duration(days: 7)).toIso8601String()});
      audit('ACTIVATION_CODE_CREATED', 'clinic=${row['name']} plan=${plan['name']}');
      return _json({'code': '${text.substring(0, 4)}-${text.substring(4, 8)}-${text.substring(8)}',
        'expiresAt': now.add(const Duration(days: 7)).toIso8601String(), 'plan': plan, 'amount': amount,
        'currency': currency}, 201);
    }
    final stored = row['stored'] as Map;
    final until = stored['status'] == 'ACTIVE' && stored['validUntil'] != null
        ? DateTime.parse(stored['validUntil'] as String) : null;
    final start = until != null && until.isAfter(now) ? until : now;
    final end = start.add(Duration(days: plan['durationDays'] as int));
    _change(row, {'status': 'ACTIVE', 'validUntil': end.toIso8601String()}, reason: plan['name'] as String);
    payments.add({'id': 'pay${payments.length + 1}', 'clinicId': row['id'], 'planId': plan['id'],
      'planName': plan['name'], 'amount': amount, 'currency': currency, 'periodStart': start.toIso8601String(),
      'periodEnd': end.toIso8601String(), 'source': 'DIRECT', 'note': ?body['note'],
      'createdAt': now.toIso8601String()});
    audit('CLINIC_ACTIVATED', 'clinic=${row['name']} plan=${plan['name']}');
    return _json(_details(row));
  }

  Future<http.Response> answer(http.Request request) async {
    // Long enough to see the waiting states.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final parts = request.url.pathSegments.skip(2).toList();
    final body = request.body.isEmpty ? <String, dynamic>{} : jsonDecode(request.body) as Map<String, dynamic>;
    final route = '${request.method} ${parts.join('/')}';
    switch (route) {
      case 'POST auth/login':
        final typedName = '${body['username']}'.trim().toLowerCase();
        final known = admins.where((row) => row['username'] == typedName).firstOrNull;
        // Any other name signs in as the first administrator; a disabled one, or a wrong temporary password, is refused.
        if (known != null && (known['status'] != 'ACTIVE' || (known['mustChange'] == true && body['password'] != known['temporary']))) {
          return _problem(401, 'INVALID_CREDENTIALS');
        }
        pendingId = known == null ? admins.first['id'] as String : known['id'] as String;
        if (known != null && known['mustChange'] == true) {
          return _json({'state': 'PASSWORD_CHANGE_REQUIRED', 'token': 'demo-change'});
        }
        return _json({'state': known != null && known['enrolled'] != true ? 'ENROLMENT_REQUIRED' : 'MFA_REQUIRED',
          'token': 'demo-step'});
      case 'POST auth/password/initial':
        final changing = _adminById(pendingId);
        if (changing == null || changing['mustChange'] != true) return _problem(409, 'PASSWORD_CHANGE_NOT_PENDING');
        if (body['currentPassword'] != changing['temporary']) return _problem(400, 'INVALID_CURRENT_PASSWORD');
        final next = body['newPassword'] as String? ?? '';
        if (next.length < 12) return _problem(400, 'WEAK_PASSWORD');
        if (next == changing['temporary']) return _problem(400, 'VALIDATION_FAILED');
        changing..['mustChange'] = false..remove('temporary');
        audit('ADMIN_PASSWORD_CHANGED', 'first sign-in');
        return _json({'state': changing['enrolled'] == true ? 'MFA_REQUIRED' : 'ENROLMENT_REQUIRED', 'token': 'demo-step'});
      case 'POST auth/enrol/start':
        return _json({'secret': 'JBSWY3DPEHPK3PXP', 'uri': 'otpauth://totp/demo?secret=JBSWY3DPEHPK3PXP'});
      case 'POST auth/enrol/confirm':
        if (body['code'] != '123456') return _problem(401, 'INVALID_CODE');
        _adminById(pendingId)?['enrolled'] = true;
        audit('ADMIN_MFA_ENROLLED', null);
        return _json(['K3M9P-X2QAT', 'B7WNE-4HDRV', 'T5GYC-9LQ2M', 'R8ZPA-6JKXD', 'N2VHT-3BCWE', 'Q4DMS-7FYGU',
          'H6XKL-5RNPB', 'W9CJE-2TAVM']);
      case 'POST auth/mfa':
        if (body['code'] != '123456') return _problem(401, 'INVALID_CODE');
        meId = pendingId ?? meId;
        provenAt = DateTime.now();
        return _json({'token': 'demo', 'expiresInSeconds': 900});
      case 'POST auth/step-up':
        if (body['code'] != '123456') return _problem(401, 'INVALID_CODE');
        steppedUp = true;
        provenAt = DateTime.now();
        return http.Response('', 204);
      case 'GET me':
        return _json({'id': meId, 'username': _adminById(meId)?['username']});
      case 'POST auth/device/challenge':
        final text = base64Url.encode([for (var i = 0; i < 32; i++) _random.nextInt(256)]).replaceAll('=', '');
        challenges[text] = {'deviceId': '${body['deviceId']}'.toLowerCase(),
          'expires': DateTime.now().add(const Duration(seconds: 60))};
        return _json({'challenge': text, 'expiresInSeconds': 60});
      case 'POST auth/device/login':
        final signedIn = _proof('login', body);
        if (signedIn == null) return _problem(401, 'DEVICE_PROOF_REFUSED');
        signedIn['lastUsedAt'] = DateTime.now().toUtc().toIso8601String();
        meId = signedIn['adminId'] as String;
        provenAt = DateTime.now();
        audit('ADMIN_DEVICE_LOGIN', 'device=${signedIn['label']}');
        return _json({'token': 'demo', 'expiresInSeconds': 900});
      case 'POST auth/device/step-up':
        final proven = _proof('step-up', body, onlyAdmin: meId);
        if (proven == null) return _problem(401, 'DEVICE_PROOF_REFUSED');
        proven['lastUsedAt'] = DateTime.now().toUtc().toIso8601String();
        steppedUp = true;
        provenAt = DateTime.now();
        audit('ADMIN_DEVICE_STEP_UP', 'device=${proven['label']}');
        return http.Response('', 204);
      case 'POST auth/password':
        if (!steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
        if ((body['newPassword'] as String).length < 12) return _problem(400, 'WEAK_PASSWORD');
        _revokeAllPhones(meId);
        audit('ADMIN_PASSWORD_CHANGED', null);
        return http.Response('', 204);
      case 'POST auth/recovery-codes':
        if (!steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
        _revokeAllPhones(meId);
        audit('ADMIN_RECOVERY_CODES_RENEWED', null);
        return _json(['K3M9P-X2QAT', 'B7WNE-4HDRV', 'T5GYC-9LQ2M', 'R8ZPA-6JKXD', 'N2VHT-3BCWE', 'Q4DMS-7FYGU',
          'H6XKL-5RNPB', 'W9CJE-2TAVM']);
      case 'POST auth/logout':
        return http.Response('', 204);
      case 'GET dashboard':
        return _json(_dashboard(int.parse(request.url.queryParameters['endingWithinDays'] ?? '14')));
      case 'GET payments':
        return _json([
          for (final payment in payments.reversed)
            {'payment': payment, 'clinicName': clinics.firstWhere((row) => row['id'] == payment['clinicId'])['name']},
        ]);
      case 'GET audit':
        return _json(audits);
      case 'POST clinics':
        if (clinics.any((row) => row['phone'] == body['phone'])) return _problem(409, 'DATA_CONFLICT');
        final made = DateTime.now().toUtc().toIso8601String();
        clinics.add({
          'id': 'c${clinics.length + 1}', 'name': body['clinicName'], 'doctor': body['doctorName'],
          'phone': body['phone'], 'members': 1, 'self': false, 'createdAt': made,
          'stored': {...body['license'] as Map<String, dynamic>, 'updatedAt': made},
          'events': [{'to': 'TRIAL', 'changedBy': 'owner', 'occurredAt': made}],
        });
        audit('CLINIC_CREATED', 'clinic=${body['clinicName']}');
        return _json(_details(clinics.last), 201);
      case 'GET clinics':
        return _json(clinics.map(_clinic).toList());
      case 'GET plans':
        return _json(plans);
      case 'POST plans':
        plans.add({'id': 'p${plans.length + 1}', ...body, 'price': num.parse(body['price'] as String)});
        audit('PLAN_CREATED', 'plan=${body['name']}');
        return _json(plans.last, 201);
      case 'GET releases':
        return _json({'app': 'DOCTOR', 'totalClinics': clinics.length,
          'unknownClinics': clinics.length - _adoption.values.fold<int>(0, (sum, count) => sum + count),
          'releases': [for (final release in releases) _releaseView(release)]});
      case 'POST releases':
        if (releases.any((release) => release['build'] == body['build'])) return _problem(409, 'RELEASE_EXISTS');
        releases.insert(0, _release(body['build'] as int, body['versionName'] as String, 'STAGED', 'OPTIONAL', 100,
            body['notesAr'] as String? ?? '')..['apkUrl'] = body['apkUrl']..['sha256'] = body['sha256']..['sizeBytes'] = body['sizeBytes']);
        releases.sort((a, b) => (b['build'] as int).compareTo(a['build'] as int));
        audit('RELEASE_REGISTERED', 'build=${body['build']}');
        return _json(_releaseView(releases.firstWhere((release) => release['build'] == body['build'])), 201);
      case 'GET policy/DOCTOR':
        return _json(_policyView());
      case 'PUT policy/DOCTOR':
        return _setPolicy(request, body);
      case 'GET settings':
        return _json(settings);
      case 'PUT settings':
        settings = body;
        audit('SETTINGS_CHANGED', 'trialDays=${body['trialDays']}');
        return _json(settings);
      case 'GET legal':
        return _json(legal);
      case 'PUT legal/terms' || 'PUT legal/privacy':
        final text = (body['body'] as String? ?? '').trim();
        if (text.isEmpty || text.length > 60000) return _problem(400, 'VALIDATION_FAILED');
        final current = legal[parts[1]];
        if (current != null && current['body'] == text) return _problem(409, 'DATA_CONFLICT');
        legal[parts[1]] = {'version': (current?['version'] as int? ?? 0) + 1,
          'publishedAt': DateTime.now().toUtc().toIso8601String(), 'body': text};
        audit('LEGAL_PUBLISHED', '${parts[1]} version=${legal[parts[1]]!['version']}');
        return _json(legal[parts[1]]);
    }
    final adminsRoute = parts.isNotEmpty && parts[0] == 'admins' && (parts.length == 1 ||
        parts.length == 3 && request.method == 'POST' && (parts[2] == 'disable' || parts[2] == 'enable'));
    if (adminsRoute) return _adminRoute(request, parts, body);
    if (parts.isNotEmpty && parts[0] == 'devices' && parts.length == (request.method == 'DELETE' ? 2 : 1)) {
      return _deviceRoute(request, parts, body);
    }
    if (parts.length == 4 && parts[0] == 'releases' && request.method == 'POST') return _releaseRoute(request, parts, body);
    if (parts.length == 4 && parts[0] == 'releases' && parts[3] == 'requirement' && request.method == 'PUT') {
      final row = releases.where((release) => '${release['build']}' == parts[2]).firstOrNull;
      return row == null ? _problem(404, 'NOT_FOUND') : _requirement(request, row, body);
    }
    if (parts.length == 2 && parts[0] == 'plans' && request.method == 'PUT') {
      final plan = plans.firstWhere((plan) => plan['id'] == parts[1]);
      plan..addAll(body)..['price'] = num.parse(body['price'] as String);
      audit('PLAN_UPDATED', 'plan=${plan['name']}');
      return _json(plan);
    }
    if (parts.length == 3 && parts[0] == 'payments' && parts[2] == 'void') {
      final payment = payments.where((payment) => payment['id'] == parts[1]).firstOrNull;
      if (payment == null) return _problem(404, 'NOT_FOUND');
      if (payment['voidedAt'] != null) return _problem(409, 'ALREADY_VOIDED');
      payment['voidedAt'] = DateTime.now().toUtc().toIso8601String();
      if (body['reason'] != null) payment['voidReason'] = body['reason'];
      audit('PAYMENT_VOIDED', '${payment['amount']} ${payment['currency']}');
      return _json(payment);
    }
    if (parts.length == 4 && parts[0] == 'clinics' && parts[2] == 'activation-codes' && request.method == 'DELETE') {
      final before = pending.length;
      pending.removeWhere((code) => code['id'] == parts[3] && code['clinicId'] == parts[1]);
      if (pending.length == before) return _problem(404, 'NOT_FOUND');
      audit('ACTIVATION_CODE_CANCELLED', null);
      return http.Response('', 204);
    }
    if (parts.length >= 2 && parts[0] == 'clinics') {
      final row = clinics.where((row) => row['id'] == parts[1]).firstOrNull;
      if (row == null) return _problem(404, 'NOT_FOUND');
      switch ((request.method, parts.length == 3 ? parts[2] : '')) {
        case ('GET', ''):
          return _json(_details(row));
        case ('POST', 'activation'):
          return _activate(row, body, code: false);
        case ('POST', 'activation-codes'):
          return _activate(row, body, code: true);
        case ('POST', 'extension'):
          final stored = Map<String, dynamic>.from(row['stored'] as Map);
          final key = stored['status'] == 'TRIAL' ? 'trialEndsAt' : 'validUntil';
          if ((stored['status'] != 'TRIAL' && stored['status'] != 'ACTIVE') || stored[key] == null) {
            return _problem(400, 'VALIDATION_FAILED');
          }
          final end = DateTime.parse(stored[key] as String);
          final now = DateTime.now().toUtc();
          stored[key] = (end.isAfter(now) ? end : now).add(Duration(days: body['days'] as int)).toIso8601String();
          _change(row, stored..remove('updatedAt'), reason: 'extended ${body['days']} days');
          audit('LICENSE_CHANGED', 'clinic=${row['name']} extended ${body['days']} days');
          return _json(_details(row));
        case ('PUT', 'doctor-pin'):
          if (!steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
          steppedUp = false;
          audit('DOCTOR_PIN_RESET', 'clinic=${row['name']}');
          return http.Response('', 204);
        case ('PUT', 'license'):
          if (body['status'] == 'REVOKED' && !steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
          steppedUp = false;
          final reason = body.remove('reason') as String?;
          _change(row, body, reason: reason);
          audit('LICENSE_CHANGED', 'clinic=${row['name']} to=${body['status']}');
          return _json(_details(row));
      }
    }
    return _problem(404, 'NOT_FOUND');
  }
}
