import 'device_lock.dart';
import 'local/sync_page.dart';
import 'local/synced_store.dart';
import 'lock_page.dart';
import 'package:material_ui/material_ui.dart';

import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'clinic.dart';
import 'balances.dart';
import 'expenses_page.dart';
import 'kit.dart';
import 'legal.dart';
import 'letterhead_page.dart';
import 'manage_lists.dart';
import 'price_list_page.dart';
import 'profile.dart';
import 'shell.dart';
import 'staff.dart';
import 'statistics.dart';
import 'update.dart';
import 'theme.dart';
import 'ui.dart';

/// The المزيد tab: the clinic's tools, updates, and about. The look and sign-out are in «حسابي».
class MorePage extends StatelessWidget {
  const MorePage({super.key, required this.store});

  final ClinicStore store;

  @override
  Widget build(BuildContext context) {
    final assistant = AssistantHost.maybeOf(context);
    final updates = UpdateScope.maybeOf(context);
    // What the clinic sets up once and every form then offers (D109, D110).
    final lists = [
      ...managedListRows(context, store, const [ListKind.procedure]),
      if (store.can('FINANCE_READ') || store.can('FINANCE_WRITE')) SettingRow(icon: Icons.sell_rounded,
          title: context.strings.pricesTitle, subtitle: context.strings.pricesRowHint,
          onTap: () => openPriceList(context, store)),
      ...managedListRows(context, store, const [ListKind.medicine]),
      if (store.me.isClinicDoctor) SettingRow(icon: Icons.badge_rounded, title: context.strings.headTitle,
          subtitle: context.strings.headRowHint, onTap: () => open<void>(context, LetterheadPage(store: store))),
      if (managesOtherLists(store)) SettingRow(icon: Icons.tune_rounded, title: context.strings.manageOthers,
          subtitle: context.strings.manageOthersHint, onTap: () => open<void>(context, OtherListsPage(store: store))),
    ];
    return AssistantScope(
      screen: AssistantScreen.more,
      child: Scaffold(body: HeaderPage(
        maxWidth: 620,
        header: HeaderBar(leading: const AccountButton(), title: context.strings.tabMore, subtitle: store.me.clinicName),
        children: [
          SettingCard(children: [
            // The account's look, password and sign-out, also reached from the picture at the top (D100).
            if (ShellScope.maybeOf(context) case final shell?) SettingRow(icon: Icons.manage_accounts_rounded,
                title: context.strings.myAccount, onTap: shell.openAccount),
            if (store.can('STAFF_MANAGE')) SettingRow(icon: Icons.groups_rounded, title: context.strings.staffTitle,
                subtitle: context.strings.staffRowHint, onTap: () => open<void>(context, StaffPage(store: store))),
            if (store.can('FINANCE_READ') && store.can('PATIENTS_READ')) SettingRow(
                icon: Icons.account_balance_wallet_rounded, tone: GlassTone.warn, title: context.strings.balancesTitle,
                subtitle: context.strings.balancesRowHint,
                onTap: () => open<void>(context, BalancesPage(store: store))),
            if (store.can('EXPENSES_READ')) SettingRow(icon: Icons.receipt_long_rounded,
                title: store.can('FINANCE_READ') ? context.strings.expensesTitle : context.strings.expensesOnlyTitle,
                subtitle: store.can('FINANCE_READ') ? context.strings.expensesRowHint
                    : context.strings.expensesOnlyRowHint,
                onTap: () => open<void>(context, ExpensesPage(store: store))),
            SettingRow(icon: Icons.bar_chart_rounded, tone: GlassTone.ok, title: context.strings.statsTitle,
                subtitle: context.strings.statsRowHint,
                onTap: () => open<void>(context, StatisticsPage(store: store))),
          ]),
          if (lists.isNotEmpty) ...[const SizedBox(height: 14), SettingCard(children: lists)],
          if (assistant != null) ListenableBuilder(listenable: assistant, builder: (context, _) =>
              !assistant.capabilities.enabled ? const SizedBox.shrink() : Padding(
                padding: const EdgeInsets.only(top: 14),
                child: SettingCard(children: [SettingRow(
                  icon: Icons.lightbulb_rounded, tone: GlassTone.warn,
                  title: context.strings.assistantHelpTitle,
                  subtitle: context.strings.assistantHelpHint,
                  onTap: assistant.showHelp,
                )]),
              )),
          const SizedBox(height: 14),
          SettingCard(children: [
            if (store case final SyncedClinicStore synced) SettingRow(icon: Icons.sync_rounded,
                title: context.strings.syncTitle, subtitle: context.strings.syncRowHint,
                onTap: () => open<void>(context, SyncPage(store: synced))),
            if (updates != null && updates.active) _UpdateRow(service: updates),
            if (DeviceLockScope.maybeOf(context) case final lock?) SettingRow(icon: Icons.lock_clock_rounded,
                title: context.strings.securityTitle,
                subtitle: '${context.strings.lockTitle} ${lockName(context.strings, lock.minutes)}',
                onTap: () => open<void>(context, const LockPage())),
            SettingRow(icon: Icons.palette_rounded, title: context.strings.appearanceTitle,
                subtitle: context.strings.appearanceHint,
                onTap: () => open<void>(context, const AppearancePage())),
            SettingRow(icon: Icons.gavel_rounded, title: context.strings.legalTitle,
                onTap: () => open<void>(context, LegalPage(store: store))),
            SettingRow(icon: Icons.info_rounded, title: context.strings.aboutApp, onTap: () => showAboutDialog(
              context: context,
              applicationName: context.strings.appName,
              applicationVersion: appBuild > 0 ? '$appVersion ($appBuild)'
                  : isDemoBuild ? context.strings.demoVersion : appVersion,
            )),
          ]),
          // Only the deliberate demo build says so; the real app carries no test wording.
          if (isDemoBuild) ...[
            const SizedBox(height: 18),
            Text(context.strings.demoNotice, textAlign: TextAlign.center,
                style: TextStyle(color: context.glass.ink3, fontSize: 13.5)),
          ],
        ],
      )),
    );
  }
}

/// The installed version, with a button to check for a newer one or to install it.
class _UpdateRow extends StatelessWidget {
  const _UpdateRow({required this.service});
  final UpdateService service;

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Listenable.merge([service, service.downloader]), builder: (context, _) {
    final offer = service.offer;
    final newer = offer != null && (service.status == UpdateStatus.optional || service.status == UpdateStatus.mandatory);
    final strings = context.strings;
    final download = service.inApp ? service.downloader : null;
    final total = download?.total;
    // A hidden download is still followed here; a tap on the row brings the card back.
    final subtitle = download != null && download.busy && total != null
        ? strings.updateProgress((download.received / (1024 * 1024)).toStringAsFixed(1),
            (total / (1024 * 1024)).toStringAsFixed(1))
        : service.checking ? strings.updateChecking
        : newer ? strings.updateAvailable(offer.versionName)
        : service.failed ? strings.updateCheckFailed
        : service.status == UpdateStatus.current ? strings.updateCurrent : strings.updateTapToCheck;
    return SettingRow(
      icon: newer ? Icons.system_update_alt_rounded : Icons.update_rounded,
      title: newer ? strings.updateTo(offer.versionName) : strings.versionLine('$appVersion ($appBuild)'),
      subtitle: subtitle,
      onTap: service.checking ? null : newer ? service.install : service.check,
    );
  });
}
