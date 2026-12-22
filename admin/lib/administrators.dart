import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'guarded.dart';
import 'models.dart';
import 'widgets.dart';

/// A Latin name inside an Arabic sentence keeps its order.
String _isolated(String name) => '\u2066$name\u2069';

class _Roster {
  const _Roster(this.me, this.admins);
  final Me me;
  final List<AdminAccount> admins;
}

/// The administrators: who they are, whether each has set the authenticator up, how many phones each trusts, and the
/// moves that need the second factor (D92): adding one, disabling one, enabling one again. Every administrator has the
/// same powers.
class AdministratorsPage extends StatelessWidget {
  const AdministratorsPage({super.key, required this.api});
  final AdminApi api;

  Future<_Roster> _load() async {
    final me = await api.me();
    return _Roster(me, await api.admins());
  }

  Future<void> _add(BuildContext context, Future<void> Function() reload) async {
    final created = await showModalBottomSheet<CreatedAdmin>(context: context, isScrollControlled: true, useSafeArea: true,
        builder: (_) => _NewAdminSheet(api: api));
    if (created == null || !context.mounted) return;
    // The password is shown before anything else, and only once: the list is read again after it is closed.
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true,
        isDismissible: false, enableDrag: false, builder: (_) => _TemporaryPasswordSheet(created: created));
    if (context.mounted) await reload();
  }

  Future<void> _toggle(BuildContext context, AdminAccount admin, {required bool disable,
    required Future<void> Function() reload}) async {
    final t = context.t;
    final name = _isolated(admin.username);
    try {
      final done = await runGuarded<AdminAccount>(context, api,
          title: disable ? t.disableAdminQuestion(name) : t.enableAdminQuestion(name),
          effect: disable ? t.disableAdminEffect(name) : t.enableAdminEffect(name),
          action: disable ? t.disableAdmin : t.enableAdmin, needsCode: true,
          send: () => disable ? api.disableAdmin(admin.id) : api.enableAdmin(admin.id));
      if (done == null) return;
      await reload();
      if (context.mounted) showDone(context, disable ? t.adminDisabledDone : t.adminEnabledDone);
    } on AdminFailure catch (failure) {
      // The list may be out of date (another administrator changed it meanwhile): show it as the server has it.
      if (context.mounted) await reload();
      if (context.mounted) showProblem(context, failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    return Scaffold(
      appBar: AppBar(title: Text(t.administrators)),
      body: SafeArea(child: Loaded<_Roster>(
        load: _load,
        builder: (context, roster, reload) => ListView(padding: const EdgeInsets.all(16), children: [
          FilledButton.icon(key: const ValueKey('add-admin'), onPressed: () => _add(context, reload),
              icon: const Icon(Icons.person_add_alt_1_rounded), label: Text(t.addAdmin)),
          const SizedBox(height: 12),
          Text(t.adminsAbout, style: TextStyle(color: g.ink2, height: 1.6)),
          const SizedBox(height: 14),
          for (final admin in roster.admins) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(admin.username, textDirection: TextDirection.ltr, textAlign: TextAlign.end,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
              const SizedBox(width: 8),
              GlassTag(admin.active ? t.adminActive : t.adminDisabled,
                  tone: admin.active ? GlassTone.ok : GlassTone.danger),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              if (admin.id.toLowerCase() == roster.me.id.toLowerCase()) GlassTag(t.thisIsYou, tone: GlassTone.brand),
              GlassTag(admin.enrolled ? t.adminEnrolled : t.adminNotEnrolled,
                  tone: admin.enrolled ? GlassTone.neutral : GlassTone.warn),
            ]),
            const SizedBox(height: 8),
            Text(t.trustedPhonesCount(admin.deviceCount), style: TextStyle(color: g.ink2, fontSize: 14.5)),
            Text(t.addedOnLine(day(admin.createdAt)), style: TextStyle(color: g.ink2, fontSize: 14.5)),
            // Nobody disables themselves; the server refuses it too.
            if (admin.id.toLowerCase() != roster.me.id.toLowerCase()) Padding(padding: const EdgeInsets.only(top: 10),
                child: Align(alignment: AlignmentDirectional.centerStart, child: admin.active
                    ? OutlinedButton(key: ValueKey('disable-${admin.id}'), onPressed: () => _toggle(context, admin,
                        disable: true, reload: reload), child: Text(t.disableAdmin))
                    : OutlinedButton(key: ValueKey('enable-${admin.id}'), onPressed: () => _toggle(context, admin,
                        disable: false, reload: reload), child: Text(t.enableAdmin)))),
          ])),
        ]),
      )),
    );
  }
}

/// The username of a new administrator. The second factor is asked here too, so an error (a taken name, a refused
/// code) is shown beside the field it concerns. Closes with the answer, which holds the temporary password.
class _NewAdminSheet extends StatefulWidget {
  const _NewAdminSheet({required this.api});
  final AdminApi api;

  @override
  State<_NewAdminSheet> createState() => _NewAdminSheetState();
}

class _NewAdminSheetState extends State<_NewAdminSheet> {
  static final _allowed = RegExp(r'^[a-z0-9._-]{3,40}$');

  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  bool busy = false;
  String? problem;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (busy || !form.currentState!.validate()) return;
    final t = context.t;
    final username = name.text.trim().toLowerCase();
    setState(() { busy = true; problem = null; });
    try {
      final created = await runGuarded<CreatedAdmin>(context, widget.api, title: t.addAdmin,
          effect: t.addAdminEffect(_isolated(username)), action: t.addAdminAction, needsCode: true,
          send: () => widget.api.createAdmin(username));
      if (!mounted) return;
      if (created == null) {
        setState(() => busy = false);
      } else {
        Navigator.pop(context, created);
      }
    } on AdminFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        busy = false;
        problem = switch (failure.code) {
          'DATA_CONFLICT' => t.adminNameTaken,
          'VALIDATION_FAILED' => t.adminNameInvalid,
          _ => failure.message,
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    return SingleChildScrollView(padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(key: form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(header: true, child: Text(t.addAdmin,
              style: TextStyle(color: g.ink, fontSize: 19, fontWeight: FontWeight.w700))),
          const SizedBox(height: 8),
          Text(t.newAdminAbout, style: TextStyle(color: g.ink2, height: 1.6)),
          const SizedBox(height: 14),
          Field(id: 'new-admin-name', label: t.username, controller: name, latin: true, maxLength: 40, enabled: !busy,
              helper: t.adminUsernameHelper, onSubmit: _submit,
              validator: (value) => _allowed.hasMatch((value ?? '').trim().toLowerCase()) ? null : t.adminNameInvalid),
          if (problem case final text?) Problem(text),
          FilledButton(key: const ValueKey('new-admin-save'), onPressed: busy ? null : _submit,
              child: Text(busy ? t.wait : t.addAdminAction)),
          TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: Text(t.cancel)),
        ])));
  }
}

/// The new administrator's temporary password, shown once. The sheet closes only with its button, so it is not lost by a
/// stray touch or the back key.
class _TemporaryPasswordSheet extends StatelessWidget {
  const _TemporaryPasswordSheet({required this.created});
  final CreatedAdmin created;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    return PopScope(canPop: false, child: SingleChildScrollView(padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.key_rounded, size: 44, color: g.brandStrong),
        const SizedBox(height: 8),
        Semantics(header: true, child: Text(t.tempPasswordTitle, textAlign: TextAlign.center,
            style: TextStyle(color: g.ink, fontSize: 19, fontWeight: FontWeight.w700))),
        const SizedBox(height: 10),
        Text(t.tempPasswordHint(_isolated(created.admin.username)), style: TextStyle(color: g.ink2, height: 1.6)),
        const SizedBox(height: 12),
        Copyable(created.temporaryPassword),
        const SizedBox(height: 10),
        Problem(t.tempPasswordWarning),
        OutlinedButton.icon(key: const ValueKey('copy-password'), onPressed: () => copy(context, created.temporaryPassword),
            icon: const Icon(Icons.copy_rounded), label: Text(t.copy)),
        const SizedBox(height: 8),
        FilledButton(key: const ValueKey('password-handed'), onPressed: () => Navigator.pop(context),
            child: Text(t.tempPasswordHanded)),
      ])));
  }
}
