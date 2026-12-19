import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'models.dart';
import 'widgets.dart';

/// The plans the owner sells: a length in days and a price in one currency.
class PlansPage extends StatelessWidget {
  const PlansPage({super.key, required this.api});
  final AdminApi api;

  @override
  Widget build(BuildContext context) => Loaded<List<Plan>>(
    load: api.plans,
    builder: (context, plans, reload) {
      final t = context.t;
      Future<void> edit([Plan? plan]) async {
        final saved = await Navigator.of(context).push(MaterialPageRoute<bool>(
            builder: (_) => PlanForm(api: api, plan: plan)));
        if (saved == true) await reload();
      }
      return ListView(padding: const EdgeInsets.all(16), children: [
        FilledButton.icon(key: const ValueKey('new-plan'), onPressed: edit,
            icon: const Icon(Icons.add_rounded), label: Text(t.newPlan)),
        const SizedBox(height: 12),
        if (plans.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(t.noPlansYet, textAlign: TextAlign.center)),
        for (final plan in plans) Panel(onTap: () => edit(plan), child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(plan.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            Text(t.days(plan.durationDays), style: TextStyle(color: context.glass.ink2)),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(money(plan.price, plan.currency), textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            if (!plan.active) GlassTag(t.planOff, tone: GlassTone.neutral),
          ]),
        ])),
      ]);
    },
  );
}

class PlanForm extends StatefulWidget {
  const PlanForm({super.key, required this.api, this.plan});
  final AdminApi api;
  final Plan? plan;

  @override
  State<PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<PlanForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.plan?.name);
  late final days = TextEditingController(text: widget.plan?.durationDays.toString());
  late final price = TextEditingController(text: widget.plan == null ? null : _plain(widget.plan!.price));
  late String currency = widget.plan?.currency ?? 'USD';
  late bool active = widget.plan?.active ?? true;
  bool busy = false;
  String? problem;

  static String _plain(double value) => value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

  @override
  void dispose() {
    name.dispose();
    days.dispose();
    price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() { busy = true; problem = null; });
    try {
      await widget.api.savePlan(PlanInput(name: name.text, durationDays: int.parse(days.text.trim()),
          price: price.text, currency: currency, active: active), id: widget.plan?.id);
      if (mounted) Navigator.of(context).pop(true);
    } on AdminFailure catch (failure) {
      if (mounted) setState(() { busy = false; problem = failure.message; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: AppBar(title: Text(widget.plan == null ? t.newPlan : t.editPlan)),
      body: SafeArea(child: Form(key: form, child: ListView(padding: const EdgeInsets.all(16), children: [
        Field(id: 'plan-name', label: t.planName, controller: name, maxLength: 80, enabled: !busy,
            hint: t.planNameHint, validator: (value) => value!.trim().isEmpty ? t.required : null),
        Field(id: 'plan-days', label: t.planDays, controller: days, number: true, enabled: !busy, hint: '30',
            validator: (value) {
              final count = int.tryParse(value!.trim());
              return count == null || count < 1 || count > 3660 ? t.planDaysInvalid : null;
            }),
        Field(id: 'plan-price', label: t.planPrice, controller: price, number: true, enabled: !busy,
            validator: (value) => RegExp(r'^\d{1,12}(\.\d{1,2})?$').hasMatch(value!.trim()) ? null : t.amountInvalid),
        CurrencyChoice(value: currency, onChanged: busy ? null : (value) => setState(() => currency = value)),
        const SizedBox(height: 8),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(t.planActive), subtitle: Text(t.planActiveHint),
            value: active, onChanged: busy ? null : (value) => setState(() => active = value)),
        const SizedBox(height: 8),
        if (problem case final text?) Problem(text),
        FilledButton(key: const ValueKey('save-plan'), onPressed: busy ? null : _save, child: Text(busy ? t.wait : t.save)),
      ]))),
    );
  }
}
