import 'dart:math' show Random;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'clinic.dart' show pinProblem;
import 'kit.dart';
import 'theme.dart';

/// Eight digits the PIN rules accept for the account with [phoneDigits].
String _newPin(String? phoneDigits) {
  final random = Random.secure();
  while (true) {
    final pin = List.generate(8, (_) => random.nextInt(10)).join();
    if (pinProblem(pin, phoneDigits) == null) return pin;
  }
}

/// Shows a suggested PIN in a window where the person copies it before it is taken (D101). Wherever the app
/// suggests a PIN it goes through here. The taken PIN, or null when the window is closed without one.
Future<String?> askSuggestedPin(BuildContext context, {String? phoneDigits}) =>
    showDialog<String>(context: context, builder: (_) => _SuggestedPin(phoneDigits: phoneDigits));

class _SuggestedPin extends StatefulWidget {
  const _SuggestedPin({required this.phoneDigits});
  final String? phoneDigits;

  @override
  State<_SuggestedPin> createState() => _SuggestedPinState();
}

class _SuggestedPinState extends State<_SuggestedPin> {
  late String pin = _newPin(widget.phoneDigits);
  bool copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: pin));
    if (mounted) setState(() => copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return AlertDialog(
      title: Text(strings.suggestedPin),
      content: SizedBox(width: 340, child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          decoration: BoxDecoration(color: g.brandSoft, borderRadius: BorderRadius.circular(16)),
          // Digits read left to right inside Arabic text.
          child: FittedBox(fit: BoxFit.scaleDown, child: SelectableText(pin, key: const ValueKey('suggested-pin'),
              textDirection: TextDirection.ltr,
              style: TextStyle(color: g.brandStrong, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 5))),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton.icon(key: const ValueKey('suggested-pin-copy'), onPressed: _copy,
              icon: Icon(copied ? Icons.check_rounded : Icons.copy_rounded, size: 18),
              label: Text(copied ? strings.pinCopied : strings.copyPin))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(
              onPressed: () => setState(() { pin = _newPin(widget.phoneDigits); copied = false; }),
              icon: const Icon(Icons.refresh_rounded, size: 18), label: Text(strings.anotherPin))),
        ]),
        const SizedBox(height: 12),
        Text(strings.pinCopyHint, style: TextStyle(color: g.ink2, fontSize: 14, height: 1.5)),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(strings.cancel)),
        FilledButton(key: const ValueKey('suggested-pin-use'), onPressed: () => Navigator.pop(context, pin),
            child: Text(strings.usePin)),
      ],
    );
  }
}
