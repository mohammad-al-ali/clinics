// «قائمة الأسعار» (D109): one price for each procedure. Visits and new treatments fill their amount from it.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'clinic.dart';
import 'clinic_lists.dart';
import 'codes.dart';
import 'finance.dart';
import 'floating.dart';
import 'kit.dart';
import 'money.dart';
import 'notices.dart';
import 'price_list.dart';
import 'theme.dart';
import 'ui.dart';

/// Opens the list. Returns it as saved, or null when nothing was saved.
Future<PriceList?> openPriceList(BuildContext context, ClinicStore store) =>
    open<PriceList>(context, PriceListPage(store: store));

class _Line {
  _Line(this.name, [String price = '']) : price = TextEditingController(text: price);
  final String name;
  final TextEditingController price;
  final focus = FocusNode();

  void dispose() { price.dispose(); focus.dispose(); }
}

class PriceListPage extends StatefulWidget {
  const PriceListPage({super.key, required this.store});

  final ClinicStore store;

  @override
  State<PriceListPage> createState() => _PriceListPageState();
}

class _PriceListPageState extends State<PriceListPage> {
  List<_Line>? lines;
  int version = 0;

  /// Prices of procedures the clinic removed: not shown, and kept for when one comes back (D110).
  List<PriceItem> removedPrices = const [];
  Currency currency = lastCurrency;
  final custom = TextEditingController();
  bool busy = false;
  bool dirty = false;
  String? error;

  ClinicStore get store => widget.store;
  bool get canWrite => store.can('FINANCE_WRITE');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final line in lines ?? const <_Line>[]) { line.dispose(); }
    custom.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final loaded = await store.priceList();
      var list = const ClinicList();
      if (store.can('VISITS_WRITE')) list = await store.clinicList(ListKind.procedure);
      if (!mounted) return;
      final names = list.keep([...ListKind.procedure.builtIn, ...list.added, for (final item in loaded.items) item.name]);
      setState(() {
        version = loaded.version;
        removedPrices = [for (final item in loaded.items) if (list.hides(item.name)) item];
        currency = loaded.currency ?? lastCurrency;
        lines = [for (final name in names) _Line(name, plainAmount(loaded.priceOf(name)))];
      });
    } on Exception catch (failure) {
      if (mounted) setState(() => error = failure is ApiFailure ? failure.message : context.strings.pricesLoadFailed);
    }
  }

  /// Another currency makes every price wrong, and nothing is converted (D28): the prices are typed again.
  Future<void> _changeCurrency(Currency value) async {
    if (value == currency) return;
    if (lines!.any((line) => line.price.text.trim().isNotEmpty)) {
      final clear = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
        title: Text(dialog.strings.pricesCurrencyTitle),
        content: Text(dialog.strings.pricesCurrencyBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.strings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.pricesCurrencyClear)),
        ],
      ));
      if (clear != true || !mounted) return;
    }
    setState(() {
      currency = value;
      dirty = true;
      for (final line in lines!) { line.price.clear(); }
    });
  }

  /// A new procedure goes to the clinic's list at once, so visits offer it too, and waits here for its price.
  Future<void> _add() async {
    final text = custom.text.trim();
    if (text.isEmpty || busy) return;
    var line = lines!.where((line) => foldName(line.name) == foldName(text)).firstOrNull;
    if (line == null) {
      final messenger = Notices.of(context), failed = context.strings.pricesAddFailed;
      setState(() => busy = true);
      try {
        await store.addToClinicList(ListKind.procedure, text);
      } on Exception catch (failure) {
        messenger.showSnackBar(SnackBar(content: Text(failure is ApiFailure ? failure.message : failed)));
        if (mounted) setState(() => busy = false);
        return;
      }
      if (!mounted) return;
      line = _Line(text);
      setState(() { busy = false; lines!.add(line!); });
    }
    custom.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) line!.focus.requestFocus(); });
  }

  Future<void> _save() async {
    if (busy) return;
    // One added again here has its own line, which counts.
    final items = [for (final item in removedPrices)
      if (!lines!.any((line) => foldName(line.name) == foldName(item.name))) item];
    for (final line in lines!) {
      if (line.price.text.trim().isEmpty) continue;
      final price = parseAmount(line.price.text);
      if (price == null) {
        setState(() => error = context.strings.pricesInvalid(line.name));
        line.focus.requestFocus();
        return;
      }
      items.add(PriceItem(line.name, price));
    }
    final messenger = Notices.of(context), strings = context.strings;
    setState(() { busy = true; error = null; });
    try {
      final saved = await store.savePriceList(PriceList(currency: currency, items: items, version: version));
      if (!mounted) return;
      setState(() => dirty = false);
      messenger.showSnackBar(SnackBar(content: Text(strings.pricesSaved)));
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.pop(context, saved);
    } on Exception catch (failure) {
      if (mounted) {
        setState(() { busy = false; error = failure is ApiFailure ? failure.message : strings.pricesSaveFailed; });
      }
    }
  }

  Future<void> _confirmLeave() async {
    final discard = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(dialog.strings.discardChanges),
      content: Text(dialog.strings.pricesNotSaved),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.strings.keepEditing)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.discard)),
      ],
    ));
    if (discard != true || !mounted) return;
    setState(() => dirty = false);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.pop(context);
  }

  Widget _row(_Line line) {
    final g = context.glass;
    return Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), child: Row(children: [
      Expanded(child: Text(line.name, style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w600))),
      const SizedBox(width: 12),
      SizedBox(width: 148, child: Semantics(label: context.strings.pricesOf(line.name), child: TextField(
        controller: line.price, focusNode: line.focus, enabled: canWrite && !busy,
        textDirection: TextDirection.ltr, textAlign: TextAlign.center,
        textInputAction: TextInputAction.next,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) { if (!dirty || error != null) setState(() { dirty = true; error = null; }); },
        decoration: InputDecoration(hintText: context.strings.pricesNone, suffixText: currency.symbol, isDense: true),
      ))),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final loaded = lines;
    return PopScope(
      canPop: !dirty || busy,
      onPopInvokedWithResult: (didPop, _) { if (!didPop && !busy) unawaited(_confirmLeave()); },
      child: Scaffold(
        backgroundColor: g.background,
        bottomNavigationBar: loaded == null || !canWrite || MediaQuery.viewInsetsOf(context).bottom > 0 ? null
            : SaveBar(label: strings.pricesSave, busy: busy, error: error, onSave: _save),
        body: HeaderPage(
          maxWidth: 560,
          header: HeaderBar(title: strings.pricesTitle, subtitle: store.me.clinicName,
              leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
                  onTap: () => Navigator.maybePop(context))),
          children: [
            if (loaded == null && error != null) StateCard(icon: Icons.error_outline_rounded, tone: GlassTone.danger,
                title: error!, action: strings.retry, onAction: _load)
            else if (loaded == null) const Padding(padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()))
            else ...[
              Notice(strings.pricesExplain),
              const SizedBox(height: 12),
              Container(decoration: floating(g), padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(strings.pricesCurrency, style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  CurrencyChoice(value: currency, enabled: canWrite && !busy, onChanged: _changeCurrency),
                ])),
              const SizedBox(height: 12),
              SettingCard(children: [
                for (final line in loaded) _row(line),
                if (canWrite && store.can('VISITS_WRITE')) Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Row(children: [
                    Expanded(child: TextField(controller: custom, enabled: !busy, maxLength: 80,
                        onSubmitted: (_) => _add(),
                        decoration: InputDecoration(labelText: strings.pricesNew, counterText: ''))),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(icon: const Icon(Icons.add_rounded, size: 18), label: Text(strings.addShort),
                        onPressed: busy ? null : _add),
                  ]),
                ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

/// Asks for the price of one procedure and adds it to [list]. Returns the list as saved, or null.
Future<PriceList?> askForPrice(BuildContext context, ClinicStore store, PriceList list, String name) =>
    showDialog<PriceList>(context: context, builder: (_) => _PriceDialog(store: store, list: list, name: name));

class _PriceDialog extends StatefulWidget {
  const _PriceDialog({required this.store, required this.list, required this.name});

  final ClinicStore store;
  final PriceList list;
  final String name;

  @override
  State<_PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends State<_PriceDialog> {
  final price = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (busy) return;
    final amount = parseAmount(price.text);
    if (amount == null) {
      setState(() => error = context.strings.pricesInvalidShort);
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      final saved = await widget.store.savePriceList(widget.list.withPrice(widget.name, amount));
      if (mounted) Navigator.pop(context, saved);
    } on Exception catch (failure) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = failure is ApiFailure ? failure.message : context.strings.pricesSaveFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.strings.pricesOf(widget.name)),
    content: TextField(controller: price, autofocus: true, enabled: !busy, textDirection: TextDirection.ltr,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) { if (error != null) setState(() => error = null); },
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(suffixText: widget.list.currency?.symbol, errorText: error, errorMaxLines: 3)),
    actions: [
      TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: Text(context.strings.cancel)),
      FilledButton(onPressed: busy ? null : _save, child: Text(context.strings.pricesSaveOne)),
    ],
  );
}
