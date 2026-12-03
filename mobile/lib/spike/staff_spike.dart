// Prototype of staff management (D55, D60 to D62; increment 1.2), not part of the app yet.
//
// The clinic's doctor sees the team and adds a member with a name, a phone number (the sign-in
// name) and a permanent eight-digit PIN. What the member may do is chosen from ready templates; the
// detailed switches stay hidden until asked. The look follows D62: cards that float on a faintly
// tinted background, large corners, simple filled icons, count tiles that filter the list, and
// feedback on press. Demo data only. The templates will come from the server
// (`GET /api/staff/templates`); they are written out here so the screen runs alone:
//   flutter run -d chrome -t lib/spike/staff_spike.dart
import 'dart:math' show Random;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'kit_spike.dart' show Palette, brands;

void main() => runApp(const StaffSpike());

// A few clear colours for icons. They mark kinds of things and do not follow the brand colour.
const _sky = Color(0xff4c9ff0), _coral = Color(0xfff26d6d), _amber = Color(0xfff2ae2e), _teal = Color(0xff27bfae),
    _violet = Color(0xff8e7cf0), _slate = Color(0xff8a93a6);

/// What the doctor can grant, in the groups a person thinks in. The keys are the server's.
typedef Group = ({String title, String hint, IconData icon, Color tint, bool sensitive, List<({String key, String label})> keys});

const groups = <Group>[
  (title: 'المرضى والمواعيد', hint: 'البحث وإضافة المرضى وحجز المواعيد وتغيير حالتها', icon: Icons.event_note_rounded, tint: _sky, sensitive: false,
    keys: [(key: 'PATIENTS_READ', label: 'رؤية المرضى'), (key: 'PATIENTS_WRITE', label: 'إضافة المرضى وتعديلهم'),
      (key: 'APPOINTMENTS_READ', label: 'رؤية المواعيد'), (key: 'APPOINTMENTS_WRITE', label: 'الحجز والتعديل')]),
  (title: 'السجل الطبي والزيارات', hint: 'ما يخص صحة المريض وعلاجه', icon: Icons.medical_services_rounded, tint: _coral, sensitive: false,
    keys: [(key: 'MEDICAL_READ', label: 'قراءة السجل الطبي والتنبيهات'), (key: 'MEDICAL_WRITE', label: 'تعديل السجل الطبي'),
      (key: 'VISITS_READ', label: 'قراءة الزيارات'), (key: 'VISITS_WRITE', label: 'تسجيل زيارة')]),
  (title: 'الملفات', hint: 'الصور والأشعة والمستندات', icon: Icons.folder_rounded, tint: _violet, sensitive: false,
    keys: [(key: 'FILES_READ', label: 'فتح الملفات'), (key: 'FILES_WRITE', label: 'رفع الملفات')]),
  (title: 'المال', hint: 'الأرصدة والدفعات والمصروفات. بدونه لا يصل أي رقم مالي', icon: Icons.account_balance_wallet_rounded, tint: _amber, sensitive: true,
    keys: [(key: 'FINANCE_READ', label: 'رؤية الأرصدة والدفعات'), (key: 'FINANCE_WRITE', label: 'تسجيل الدفعات وإلغاؤها')]),
  (title: 'الإحصاءات والمساعد', hint: 'أعداد العيادة والمساعد الذكي', icon: Icons.insights_rounded, tint: _teal, sensitive: false,
    keys: [(key: 'STATISTICS_READ', label: 'الإحصاءات'), (key: 'ASSISTANT_USE', label: 'المساعد الذكي')]),
];

/// A ready choice of permissions. `CUSTOM` has no keys of its own: it keeps what the doctor ticks.
typedef Template = ({String id, String label, String hint, IconData icon, Color tint, Set<String> keys});

const templates = <Template>[
  (id: 'SECRETARY', label: 'سكرتيرة', hint: 'تدير المرضى والمواعيد، وتقرأ السجل. بلا مال', icon: Icons.event_available_rounded, tint: _sky,
    keys: {'PATIENTS_READ', 'PATIENTS_WRITE', 'APPOINTMENTS_READ', 'APPOINTMENTS_WRITE', 'MEDICAL_READ', 'VISITS_READ',
      'FILES_READ', 'STATISTICS_READ', 'ASSISTANT_USE'}),
  (id: 'NURSE', label: 'ممرضة', hint: 'تسجل الزيارات والسجل الطبي والملفات. بلا مال', icon: Icons.favorite_rounded, tint: _coral,
    keys: {'PATIENTS_READ', 'APPOINTMENTS_READ', 'MEDICAL_READ', 'MEDICAL_WRITE', 'VISITS_READ', 'VISITS_WRITE',
      'FILES_READ', 'FILES_WRITE', 'ASSISTANT_USE'}),
  (id: 'ACCOUNTANT', label: 'محاسب', hint: 'يدير المال والإحصاءات. لا يرى السجل الطبي', icon: Icons.account_balance_wallet_rounded, tint: _amber,
    keys: {'PATIENTS_READ', 'APPOINTMENTS_READ', 'FINANCE_READ', 'FINANCE_WRITE', 'STATISTICS_READ'}),
  (id: 'CUSTOM', label: 'مخصّص', hint: 'تختار الصلاحيات واحدة واحدة', icon: Icons.tune_rounded, tint: _violet, keys: {}),
];

/// The template whose keys are exactly [keys], else the custom one.
Template templateOf(Set<String> keys) => templates.firstWhere(
    (t) => t.id != 'CUSTOM' && t.keys.length == keys.length && t.keys.containsAll(keys), orElse: () => templates.last);

/// A Syrian mobile number as `+9639XXXXXXXX`, or null. Mirrors the server's rule (D60).
String? normalizePhone(String input) {
  var s = input.trim();
  const arabic = '٠١٢٣٤٥٦٧٨٩', persian = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
  }
  s = s.replaceAll(RegExp(r'[\s\-().]'), '');
  if (s.startsWith('00963')) {
    s = s.substring(5);
  } else if (s.startsWith('+963')) {
    s = s.substring(4);
  } else if (s.startsWith('963') && s.length == 12) {
    s = s.substring(3);
  } else if (s.startsWith('0')) {
    s = s.substring(1);
  }
  return RegExp(r'^9\d{8}$').hasMatch(s) ? '+963$s' : null;
}

/// Why a PIN is refused, or null when it is acceptable. Same rules as the server.
String? pinProblem(String pin, String? phone) {
  if (pin.isEmpty) return null;
  if (!RegExp(r'^\d{8}$').hasMatch(pin)) return 'ثمانية أرقام بالضبط';
  final digits = pin.codeUnits.map((c) => c - 48).toList();
  final steps = {for (var i = 1; i < 8; i++) digits[i] - digits[i - 1]};
  if (steps.length == 1 && (steps.first == 0 || steps.first == 1 || steps.first == -1)) {
    return 'رمز سهل التخمين، اختر أرقاماً غير متكررة أو متتابعة';
  }
  if (phone != null && phone.endsWith(pin)) return 'لا تستعمل رقم الهاتف نفسه';
  return null;
}

String _spaced(String phone) => '0${phone.substring(4, 7)} ${phone.substring(7, 10)} ${phone.substring(10)}';

/// A surface that floats: no outline in the light theme, a soft wide shadow tinted by the brand.
/// The border keeps one width so that selecting a card never moves its content.
BoxDecoration floating(Palette p, {double radius = 26, bool selected = false, Color? color}) => BoxDecoration(
  color: color ?? p.surface,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(width: 2, color: selected ? p.primary : p.dark ? p.line.withValues(alpha: 0.6) : Colors.transparent),
  boxShadow: p.dark
      ? const [BoxShadow(color: Color(0x59000000), blurRadius: 20, offset: Offset(0, 8))]
      : [
          BoxShadow(color: p.primary.withValues(alpha: 0.10), blurRadius: 30, offset: const Offset(0, 12)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 1)),
        ],
);

/// Feedback on press: the child sinks a little while the finger is down, with a light haptic tick.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool down = false;

  void _set(bool value) {
    if (widget.onTap != null && down != value) setState(() => down = value);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null ? null : () {
        HapticFeedback.selectionClick();
        widget.onTap!();
      },
      child: AnimatedScale(
        scale: down ? 0.96 : 1, duration: const Duration(milliseconds: 120), curve: Curves.easeOut,
        child: AnimatedOpacity(opacity: down ? 0.82 : 1, duration: const Duration(milliseconds: 120), child: widget.child),
      ),
    ),
  );
}

class Member {
  Member({required this.name, required this.phone, required this.keys, this.active = true, this.isDoctor = false});

  String name, phone;
  Set<String> keys;
  bool active;
  final bool isDoctor;

  String get title => isDoctor ? 'طبيب العيادة' : templateOf(keys).label;
  bool get hasFinance => keys.contains('FINANCE_READ') || keys.contains('FINANCE_WRITE');
}

class StaffSpike extends StatefulWidget {
  const StaffSpike({super.key});

  @override
  State<StaffSpike> createState() => _StaffSpikeState();
}

class _StaffSpikeState extends State<StaffSpike> {
  bool dark = false;
  int brand = 0;

  @override
  Widget build(BuildContext context) => ShadApp(
    title: 'الموظفون',
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    theme: Palette(brands[brand], dark: false).theme,
    darkTheme: Palette(brands[brand], dark: true).theme,
    home: StaffPage(
      palette: Palette(brands[brand], dark: dark),
      brand: brand, onBrand: (v) => setState(() => brand = v), onDark: (v) => setState(() => dark = v),
    ),
  );
}

class StaffPage extends StatefulWidget {
  const StaffPage({super.key, required this.palette, required this.brand, required this.onBrand, required this.onDark});

  final Palette palette;
  final int brand;
  final ValueChanged<int> onBrand;
  final ValueChanged<bool> onDark;

  @override
  State<StaffPage> createState() => _StaffPageState();
}

enum _Filter { all, active, money }

class _StaffPageState extends State<StaffPage> {
  Palette get p => widget.palette;
  _Filter filter = _Filter.all;

  final members = <Member>[
    Member(name: 'د. سامر الخطيب', phone: '+963944000100', isDoctor: true,
        keys: {for (final g in groups) for (final k in g.keys) k.key}),
    Member(name: 'رنا يوسف', phone: '+963944000101', keys: {...templates[0].keys}),
    Member(name: 'ليلى حسن', phone: '+963955000102', active: false, keys: {...templates[1].keys}),
  ];

  bool _shown(Member m) => switch (filter) {
    _Filter.all => true,
    _Filter.active => m.active,
    _Filter.money => m.hasFinance,
  };

  Future<void> _edit(Member? member) async {
    final result = await showModalBottomSheet<Member>(
      context: context, isScrollControlled: true, useSafeArea: true, backgroundColor: p.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      builder: (_) => MemberSheet(palette: p, member: member),
    );
    if (result == null) return;
    setState(() {
      if (member == null) {
        members.add(result);
        filter = _Filter.all;
      } else {
        member.keys = result.keys;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final shown = members.where(_shown).toList();
    return Scaffold(
      backgroundColor: p.bg,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [p.bg, Color.lerp(p.bg, p.soft, p.dark ? 0.25 : 0.6)!],
        )),
        child: SafeArea(child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Stack(children: [
            ListView(padding: const EdgeInsets.fromLTRB(18, 14, 18, 120), children: [
              Row(children: [
                Pressable(onTap: () {}, child: Container(
                  width: 44, height: 44, decoration: floating(p, radius: 22),
                  child: Icon(Icons.arrow_back_rounded, size: 22, color: p.ink),
                )),
                const SizedBox(width: 14),
                Expanded(child: Text('الموظفون', style: TextStyle(color: p.primary, fontSize: 32, fontWeight: FontWeight.w700, height: 1.2))),
              ]),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: _tile(_Filter.all, 'الفريق', members.length, Icons.groups_rounded, _sky)),
                const SizedBox(width: 10),
                Expanded(child: _tile(_Filter.active, 'نشط', members.where((m) => m.active).length, Icons.check_circle_rounded, _teal)),
                const SizedBox(width: 10),
                Expanded(child: _tile(_Filter.money, 'يرى المال', members.where((m) => m.hasFinance).length,
                    Icons.account_balance_wallet_rounded, _amber)),
              ]),
              const SizedBox(height: 22),
              Padding(padding: const EdgeInsetsDirectional.only(start: 8, bottom: 8), child: Text(
                switch (filter) { _Filter.all => 'كل الفريق', _Filter.active => 'النشطون', _Filter.money => 'من يصله المال' },
                style: TextStyle(color: p.ink2, fontSize: 16, fontWeight: FontWeight.w700),
              )),
              for (final member in shown) Padding(padding: const EdgeInsets.only(bottom: 14), child: _card(member)),
              if (shown.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text('لا أحد في هذه القائمة.', textAlign: TextAlign.center, style: TextStyle(color: p.ink3, fontSize: 16))),
              const SizedBox(height: 4),
              Container(
                decoration: floating(p, radius: 22), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(children: [
                  for (final (i, brand) in brands.indexed) Padding(
                    padding: const EdgeInsetsDirectional.only(end: 10),
                    child: Pressable(onTap: () => widget.onBrand(i), child: Container(
                      width: 28, height: 28,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: Palette(brand, dark: p.dark).primary,
                          border: Border.all(color: widget.brand == i ? p.ink : Colors.transparent, width: 2.5)),
                    )),
                  ),
                  const Spacer(),
                  Icon(Icons.dark_mode_rounded, size: 20, color: p.ink2),
                  const SizedBox(width: 8),
                  ShadSwitch(value: p.dark, onChanged: widget.onDark),
                ]),
              ),
            ]),
            PositionedDirectional(start: 28, end: 28, bottom: 18, child: Pressable(
              onTap: () => _edit(null),
              child: Container(
                height: 60,
                decoration: BoxDecoration(
                  color: p.dark ? p.primary : p.hero, borderRadius: BorderRadius.circular(999),
                  boxShadow: [BoxShadow(color: p.hero.withValues(alpha: p.dark ? 0.35 : 0.38), blurRadius: 26, offset: const Offset(0, 12))],
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.person_add_alt_1_rounded, size: 22, color: p.dark ? p.bg : Colors.white),
                  const SizedBox(width: 10),
                  Text('إضافة موظف', style: TextStyle(color: p.dark ? p.bg : Colors.white, fontSize: 19, fontWeight: FontWeight.w700)),
                ]),
              ),
            )),
          ]),
        ))),
      ),
    );
  }

  /// A count that is also a filter: pressing it narrows the list below to that group.
  Widget _tile(_Filter value, String label, int count, IconData icon, Color tint) => Pressable(
    onTap: () => setState(() => filter = value),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      decoration: floating(p, radius: 24, selected: filter == value),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 30, color: tint),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink2, fontSize: 15))),
          Text('$count', style: TextStyle(color: p.ink, fontSize: 20, fontWeight: FontWeight.w700, height: 1.1)),
        ]),
      ]),
    ),
  );

  Widget _card(Member m) {
    final (label, fg, bg) = m.isDoctor ? ('كل الصلاحيات', p.primary, p.soft)
        : m.active ? ('نشط', p.ok, p.okSoft) : ('معطّل', p.ink3, p.bg);
    final tint = m.isDoctor ? p.primary : templateOf(m.keys).tint;
    return Opacity(opacity: m.active ? 1 : 0.72, child: Pressable(
      onTap: m.isDoctor ? null : () => _edit(m),
      child: Container(
        decoration: floating(p), padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 50, height: 50, alignment: Alignment.center,
                decoration: BoxDecoration(color: tint.withValues(alpha: p.dark ? 0.22 : 0.14), shape: BoxShape.circle),
                child: Text(m.name.replaceFirst('د. ', '').characters.first,
                    style: TextStyle(color: tint, fontSize: 22, fontWeight: FontWeight.w700, height: 1.2))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.name, style: TextStyle(color: p.ink, fontSize: 20, fontWeight: FontWeight.w700, height: 1.3)),
              Row(children: [
                Text('${m.title}  ·  ', style: TextStyle(color: p.ink2, fontSize: 15)),
                Directionality(textDirection: TextDirection.ltr,
                    child: Text(_spaced(m.phone), style: TextStyle(color: p.ink2, fontSize: 15, letterSpacing: 0.4))),
              ]),
            ])),
            _pill(label, fg, bg),
          ]),
          if (!m.isDoctor) ...[
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(18)),
              padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 8, 6),
              child: Row(children: [
                Icon(m.hasFinance ? Icons.account_balance_wallet_rounded : Icons.lock_rounded, size: 20,
                    color: m.hasFinance ? _amber : _slate),
                const SizedBox(width: 8),
                Expanded(child: Text(m.hasFinance ? 'يصله المال' : 'لا يصله المال',
                    style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w700))),
                Text(m.active ? 'مفعّل' : 'معطّل', style: TextStyle(color: p.ink2, fontSize: 14)),
                const SizedBox(width: 8),
                ShadSwitch(value: m.active, onChanged: (v) => setState(() => m.active = v)),
              ]),
            ),
          ],
        ]),
      ),
    ));
  }

  Widget _pill(String label, Color fg, Color bg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
    child: Text(label, style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w700)),
  );
}

/// Add or edit a member: name, phone, PIN, then a template, with the details on request.
class MemberSheet extends StatefulWidget {
  const MemberSheet({super.key, required this.palette, this.member});

  final Palette palette;
  final Member? member;

  @override
  State<MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends State<MemberSheet> {
  Palette get p => widget.palette;
  final name = TextEditingController(), phone = TextEditingController(), pin = TextEditingController();
  late final Set<String> keys = {...(widget.member?.keys ?? templates[0].keys)};
  late String chosen = templateOf(keys).id;
  bool get editing => widget.member != null;
  bool show = false, details = false;

  String? get _phone => normalizePhone(phone.text);
  String? get _pinProblem => pinProblem(pin.text, _phone);
  bool get _valid => name.text.trim().isNotEmpty && _phone != null && pin.text.length == 8 && _pinProblem == null;

  void _pick(Template t) => setState(() {
    chosen = t.id;
    if (t.id == 'CUSTOM') {
      details = true;
    } else {
      keys..clear()..addAll(t.keys);
    }
  });

  void _toggle(String key, bool on) => setState(() {
    if (on) { keys.add(key); } else { keys.remove(key); }
    chosen = templateOf(keys).id;
  });

  void _generate() {
    final random = Random.secure();
    String next() => List.generate(8, (_) => random.nextInt(10)).join();
    var s = next();
    while (pinProblem(s, _phone) != null) {
      s = next();
    }
    setState(() { pin.text = s; show = true; });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(18, 14, 18, 16 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(5)))),
      const SizedBox(height: 12),
      Flexible(child: ListView(shrinkWrap: true, clipBehavior: Clip.none, children: [
        Text(editing ? 'صلاحيات ${widget.member!.name}' : 'موظف جديد',
            style: TextStyle(color: p.primary, fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (!editing) Container(
          decoration: floating(p), padding: const EdgeInsets.fromLTRB(16, 14, 16, 4), margin: const EdgeInsets.only(bottom: 18),
          child: Column(children: [
            _field('الاسم', ShadInput(controller: name, placeholder: const Text('مثال: رنا يوسف'), onChanged: (_) => setState(() {}))),
            _field('رقم الهاتف', ShadInput(controller: phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr,
                placeholder: const Text('0944000000'), onChanged: (_) => setState(() {})),
                hint: 'هو اسم الدخول. رقم سوري يبدأ بـ 09.',
                error: phone.text.isNotEmpty && _phone == null ? 'رقم موبايل سوري، مثل 0944000000' : null),
            _field('رمز الدخول', ShadInput(controller: pin, obscureText: !show, keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
                placeholder: const Text('8 أرقام'), onChanged: (_) => setState(() {}),
                trailing: GestureDetector(onTap: () => setState(() => show = !show),
                    child: Icon(show ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 20, color: p.ink3))),
                hint: 'رمز دائم من ثمانية أرقام. أخبره به مباشرة.',
                error: pin.text.length == 8 ? _pinProblem : null,
                action: Pressable(onTap: _generate, child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.casino_rounded, size: 16, color: p.primary),
                    const SizedBox(width: 6),
                    Text('اقترح رمزاً', style: TextStyle(color: p.primary, fontSize: 14, fontWeight: FontWeight.w700)),
                  ]),
                ))),
          ]),
        ),
        Padding(padding: const EdgeInsetsDirectional.only(start: 8, bottom: 10),
            child: Text('ماذا يستطيع أن يفعل؟', style: TextStyle(color: p.ink2, fontSize: 16, fontWeight: FontWeight.w700))),
        for (var i = 0; i < templates.length; i += 2) Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _tile(templates[i])),
            const SizedBox(width: 10),
            Expanded(child: _tile(templates[i + 1])),
          ])),
        ),
        Align(alignment: AlignmentDirectional.centerStart, child: Pressable(
          onTap: () => setState(() => details = !details),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(details ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 22, color: p.primary),
            const SizedBox(width: 4),
            Text(details ? 'إخفاء التفاصيل' : 'عرض التفاصيل وتعديلها',
                style: TextStyle(color: p.primary, fontSize: 15, fontWeight: FontWeight.w700)),
          ])),
        )),
        if (details) for (final g in groups) _group(g),
        const SizedBox(height: 8),
      ])),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _action('إلغاء', filled: false, onTap: () => Navigator.pop(context))),
        const SizedBox(width: 10),
        Expanded(flex: 2, child: _action(editing ? 'حفظ الصلاحيات' : 'إضافة الموظف', filled: true,
            onTap: editing || _valid
                ? () => Navigator.pop(context, Member(name: name.text.trim(), phone: _phone ?? '', keys: {...keys}))
                : null)),
      ]),
    ]),
  );

  /// A pill button. A filled one without [onTap] is shown faded and does nothing.
  Widget _action(String label, {required bool filled, VoidCallback? onTap}) {
    final fill = p.dark ? p.primary : p.hero;
    return Opacity(opacity: onTap == null ? 0.4 : 1, child: Pressable(onTap: onTap, child: Container(
      height: 54, alignment: Alignment.center,
      decoration: filled
          ? BoxDecoration(color: fill, borderRadius: BorderRadius.circular(999))
          : floating(p, radius: 27),
      child: Text(label, style: TextStyle(
          color: filled ? (p.dark ? p.bg : Colors.white) : p.ink, fontSize: 17, fontWeight: FontWeight.w700)),
    )));
  }

  Widget _tile(Template t) {
    final on = chosen == t.id;
    return Pressable(onTap: () => _pick(t), child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: floating(p, radius: 24, selected: on),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(t.icon, size: 28, color: t.tint),
          const Spacer(),
          AnimatedOpacity(opacity: on ? 1 : 0, duration: const Duration(milliseconds: 160),
              child: Icon(Icons.check_circle_rounded, size: 22, color: p.primary)),
        ]),
        const SizedBox(height: 10),
        Text(t.label, style: TextStyle(color: p.ink, fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(t.hint, style: TextStyle(color: p.ink2, fontSize: 13.5, height: 1.5)),
      ]),
    ));
  }

  Widget _field(String label, Widget input, {String? hint, String? error, Widget? action}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(label, style: TextStyle(color: p.ink, fontSize: 16, fontWeight: FontWeight.w700)),
        const Spacer(),
        if (action != null) action,
      ]),
      const SizedBox(height: 6),
      input,
      if (error != null)
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(error, style: TextStyle(color: p.warn, fontSize: 13.5, fontWeight: FontWeight.w700)))
      else if (hint != null)
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(hint, style: TextStyle(color: p.ink3, fontSize: 13.5))),
    ]),
  );

  Widget _group(Group g) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    decoration: floating(p, radius: 24),
    child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 2), child: Row(children: [
        Icon(g.icon, size: 24, color: g.tint),
        const SizedBox(width: 10),
        Expanded(child: Text(g.title, style: TextStyle(color: p.ink, fontSize: 17, fontWeight: FontWeight.w700))),
        if (g.sensitive) Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 1),
          decoration: BoxDecoration(color: p.warnSoft, borderRadius: BorderRadius.circular(999)),
          child: Text('حساس', style: TextStyle(color: p.warn, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 4), child: Align(alignment: AlignmentDirectional.centerStart,
          child: Text(g.hint, style: TextStyle(color: p.ink2, fontSize: 13)))),
      for (final k in g.keys) Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), child: Row(children: [
        Expanded(child: Text(k.label, style: TextStyle(color: p.ink, fontSize: 16))),
        ShadSwitch(value: keys.contains(k.key), onChanged: (v) => _toggle(k.key, v)),
      ])),
      const SizedBox(height: 8),
    ]),
  );
}
