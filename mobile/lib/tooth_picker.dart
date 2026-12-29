import 'package:material_ui/material_ui.dart';

import 'codes.dart';
import 'floating.dart';
import 'kit.dart';
import 'theme.dart';


/// What the picker returns: [code] is null for «بدون سن».
typedef ToothChoice = ({String? code});

/// Opens the FDI tooth picker: a sheet on phones, a dialog on wide windows. Returns null when
/// closed without a choice.
Future<ToothChoice?> pickTooth(BuildContext context, {String? current}) =>
    _show<ToothChoice>(context, ToothPicker(current: current));

/// The same chart for a procedure that spans several teeth (D100): tap each, then confirm. An empty
/// list means no tooth; null means closed without a choice.
Future<List<String>?> pickTeeth(BuildContext context, {Iterable<String> current = const []}) =>
    _show<List<String>>(context, ToothPicker(current: current.firstOrNull, many: current.toSet()));

Future<T?> _show<T>(BuildContext context, Widget picker) {
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  if (wide) {
    return showDialog<T>(context: context, builder: (_) => Dialog(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: picker)));
  }
  return showModalBottomSheet<T>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => picker);
}

/// Every tooth at once, so one tap chooses it. Laid out as the dentist faces the patient, never mirrored
/// with RTL text: the patient's upper right (quadrant 1, or 5) is at the top left.
class ToothPicker extends StatefulWidget {
  const ToothPicker({super.key, this.current, this.many});
  final String? current;

  /// Not null when several teeth may be chosen: the ones ticked at first.
  final Set<String>? many;

  @override
  State<ToothPicker> createState() => _ToothPickerState();
}

class _ToothPickerState extends State<ToothPicker> {
  late bool primaryTeeth = widget.current != null && Fdi.isPrimary(widget.current!);
  late final Set<String> ticked = {...?widget.many};
  final typed = TextEditingController();
  String? typedError;

  bool get many => widget.many != null;

  @override
  void dispose() {
    typed.dispose();
    super.dispose();
  }

  void choose(String? code) {
    if (!many) {
      Navigator.pop<ToothChoice>(context, (code: code));
    } else if (code == null) {
      Navigator.pop<List<String>>(context, const []);
    } else {
      setState(() => ticked.contains(code) ? ticked.remove(code) : ticked.add(code));
    }
  }

  void useTyped() {
    final code = Fdi.parse(typed.text);
    if (code == null) {
      setState(() => typedError = context.strings.toothInvalid);
      return;
    }
    if (many) {
      setState(() { ticked.add(code); typed.clear(); typedError = null; });
    } else {
      choose(code);
    }
  }

  void confirm() => Navigator.pop<List<String>>(context, ticked.toList()..sort());

  Widget tooth(String code) {
    final g = context.glass;
    final on = many ? ticked.contains(code) : widget.current == code;
    return Expanded(child: Padding(
      padding: const EdgeInsets.all(1.5),
      child: Pressable(
        radius: 12, selected: on, label: context.strings.toothNumber(code), onTap: () => choose(code),
        child: Container(
          height: 46, alignment: Alignment.center,
          decoration: BoxDecoration(color: on ? null : g.brandSoft, gradient: on ? g.fill : null,
              borderRadius: BorderRadius.circular(12)),
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(code,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: on ? g.onBrand : g.ink))),
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final rows = Fdi.chart(primary: primaryTeeth);
    return SafeArea(child: Padding(
      padding: EdgeInsets.fromLTRB(12, 4, 12, 12 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: Text(many ? strings.pickTeeth : strings.pickTooth,
            style: TextStyle(color: g.ink, fontSize: 19, fontWeight: FontWeight.w700))),
        const SizedBox(height: 4),
        Text(strings.pickToothHint, style: TextStyle(color: g.ink2, fontSize: 14)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: ChoicePill(label: strings.permanentTeeth, selected: !primaryTeeth, height: 44,
              onTap: () => setState(() => primaryTeeth = false))),
          const SizedBox(width: 10),
          Expanded(child: ChoicePill(label: strings.primaryTeeth, selected: primaryTeeth, height: 44,
              onTap: () => setState(() => primaryTeeth = true))),
        ]),
        // Upper jaw, then lower; in each, the patient's right half above the left, eight teeth a line.
        for (final (index, row) in rows.indexed) ...[
          for (final number in row) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 2),
              child: Text(Fdi.quadrantLabel(number), style: TextStyle(color: g.ink2, fontSize: 13)),
            ),
            Directionality(textDirection: TextDirection.ltr,
                child: Row(children: [for (final code in Fdi.teeth(number)) tooth(code)])),
          ],
          if (index == 0) const Divider(height: 16),
        ],
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(
            controller: typed, keyboardType: TextInputType.number, textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: strings.orTypeNumber, errorText: typedError),
            onSubmitted: (_) => useTyped(),
          )),
          const SizedBox(width: 8),
          Padding(padding: const EdgeInsets.only(top: 2), child: SizedBox(width: 120, child: PillButton(
              many && ticked.isNotEmpty ? '${strings.confirmAction} (${ticked.length})' : strings.confirmAction,
              filled: true, height: 52, onTap: () => many && typed.text.trim().isEmpty ? confirm() : useTyped()))),
        ]),
        const SizedBox(height: 4),
        TextButton(onPressed: () => choose(null), child: Text(strings.noTooth)),
      ])),
    ));
  }
}
