import 'package:material_ui/material_ui.dart';

import 'codes.dart';
import 'floating.dart';
import 'kit.dart';
import 'theme.dart';


/// What the picker returns: [code] is null for «بدون سن».
typedef ToothChoice = ({String? code});

/// Opens the FDI tooth picker: a sheet on phones, a dialog on wide windows. Returns null when
/// closed without a choice.
Future<ToothChoice?> pickTooth(BuildContext context, {String? current}) {
  final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
  if (wide) {
    return showDialog<ToothChoice>(context: context, builder: (_) => Dialog(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420),
          child: ToothPicker(current: current))));
  }
  return showModalBottomSheet<ToothChoice>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => ToothPicker(current: current));
}

/// Quadrants as the dentist faces the patient, never mirrored with RTL text: the patient's upper
/// right (quadrant 1, or 5) is at the top left. Then the quadrant's teeth, 44 px buttons.
class ToothPicker extends StatefulWidget {
  const ToothPicker({super.key, this.current});
  final String? current;

  @override
  State<ToothPicker> createState() => _ToothPickerState();
}

class _ToothPickerState extends State<ToothPicker> {
  late bool primaryTeeth = widget.current != null && Fdi.isPrimary(widget.current!);
  late int? quadrant = widget.current == null ? null : int.parse(widget.current![0]);
  final typed = TextEditingController();
  String? typedError;

  @override
  void dispose() {
    typed.dispose();
    super.dispose();
  }

  void choose(String? code) => Navigator.pop<ToothChoice>(context, (code: code));

  void useTyped() {
    final code = Fdi.parse(typed.text);
    if (code == null) {
      setState(() => typedError = context.strings.toothInvalid);
      return;
    }
    choose(code);
  }

  Widget quadrantButton(int number) {
    final g = context.glass;
    final on = quadrant == number;
    return Expanded(child: Padding(
      padding: const EdgeInsets.all(4),
      child: Pressable(
        radius: 18, selected: on, label: context.strings.quadrantSemantics(number, Fdi.quadrantLabel(number)),
        onTap: () => setState(() => quadrant = number),
        // At least 68 high, and taller when the larger type needs it.
        child: Container(
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: on ? null : g.brandSoft, gradient: on ? g.fill : null, borderRadius: BorderRadius.circular(18)),
          child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('$number', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700,
                color: on ? g.onBrand : g.brandStrong)),
            Text(Fdi.quadrantLabel(number), style: TextStyle(fontSize: 13.5,
                color: on ? g.onBrand.withValues(alpha: 0.9) : g.ink2)),
          ])),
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
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: Text(strings.pickTooth,
            style: TextStyle(color: g.ink, fontSize: 19, fontWeight: FontWeight.w700))),
        const SizedBox(height: 4),
        Text(strings.pickToothHint, style: TextStyle(color: g.ink2, fontSize: 14)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: ChoicePill(label: strings.permanentTeeth, selected: !primaryTeeth, height: 46,
              onTap: () => setState(() { primaryTeeth = false; quadrant = null; }))),
          const SizedBox(width: 10),
          Expanded(child: ChoicePill(label: strings.primaryTeeth, selected: primaryTeeth, height: 46,
              onTap: () => setState(() { primaryTeeth = true; quadrant = null; }))),
        ]),
        const SizedBox(height: 12),
        Directionality(textDirection: TextDirection.ltr, child: Column(children: [
          for (final row in rows) Row(children: [for (final number in row) quadrantButton(number)]),
        ])),
        if (quadrant != null) ...[
          const SizedBox(height: 12),
          Text(strings.quadrantTeeth(quadrant!), style: TextStyle(color: g.ink, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Directionality(textDirection: TextDirection.ltr, child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final code in Fdi.teeth(quadrant!)) Pressable(
              radius: 18, selected: widget.current == code, onTap: () => choose(code),
              child: Container(
                width: 58, height: 48, alignment: Alignment.center,
                decoration: widget.current == code
                    ? BoxDecoration(gradient: g.fill, borderRadius: BorderRadius.circular(18))
                    : floating(g, radius: 18),
                child: Text(code, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700,
                    color: widget.current == code ? g.onBrand : g.ink)),
              ),
            ),
          ])),
        ],
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(
            controller: typed, keyboardType: TextInputType.number, textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: strings.orTypeNumber, errorText: typedError),
            onSubmitted: (_) => useTyped(),
          )),
          const SizedBox(width: 8),
          Padding(padding: const EdgeInsets.only(top: 2),
              child: SizedBox(width: 104, child: PillButton(strings.confirmAction, filled: true, height: 52, onTap: useTyped))),
        ]),
        const SizedBox(height: 8),
        TextButton(onPressed: () => choose(null), child: Text(strings.noTooth)),
      ])),
    ));
  }
}
