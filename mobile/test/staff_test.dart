import 'dart:convert';

import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/l10n/strings.dart';
import 'package:clinics_mobile/more.dart';
import 'package:clinics_mobile/staff.dart';
import 'package:clinics_mobile/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

final day = DateTime(2026, 11, 6, 9, 30);

Future<void> pumpPage(WidgetTester tester, Widget page,
    {Size size = const Size(390, 844), Brightness brightness = Brightness.light}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(MaterialApp(
    key: ValueKey((size, brightness)),
    locale: const Locale('ar'),
    supportedLocales: Strings.supportedLocales,
    localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
    theme: clinicsTheme(brightness),
    home: page,
  ));
  await tester.pumpAndSettle();
}

Finder tile(String label) => find.widgetWithText(AnimatedContainer, label);
Finder field(String label) => find.widgetWithText(TextField, label);

Future<void> openAddSheet(WidgetTester tester) async {
  await tester.tap(find.text('إضافة موظف'));
  await tester.pumpAndSettle();
  expect(find.text('موظف جديد'), findsOneWidget);
}

/// Scrolls the open sheet until [label] is built and on screen.
Future<void> reveal(WidgetTester tester, String label) async {
  await tester.scrollUntilVisible(find.text(label), 200,
      scrollable: find.descendant(of: find.byType(MemberSheet), matching: find.byType(Scrollable)).first);
  await tester.ensureVisible(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.enterText(field(label), text);
  await tester.pump();
}

/// The demo, except that the server refuses to enable or disable anyone.
class RefusingStore extends DemoClinicStore {
  RefusingStore(super.day);

  @override
  StaffMember changeStaff(String id, {String? name, String? jobTitle, Set<String>? permissions, bool? active}) {
    if (active != null) throw const ApiFailure('HTTP_403', 'تعذّر تأكيد صلاحية الطلب. حاول مجددًا.');
    return super.changeStaff(id, name: name, jobTitle: jobTitle, permissions: permissions, active: active);
  }
}

/// A secretary's account: everything but staff management.
class SecretaryStore extends DemoClinicStore {
  SecretaryStore(super.day);

  @override
  bool can(String permission) => permission != 'STAFF_MANAGE';
}

http.Response json(Object? value, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(value)), status, headers: {'content-type': 'application/json'});

Map<String, Object?> member([Map<String, Object?> extra = const {}]) => {
  'id': 'member-id', 'name': 'موظفة تجريبية', 'phone': '+963944000222', 'email': null, 'role': 'SECRETARY',
  'jobTitle': 'سكرتيرة', 'status': 'ACTIVE', 'permissions': ['PATIENTS_READ'], 'isClinicDoctor': false, ...extra,
};

void main() {
  testWidgets('the team and its counts are listed; a count filters the list', (tester) async {
    await pumpPage(tester, StaffPage(store: DemoClinicStore(day)));
    expect(find.text('د. سامر الخطيب'), findsOneWidget);
    expect(find.text('رنا يوسف'), findsOneWidget);
    expect(find.text('ليلى حسن'), findsOneWidget);
    expect(find.descendant(of: tile('الفريق'), matching: find.text('3')), findsOneWidget);
    expect(find.descendant(of: tile('نشط'), matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: tile('يرى المال'), matching: find.text('1')), findsOneWidget);

    await tester.tap(tile('نشط'));
    await tester.pumpAndSettle();
    expect(find.text('النشطون'), findsOneWidget);
    expect(find.text('ليلى حسن'), findsNothing, reason: 'Disabled members leave the active list');

    await tester.tap(tile('يرى المال'));
    await tester.pumpAndSettle();
    expect(find.text('د. سامر الخطيب'), findsOneWidget);
    expect(find.text('رنا يوسف'), findsNothing);
  });

  testWidgets('the add sheet blocks a bad phone and an obvious PIN, then adds a member', (tester) async {
    final store = DemoClinicStore(day);
    await pumpPage(tester, StaffPage(store: store));
    await openAddSheet(tester);
    await type(tester, 'الاسم', 'سارة علي');
    await type(tester, 'رقم الهاتف', '0123');
    expect(find.text('رقم موبايل سوري، مثل 0944000000'), findsOneWidget);
    await type(tester, 'رقم الهاتف', '0944 000 222');
    await type(tester, 'رمز الدخول', '12345678');
    expect(find.text('رمز سهل التخمين، اختر أرقاماً غير متكررة أو متتابعة'), findsOneWidget);
    await tester.tap(find.text('إضافة الموظف'));
    await tester.pumpAndSettle();
    expect(find.text('موظف جديد'), findsOneWidget, reason: 'An obvious PIN cannot be sent');
    expect(store.staff(), hasLength(3));

    await type(tester, 'رمز الدخول', '40719358');
    await tester.tap(find.text('إضافة الموظف'));
    await tester.pumpAndSettle();
    expect(find.text('موظف جديد'), findsNothing);
    expect(find.text('سارة علي'), findsOneWidget);
    final added = store.staff().last;
    expect((added.phone, added.jobTitle, added.active), ('+963944000222', 'سكرتيرة', true));
  });

  testWidgets('a refusal from the server shows in the sheet, which keeps what was typed', (tester) async {
    await pumpPage(tester, StaffPage(store: DemoClinicStore(day)));
    await openAddSheet(tester);
    await type(tester, 'الاسم', 'سارة علي');
    await type(tester, 'رقم الهاتف', '0944000101');
    await type(tester, 'رمز الدخول', '40719358');
    await tester.tap(find.text('إضافة الموظف'));
    await tester.pumpAndSettle();
    expect(find.text('هذا الرقم مسجّل لحساب آخر.'), findsOneWidget);
    expect(find.text('موظف جديد'), findsOneWidget);
    expect(tester.widget<TextField>(field('الاسم')).controller!.text, 'سارة علي');
  });

  testWidgets('a refused deactivation puts the switch back and says why', (tester) async {
    await pumpPage(tester, StaffPage(store: RefusingStore(day)));
    final rana = find.byType(Switch).first;
    expect(tester.widget<Switch>(rana).value, isTrue);
    await tester.tap(rana);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
    expect(find.text('تعذّر تأكيد صلاحية الطلب. حاول مجددًا.'), findsOneWidget);
  });

  testWidgets('a deactivation the server accepts stays', (tester) async {
    final store = DemoClinicStore(day);
    await pumpPage(tester, StaffPage(store: store));
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(store.staff()[1].active, isFalse);
    expect(find.descendant(of: tile('نشط'), matching: find.text('1')), findsOneWidget);
  });

  testWidgets('the staff row shows only to an account that manages staff', (tester) async {
    await pumpPage(tester, MorePage(store: SecretaryStore(day)));
    expect(find.text('الموظفون'), findsNothing);
    await pumpPage(tester, MorePage(store: DemoClinicStore(day)), size: const Size(391, 844));
    expect(find.text('الموظفون'), findsOneWidget);
  });

  testWidgets('the list and the sheet fit phone, tablet and desktop widths in both themes', (tester) async {
    for (final brightness in Brightness.values) {
      for (final size in const [Size(360, 640), Size(768, 1024), Size(1280, 720)]) {
        await pumpPage(tester, StaffPage(store: DemoClinicStore(day)), size: size, brightness: brightness);
        expect(tester.takeException(), isNull);
        await openAddSheet(tester);
        await reveal(tester, 'عرض التفاصيل وتعديلها');
        await tester.tap(find.text('عرض التفاصيل وتعديلها'));
        await tester.pumpAndSettle();
        await reveal(tester, 'تسجيل الدفعات وإلغاؤها');
        expect(tester.takeException(), isNull, reason: '$size $brightness');
        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('رنا يوسف'));
        await tester.pumpAndSettle();
        expect(find.text('صلاحيات رنا يوسف'), findsOneWidget, reason: '$size $brightness');
        await reveal(tester, 'تغيير رمز الدخول');
        await tester.tap(find.text('تغيير رمز الدخول'));
        await tester.pumpAndSettle();
        await reveal(tester, 'حفظ الرمز الجديد');
        expect(tester.takeException(), isNull, reason: '$size $brightness edit');
      }
    }
  });

  group('staff requests follow openapi.yaml', () {
    late List<http.Request> requests;
    late ApiClinicStore store;

    setUp(() {
      requests = [];
      final api = ClinicApi(origin: Uri.parse('https://clinic.example.test/'), client: MockClient((request) async {
        if (request.url.path == '/api/auth/csrf') return json({'token': 't', 'headerName': 'X-CSRF-TOKEN'});
        requests.add(request);
        if (request.url.path.endsWith('/password')) return http.Response('', 204);
        return json(member(), request.method == 'POST' ? 201 : 200);
      }));
      addTearDown(api.close);
      store = ApiClinicStore(api, {'name': 'عيادة', 'timezone': 'Asia/Damascus',
          'permissions': ['PATIENTS_READ', 'STAFF_MANAGE']});
    });

    test('permissions come from the sign-in answer', () {
      expect(store.can('STAFF_MANAGE'), isTrue);
      expect(store.can('FINANCE_READ'), isFalse);
    });

    test('adding sends a template, or the chosen keys in catalogue order', () async {
      final added = await store.addStaff(name: ' سارة ', phone: '+963944000222', pin: '40719358', template: 'NURSE');
      expect(requests.last.method, 'POST');
      expect(requests.last.url.path, '/api/staff');
      expect(jsonDecode(requests.last.body),
          {'name': 'سارة', 'phone': '+963944000222', 'pin': '40719358', 'template': 'NURSE'});
      expect((added.id, added.jobTitle, added.active), ('member-id', 'سكرتيرة', true));

      await store.addStaff(name: 'سارة', phone: '+963944000222', pin: '40719358',
          permissions: {'FINANCE_READ', 'PATIENTS_READ'});
      expect(jsonDecode(requests.last.body), {'name': 'سارة', 'phone': '+963944000222', 'pin': '40719358',
          'permissions': ['PATIENTS_READ', 'FINANCE_READ']});
    });

    test('a change sends only what changed', () async {
      await store.changeStaff('member-id', permissions: {'VISITS_READ', 'PATIENTS_READ'}, jobTitle: '');
      expect(requests.last.method, 'PATCH');
      expect(requests.last.url.path, '/api/staff/member-id');
      expect(jsonDecode(requests.last.body), {'jobTitle': '', 'permissions': ['PATIENTS_READ', 'VISITS_READ']});
      await store.changeStaff('member-id', active: false);
      expect(jsonDecode(requests.last.body), {'status': 'DISABLED'});
    });

    test('a new PIN goes in the pin field', () async {
      await store.setStaffPin('member-id', '40719358');
      expect(requests.last.method, 'POST');
      expect(requests.last.url.path, '/api/staff/member-id/password');
      expect(jsonDecode(requests.last.body), {'pin': '40719358'});
    });

    test('the list reads disabled members and the doctor', () async {
      final api = ClinicApi(origin: Uri.parse('https://clinic.example.test/'), client: MockClient((_) async => json([
        member({'id': 'doctor', 'isClinicDoctor': true, 'role': 'DOCTOR', 'phone': null, 'email': 'd@example.test'}),
        member({'status': 'DISABLED', 'permissions': ['FINANCE_READ']}),
      ])));
      addTearDown(api.close);
      final team = await ApiClinicStore(api, {'name': 'عيادة', 'timezone': 'Asia/Damascus'}).staff();
      expect((team[0].isClinicDoctor, team[0].phone, team[0].email), (true, null, 'd@example.test'));
      expect((team[1].active, team[1].hasFinance), (false, true));
    });
  });

  test('phones and PINs are checked as the server checks them', () {
    expect(normalizePhone('٠٩٤٤ ٠٠٠ ٢٢٢'), '+963944000222');
    expect(normalizePhone('00963944000222'), '+963944000222');
    expect(normalizePhone('0114000222'), isNull);
    expect(pinProblem('11111111', null), isNotNull);
    expect(pinProblem('87654321', null), isNotNull);
    expect(pinProblem('44000222', '+963944000222'), isNotNull);
    expect(pinProblem('40719358', '+963944000222'), isNull);
  });
}
