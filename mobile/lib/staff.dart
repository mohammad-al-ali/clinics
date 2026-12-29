import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart' show ApiFailure;
import 'clinic.dart';
import 'floating.dart';
import 'kit.dart';
import 'l10n/app_strings.dart';
import 'pin_suggestion.dart';
import 'theme.dart';
import 'ui.dart';
import 'notices.dart';

// Staff management (D55, D60 to D63): the clinic's doctor sees the team, adds a member with a name,
// a phone number (her sign-in name) and an eight-digit PIN, chooses what she may do from ready
// templates, disables or restores her, and replaces her PIN. The look is the approved prototype's.

typedef PermissionGroup = ({String title, String hint, IconData icon, IconTint tint, bool sensitive,
    List<({String key, String label})> keys});

/// What the doctor can grant, in the groups a person thinks in. The keys are the server's.
List<PermissionGroup> get permissionGroups => [
  (title: appStrings.staffGroupPatients, hint: appStrings.staffGroupPatientsHint, icon: Icons.event_note_rounded,
    tint: IconTint.sky, sensitive: false,
    keys: [(key: 'PATIENTS_READ', label: appStrings.staffPermPatientsRead),
      (key: 'PATIENTS_WRITE', label: appStrings.staffPermPatientsWrite),
      (key: 'APPOINTMENTS_READ', label: appStrings.staffPermAppointmentsRead),
      (key: 'APPOINTMENTS_WRITE', label: appStrings.staffPermAppointmentsWrite)]),
  (title: appStrings.staffGroupMedical, hint: appStrings.staffGroupMedicalHint, icon: Icons.medical_services_rounded,
    tint: IconTint.coral, sensitive: false,
    keys: [(key: 'MEDICAL_READ', label: appStrings.staffPermMedicalRead),
      (key: 'MEDICAL_WRITE', label: appStrings.staffPermMedicalWrite),
      (key: 'VISITS_READ', label: appStrings.staffPermVisitsRead),
      (key: 'VISITS_WRITE', label: appStrings.recordVisitAction)]),
  (title: appStrings.tabFiles, hint: appStrings.staffGroupFilesHint, icon: Icons.folder_rounded, tint: IconTint.violet,
    sensitive: false,
    keys: [(key: 'FILES_READ', label: appStrings.staffPermFilesRead),
      (key: 'FILES_WRITE', label: appStrings.staffPermFilesWrite)]),
  (title: appStrings.tabMoney, hint: appStrings.staffGroupMoneyHint, icon: Icons.account_balance_wallet_rounded,
    tint: IconTint.amber, sensitive: true,
    keys: [(key: 'FINANCE_READ', label: appStrings.staffPermFinanceRead),
      (key: 'FINANCE_WRITE', label: appStrings.staffPermFinanceWrite),
      (key: 'FINANCE_REFUND', label: appStrings.staffPermFinanceRefund),
      (key: 'EXPENSES_READ', label: appStrings.staffPermExpensesRead),
      (key: 'EXPENSES_WRITE', label: appStrings.staffPermExpensesWrite)]),
  (title: appStrings.staffGroupInsights, hint: appStrings.staffGroupInsightsHint, icon: Icons.insights_rounded,
    tint: IconTint.teal, sensitive: false,
    keys: [(key: 'STATISTICS_READ', label: appStrings.statsTitle),
      (key: 'ASSISTANT_USE', label: appStrings.staffPermAssistant)]),
];

/// The choice that keeps what the doctor ticks. It is the client's; the server has no such template.
({String id, String label, String hint}) get _custom =>
    (id: 'CUSTOM', label: appStrings.staffCustom, hint: appStrings.staffCustomHint);

/// The icon and colour of a template, by its id. The server sends the words, the client the look.
(IconData, IconTint) _look(String? id) => switch (id) {
  'SECRETARY' => (Icons.event_available_rounded, IconTint.sky),
  'NURSE' => (Icons.favorite_rounded, IconTint.coral),
  'ACCOUNTANT' => (Icons.account_balance_wallet_rounded, IconTint.amber),
  _ => (Icons.tune_rounded, IconTint.violet),
};

/// «0944 000 101» for a +963 mobile number; anything else as it is.
String _spaced(String phone) => RegExp(r'^\+9639\d{8}$').hasMatch(phone)
    ? '0${phone.substring(4, 7)} ${phone.substring(7, 10)} ${phone.substring(10)}' : phone;

/// Left-to-right inside Arabic text, so the digits keep their order.
String _ltr(String text) => '${String.fromCharCode(0x2066)}$text${String.fromCharCode(0x2069)}';

class StaffPage extends StatefulWidget {
  const StaffPage({super.key, required this.store});

  final ClinicStore store;

  @override
  State<StaffPage> createState() => _StaffPageState();
}

enum _Filter { all, active, money }

class _StaffPageState extends State<StaffPage> {
  List<StaffMember>? members;
  List<PermissionTemplate> templates = const [];
  String? error;
  _Filter filter = _Filter.all;

  /// Members whose switch waits for the server.
  final pending = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final loadedTemplates = templates.isEmpty ? await widget.store.staffTemplates() : templates;
      final loaded = await widget.store.staff();
      if (mounted) setState(() { templates = loadedTemplates; members = loaded; });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      if (members == null) {
        setState(() => error = failure.message);
      } else {
        _tell(failure.message);
      }
    }
  }

  void _tell(String message) => Notices.of(context).showSnackBar(SnackBar(content: Text(message)));

  void _replace(StaffMember member) =>
      members = [for (final item in members!) item.id == member.id ? member : item];

  /// Shows the new state at once and puts the old one back if the server refuses.
  Future<void> _setActive(StaffMember member, bool active) async {
    setState(() { pending.add(member.id); _replace(member.copyWith(active: active)); });
    try {
      await widget.store.changeStaff(member.id, active: active);
      if (!mounted) return;
      setState(() => pending.remove(member.id));
      await _load();
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() { pending.remove(member.id); _replace(member); });
      _tell(failure.message);
    }
  }

  Future<void> _edit(StaffMember? member) async {
    final g = context.glass;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true, backgroundColor: g.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      builder: (_) => MemberSheet(store: widget.store, templates: templates, member: member, onSaved: () {
        if (member == null) setState(() => filter = _Filter.all);
        _load();
      }),
    );
  }

  bool _shown(StaffMember member) => switch (filter) {
    _Filter.all => true,
    _Filter.active => member.active,
    _Filter.money => member.hasFinance,
  };

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final list = members;
    final shown = list?.where(_shown).toList() ?? const [];
    return Scaffold(
      backgroundColor: g.background,
      bottomNavigationBar: list == null ? null : SafeArea(child: DecoratedBox(
        decoration: BoxDecoration(color: g.surface, border: Border(top: BorderSide(color: g.stroke))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Center(heightFactor: 1, child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: PillButton(strings.addStaff, icon: Icons.person_add_alt_1_rounded, filled: true,
                onTap: () => _edit(null)),
          )),
        ),
      )),
      body: HeaderPage(
        maxWidth: 560,
        header: HeaderBar(
          title: strings.staffTitle, subtitle: widget.store.me.clinicName,
          leading: Navigator.canPop(context)
              ? HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back, onTap: () => Navigator.maybePop(context))
              : null,
        ),
        children: [
          if (list == null && error == null)
            const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: Center(child: CircularProgressIndicator()))
          else if (list == null) ...[
            Notice(error!, error: true),
            const SizedBox(height: 8),
            Align(alignment: AlignmentDirectional.centerStart,
                child: TextButton(onPressed: () {
                  setState(() => error = null);
                  _load();
                }, child: Text(strings.retry))),
          ] else ...[
            Row(children: [
              Expanded(child: _tile(_Filter.all, strings.staffTileTeam, list.length, Icons.groups_rounded, IconTint.sky)),
              const SizedBox(width: 10),
              Expanded(child: _tile(_Filter.active, strings.staffActive, list.where((m) => m.active).length,
                  Icons.check_circle_rounded, IconTint.teal)),
              const SizedBox(width: 10),
              Expanded(child: _tile(_Filter.money, strings.staffTileSeesMoney, list.where((m) => m.hasFinance).length,
                  Icons.account_balance_wallet_rounded, IconTint.amber)),
            ]),
            const SizedBox(height: 22),
            Padding(padding: const EdgeInsetsDirectional.only(start: 8, bottom: 8), child: Text(
              switch (filter) {
                _Filter.all => strings.staffListAll,
                _Filter.active => strings.staffListActive,
                _Filter.money => strings.staffListMoney,
              },
              style: TextStyle(color: g.ink2, fontSize: 16, fontWeight: FontWeight.w700),
            )),
            for (final member in shown) Padding(padding: const EdgeInsets.only(bottom: 14), child: _card(member)),
            if (shown.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 28), child: Text(
                list.isEmpty ? strings.staffEmpty : strings.staffListEmpty,
                textAlign: TextAlign.center, style: TextStyle(color: g.ink3, fontSize: 16))),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  /// A count that is also a filter: pressing it narrows the list below to that group.
  Widget _tile(_Filter value, String label, int count, IconData icon, IconTint tint) {
    final g = context.glass;
    return Pressable(
      onTap: () => setState(() => filter = value), selected: filter == value, radius: 24,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
        decoration: floating(g, radius: 24, selected: filter == value),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 30, color: tint.color),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: g.ink2, fontSize: 15))),
            Text('$count', style: TextStyle(color: g.ink, fontSize: 20, fontWeight: FontWeight.w700, height: 1.1)),
          ]),
        ]),
      ),
    );
  }

  Widget _card(StaffMember m) {
    final g = context.glass;
    final strings = context.strings;
    final template = templateOf(m.permissions, templates);
    final title = m.isClinicDoctor ? strings.clinicDoctor : m.jobTitle ?? template?.label ?? _custom.label;
    final tint = m.isClinicDoctor ? g.brandStrong : _look(template?.id).$2.color;
    final contact = m.phone != null ? _spaced(m.phone!) : m.email ?? '';
    final (status, tone) = m.isClinicDoctor ? (strings.staffAllPermissions, GlassTone.brand)
        : m.active ? (strings.staffActive, GlassTone.ok) : (strings.staffDisabled, GlassTone.neutral);
    final initial = m.name.replaceFirst('د. ', '').trim(); // i18n-ignore: title prefix stripped from a stored name
    return Opacity(opacity: m.active ? 1 : 0.72, child: Pressable(
      onTap: m.isClinicDoctor ? null : () => _edit(m),
      child: Container(
        decoration: floating(g), padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ExcludeSemantics(child: Container(width: 50, height: 50, alignment: Alignment.center,
                decoration: BoxDecoration(color: tint.withValues(alpha: g.isDark ? 0.22 : 0.14), shape: BoxShape.circle),
                child: Text(initial.isEmpty ? strings.unknownInitial : initial.characters.first,
                    style: TextStyle(color: tint, fontSize: 22, fontWeight: FontWeight.w700, height: 1.2)))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: g.ink, fontSize: 20, fontWeight: FontWeight.w700, height: 1.3)),
              Text('$title  ·  ${_ltr(contact)}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: g.ink2, fontSize: 15)),
              const SizedBox(height: 6),
              Tag(status, tone: tone),
            ])),
          ]),
          if (!m.isClinicDoctor) ...[
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(color: g.background, borderRadius: BorderRadius.circular(18)),
              padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 8, 6),
              child: Row(children: [
                Icon(m.hasFinance ? Icons.account_balance_wallet_rounded : Icons.lock_rounded, size: 20,
                    color: (m.hasFinance ? IconTint.amber : IconTint.slate).color),
                const SizedBox(width: 8),
                Expanded(child: Text(m.hasFinance ? strings.staffHasMoney : strings.staffNoMoney,
                    style: TextStyle(color: g.ink, fontSize: 15, fontWeight: FontWeight.w700))),
                ExcludeSemantics(child: Text(m.active ? strings.staffEnabled : strings.staffDisabled, style: TextStyle(color: g.ink2, fontSize: 14))),
                const SizedBox(width: 8),
                LabelledSwitch(label: strings.staffAccountEnabled(m.name), value: m.active,
                    onChanged: pending.contains(m.id) ? null : (value) => _setActive(m, value)),
              ]),
            ),
          ],
        ]),
      ),
    ));
  }
}

/// Add a member (name, phone, PIN, then a template, with the details on request), or edit one's
/// permissions and PIN. It saves by itself, so a refusal is shown here and nothing typed is lost.
class MemberSheet extends StatefulWidget {
  const MemberSheet({super.key, required this.store, required this.templates, this.member, required this.onSaved});

  final ClinicStore store;
  final List<PermissionTemplate> templates;
  final StaffMember? member;

  /// Called after each change the server accepted.
  final VoidCallback onSaved;

  @override
  State<MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends State<MemberSheet> {
  // The PIN lives only in this controller, which goes with the sheet.
  final name = TextEditingController(), phone = TextEditingController(), pin = TextEditingController();
  late final Set<String> keys = {...widget.member?.permissions ?? widget.templates.firstOrNull?.permissions ?? const {}};
  late String chosen = templateOf(keys, widget.templates)?.id ?? _custom.id;
  bool show = false, details = false, busy = false, changingPin = false;
  String? error, notice;

  bool get editing => widget.member != null;
  String? get _phone => editing ? widget.member!.phone : normalizePhone(phone.text);
  String? get _pinProblem => pinProblem(pin.text, _phone);
  bool get _pinReady => pin.text.length == 8 && _pinProblem == null;
  bool get _valid => name.text.trim().isNotEmpty && _phone != null && _pinReady;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    pin.dispose();
    super.dispose();
  }

  void _pick(String id) => setState(() {
    chosen = id;
    if (id == _custom.id) {
      details = true;
    } else {
      keys..clear()..addAll(widget.templates.firstWhere((t) => t.id == id).permissions);
    }
  });

  void _toggle(String key, bool on) => setState(() {
    if (on) {
      keys.add(key);
    } else {
      keys.remove(key);
    }
    chosen = templateOf(keys, widget.templates)?.id ?? _custom.id;
  });

  /// The suggested PIN is shown in a window to copy, and goes into the field once it is taken (D101).
  Future<void> _generate() async {
    final s = await askSuggestedPin(context, phoneDigits: _phone);
    if (s != null && mounted) setState(() => pin.text = s);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() { busy = true; error = null; notice = null; });
    try {
      await action();
    } on ApiFailure catch (failure) {
      if (mounted) setState(() { busy = false; error = failure.message; });
    }
  }

  Future<void> _save() => _run(() async {
    final template = templateOf(keys, widget.templates);
    final member = widget.member;
    if (member == null) {
      await widget.store.addStaff(name: name.text, phone: _phone!, pin: pin.text, template: template?.id,
          permissions: template == null ? keys : const {});
    } else {
      // A title that came from a template follows the new choice; one the doctor wrote stays.
      final automatic = member.jobTitle == null || widget.templates.any((t) => t.label == member.jobTitle);
      final title = template?.label ?? '';
      await widget.store.changeStaff(member.id, permissions: keys,
          jobTitle: automatic && title != (member.jobTitle ?? '') ? title : null);
    }
    if (!mounted) return;
    widget.onSaved();
    Navigator.pop(context);
  });

  Future<void> _savePin() => _run(() async {
    await widget.store.setStaffPin(widget.member!.id, pin.text);
    if (!mounted) return;
    pin.clear();
    setState(() {
      busy = false; changingPin = false; show = false;
      notice = context.strings.staffPinChanged;
    });
    widget.onSaved();
  });

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final choices = [
      for (final t in widget.templates) (id: t.id, label: t.label, hint: t.description),
      _custom,
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(0, 14, 0, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Center(child: Container(width: 44, height: 5,
            decoration: BoxDecoration(color: g.stroke2, borderRadius: BorderRadius.circular(5)))),
        const SizedBox(height: 12),
        // Side padding inside the list, so the cards' shadows are not cut at its edges.
        Flexible(child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(18, 0, 18, 8), children: [
          Semantics(header: true, child: Text(editing ? strings.staffPermissionsOf(widget.member!.name) : strings.staffNewMember,
              style: TextStyle(color: g.brandStrong, fontSize: 26, fontWeight: FontWeight.w700))),
          const SizedBox(height: 12),
          if (!editing) Container(
            decoration: floating(g), padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            margin: const EdgeInsets.only(bottom: 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: name, enabled: !busy, maxLength: 80, textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: strings.myName, hintText: strings.staffNameExample, counterText: ''),
                  onChanged: (_) => setState(() {})),
              const SizedBox(height: 14),
              TextField(controller: phone, enabled: !busy, keyboardType: TextInputType.phone, maxLength: 40,
                  textDirection: TextDirection.ltr, autocorrect: false, textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: strings.phoneLabel, hintText: '0944000000', counterText: '',
                      helperText: strings.staffPhoneHelper,
                      errorText: phone.text.isNotEmpty && _phone == null ? strings.staffPhoneError : null),
                  onChanged: (_) => setState(() {})),
              const SizedBox(height: 10),
              _pinField(),
            ]),
          ),
          Padding(padding: const EdgeInsetsDirectional.only(start: 8, bottom: 10),
              child: Text(strings.staffWhatCanDo, style: TextStyle(color: g.ink2, fontSize: 16, fontWeight: FontWeight.w700))),
          for (var i = 0; i < choices.length; i += 2) Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _template(choices[i])),
              const SizedBox(width: 10),
              Expanded(child: i + 1 < choices.length ? _template(choices[i + 1]) : const SizedBox()),
            ])),
          ),
          Align(alignment: AlignmentDirectional.centerStart, child: _link(
            details ? strings.staffHideDetails : strings.staffShowDetails,
            details ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            () => setState(() => details = !details),
          )),
          if (details) for (final group in permissionGroups) _group(group),
          if (editing) ...[
            Align(alignment: AlignmentDirectional.centerStart, child: _link(strings.changePin, Icons.key_rounded,
                busy ? null : () => setState(() { changingPin = !changingPin; pin.clear(); show = false; }))),
            if (changingPin) Container(
              decoration: floating(g), padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              margin: const EdgeInsets.only(top: 4, bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _pinField(label: strings.staffNewPinLabel),
                const SizedBox(height: 6),
                PillButton(strings.staffSaveNewPin, filled: true, height: 50, onTap: busy || !_pinReady ? null : _savePin),
              ]),
            ),
          ],
          const SizedBox(height: 8),
        ])),
        if (error != null || notice != null) Padding(padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: Notice(error ?? notice!, error: error != null)),
        const SizedBox(height: 10),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Row(children: [
          Expanded(child: PillButton(strings.cancel, onTap: () => Navigator.pop(context))),
          const SizedBox(width: 10),
          Expanded(flex: 2, child: PillButton(busy ? strings.saving : editing ? strings.staffSavePermissions : strings.staffAddMember,
              filled: true, onTap: !busy && (editing || _valid) ? _save : null)),
        ])),
      ]),
    );
  }

  /// The PIN with «اقترح رمزاً» above it. Hidden unless the doctor shows it or a PIN was suggested.
  Widget _pinField({String? label}) {
    final g = context.glass;
    final strings = context.strings;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(alignment: AlignmentDirectional.centerEnd, child: Pressable(
        onTap: busy ? null : _generate, radius: 999,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(color: g.brandSoft, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.casino_rounded, size: 16, color: g.brandStrong),
            const SizedBox(width: 6),
            Flexible(child: Text(strings.staffSuggestPin,
                style: TextStyle(color: g.brandStrong, fontSize: 14, fontWeight: FontWeight.w700))),
          ]),
        ),
      )),
      const SizedBox(height: 6),
      TextField(controller: pin, enabled: !busy, obscureText: !show, keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr, autocorrect: false, enableSuggestions: false,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
          decoration: InputDecoration(labelText: label ?? strings.pin, hintText: strings.pinHint,
              helperText: strings.staffPinHelper, helperMaxLines: 2,
              errorText: pin.text.length == 8 ? _pinProblem : null,
              suffixIcon: IconButton(tooltip: show ? strings.hidePin : strings.showPin,
                  onPressed: () => setState(() => show = !show),
                  icon: Icon(show ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 20))),
          onChanged: (_) => setState(() {})),
    ]);
  }

  Widget _link(String label, IconData icon, VoidCallback? onTap) {
    final g = context.glass;
    return Pressable(onTap: onTap, radius: 16, child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 22, color: g.brandStrong),
        const SizedBox(width: 4),
        Flexible(child: Text(label, style: TextStyle(color: g.brandStrong, fontSize: 15, fontWeight: FontWeight.w700))),
      ]),
    ));
  }

  Widget _template(({String id, String label, String hint}) choice) {
    final g = context.glass;
    final on = chosen == choice.id;
    final (icon, tint) = _look(choice.id);
    return Pressable(onTap: busy ? null : () => _pick(choice.id), selected: on, radius: 24, child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: floating(g, radius: 24, selected: on),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 28, color: tint.color),
          const Spacer(),
          AnimatedOpacity(opacity: on ? 1 : 0, duration: const Duration(milliseconds: 160),
              child: Icon(Icons.check_circle_rounded, size: 22, color: g.brandStrong)),
        ]),
        const SizedBox(height: 10),
        Text(choice.label, style: TextStyle(color: g.ink, fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(choice.hint, style: TextStyle(color: g.ink2, fontSize: 13.5, height: 1.5)),
      ]),
    ));
  }

  Widget _group(PermissionGroup group) {
    final g = context.glass;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: floating(g, radius: 24),
      child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 2), child: Row(children: [
          Icon(group.icon, size: 24, color: group.tint.color),
          const SizedBox(width: 10),
          Expanded(child: Text(group.title, style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700))),
          if (group.sensitive) Tag(context.strings.staffSensitive, tone: GlassTone.warn),
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 4), child: Align(alignment: AlignmentDirectional.centerStart,
            child: Text(group.hint, style: TextStyle(color: g.ink2, fontSize: 13)))),
        for (final key in group.keys) Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: MergeSemantics(child: Row(children: [
            Expanded(child: Text(key.label, style: TextStyle(color: g.ink, fontSize: 16))),
            Switch(value: keys.contains(key.key), onChanged: busy ? null : (on) => _toggle(key.key, on)),
          ])),
        ),
        const SizedBox(height: 8),
      ]),
    );
  }
}
