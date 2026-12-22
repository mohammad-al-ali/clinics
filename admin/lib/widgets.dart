import 'package:flutter/services.dart';
import 'package:glass_ui/glass_ui.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'l10n/strings.dart';
import 'models.dart';

extension AdminContext on BuildContext {
  Strings get t => Strings.of(this);
}

final _number = NumberFormat('#,##0.##', 'en');
final _day = DateFormat('yyyy-MM-dd', 'en');
final _minute = DateFormat('yyyy-MM-dd HH:mm', 'en');

/// «25 $» or «2,000,000 ل.س». Amounts are never converted or added across currencies.
String money(double amount, String currency) => '${_number.format(amount)} ${currency == 'USD' ? r'$' : 'ل.س'}';
/// Dates are wrapped in a left-to-right isolate, so one inside an Arabic sentence keeps its order.
String day(DateTime time) => '\u2066${_day.format(time)}\u2069';
String minute(DateTime time) => '\u2066${_minute.format(time)}\u2069';

String statusLabel(Strings t, String status) => switch (status) {
  'TRIAL' => t.statusTrial,
  'ACTIVE' => t.statusActive,
  'EXPIRED' => t.statusExpired,
  'SUSPENDED' => t.statusSuspended,
  'REVOKED' => t.statusRevoked,
  _ => status,
};

GlassTone statusTone(String status) => switch (status) {
  'ACTIVE' => GlassTone.ok,
  'TRIAL' => GlassTone.brand,
  'EXPIRED' => GlassTone.warn,
  _ => GlassTone.danger,
};

class StatusTag extends StatelessWidget {
  const StatusTag(this.license, {super.key});
  final License license;
  @override
  Widget build(BuildContext context) => GlassTag(statusLabel(context.t, license.status), tone: statusTone(license.status));
}

/// A plain surface for one group of facts.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.title, this.onTap});
  final Widget child;
  final String? title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final content = Padding(padding: const EdgeInsets.all(16), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (title case final text?) Padding(padding: const EdgeInsets.only(bottom: 10), child: Semantics(header: true,
            child: Text(text, style: TextStyle(color: g.ink2, fontSize: 14.5, fontWeight: FontWeight.w700)))),
        child,
      ]));
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Material(
      color: g.surface, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: g.stroke)),
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    ));
  }
}

/// A label and its value on one line.
class Fact extends StatelessWidget {
  const Fact(this.label, this.value, {super.key, this.latin = false});
  final String label;
  final String value;

  /// Numbers, dates, and phone numbers read left to right inside Arabic text.
  final bool latin;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(label, style: TextStyle(color: g.ink2, fontSize: 15))),
        const SizedBox(width: 12),
        Flexible(child: Text(value, textDirection: latin ? TextDirection.ltr : null, textAlign: TextAlign.end,
            style: TextStyle(color: g.ink, fontSize: 15.5, fontWeight: FontWeight.w600))),
      ]));
  }
}

/// Loads one thing, with the waiting, failed, and loaded states, and pull to refresh.
class Loaded<T> extends StatefulWidget {
  const Loaded({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T value, Future<void> Function() reload) builder;

  @override
  State<Loaded<T>> createState() => LoadedState<T>();
}

class LoadedState<T> extends State<Loaded<T>> {
  T? value;
  String? problem;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    if (value == null) setState(() { loading = true; problem = null; });
    try {
      final loaded = await widget.load();
      if (mounted) setState(() { value = loaded; loading = false; problem = null; });
    } on AdminFailure catch (failure) {
      if (!mounted) return;
      if (value == null) {
        setState(() { loading = false; problem = failure.message; });
      } else {
        setState(() => loading = false);
        showProblem(context, failure);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (value case final loaded?) {
      return RefreshIndicator(onRefresh: reload, child: widget.builder(context, loaded, reload));
    }
    if (loading) return Center(child: Semantics(label: t.loading, child: const CircularProgressIndicator()));
    return Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.wifi_off_rounded, size: 40, color: context.glass.warn),
      const SizedBox(height: 12),
      Text(problem ?? t.failed, textAlign: TextAlign.center),
      const SizedBox(height: 12),
      FilledButton(onPressed: reload, child: Text(t.retry)),
    ])));
  }
}

void showProblem(BuildContext context, AdminFailure failure) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.message)));

void showDone(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

Future<void> copy(BuildContext context, String text) async {
  final copied = context.t.copied;
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showDone(context, copied);
}

/// A text shown left to right that the owner can copy, such as a code or a phone number.
class Copyable extends StatelessWidget {
  const Copyable(this.text, {super.key, this.large = false});
  final String text;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Material(color: g.brandSoft, borderRadius: BorderRadius.circular(14), child: InkWell(
      borderRadius: BorderRadius.circular(14), onTap: () => copy(context, text),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Row(children: [
        Expanded(child: SelectableText(text, textDirection: TextDirection.ltr, textAlign: TextAlign.center,
            style: TextStyle(color: g.brandStrong, fontSize: large ? 24 : 16, fontWeight: FontWeight.w700,
                letterSpacing: large ? 2 : 0.5))),
        Tooltip(message: context.t.copy, child: Icon(Icons.copy_rounded, color: g.brandStrong, size: 22)),
      ])),
    ));
  }
}

/// Latin digits whatever keyboard typed them.
String latinDigits(String text) => text.replaceAllMapped(RegExp('[٠-٩۰-۹]'),
    (match) => String.fromCharCode(match[0]!.codeUnitAt(0) - (match[0]!.codeUnitAt(0) >= 0x6F0 ? 0x6F0 : 0x660) + 0x30));

final digitsFolded = TextInputFormatter.withFunction((old, value) => value.copyWith(text: latinDigits(value.text)));

/// A labelled field of the forms.
class Field extends StatelessWidget {
  const Field({super.key, required this.id, required this.label, required this.controller, this.validator,
    this.latin = false, this.obscure = false, this.number = false, this.hint, this.helper, this.maxLength,
    this.enabled = true, this.onSubmit, this.autofill, this.maxLines = 1});
  final String id;
  final String label;
  final TextEditingController controller;
  final FormFieldValidator<String>? validator;
  final bool latin, obscure, number, enabled;
  final String? hint, helper;
  final int? maxLength;
  final VoidCallback? onSubmit;
  final Iterable<String>? autofill;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 14), child: TextFormField(
    key: ValueKey(id), controller: controller, enabled: enabled, obscureText: obscure, maxLength: maxLength, maxLines: obscure ? 1 : maxLines,
    textDirection: latin || number ? TextDirection.ltr : null, autocorrect: !latin && !number, enableSuggestions: !latin && !number,
    keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : obscure ? TextInputType.visiblePassword : null,
    inputFormatters: number || latin ? [digitsFolded] : null, autofillHints: autofill,
    textInputAction: maxLines > 1 ? TextInputAction.newline : onSubmit == null ? TextInputAction.next : TextInputAction.done,
    onFieldSubmitted: onSubmit == null ? null : (_) => onSubmit!(),
    decoration: InputDecoration(labelText: label, hintText: hint, helperText: helper, helperMaxLines: 3,
        errorMaxLines: 3, counterText: ''),
    validator: validator,
  ));
}

/// The message under a form when the server refused it.
class Problem extends StatelessWidget {
  const Problem(this.text, {super.key, this.error = true});
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Padding(padding: const EdgeInsets.only(bottom: 14), child: Semantics(liveRegion: true, child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: error ? g.dangerSoft : g.okSoft, borderRadius: BorderRadius.circular(14)),
      child: Text(text, style: TextStyle(color: error ? g.danger : g.ok, fontWeight: FontWeight.w600)),
    )));
  }
}

/// SYP or USD.
class CurrencyChoice extends StatelessWidget {
  const CurrencyChoice({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<String>(
    showSelectedIcon: false,
    segments: [
      ButtonSegment(value: 'USD', label: Text(context.t.usd)),
      ButtonSegment(value: 'SYP', label: Text(context.t.syp)),
    ],
    selected: {value},
    onSelectionChanged: onChanged == null ? null : (choice) => onChanged!(choice.first),
  );
}

/// Asks for one line of text before an action; returns it, or null when cancelled.
Future<String?> askText(BuildContext context, {required String title, required String hint, required String action,
  required String label, bool latin = false, int maxLength = 200}) {
  final input = TextEditingController();
  return showDialog<String>(context: context, builder: (dialog) => AlertDialog(
    title: Text(title),
    content: SizedBox(width: 360, child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(hint),
      const SizedBox(height: 12),
      TextField(key: const ValueKey('confirm-input'), controller: input, maxLength: maxLength, autofocus: true,
          textDirection: latin ? TextDirection.ltr : null, inputFormatters: latin ? [digitsFolded] : null,
          decoration: InputDecoration(labelText: label, counterText: '')),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.t.cancel)),
      FilledButton(onPressed: () => Navigator.pop(dialog, input.text), child: Text(action)),
    ],
  ));
}

/// Shows codes or other text that is displayed only now.
Future<void> showOnce(BuildContext context, {required String title, required String hint, required String text,
  bool large = false}) => showDialog<void>(context: context, builder: (dialog) => AlertDialog(
    title: Text(title),
    content: SizedBox(width: 360, child: Column(mainAxisSize: MainAxisSize.min, children: [
      Copyable(text, large: large),
      const SizedBox(height: 12),
      Text(hint),
    ])),
    actions: [FilledButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.t.done))],
  ));

/// Opens a link in the app that owns it. Replaced in tests.
Future<bool> Function(Uri) openLink = (url) => launchUrl(url, mode: LaunchMode.externalApplication);

/// The WhatsApp chat of a phone number, or null when the number cannot be one. A Syrian number written the local way
/// (0944 000 111) gets the country code; a number with + or 00 is taken as it is.
Uri? whatsappLink(String phone) {
  var digits = latinDigits(phone).replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.startsWith('+')) {
    digits = digits.substring(1);
  } else if (digits.startsWith('00')) {
    digits = digits.substring(2);
  } else if (digits.startsWith('0')) {
    digits = '963${digits.substring(1)}';
  }
  digits = digits.replaceAll('+', '');
  return digits.length < 8 || digits.length > 15 ? null : Uri.parse('https://wa.me/$digits');
}
