import 'package:material_ui/material_ui.dart';

import '../floating.dart';
import '../kit.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../ui.dart';
import 'changes.dart';
import 'database.dart';
import 'local_copy.dart';
import 'synced_store.dart';

String _what(Strings strings, String name) => switch (ChangeKind.values.asNameMap()[name]) {
  ChangeKind.patient => strings.changePatient,
  ChangeKind.patientEdit => strings.changePatientEdit,
  ChangeKind.booking => strings.changeBooking,
  ChangeKind.status => strings.changeStatus,
  ChangeKind.schedule => strings.changeSchedule,
  ChangeKind.payment => strings.changePayment,
  ChangeKind.charge => strings.changeCharge,
  ChangeKind.visit => strings.changeVisit,
  ChangeKind.medical => strings.changeMedical,
  ChangeKind.tooth => strings.changeTooth,
  ChangeKind.plan => strings.changePlan,
  ChangeKind.prescription => strings.changePrescription,
  null => name,
};

String _why(Strings strings, String code) => switch (code) {
  'STALE_VERSION' => strings.refusedStale,
  LocalCopy.newWarning => strings.refusedNewWarning,
  'BLOCKED' => strings.refusedBlocked,
  'ACCESS_DENIED' => strings.refusedAccess,
  _ => strings.refusedOther,
};

/// «المزامنة»: what is still only on this phone, and what the server did not take (OFFLINE_SYNC.md).
class SyncPage extends StatefulWidget {
  const SyncPage({super.key, required this.store});
  final SyncedClinicStore store;

  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  bool busy = false;

  Future<void> _sync() async {
    setState(() => busy = true);
    await widget.store.syncNow();
    if (mounted) setState(() => busy = false);
  }

  Future<void> _discard(QueuedChange change) async {
    // It was sent; there is nothing to lose by marking it as seen.
    if (change.refused == LocalCopy.newWarning) return widget.store.copy.discard(change.seq);
    final sure = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(dialog.strings.discardChange),
      content: Text(dialog.strings.discardChangeHint),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.strings.cancel)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.discardQueued)),
      ],
    ));
    if (sure == true) await widget.store.copy.discard(change.seq);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final copy = widget.store.copy;
    return Scaffold(body: ListenableBuilder(listenable: Listenable.merge([copy.changes, copy.synced]),
      builder: (context, _) {
        final g = context.glass;
        final waiting = copy.waiting;
        final refused = [for (final each in copy.changes.value) if (each.refused != null) each];
        final at = copy.synced.value?.toLocal();
        return HeaderPage(
          maxWidth: 620,
          header: HeaderBar(title: strings.syncTitle, leading: HeaderButton(icon: Icons.arrow_back_rounded,
              tooltip: strings.back, onTap: () => Navigator.maybePop(context))),
          children: [
            Container(width: double.infinity, decoration: floating(g), padding: const EdgeInsets.all(18),
              child: Column(children: [
                Icon(waiting == 0 ? Icons.cloud_done_rounded : Icons.cloud_upload_rounded, size: 46,
                    color: waiting == 0 ? g.ok : g.warn),
                const SizedBox(height: 10),
                Text(waiting == 0 ? strings.syncAllSaved : strings.syncWaiting(waiting), textAlign: TextAlign.center,
                    style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700, height: 1.5)),
                if (at != null) Text(strings.syncLast('${longDate(at)} ${displayTime(context, at)}'),
                    textAlign: TextAlign.center, style: TextStyle(color: g.ink2, fontSize: 14)),
              ])),
            const SizedBox(height: 14),
            PillButton(busy ? strings.connecting : strings.syncNow, filled: true, icon: Icons.sync_rounded,
                onTap: busy ? null : _sync),
            if (refused.isNotEmpty) ...[
              const SizedBox(height: 18),
              Notice(strings.refusedTitle, error: true),
              const SizedBox(height: 10),
              SettingCard(children: [
                for (final change in refused) SettingRow(
                  icon: Icons.error_outline_rounded, tone: GlassTone.danger,
                  title: [_what(strings, change.what), ?change.who].join(' · '),
                  subtitle: _why(strings, change.refused!),
                  trailing: IconButton(
                      tooltip: change.refused == LocalCopy.newWarning ? strings.markSeen : strings.discardQueued,
                      icon: Icon(change.refused == LocalCopy.newWarning
                          ? Icons.check_rounded : Icons.delete_outline_rounded),
                      onPressed: () => _discard(change)),
                ),
              ]),
            ],
          ],
        );
      }));
  }
}
