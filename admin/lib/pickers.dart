import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/strings.dart';
import 'widgets.dart';

// The admin app's own way to choose a day and a time (D68, D74, D76): a month calendar that starts the week on
// Saturday, and a 12-hour clock with morning or evening. Nothing here is the system's picker. The doctors' app has
// the same calendar with a time wheel; this one steps the hour and the minute with buttons, which is enough for the
// few moments a release or a maintenance window needs.

const _weekdays = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

/// The first letter of each weekday, Saturday first, as the week is laid out.
const _weekdayLetters = ['س', 'ح', 'ن', 'ث', 'ر', 'خ', 'ج'];

String _two(int value) => '$value'.padLeft(2, '0');

/// «الجمعة 20/12/2026»: the weekday, then the day, month and year (D68). The numbers stay left to right.
String weekdayDate(DateTime time) => '${_weekdays[time.weekday - 1]} \u2066${_two(time.day)}/${_two(time.month)}/${time.year}\u2069';

/// «10:30 ص»: a 12-hour clock with morning or evening (D76).
String clockText(Strings t, DateTime time) {
  final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return '\u2066$hour:${_two(time.minute)}\u2069 ${time.hour < 12 ? t.amShort : t.pmShort}';
}

String dateTimeText(Strings t, DateTime time) => '${weekdayDate(time)} ${clockText(t, time)}';

/// Asks for a day and a time in the app's own picker. Null when closed without a choice. The day is limited to
/// [first]..[last]; the time of day is the caller's to check.
Future<DateTime?> askForDateTime(BuildContext context, {required DateTime initial, required DateTime first,
  required DateTime last}) => showDialog<DateTime>(context: context,
    builder: (dialog) => _DateTimeDialog(initial: initial, first: DateUtils.dateOnly(first), last: DateUtils.dateOnly(last)));

class _DateTimeDialog extends StatefulWidget {
  const _DateTimeDialog({required this.initial, required this.first, required this.last});
  final DateTime initial, first, last;

  @override
  State<_DateTimeDialog> createState() => _DateTimeDialogState();
}

class _DateTimeDialogState extends State<_DateTimeDialog> {
  late DateTime day = _clampDay(widget.initial);
  late DateTime month = DateTime(day.year, day.month);
  late int hour = widget.initial.hour % 12 == 0 ? 12 : widget.initial.hour % 12;
  late int minute = widget.initial.minute;
  late bool evening = widget.initial.hour >= 12;

  DateTime _clampDay(DateTime value) {
    final only = DateUtils.dateOnly(value);
    return only.isBefore(widget.first) ? widget.first : only.isAfter(widget.last) ? widget.last : only;
  }

  bool _monthAllowed(int by) {
    final target = DateTime(month.year, month.month + by);
    return !target.isBefore(DateTime(widget.first.year, widget.first.month)) && !target.isAfter(widget.last);
  }

  DateTime get _chosen => DateTime(day.year, day.month, day.day, hour % 12 + (evening ? 12 : 0), minute);

  void _hour(int by) => setState(() => hour = (hour - 1 + by) % 12 + 1);

  void _minute(int by) => setState(() => minute = by > 0 ? ((minute ~/ 5) + 1) * 5 % 60 : ((minute + 4) ~/ 5 - 1) * 5 % 60);

  Widget _arrow(BuildContext context, {required IconData icon, required String label, required VoidCallback? onTap, Key? key}) =>
      IconButton(key: key, tooltip: label, onPressed: onTap, icon: Icon(icon));

  Widget _stepper(BuildContext context, {required String keyName, required String label, required String value,
    required VoidCallback up, required VoidCallback down}) {
    final g = context.glass;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      _arrow(context, key: ValueKey('$keyName-up'), icon: Icons.keyboard_arrow_up_rounded, label: label, onTap: up),
      Text(value, key: ValueKey(keyName), textDirection: TextDirection.ltr,
          style: TextStyle(color: g.ink, fontSize: 28, fontWeight: FontWeight.w700)),
      _arrow(context, key: ValueKey('$keyName-down'), icon: Icons.keyboard_arrow_down_rounded, label: label, onTap: down),
    ]);
  }

  Widget _days(BuildContext context) {
    final g = context.glass;
    // DateTime.weekday is 1 for Monday, so Saturday (6) becomes 0.
    final lead = (month.weekday + 1) % 7;
    final count = DateUtils.getDaysInMonth(month.year, month.month);
    final today = DateUtils.dateOnly(DateTime.now());
    Widget cell(int number) {
      if (number < 1 || number > count) return const SizedBox(height: 44);
      final date = DateTime(month.year, month.month, number);
      final on = !date.isBefore(widget.first) && !date.isAfter(widget.last);
      final chosen = DateUtils.isSameDay(date, day);
      return Semantics(button: true, selected: chosen, enabled: on, label: weekdayDate(date), excludeSemantics: true,
        child: InkResponse(key: ValueKey('pick-day-$number'), radius: 22, onTap: on ? () => setState(() => day = date) : null,
          child: Center(child: Container(
            width: 40, height: 40, margin: const EdgeInsets.symmetric(vertical: 2), alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: chosen ? g.fill : null,
                border: DateUtils.isSameDay(date, today) && !chosen ? Border.all(color: g.brand, width: 2) : null),
            child: Text('$number', textScaler: TextScaler.noScaling, style: TextStyle(
                color: chosen ? g.onBrand : on ? g.ink : g.ink3.withValues(alpha: 0.55), fontSize: 16,
                fontWeight: chosen ? FontWeight.w700 : FontWeight.w500)),
          ))));
    }
    final rows = (lead + count + 6) ~/ 7;
    return Column(children: [
      ExcludeSemantics(child: Row(children: [
        for (final letter in _weekdayLetters) Expanded(child: Center(child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(letter, style: TextStyle(color: g.ink3, fontSize: 13, fontWeight: FontWeight.w700))))),
      ])),
      for (var row = 0; row < rows; row++) Row(children: [
        for (var column = 0; column < 7; column++) Expanded(child: cell(row * 7 + column - lead + 1)),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t.pickerTitle, style: TextStyle(color: g.ink2, fontSize: 14.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(children: [
            // Icons mirror with the text direction, so «previous» points right in Arabic.
            _arrow(context, key: const ValueKey('pick-month-back'), icon: Icons.chevron_left_rounded, label: t.previousMonth,
                onTap: _monthAllowed(-1) ? () => setState(() => month = DateTime(month.year, month.month - 1)) : null),
            Expanded(child: Center(child: Text('${_two(month.month)} / ${month.year}', textDirection: TextDirection.ltr,
                style: TextStyle(color: g.ink, fontSize: 18, fontWeight: FontWeight.w700)))),
            _arrow(context, key: const ValueKey('pick-month-next'), icon: Icons.chevron_right_rounded, label: t.nextMonth,
                onTap: _monthAllowed(1) ? () => setState(() => month = DateTime(month.year, month.month + 1)) : null),
          ]),
          _days(context),
          const Divider(height: 24),
          // The clock reads hour then minute from the left, in Arabic as well.
          Directionality(textDirection: TextDirection.ltr, child: FittedBox(fit: BoxFit.scaleDown, child: Row(
            mainAxisSize: MainAxisSize.min, children: [
              _stepper(context, keyName: 'pick-hour', label: t.pickerHour, value: '$hour', up: () => _hour(1), down: () => _hour(-1)),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(':', style: TextStyle(color: g.ink, fontSize: 28, fontWeight: FontWeight.w700))),
              _stepper(context, keyName: 'pick-minute', label: t.pickerMinute, value: _two(minute),
                  up: () => _minute(1), down: () => _minute(-1)),
              const SizedBox(width: 16),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: false, label: Text(t.pickerAm, key: const ValueKey('pick-am'))),
                  ButtonSegment(value: true, label: Text(t.pickerPm, key: const ValueKey('pick-pm'))),
                ],
                selected: {evening},
                onSelectionChanged: (choice) => setState(() => evening = choice.first),
              ),
            ]))),
          const SizedBox(height: 10),
          Text(dateTimeText(t, _chosen), textAlign: TextAlign.center,
              style: TextStyle(color: g.brandStrong, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(key: const ValueKey('pick-done'),
                onPressed: () => Navigator.pop(context, _chosen), child: Text(t.pickerChoose))),
          ]),
        ]),
      )),
    );
  }
}
