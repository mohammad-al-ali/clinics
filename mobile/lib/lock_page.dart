import 'package:material_ui/material_ui.dart';

import 'device_lock.dart';
import 'kit.dart';
import 'l10n/strings.dart';
import 'local/phone_copy.dart';
import 'local/unlock_pages.dart' show biometricProblem;
import 'notices.dart';
import 'theme.dart';

String lockName(Strings strings, int minutes) => switch (minutes) {
  0 => strings.lockAlways,
  15 => strings.lockQuarter,
  60 => strings.lockHour,
  _ => strings.lockMonth,
};

/// «متى نطلب الرمز؟», for this device (D106).
class LockPage extends StatelessWidget {
  const LockPage({super.key});

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final lock = DeviceLockScope.maybeOf(context)!;
    return Scaffold(body: HeaderPage(
      maxWidth: 620,
      header: HeaderBar(
        title: strings.lockTitle,
        subtitle: strings.lockHint,
        leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
            onTap: () => Navigator.maybePop(context)),
      ),
      children: [
        SettingCard(children: [
          for (final minutes in lockChoices) SettingRow(
            icon: switch (minutes) {
              0 => Icons.lock_rounded,
              15 => Icons.timer_outlined,
              60 => Icons.schedule_rounded,
              _ => Icons.calendar_month_rounded,
            },
            tone: minutes == 43200 ? GlassTone.warn : GlassTone.brand,
            title: lockName(strings, minutes),
            subtitle: switch (minutes) { 0 => strings.lockAlwaysHint, 43200 => strings.lockMonthHint, _ => null },
            trailing: Semantics(selected: lock.minutes == minutes, child: Icon(
                lock.minutes == minutes ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: lock.minutes == minutes ? g.brandStrong : g.ink3)),
            onTap: () => lock.choose(minutes),
          ),
        ]),
        if (lock.phone case final phone? when phone.isOpen && phone.canBiometric) ...[
          const SizedBox(height: 14),
          SettingCard(children: [_FingerprintRow(lock: lock, phone: phone)]),
        ],
      ],
    ));
  }
}

/// Turns the fingerprint of this phone on and off, where the phone keeps its own copy.
class _FingerprintRow extends StatefulWidget {
  const _FingerprintRow({required this.lock, required this.phone});
  final DeviceLock lock;
  final PhoneCopy phone;

  @override
  State<_FingerprintRow> createState() => _FingerprintRowState();
}

class _FingerprintRowState extends State<_FingerprintRow> {
  bool busy = false;

  Future<void> _set(bool on) async {
    final strings = context.strings;
    setState(() => busy = true);
    String? problem;
    try {
      await widget.phone.setBiometric(on, title: strings.fingerprintPrompt, cancel: strings.cancel);
      await widget.lock.phoneChanged();
    } on VaultRefusal catch (refusal) {
      problem = biometricProblem(strings, refusal);
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (problem != null) Notices.of(context).showSnackBar(SnackBar(content: Text(problem)));
  }

  @override
  Widget build(BuildContext context) => SettingRow(icon: Icons.fingerprint_rounded,
      title: context.strings.fingerprintRow, subtitle: context.strings.fingerprintRowHint,
      onTap: busy ? null : () => _set(!widget.phone.biometric),
      trailing: Switch(value: widget.phone.biometric, onChanged: busy ? null : _set));
}
