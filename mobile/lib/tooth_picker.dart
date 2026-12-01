import 'package:material_ui/material_ui.dart';

import 'codes.dart';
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
      setState(() => typedError = 'رقم السن من رقمين، مثل 46 أو 84.');
      return;
    }
    choose(code);
  }

  Widget quadrantButton(int number) {
    final g = context.glass;
    return Expanded(child: Padding(
      padding: const EdgeInsets.all(4),
      child: Semantics(
        button: true, selected: quadrant == number, label: 'الربع $number: ${Fdi.quadrantLabel(number)}',
        excludeSemantics: true,
        child: Material(
          color: quadrant == number ? g.brandStrong : g.brandSoft,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => quadrant = number),
            // At least 68 high, and taller when the larger type needs it.
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 68),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('$number', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800,
                      color: quadrant == number ? g.onBrand : g.brandStrong)),
                  Text(Fdi.quadrantLabel(number), style: TextStyle(fontSize: 13.5,
                      color: quadrant == number ? g.onBrand.withValues(alpha: 0.85) : g.ink2)),
                ])),
              ),
            ),
          ),
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final rows = Fdi.chart(primary: primaryTeeth);
    return SafeArea(child: Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('اختر السن', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('كما تنظر إلى المريض: يمين المريض على يسارك.',
            style: TextStyle(color: context.glass.ink2, fontSize: 13)),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: false, label: Text('دائمة')),
            ButtonSegment(value: true, label: Text('لبنية'))],
          selected: {primaryTeeth},
          onSelectionChanged: (value) => setState(() { primaryTeeth = value.first; quadrant = null; }),
        ),
        const SizedBox(height: 12),
        Directionality(textDirection: TextDirection.ltr, child: Column(children: [
          for (final row in rows) Row(children: [for (final number in row) quadrantButton(number)]),
        ])),
        if (quadrant != null) ...[
          const SizedBox(height: 12),
          Text('أسنان الربع $quadrant', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Directionality(textDirection: TextDirection.ltr, child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final code in Fdi.teeth(quadrant!)) SizedBox(width: 56, height: 48, child: widget.current == code
                ? FilledButton(onPressed: () => choose(code), style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                    child: Text(code))
                : OutlinedButton(onPressed: () => choose(code), style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                    child: Text(code))),
          ])),
        ],
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: TextField(
            controller: typed, keyboardType: TextInputType.number, textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: 'أو اكتب الرقم', errorText: typedError),
            onSubmitted: (_) => useTyped(),
          )),
          const SizedBox(width: 8),
          FilledButton.tonal(onPressed: useTyped, child: const Text('تأكيد')),
        ]),
        const SizedBox(height: 8),
        TextButton(onPressed: () => choose(null), child: const Text('بدون سن')),
      ])),
    ));
  }
}
