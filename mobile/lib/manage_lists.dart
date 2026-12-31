// «إدارة القوائم» (D110): every list a form offers, in one place, to add to and remove from. Removing takes a name out
// of the choices only; what was recorded with it keeps it, and a removed name can be brought back.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'clinic.dart';
import 'clinic_lists.dart';
import 'expenses_page.dart';
import 'floating.dart';
import 'kit.dart';
import 'l10n/app_strings.dart';
import 'notices.dart';
import 'theme.dart';
import 'ui.dart';

extension ManagedList on ListKind {
  IconData get icon => switch (this) {
    ListKind.procedure => Icons.medical_services_rounded,
    ListKind.medicine => Icons.medication_rounded,
    ListKind.dose => Icons.vaccines_rounded,
    ListKind.frequency => Icons.repeat_rounded,
    ListKind.duration => Icons.date_range_rounded,
    ListKind.disease => Icons.monitor_heart_rounded,
    ListKind.allergy => Icons.warning_rounded,
    ListKind.visitReason => Icons.event_note_rounded,
    ListKind.area => Icons.place_rounded,
    ListKind.occupation => Icons.work_rounded,
  };

  String title(Strings strings) => switch (this) {
    ListKind.procedure => strings.manageProcedures,
    ListKind.medicine => strings.manageMedicines,
    ListKind.dose => strings.manageDoses,
    ListKind.frequency => strings.manageFrequencies,
    ListKind.duration => strings.manageDurations,
    ListKind.disease => strings.manageDiseases,
    ListKind.allergy => strings.manageAllergies,
    ListKind.visitReason => strings.manageReasons,
    ListKind.area => strings.manageAreas,
    ListKind.occupation => strings.manageOccupations,
  };

  /// Where the list is offered, in words.
  String hint(Strings strings) => switch (this) {
    ListKind.procedure => strings.manageProceduresHint,
    ListKind.medicine => strings.manageMedicinesHint,
    ListKind.dose || ListKind.frequency || ListKind.duration => strings.manageRxHint,
    ListKind.disease || ListKind.allergy => strings.manageMedicalHint,
    ListKind.visitReason => strings.manageReasonsHint,
    ListKind.area || ListKind.occupation => strings.managePatientHint,
  };
}

/// The lists beside procedures and medicines, which have their own rows in «المزيد».
const _others = [ListKind.dose, ListKind.frequency, ListKind.duration, ListKind.disease, ListKind.allergy,
  ListKind.visitReason, ListKind.area, ListKind.occupation];

Future<void> openManagedList(BuildContext context, ClinicStore store, ListKind kind) =>
    open<void>(context, ManageListPage(store: store, kind: kind));

/// The rows of «المزيد» for the lists this account may manage.
List<Widget> managedListRows(BuildContext context, ClinicStore store) => [
  for (final kind in const [ListKind.procedure, ListKind.medicine])
    if (store.can(kind.permission)) _row(context, store, kind),
  if (_others.any((kind) => store.can(kind.permission)) || store.can('EXPENSES_WRITE'))
    SettingRow(icon: Icons.tune_rounded, title: context.strings.manageOthers,
        subtitle: context.strings.manageOthersHint, onTap: () => open<void>(context, OtherListsPage(store: store))),
];

Widget _row(BuildContext context, ClinicStore store, ListKind kind) => SettingRow(icon: kind.icon,
    title: kind.title(context.strings), subtitle: kind.hint(context.strings),
    onTap: () => openManagedList(context, store, kind));

class OtherListsPage extends StatelessWidget {
  const OtherListsPage({super.key, required this.store});

  final ClinicStore store;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.glass.background,
    body: HeaderPage(
      maxWidth: 560,
      header: HeaderBar(title: context.strings.manageOthers, subtitle: store.me.clinicName,
          leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: context.strings.back,
              onTap: () => Navigator.maybePop(context))),
      children: [SettingCard(children: [
        for (final kind in _others) if (store.can(kind.permission)) _row(context, store, kind),
        if (store.can('EXPENSES_WRITE')) SettingRow(icon: Icons.receipt_long_rounded,
            title: context.strings.categoriesTitle, subtitle: context.strings.manageCategoriesHint,
            onTap: () => open<void>(context, ExpenseCategoriesPage(store: store))),
      ])],
    ),
  );
}

/// One list: every name it offers, with one field that both searches it and adds to it, as the forms have.
class ManageListPage extends StatefulWidget {
  const ManageListPage({super.key, required this.store, required this.kind});

  final ClinicStore store;
  final ListKind kind;

  @override
  State<ManageListPage> createState() => _ManageListPageState();
}

class _ManageListPageState extends State<ManageListPage> {
  final text = TextEditingController();
  ClinicList? list;

  /// Names the clinic never added but the form offers, because it used them before.
  List<String> used = const [];
  String? error;
  bool busy = false;

  ListKind get kind => widget.kind;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final loaded = await widget.store.clinicList(kind);
      final before = switch (kind) {
        ListKind.medicine => await widget.store.medicineSuggestions(limit: 50),
        ListKind.visitReason => await widget.store.appointmentReasons(),
        _ => const <String>[],
      };
      if (mounted) setState(() { list = loaded; used = before; });
    } on Exception catch (failure) {
      if (mounted) setState(() => error = failure is ApiFailure ? failure.message : context.strings.manageFailed);
    }
  }

  /// In the order the forms offer them.
  List<String> get names {
    final own = list!.added.reversed;
    return switch (kind) {
      ListKind.medicine || ListKind.visitReason || ListKind.area || ListKind.occupation =>
        list!.keep([...own, ...used, ...kind.builtIn]),
      _ => list!.after(kind.builtIn),
    };
  }

  bool _matches(String name) => foldName(name).contains(foldName(text.text));

  /// Runs one change at a time; true when it was made.
  Future<bool> _change(Future<ClinicList> Function() change) async {
    if (busy || !mounted) return false;
    final messenger = Notices.of(context), failed = context.strings.manageSaveFailed;
    setState(() => busy = true);
    try {
      final changed = await change();
      if (mounted) setState(() { list = changed; busy = false; });
      return true;
    } on Exception catch (failure) {
      messenger.showSnackBar(SnackBar(content: Text(failure is ApiFailure ? failure.message : failed)));
      if (mounted) setState(() => busy = false);
      return false;
    }
  }

  Future<void> _add(String name) async {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return;
    final messenger = Notices.of(context), strings = context.strings;
    if (names.any((each) => foldName(each) == foldName(cleaned))) {
      messenger.showSnackBar(SnackBar(content: Text(strings.manageAlready(cleaned))));
      return;
    }
    if (!await _change(() async => widget.store.addToClinicList(kind, cleaned))) return;
    messenger.showSnackBar(SnackBar(content: Text(strings.manageAdded(cleaned))));
    if (mounted) setState(text.clear);
  }

  Future<void> _remove(String name) async {
    final messenger = Notices.of(context), strings = context.strings;
    if (!await _change(() async => widget.store.removeFromClinicList(kind, name))) return;
    messenger.showSnackBar(SnackBar(content: Text(strings.categoriesRemoved(name)),
        action: SnackBarAction(label: strings.categoriesUndo,
            onPressed: () => _change(() async => widget.store.addToClinicList(kind, name)))));
  }

  Widget _name(String name, {bool removed = false}) {
    final g = context.glass;
    final strings = context.strings;
    final own = !removed && list!.added.any((each) => foldName(each) == foldName(name))
        && !kind.builtIn.any((each) => foldName(each) == foldName(name));
    return Padding(padding: const EdgeInsetsDirectional.only(start: 16, end: 10, top: 5, bottom: 5), child: Row(children: [
      Expanded(child: Text.rich(TextSpan(text: name, children: [
        if (own) TextSpan(text: ' · ${strings.categoriesOwn}',
            style: TextStyle(color: g.ink2, fontSize: 13, fontWeight: FontWeight.w500)),
      ]), style: TextStyle(color: removed ? g.ink2 : g.ink, fontSize: 16, fontWeight: FontWeight.w600))),
      const SizedBox(width: 8),
      if (removed) TextButton.icon(onPressed: busy ? null : () => _change(() async =>
              widget.store.addToClinicList(kind, name)),
          icon: const Icon(Icons.undo_rounded, size: 18), label: Text(strings.manageRestore))
      else if (kind.isFixed(name)) SizedBox(height: 44, child: Center(widthFactor: 1,
          child: Text(strings.categoriesFixed, style: TextStyle(color: g.ink2, fontSize: 14))))
      else IconButton(onPressed: busy ? null : () => _remove(name), tooltip: strings.categoriesRemove(name),
          color: g.danger, icon: const Icon(Icons.delete_outline_rounded, size: 21)),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final loaded = list;
    final shown = loaded == null ? const <String>[] : names.where(_matches).toList();
    final removed = loaded == null ? const <String>[] : loaded.hidden.where(_matches).toList();
    return Scaffold(
      backgroundColor: g.background,
      body: HeaderPage(
        maxWidth: 560,
        header: HeaderBar(title: kind.title(strings), subtitle: widget.store.me.clinicName,
            leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
                onTap: () => Navigator.maybePop(context))),
        children: [
          if (loaded == null && error != null) StateCard(icon: Icons.error_outline_rounded, tone: GlassTone.danger,
              title: error!, action: strings.retry, onAction: _load)
          else if (loaded == null) const Padding(padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()))
          else ...[
            Container(decoration: floating(g), padding: const EdgeInsets.all(14), child: Row(children: [
              Expanded(child: TextField(controller: text, enabled: !busy, maxLength: kind.maxLength,
                  onChanged: (_) => setState(() {}), onSubmitted: _add,
                  decoration: InputDecoration(labelText: strings.manageSearchOrAdd, counterText: '',
                      prefixIcon: const Icon(Icons.search_rounded)))),
              const SizedBox(width: 8),
              OutlinedButton.icon(icon: const Icon(Icons.add_rounded, size: 18), label: Text(strings.addShort),
                  onPressed: busy || text.text.trim().isEmpty ? null : () => _add(text.text)),
            ])),
            const SizedBox(height: 12),
            if (shown.isNotEmpty) SettingCard(children: [for (final name in shown) _name(name)])
            else if (text.text.trim().isNotEmpty) Notice(strings.manageNoMatch(text.text.trim()))
            else Notice(strings.manageEmpty),
            if (kind == ListKind.area) ...[const SizedBox(height: 12), Notice(strings.manageAreasNote)],
            if (kind == ListKind.disease || kind == ListKind.allergy) ...[
              const SizedBox(height: 12), Notice(strings.manageFixedNote),
            ],
            if (removed.isNotEmpty) ...[
              Padding(padding: const EdgeInsetsDirectional.only(start: 6, top: 18, bottom: 8), child: Semantics(
                  header: true, child: Text(strings.manageRemoved,
                      style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700)))),
              SettingCard(children: [for (final name in removed) _name(name, removed: true)]),
            ],
            const SizedBox(height: 12),
            Notice(strings.manageExplain),
          ],
        ],
      ),
    );
  }
}
