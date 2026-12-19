import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'clinics.dart';
import 'models.dart';
import 'widgets.dart';

/// What the owner looks at first: clinics by state, the ones ending soon, and revenue.
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.api});
  final AdminApi api;

  @override
  Widget build(BuildContext context) => Loaded<Dashboard>(
    load: api.dashboard,
    builder: (context, data, reload) {
      final t = context.t;
      return ListView(padding: const EdgeInsets.all(16), children: [
        Panel(title: t.clinics, child: Column(children: [
          Row(children: [
            _Count(t.statusActive, data.active, GlassTone.ok),
            _Count(t.statusTrial, data.trial, GlassTone.brand),
            _Count(t.statusExpired, data.expired, GlassTone.warn),
            _Count(t.stopped, data.suspended + data.revoked, GlassTone.danger),
          ]),
          const SizedBox(height: 10),
          Fact(t.allClinics, '${data.total}', latin: true),
          Fact(t.newLast30Days, '${data.newLast30Days}', latin: true),
          Fact(t.activeAccounts, '${data.activeAccounts}', latin: true),
        ])),
        Panel(title: t.revenue, child: Column(children: [
          _MoneyLine(t.thisMonth, data.thisMonth),
          _MoneyLine(t.lastMonth, data.lastMonth),
          _MoneyLine(t.allTime, data.allTime),
        ])),
        Panel(title: t.endingWithin(data.endingWithinDays), child: data.endingSoon.isEmpty
            ? Text(t.noneEnding, style: TextStyle(color: context.glass.ink2))
            : Column(children: [
                for (final clinic in data.endingSoon) ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(clinic.name),
                  subtitle: Text([statusLabel(t, clinic.status), ?clinic.doctorName].join(' · ')),
                  trailing: GlassTag(t.daysLeft(clinic.daysLeft),
                      tone: clinic.daysLeft <= 3 ? GlassTone.danger : GlassTone.warn),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => ClinicPage(api: api, clinicId: clinic.clinicId)));
                    await reload();
                  },
                ),
              ])),
        if (data.byPlan.isNotEmpty) Panel(title: t.revenueByPlan, child: Column(children: [
          for (final row in data.byPlan)
            Fact('${row.planName} (${row.money.payments})', money(row.money.amount, row.money.currency), latin: true),
        ])),
        Panel(title: t.revenueByMonth, child: Column(children: [
          // Newest first; a month without a payment says so instead of showing a zero in some currency.
          for (final month in data.months.reversed.take(6)) _MoneyLine(month.month, month.totals, latinLabel: true),
        ])),
      ]);
    },
  );
}

class _Count extends StatelessWidget {
  const _Count(this.label, this.count, this.tone);
  final String label;
  final int count;
  final GlassTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.glass.tone(tone);
    return Expanded(child: Semantics(label: '$label: $count', child: ExcludeSemantics(child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(color: colors.background, borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        Text('$count', style: TextStyle(color: colors.foreground, fontSize: 22, fontWeight: FontWeight.w700)),
        Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.foreground, fontSize: 13, fontWeight: FontWeight.w600)),
      ]),
    ))));
  }
}

/// One period's totals, a line per currency.
class _MoneyLine extends StatelessWidget {
  const _MoneyLine(this.label, this.totals, {this.latinLabel = false});
  final String label;
  final List<Money> totals;
  final bool latinLabel;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(label, textDirection: latinLabel ? TextDirection.ltr : null,
            textAlign: TextAlign.start, style: TextStyle(color: g.ink2, fontSize: 15))),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (totals.isEmpty) Text(context.t.nothing, style: TextStyle(color: g.ink3, fontSize: 15)),
          for (final total in totals) Text(money(total.amount, total.currency), textDirection: TextDirection.ltr,
              style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
      ]));
  }
}
