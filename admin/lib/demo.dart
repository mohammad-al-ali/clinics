import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// True only in a build made with --dart-define=ADMIN_DEMO=true: the app then talks to [demoClient] instead of a
/// server, so its screens can be reviewed without one. A normal build contains no way to switch it on.
const demoMode = bool.fromEnvironment('ADMIN_DEMO');

final demoOrigin = Uri.parse('https://demo.invalid/');

/// A stand-in for `/admin/api` with invented clinics, kept in memory. Any password is accepted and the code
/// is 123456. It follows the server's rules closely enough to try every screen; it is not the server.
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
  }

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
  var steppedUp = false;
  var codes = 0;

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
        return _json({'state': 'MFA_REQUIRED', 'token': 'demo-step'});
      case 'POST auth/mfa':
        return body['code'] == '123456' ? _json({'token': 'demo', 'expiresInSeconds': 900}) : _problem(401, 'INVALID_CODE');
      case 'POST auth/step-up':
        if (body['code'] != '123456') return _problem(401, 'INVALID_CODE');
        steppedUp = true;
        return http.Response('', 204);
      case 'POST auth/password':
        if (!steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
        if ((body['newPassword'] as String).length < 12) return _problem(400, 'WEAK_PASSWORD');
        audit('ADMIN_PASSWORD_CHANGED', null);
        return http.Response('', 204);
      case 'POST auth/recovery-codes':
        if (!steppedUp) return _problem(401, 'STEP_UP_REQUIRED');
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
      case 'GET clinics':
        return _json(clinics.map(_clinic).toList());
      case 'GET plans':
        return _json(plans);
      case 'POST plans':
        plans.add({'id': 'p${plans.length + 1}', ...body, 'price': num.parse(body['price'] as String)});
        audit('PLAN_CREATED', 'plan=${body['name']}');
        return _json(plans.last, 201);
      case 'GET settings':
        return _json(settings);
      case 'PUT settings':
        settings = body;
        audit('SETTINGS_CHANGED', 'trialDays=${body['trialDays']}');
        return _json(settings);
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
