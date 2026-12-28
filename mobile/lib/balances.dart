import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'clinic.dart';
import 'codes.dart';
import 'floating.dart';
import 'kit.dart';
import 'main.dart' show clinicDataRevision;
import 'money.dart';
import 'patients/profile.dart';
import 'theme.dart';
import 'ui.dart';
import 'notices.dart';

/// Who owes the clinic and whom the clinic owes (D95): one total per currency and the patients behind it,
/// largest first. A tap opens the patient's record, where a payment is recorded.
class BalancesPage extends StatefulWidget {
  const BalancesPage({super.key, required this.store});

  final ClinicStore store;

  @override
  State<BalancesPage> createState() => _BalancesPageState();
}

class _BalancesPageState extends State<BalancesPage> {
  bool credit = false;
  late Future<Outstanding> data = _load();

  Future<Outstanding> _load() => Future.sync(() => widget.store.outstanding(credit: credit));

  @override
  void initState() {
    super.initState();
    clinicDataRevision.addListener(_reload);
  }

  @override
  void dispose() {
    clinicDataRevision.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    if (mounted) setState(() => data = _load());
  }

  void _show(bool value) {
    if (value == credit) return;
    setState(() { credit = value; data = _load(); });
  }

  Future<void> _open(PatientBalance row) async {
    final messenger = Notices.of(context);
    final failed = context.strings.balancesLoadFailed;
    try {
      final patient = await widget.store.getPatient(row.patientId);
      if (!mounted) return;
      await open<void>(context, PatientPage(patient: patient, store: widget.store));
      _reload();
    } on Exception catch (failure) {
      messenger.showSnackBar(SnackBar(content: Text(failure is ApiFailure ? failure.message : failed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return Scaffold(
      backgroundColor: g.background,
      body: HeaderPage(
        maxWidth: 620,
        header: HeaderBar(
          title: strings.balancesTitle, subtitle: widget.store.me.clinicName,
          leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
              onTap: () => Navigator.maybePop(context)),
        ),
        children: [
          Row(children: [
            Expanded(child: ChoicePill(label: strings.balancesOwes, selected: !credit, height: 46,
                onTap: () => _show(false))),
            const SizedBox(width: 10),
            Expanded(child: ChoicePill(label: strings.balancesCredit, selected: credit, height: 46,
                onTap: () => _show(true))),
          ]),
          const SizedBox(height: 14),
          FutureBuilder<Outstanding>(future: data, builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
            }
            if (snapshot.hasError) {
              return StateCard(icon: Icons.error_outline_rounded, tone: GlassTone.danger,
                  title: snapshot.error is ApiFailure ? snapshot.error.toString() : strings.balancesLoadFailed,
                  action: strings.retry, onAction: _reload);
            }
            final found = snapshot.data!;
            if (found.patients.isEmpty) {
              return StateCard(icon: Icons.verified_rounded, tone: GlassTone.ok,
                  title: credit ? strings.balancesNoneCredit : strings.balancesNoneOwes);
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                for (final (index, currency) in Currency.values.indexed) ...[
                  if (index > 0) const SizedBox(width: 10),
                  Expanded(child: _Total(currency: currency, amount: found.totals[currency] ?? '0.00',
                      label: strings.balancesTotal)),
                ],
              ]),
              for (final row in found.patients) Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Pressable(radius: 22, onTap: () => _open(row), child: Container(
                  decoration: floating(g, radius: 22), padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(strings.balancesLastEntry(longDate(row.lastEntry)),
                          style: TextStyle(color: g.ink2, fontSize: 13.5)),
                    ])),
                    const SizedBox(width: 10),
                    Text(formatMoney(fromCents(toCents(row.amount).abs()), row.currency),
                        textDirection: TextDirection.ltr,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800,
                            color: g.tone(credit ? GlassTone.ok : GlassTone.warn).foreground)),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, color: g.ink3),
                  ]),
                )),
              ),
            ]);
          }),
        ],
      ),
    );
  }
}

/// One currency's total on the chosen side.
class _Total extends StatelessWidget {
  const _Total({required this.currency, required this.amount, required this.label});

  final Currency currency;
  final String amount;
  final String label;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final shown = formatMoney(fromCents(toCents(amount).abs()), currency);
    return Semantics(
      label: '$label ${currency.label}: $shown', excludeSemantics: true,
      child: Container(
        decoration: floating(g, radius: 22), padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$label · ${currency.label}', style: TextStyle(color: g.ink2, fontSize: 13.5)),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: Text(shown, textDirection: TextDirection.ltr, maxLines: 1,
              style: TextStyle(color: g.ink, fontSize: 18, fontWeight: FontWeight.w700))),
        ]),
      ),
    );
  }
}
