// Prototype of staff management (D55, increment 1.2), not part of the app yet.
//
// The clinic's doctor sees the team, adds a secretary with a temporary password, chooses what she
// may do in groups, and can switch her off. Demo data only; the server side exists in the backend
// (`/api/staff`). Run it alone:
//   flutter run -d chrome -t lib/spike/staff_spike.dart
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'kit_spike.dart' show Palette, brands;

void main() => runApp(const StaffSpike());

/// What the doctor can grant, in the groups a person thinks in. The keys are the server's.
typedef Group = ({String title, String hint, IconData icon, bool sensitive, List<({String key, String label})> keys});

const groups = <Group>[
  (title: 'المرضى والمواعيد', hint: 'البحث وإضافة المرضى وحجز المواعيد وتغيير حالتها', icon: LucideIcons.calendarDays, sensitive: false,
    keys: [(key: 'PATIENTS_READ', label: 'رؤية المرضى'), (key: 'PATIENTS_WRITE', label: 'إضافة المرضى وتعديلهم'),
      (key: 'APPOINTMENTS_READ', label: 'رؤية المواعيد'), (key: 'APPOINTMENTS_WRITE', label: 'الحجز والتعديل')]),
  (title: 'السجل الطبي والزيارات', hint: 'ما يخص صحة المريض وعلاجه', icon: LucideIcons.stethoscope, sensitive: false,
    keys: [(key: 'MEDICAL_READ', label: 'قراءة السجل الطبي والتنبيهات'), (key: 'MEDICAL_WRITE', label: 'تعديل السجل الطبي'),
      (key: 'VISITS_READ', label: 'قراءة الزيارات'), (key: 'VISITS_WRITE', label: 'تسجيل زيارة')]),
  (title: 'الملفات', hint: 'الصور والأشعة والمستندات', icon: LucideIcons.paperclip, sensitive: false,
    keys: [(key: 'FILES_READ', label: 'فتح الملفات'), (key: 'FILES_WRITE', label: 'رفع الملفات')]),
  (title: 'المال', hint: 'الأرصدة والدفعات والمصروفات. بدونه لا يصل أي رقم مالي', icon: LucideIcons.wallet, sensitive: true,
    keys: [(key: 'FINANCE_READ', label: 'رؤية الأرصدة والدفعات'), (key: 'FINANCE_WRITE', label: 'تسجيل الدفعات وإلغاؤها')]),
  (title: 'الإحصاءات والمساعد', hint: 'أعداد العيادة والمساعد الذكي', icon: LucideIcons.chartColumn, sensitive: false,
    keys: [(key: 'STATISTICS_READ', label: 'الإحصاءات'), (key: 'ASSISTANT_USE', label: 'المساعد الذكي')]),
];

const _secretaryPreset = {
  'PATIENTS_READ', 'PATIENTS_WRITE', 'APPOINTMENTS_READ', 'APPOINTMENTS_WRITE',
  'MEDICAL_READ', 'VISITS_READ', 'FILES_READ', 'STATISTICS_READ', 'ASSISTANT_USE',
};

class Member {
  Member({required this.name, required this.email, required this.title, required this.keys, this.active = true,
    this.isDoctor = false});

  String name, email, title;
  Set<String> keys;
  bool active;
  final bool isDoctor;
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

class _StaffPageState extends State<StaffPage> {
  Palette get p => widget.palette;

  final members = <Member>[
    Member(name: 'د. سامر الخطيب', email: 'samer@example.com', title: 'طبيب العيادة', isDoctor: true,
        keys: {for (final g in groups) for (final k in g.keys) k.key}),
    Member(name: 'رنا يوسف', email: 'rana@example.com', title: 'سكرتيرة', keys: {..._secretaryPreset}),
    Member(name: 'ليلى حسن', email: 'laila@example.com', title: 'ممرضة', active: false,
        keys: {'PATIENTS_READ', 'APPOINTMENTS_READ', 'MEDICAL_READ', 'VISITS_READ'}),
  ];

  Future<void> _edit(Member? member) async {
    final result = await showModalBottomSheet<Member>(
      context: context, isScrollControlled: true, useSafeArea: true, backgroundColor: p.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => MemberSheet(palette: p, member: member),
    );
    if (result == null) return;
    setState(() {
      if (member == null) {
        members.add(result);
      } else {
        member.keys = result.keys;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: p.bg,
    body: SafeArea(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Stack(children: [
        ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: [
          Row(children: [
            ShadIconButton.outline(icon: const Icon(LucideIcons.chevronRight), onPressed: () {}),
            Expanded(child: Text('الموظفون', textAlign: TextAlign.center,
                style: TextStyle(color: p.ink, fontSize: 22, fontWeight: FontWeight.w700))),
            const SizedBox(width: 40),
          ]),
          const SizedBox(height: 10),
          Text('أنت من يحدد ما يراه كل موظف وما يفعله. من لا يملك صلاحية المال لا يصله أي رقم مالي.',
              style: TextStyle(color: p.ink2, fontSize: 15, height: 1.6)),
          const SizedBox(height: 14),
          for (final member in members) Padding(padding: const EdgeInsets.only(bottom: 12), child: _card(member)),
          Row(children: [
            for (final (i, brand) in brands.indexed) Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: InkResponse(onTap: () => widget.onBrand(i), radius: 22, child: Container(
                width: 26, height: 26,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Palette(brand, dark: p.dark).primary,
                    border: Border.all(color: widget.brand == i ? p.ink : p.line, width: widget.brand == i ? 2.5 : 1)),
              )),
            ),
            const Spacer(),
            Text('داكن', style: TextStyle(color: p.ink2, fontSize: 15)),
            const SizedBox(width: 8),
            ShadSwitch(value: p.dark, onChanged: widget.onDark),
          ]),
        ]),
        PositionedDirectional(start: 20, end: 20, bottom: 16, child: ShadButton(
          width: double.infinity, size: ShadButtonSize.lg, leading: const Icon(LucideIcons.userPlus, size: 18),
          onPressed: () => _edit(null), child: const Text('إضافة موظف'),
        )),
      ]),
    ))),
  );

  Widget _card(Member m) {
    final (label, fg, bg) = m.isDoctor ? ('كل الصلاحيات', p.primary, p.soft)
        : m.active ? ('نشط', p.ok, p.okSoft) : ('معطّل', p.ink3, p.bg);
    return Opacity(opacity: m.active ? 1 : 0.7, child: ShadCard(
      radius: BorderRadius.circular(20), padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(width: 46, height: 46, alignment: Alignment.center,
              decoration: BoxDecoration(color: p.soft, shape: BoxShape.circle),
              child: Text(m.name.replaceFirst('د. ', '').characters.first,
                  style: TextStyle(color: p.primary, fontSize: 20, fontWeight: FontWeight.w700, height: 1.2))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.name, style: TextStyle(color: p.ink, fontSize: 19, fontWeight: FontWeight.w700, height: 1.3)),
            Text('${m.title} · ${m.email}', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.ink2, fontSize: 14)),
          ])),
          ShadBadge(backgroundColor: bg, hoverBackgroundColor: bg, foregroundColor: fg, child: Text(label)),
        ]),
        if (!m.isDoctor) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final g in groups) _chip(g, m),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            ShadButton.outline(size: ShadButtonSize.sm, leading: const Icon(LucideIcons.slidersHorizontal, size: 16),
                onPressed: () => _edit(m), child: const Text('الصلاحيات')),
            const Spacer(),
            Text(m.active ? 'مفعّل' : 'معطّل', style: TextStyle(color: p.ink2, fontSize: 15)),
            const SizedBox(width: 8),
            ShadSwitch(value: m.active, onChanged: (v) => setState(() => m.active = v)),
          ]),
        ],
      ]),
    ));
  }

  /// One chip per group: how much of it this person holds. The money group is marked, since it is
  /// the one the owner most often wants to keep closed.
  Widget _chip(Group g, Member m) {
    final held = g.keys.where((k) => m.keys.contains(k.key)).length;
    final none = held == 0, all = held == g.keys.length;
    final color = none ? p.ink3 : g.sensitive ? p.warn : p.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
      decoration: BoxDecoration(
        color: none ? p.bg : g.sensitive ? p.warnSoft : p.soft,
        borderRadius: BorderRadius.circular(999),
        border: none ? Border.all(color: p.line) : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(none ? LucideIcons.lock : g.icon, size: 14, color: color),
        const SizedBox(width: 5),
        Text(g.title.split(' ').first, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700)),
        if (!none && !all) Text(' $held/${g.keys.length}', style: TextStyle(color: color, fontSize: 12)),
      ]),
    );
  }
}

/// Add or edit a secretary: contact, a temporary password, and the permissions in groups.
class MemberSheet extends StatefulWidget {
  const MemberSheet({super.key, required this.palette, this.member});

  final Palette palette;
  final Member? member;

  @override
  State<MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends State<MemberSheet> {
  Palette get p => widget.palette;
  final name = TextEditingController(), email = TextEditingController(), title = TextEditingController(text: 'سكرتيرة'),
      password = TextEditingController();
  late final Set<String> keys = {...(widget.member?.keys ?? _secretaryPreset)};
  bool get editing => widget.member != null;
  bool show = false;

  bool get _valid => name.text.trim().isNotEmpty && email.text.contains('@') && password.text.length >= 12;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 14, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(4)))),
      const SizedBox(height: 12),
      Flexible(child: ListView(shrinkWrap: true, children: [
        Text(editing ? 'صلاحيات ${widget.member!.name}' : 'موظف جديد',
            style: TextStyle(color: p.ink, fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (!editing) ...[
        _field('الاسم', ShadInput(controller: name, placeholder: const Text('مثال: رنا يوسف'), onChanged: (_) => setState(() {}))),
        _field('البريد الإلكتروني', ShadInput(controller: email, keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr,
            placeholder: const Text('name@example.com'), onChanged: (_) => setState(() {}))),
        _field('المسمى', ShadInput(controller: title, placeholder: const Text('سكرتيرة، ممرضة، مساعدة'))),
        _field('كلمة مرور مؤقتة', ShadInput(controller: password, obscureText: !show, textDirection: TextDirection.ltr,
            placeholder: const Text('12 حرفاً على الأقل'), onChanged: (_) => setState(() {}),
            trailing: GestureDetector(onTap: () => setState(() => show = !show),
                child: Icon(show ? LucideIcons.eyeOff : LucideIcons.eye, size: 18, color: p.ink3))),
            hint: 'يغيّرها الموظف بنفسه بعد أول دخول.'),
        ],
        const SizedBox(height: 6),
        Text('ماذا يستطيع أن يفعل؟', style: TextStyle(color: p.ink, fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        for (final g in groups) _group(g),
      ])),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: ShadButton.outline(onPressed: () => Navigator.pop(context), child: const Text('إلغاء'))),
        const SizedBox(width: 10),
        Expanded(flex: 2, child: ShadButton(
          enabled: editing || _valid,
          onPressed: () => Navigator.pop(context, Member(name: name.text.trim(), email: email.text.trim(), title: title.text.trim(), keys: keys)),
          child: Text(editing ? 'حفظ الصلاحيات' : 'إضافة الموظف'),
        )),
      ]),
    ]),
  );

  Widget _field(String label, Widget input, {String? hint}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(color: p.ink2, fontSize: 15, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      input,
      if (hint != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint, style: TextStyle(color: p.ink3, fontSize: 13))),
    ]),
  );

  Widget _group(Group g) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: p.surface, borderRadius: BorderRadius.circular(18),
      border: Border.all(color: g.sensitive ? p.warn.withValues(alpha: 0.5) : p.line),
    ),
    child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 4), child: Row(children: [
        Icon(g.icon, size: 20, color: g.sensitive ? p.warn : p.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(g.title, style: TextStyle(color: p.ink, fontSize: 17, fontWeight: FontWeight.w700))),
        if (g.sensitive) Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          decoration: BoxDecoration(color: p.warnSoft, borderRadius: BorderRadius.circular(999)),
          child: Text('حساس', style: TextStyle(color: p.warn, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 4), child: Align(alignment: AlignmentDirectional.centerStart,
          child: Text(g.hint, style: TextStyle(color: p.ink2, fontSize: 13)))),
      for (final k in g.keys) Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), child: Row(children: [
        Expanded(child: Text(k.label, style: TextStyle(color: p.ink, fontSize: 16))),
        ShadSwitch(value: keys.contains(k.key), onChanged: (v) => setState(() { if (v) { keys.add(k.key); } else { keys.remove(k.key); } })),
      ])),
      const SizedBox(height: 6),
    ]),
  );
}
