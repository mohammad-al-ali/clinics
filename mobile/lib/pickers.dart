import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'floating.dart';
import 'kit.dart';
import 'theme.dart';
import 'ui.dart';

// The app's own ways to enter a value (D69, D70, D73, D74): a field that searches and accepts new text,
// a calendar, and a time wheel. Nothing here is the browser's or the system's, so every screen asks for
// the same thing the same way.

/// [text] without the spelling differences people type: hamza forms, taa marbuta, final yaa, diacritics,
/// and Arabic digits.
String foldArabic(String text) {
  final out = StringBuffer();
  for (final code in text.trim().toLowerCase().runes) {
    switch (code) {
      case >= 0x64b && <= 0x65f || 0x670 || 0x640: break;
      case 0x622 || 0x623 || 0x625: out.write('ا'); // i18n-ignore: letter folding
      case 0x629: out.write('ه'); // i18n-ignore: letter folding
      case 0x649: out.write('ي'); // i18n-ignore: letter folding
      case >= 0x660 && <= 0x669: out.write(code - 0x660);
      case >= 0x6f0 && <= 0x6f9: out.write(code - 0x6f0);
      default: out.writeCharCode(code);
    }
  }
  return out.toString().replaceAll(RegExp(r'\s+'), ' ');
}

/// Scrolls just enough to show what opened under a field, so it does not stay behind a bottom bar.
void _reveal(GlobalKey opened) => WidgetsBinding.instance.addPostFrameCallback((_) {
  if (opened.currentContext case final context?) {
    Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 200), curve: Curves.easeOut,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
  }
});

/// The small name above a field, with an optional line under it.
class FieldBlock extends StatelessWidget {
  const FieldBlock({super.key, required this.label, required this.child, this.below});

  final String label;
  final Widget child;
  final Widget? below;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Padding(padding: const EdgeInsetsDirectional.only(start: 8, bottom: 6), child: Text(label,
        style: TextStyle(color: context.glass.ink2, fontSize: 14.5, fontWeight: FontWeight.w700))),
    child,
    ?below,
  ]);
}

/// A line under a field: what the app understood from what was typed.
class FieldHint extends StatelessWidget {
  const FieldHint(this.text, {super.key, this.icon = Icons.info_rounded, this.tone = GlassTone.brand});

  final String text;
  final IconData icon;
  final GlassTone tone;

  @override
  Widget build(BuildContext context) {
    final color = context.glass.tone(tone).foreground;
    return Padding(padding: const EdgeInsetsDirectional.only(top: 6, start: 8), child: Row(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 17, color: color)),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 14, height: 1.45))),
      ]));
  }
}

/// One field that searches and accepts new text (D69): it suggests close matches while typing, and
/// when nothing is chosen the typed text is the value. The list opens when the field is pressed; its ×
/// closes it, and typing on does not bring it back (D70). Up, Down, Enter, and Escape work too.
class SuggestField<T extends Object> extends StatefulWidget {
  const SuggestField({super.key, required this.controller, required this.label, required this.listTitle,
    required this.options, required this.textOf, required this.onChosen, required this.onTyped, this.detailOf,
    this.onFound, this.placeholder, this.icon, this.enabled = true, this.maxLength = 160,
    this.delay = Duration.zero, this.failedText, this.below});

  final TextEditingController controller;
  final String label;
  final String listTitle;

  /// The suggestions for the typed text. Called again with the same text when the field is pressed.
  final FutureOr<List<T>> Function(String typed) options;
  final String Function(T option) textOf;
  final String? Function(T option)? detailOf;
  final ValueChanged<T> onChosen;

  /// The text was edited by hand, so nothing is chosen any more.
  final ValueChanged<String> onTyped;

  /// What the last search returned, for a warning about a name that already exists.
  final ValueChanged<List<T>>? onFound;
  final String? placeholder;
  final IconData? icon;
  final bool enabled;
  final int maxLength;

  /// How long to wait after a key before searching.
  final Duration delay;

  /// Shown in the list when [options] fails; typing goes on either way.
  final String? failedText;
  final Widget? below;

  @override
  State<SuggestField<T>> createState() => _SuggestFieldState<T>();
}

class _SuggestFieldState<T extends Object> extends State<SuggestField<T>> {
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _list = GlobalKey();
  List<T> _found = const [];
  bool _dismissed = true, _failed = false;
  int _search = 0, _at = -1;
  Timer? _wait;

  static const _rowHeight = 50.0;

  /// The open list with its title row.
  double get _listHeight => 46 + (_failed ? 80 : _rowHeight * _found.length.clamp(1, 4.5));

  bool get _open => widget.enabled && _focus.hasFocus && !_dismissed && (_found.isNotEmpty || _failed);

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  @override
  void dispose() {
    _wait?.cancel();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _focusChanged() {
    if (_focus.hasFocus) {
      _pressed();
    } else if (mounted) {
      setState(() => _dismissed = true);
    }
  }

  void _pressed() {
    if (!_dismissed) return;
    setState(() => _dismissed = false);
    _load();
  }

  void _typed(String value) {
    widget.onTyped(value);
    _wait?.cancel();
    if (widget.delay == Duration.zero) {
      _load();
    } else {
      _wait = Timer(widget.delay, _load);
    }
  }

  Future<void> _load() async {
    final search = ++_search;
    List<T> found = const [];
    var failed = false;
    try {
      final result = widget.options(widget.controller.text.trim());
      found = result is Future<List<T>> ? await result : result;
    } on Exception {
      failed = true;
    }
    if (!mounted || search != _search) return;
    final wasOpen = _open;
    setState(() { _found = found; _failed = failed && widget.failedText != null; _at = -1; });
    if (_open && !wasOpen) _reveal(_list);
    if (!failed) widget.onFound?.call(found);
  }

  void _choose(T option) {
    _wait?.cancel();
    _search++;
    final text = widget.textOf(option);
    widget.controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
    setState(() => _dismissed = true);
    widget.onChosen(option);
    _focus.unfocus();
  }

  void _move(int by) {
    if (!_open || _found.isEmpty) {
      _pressed();
      return;
    }
    setState(() => _at = (_at + by).clamp(0, _found.length - 1));
    if (_scroll.hasClients) {
      _scroll.jumpTo((_at * _rowHeight - _rowHeight).clamp(0.0, _scroll.position.maxScrollExtent));
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return TextFieldTapRegion(child: FieldBlock(label: widget.label, below: widget.below, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
            if (_open) const SingleActivator(LogicalKeyboardKey.escape): () => setState(() => _dismissed = true),
          },
          child: Semantics(label: widget.label, child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            enabled: widget.enabled,
            maxLength: widget.maxLength,
            // Focus and the on-screen keyboard scroll to the caret; leave room there for the open list too.
            scrollPadding: EdgeInsets.fromLTRB(20, 20, 20, _open ? _listHeight + 40 : 20),
            style: const TextStyle(fontSize: 17),
            decoration: InputDecoration(hintText: widget.placeholder, counterText: '',
                prefixIcon: widget.icon == null ? null : Icon(widget.icon, color: g.brandStrong)),
            onTap: _pressed,
            onChanged: _typed,
            onSubmitted: (_) {
              if (_open && _at >= 0) _choose(_found[_at]);
            },
          )),
        ),
        if (_open) Container(
          key: _list,
          margin: const EdgeInsets.only(top: 6),
          clipBehavior: Clip.antiAlias,
          decoration: floating(g, radius: 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsetsDirectional.only(start: 16, end: 4), child: Row(children: [
              Expanded(child: Text(widget.listTitle, style: TextStyle(color: g.ink3, fontSize: 13.5,
                  fontWeight: FontWeight.w700))),
              Pressable(radius: 22, label: context.strings.hideList, onTap: () => setState(() => _dismissed = true),
                  child: SizedBox.square(dimension: 44, child: Icon(Icons.close_rounded, size: 20, color: g.ink2))),
            ])),
            Divider(height: 1, color: g.stroke),
            if (_failed) Padding(padding: const EdgeInsets.all(14),
                child: Text(widget.failedText!, style: TextStyle(color: g.ink2, fontSize: 14.5)))
            else ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: _rowHeight * 4.5),
              child: ListView.builder(
                controller: _scroll, shrinkWrap: true, padding: EdgeInsets.zero, itemExtent: _rowHeight,
                itemCount: _found.length,
                itemBuilder: (context, index) {
                  final detail = widget.detailOf?.call(_found[index]);
                  return Pressable(radius: 12, selected: index == _at ? true : null,
                    onTap: () => _choose(_found[index]),
                    child: Container(
                      color: index == _at ? g.brandSoft : null,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(children: [
                        Expanded(child: Text(widget.textOf(_found[index]), maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w500))),
                        if (detail != null && detail.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Text(detail, textDirection: TextDirection.ltr,
                              style: TextStyle(color: g.ink2, fontSize: 14)),
                        ],
                      ]),
                    ));
                },
              ),
            ),
          ]),
        ),
      ],
    )));
  }
}

/// A month of days (D74): the week starts on Saturday, the month is a number, today has a ring, and days
/// outside [first]..[last] are off. Pressing the title chooses a year.
class MonthCalendar extends StatefulWidget {
  const MonthCalendar({super.key, required this.selected, required this.today, required this.first,
    required this.last, required this.onChosen, this.startWithYears = false});

  /// Null when no day is chosen yet; the calendar then opens on the month of [today].
  final DateTime? selected;
  final DateTime today, first, last;
  final ValueChanged<DateTime> onChosen;

  /// Opens on the years, for a date far back such as a birth date.
  final bool startWithYears;

  @override
  State<MonthCalendar> createState() => _MonthCalendarState();
}

class _MonthCalendarState extends State<MonthCalendar> {
  late DateTime month = DateUtils.dateOnly(widget.selected ?? widget.today).copyWith(day: 1);
  late bool years = widget.startWithYears;

  bool _allowed(int by) {
    final target = DateTime(month.year, month.month + by);
    return !target.isBefore(DateTime(widget.first.year, widget.first.month)) && !target.isAfter(widget.last);
  }

  void _showYear(int year) {
    var shown = DateTime(year, month.month);
    final first = DateTime(widget.first.year, widget.first.month);
    if (shown.isBefore(first)) shown = first;
    if (shown.isAfter(widget.last)) shown = DateTime(widget.last.year, widget.last.month);
    setState(() { month = shown; years = false; });
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    Widget arrow(int by, IconData icon, String name) {
      final on = !years && _allowed(by);
      return Opacity(opacity: on ? 1 : 0.35, child: Pressable(radius: 22, label: name,
        onTap: on ? () => setState(() => month = DateTime(month.year, month.month + by)) : null,
        child: Container(width: 44, height: 44, decoration: BoxDecoration(color: g.glassSunken, shape: BoxShape.circle),
            child: Icon(icon, size: 24, color: g.ink))));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        // Icons mirror with the text direction, so «previous» points right in Arabic.
        arrow(-1, Icons.chevron_left_rounded, strings.previousMonth),
        Expanded(child: Center(child: Pressable(radius: 20, onTap: () => setState(() => years = !years),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: FittedBox(
            fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(years ? '${month.year}' : '${'${month.month}'.padLeft(2, '0')} / ${month.year}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: g.ink, fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(width: 2),
              Icon(years ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 22, color: g.ink2),
            ]))),
        ))),
        arrow(1, Icons.chevron_right_rounded, strings.nextMonth),
      ]),
      const SizedBox(height: 6),
      if (years) SizedBox(height: 280, child: _YearGrid(first: widget.first.year, last: widget.last.year,
          selected: month.year, onChosen: _showYear)) else _days(g),
    ]);
  }

  Widget _days(GlassTokens g) {
    // DateTime.weekday is 1 for Monday, so Saturday (6) becomes 0.
    final lead = (month.weekday + 1) % 7;
    final count = DateUtils.getDaysInMonth(month.year, month.month);
    final first = DateUtils.dateOnly(widget.first), last = DateUtils.dateOnly(widget.last);
    Widget cell(int number) {
      if (number < 1 || number > count) return const SizedBox(height: 44);
      final day = DateTime(month.year, month.month, number);
      final on = !day.isBefore(first) && !day.isAfter(last);
      final chosen = DateUtils.isSameDay(day, widget.selected);
      final isToday = DateUtils.isSameDay(day, widget.today);
      return Pressable(radius: 22, label: fullDate(day), selected: chosen,
        onTap: on ? () => widget.onChosen(day) : null,
        child: Center(child: Container(
          width: 40, height: 40, margin: const EdgeInsets.symmetric(vertical: 2), alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: chosen ? g.fill : null,
              border: isToday && !chosen ? Border.all(color: g.brand, width: 2) : null),
          child: ExcludeSemantics(child: Text('$number', textScaler: TextScaler.noScaling, style: TextStyle(
              color: chosen ? g.onBrand : on ? g.ink : g.ink3.withValues(alpha: 0.55), fontSize: 16, height: 1.2,
              fontWeight: chosen || isToday ? FontWeight.w700 : FontWeight.w500))),
        )));
    }
    final rows = (lead + count + 6) ~/ 7;
    return Column(children: [
      ExcludeSemantics(child: Row(children: [
        for (final weekday in const [6, 7, 1, 2, 3, 4, 5]) Expanded(child: Center(child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: FittedBox(child: Text(context.strings.weekdayShort('d$weekday'),
              style: TextStyle(color: g.ink3, fontSize: 12.5, fontWeight: FontWeight.w700)))))),
      ])),
      for (var row = 0; row < rows; row++) Row(children: [
        for (var column = 0; column < 7; column++) Expanded(child: cell(row * 7 + column - lead + 1)),
      ]),
    ]);
  }
}

class _YearGrid extends StatefulWidget {
  const _YearGrid({required this.first, required this.last, required this.selected, required this.onChosen});

  final int first, last, selected;
  final ValueChanged<int> onChosen;

  @override
  State<_YearGrid> createState() => _YearGridState();
}

class _YearGridState extends State<_YearGrid> {
  static const _row = 52.0;

  /// Opens with the shown year in view.
  late final _scroll = ScrollController(
      initialScrollOffset: ((widget.selected - widget.first) ~/ 4 - 2).clamp(0, 1000) * _row);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return GridView.builder(
      controller: _scroll,
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisExtent: _row),
      itemCount: widget.last - widget.first + 1,
      itemBuilder: (context, index) {
        final year = widget.first + index;
        final chosen = year == widget.selected;
        return Pressable(radius: 20, selected: chosen, onTap: () => widget.onChosen(year),
          child: Center(child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(gradient: chosen ? g.fill : null, borderRadius: BorderRadius.circular(20)),
            child: Text('$year', style: TextStyle(color: chosen ? g.onBrand : g.ink, fontSize: 16,
                fontWeight: chosen ? FontWeight.w700 : FontWeight.w500)),
          )));
      },
    );
  }
}

/// A small window of the app's own for one picker and its buttons.
class _PickerWindow extends StatelessWidget {
  const _PickerWindow({required this.child, required this.buttons});

  final Widget child;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(20),
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        child,
        const SizedBox(height: 14),
        Row(children: [
          for (final (index, button) in buttons.indexed) ...[
            if (index > 0) const SizedBox(width: 10),
            Expanded(child: button),
          ],
        ]),
      ]),
    )),
  );
}

/// Asks for a day in the app's own calendar (D74). Null when closed without one.
Future<DateTime?> askForDay(BuildContext context, {required DateTime initial, required DateTime today,
    DateTime? first, DateTime? last}) {
  final from = first ?? DateTime(2020), to = last ?? DateTime(2100);
  final start = initial.isBefore(from) ? from : initial.isAfter(to) ? to : initial;
  final now = DateUtils.dateOnly(today);
  return showDialog<DateTime>(context: context, builder: (dialog) => _PickerWindow(
    buttons: [
      PillButton(dialog.strings.cancel, height: 48, onTap: () => Navigator.pop(dialog)),
      if (!now.isBefore(from) && !now.isAfter(to))
        PillButton(dialog.strings.today, height: 48, onTap: () => Navigator.pop(dialog, now)),
    ],
    child: MonthCalendar(selected: start, today: now, first: from, last: to,
        onChosen: (day) => Navigator.pop(dialog, day)),
  ));
}

/// Asks for a time on the wheel (D73). Null when closed without one.
Future<TimeOfDay?> askForTime(BuildContext context, {required TimeOfDay initial}) {
  var chosen = initial;
  return showDialog<TimeOfDay>(context: context, builder: (dialog) => StatefulBuilder(
    builder: (dialog, setState) => _PickerWindow(
      buttons: [
        PillButton(dialog.strings.cancel, height: 48, onTap: () => Navigator.pop(dialog)),
        PillButton(dialog.strings.save, filled: true, height: 48, onTap: () => Navigator.pop(dialog, chosen)),
      ],
      child: TimeWheel(value: chosen, onChanged: (time) => setState(() => chosen = time)),
    ),
  ));
}

/// Today, tomorrow, or another day from a calendar that opens under the choices (D69, D74). Days before
/// [today] are off. Other [choices] may stand before the calendar, such as «بعد أسبوع».
class DayField extends StatefulWidget {
  const DayField({super.key, required this.label, required this.day, required this.today, required this.onChanged,
    this.enabled = true, this.below, this.choices});

  final String label;

  /// Null until one is chosen.
  final DateTime? day;
  final DateTime today;

  /// Today and tomorrow when null.
  final List<(String, DateTime)>? choices;
  final ValueChanged<DateTime> onChanged;
  final bool enabled;
  final Widget? below;

  @override
  State<DayField> createState() => _DayFieldState();
}

class _DayFieldState extends State<DayField> {
  final _calendar = GlobalKey();
  bool open = false;

  void _toggle() {
    setState(() => open = !open);
    if (open) _reveal(_calendar);
  }

  void _set(DateTime day) {
    setState(() => open = false);
    widget.onChanged(DateUtils.dateOnly(day));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final today = DateUtils.dateOnly(widget.today);
    final day = widget.day;
    final choices = widget.choices ?? [(strings.today, today),
      (strings.tomorrow, DateTime(today.year, today.month, today.day + 1))];
    final offered = day == null || choices.any((choice) => DateUtils.isSameDay(choice.$2, day));
    Widget chip(String text, bool on, VoidCallback onTap, {IconData? icon}) => Pressable(
      radius: 23, selected: on, onTap: widget.enabled ? onTap : null,
      child: Container(
        height: 46, padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: on ? BoxDecoration(gradient: g.fill, borderRadius: BorderRadius.circular(23))
            : floating(g, radius: 23),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 20, color: on ? g.onBrand : g.brandStrong), const SizedBox(width: 8)],
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(
              color: on ? g.onBrand : g.ink, fontSize: 15.5, fontWeight: FontWeight.w700))),
        ]),
      ));
    return FieldBlock(label: widget.label, below: widget.below, child: Opacity(opacity: widget.enabled ? 1 : 0.5,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (label, value) in choices) chip(label, DateUtils.isSameDay(value, day), () => _set(value)),
          chip(offered ? strings.otherDate : fullDate(day), !offered,
              _toggle, icon: Icons.calendar_month_rounded),
        ]),
        if (open && widget.enabled) Container(
          key: _calendar,
          margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(12), decoration: floating(g),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: MonthCalendar(
              selected: day, today: today, first: today, last: DateTime(2100), onChosen: _set))),
        ),
      ])));
  }
}

/// Morning or evening as the clinic works, from 6 in the morning to 5 in the evening (D69): 6 to 11 is
/// the morning, and 12 to 5 the afternoon.
bool usuallyMorning(int hour12) => hour12 >= 6 && hour12 <= 11;

/// Hour, minute, and morning or evening on three scrolling columns, like a phone alarm (D73). The values
/// above and below fade, and each step ticks and vibrates. Morning or evening follows the hour until it
/// is changed by hand. The parent keeps [value]; a new one from outside turns the wheel.
class TimeWheel extends StatefulWidget {
  const TimeWheel({super.key, required this.value, required this.onChanged, this.enabled = true});

  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;
  final bool enabled;

  @override
  State<TimeWheel> createState() => _TimeWheelState();
}

class _TimeWheelState extends State<TimeWheel> {
  late int hour = _hourOf(widget.value), minute = widget.value.minute;
  late bool morning = widget.value.hour < 12;

  /// A time that breaks the rule was set by hand, so the rule leaves it alone.
  late bool byHand = morning != usuallyMorning(hour);

  static int _hourOf(TimeOfDay time) => time.hour % 12 == 0 ? 12 : time.hour % 12;

  TimeOfDay get _time => TimeOfDay(hour: hour % 12 + (morning ? 0 : 12), minute: minute);

  @override
  void didUpdateWidget(TimeWheel old) {
    super.didUpdateWidget(old);
    if (widget.value == _time) return;
    hour = _hourOf(widget.value);
    minute = widget.value.minute;
    morning = widget.value.hour < 12;
    byHand = morning != usuallyMorning(hour);
  }

  void _change(VoidCallback change) {
    setState(change);
    widget.onChanged(_time);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    return IgnorePointer(ignoring: !widget.enabled, child: Opacity(opacity: widget.enabled ? 1 : 0.5, child: Column(
      mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          decoration: floating(g),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          // The columns keep their size and shrink together only where the window is too narrow.
          child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
            // The clock reads hour then minute from the left, in Arabic as well.
            Directionality(textDirection: TextDirection.ltr, child: Row(mainAxisSize: MainAxisSize.min, children: [
              WheelColumn(key: const ValueKey('wheel-hour'), label: strings.hour, count: 12, index: hour - 1,
                  textOf: (index) => '${index + 1}',
                  onChanged: (index) => _change(() {
                    hour = index + 1;
                    if (!byHand) morning = usuallyMorning(hour);
                  })),
              ExcludeSemantics(child: Text(':', textScaler: TextScaler.noScaling, style: TextStyle(color: g.ink,
                  fontSize: 32, height: 1.2, fontWeight: FontWeight.w700))),
              WheelColumn(key: const ValueKey('wheel-minute'), label: strings.minute, count: 60, index: minute,
                  textOf: (index) => '$index'.padLeft(2, '0'), onChanged: (index) => _change(() => minute = index)),
            ])),
            const SizedBox(width: 6),
            WheelColumn(key: const ValueKey('wheel-period'), label: strings.dayPart, count: 2, index: morning ? 0 : 1,
                width: 88, words: true, textOf: (index) => index == 0 ? strings.morning : strings.evening,
                onChanged: (index) => _change(() { morning = index == 0; byHand = true; })),
          ])),
        ),
        Padding(padding: const EdgeInsetsDirectional.only(top: 6, start: 8), child: Text(
            byHand ? strings.dayPartByHand : strings.dayPartAuto, style: TextStyle(color: g.ink3, fontSize: 13.5))),
      ])));
  }
}

/// One scrolling column of [TimeWheel]. Scrolls by touch, mouse drag, mouse wheel, or the Up and Down
/// keys; a value above or below can be pressed. Screen readers get an adjustable value.
class WheelColumn extends StatefulWidget {
  const WheelColumn({super.key, required this.label, required this.count, required this.index, required this.textOf,
    required this.onChanged, this.width = 72, this.words = false});

  final String label;
  final int count, index;
  final String Function(int index) textOf;
  final ValueChanged<int> onChanged;
  final double width;

  /// Words are smaller than digits, and the chosen one takes the brand colour.
  final bool words;

  @override
  State<WheelColumn> createState() => _WheelColumnState();
}

class _WheelColumnState extends State<WheelColumn> {
  static const _row = 46.0;

  late final _wheel = FixedExtentScrollController(initialItem: widget.index);
  late int _shown = widget.index;
  bool _focused = false, _following = false;

  /// Two values do not repeat; more go round.
  bool get _loops => widget.count > 2;

  @override
  void didUpdateWidget(WheelColumn old) {
    super.didUpdateWidget(old);
    if (widget.index == _shown) return;
    // The value changed elsewhere: follow it without reporting a change.
    final by = _way(widget.index);
    _shown = widget.index;
    _following = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _wheel.hasClients) _wheel.jumpToItem(_wheel.selectedItem + by);
      _following = false;
    });
  }

  /// The shortest way from the shown value to [index].
  int _way(int index) {
    final by = index - _shown;
    if (!_loops) return by;
    final half = widget.count ~/ 2;
    return (by + half) % widget.count - half;
  }

  @override
  void dispose() {
    _wheel.dispose();
    super.dispose();
  }

  void _selected(int item) {
    final index = item % widget.count;
    if (_following || index == _shown) return;
    setState(() => _shown = index);
    HapticFeedback.selectionClick();
    SystemSound.play(SystemSoundType.click);
    widget.onChanged(index);
  }

  void _step(int by) {
    final target = _wheel.selectedItem + by;
    if (by == 0 || (!_loops && (target < 0 || target >= widget.count))) return;
    _wheel.animateToItem(target, duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    Widget item(int index) {
      final away = _way(index).abs();
      final on = away == 0;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _step(_way(index)),
        child: Center(child: Text(widget.textOf(index), maxLines: 1, textScaler: TextScaler.noScaling,
          style: TextStyle(height: 1.2, fontWeight: FontWeight.w700,
              color: on ? (widget.words ? g.brandStrong : g.ink) : g.ink3.withValues(alpha: away == 1 ? 0.65 : 0.3),
              fontSize: widget.words ? (on ? 21 : 16) : (on ? 34 : 23)))),
      );
    }
    String at(int by) => widget.textOf((_shown + by) % widget.count);
    final items = [for (var index = 0; index < widget.count; index++) item(index)];
    return Semantics(
      container: true, slider: true, label: widget.label, value: at(0),
      increasedValue: at(1), decreasedValue: at(-1), onIncrease: () => _step(1), onDecrease: () => _step(-1),
      child: FocusableActionDetector(
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowDown): _StepIntent(1),
          SingleActivator(LogicalKeyboardKey.arrowUp): _StepIntent(-1),
        },
        actions: {_StepIntent: CallbackAction<_StepIntent>(onInvoke: (intent) {
          _step(intent.by);
          return null;
        })},
        child: Container(
          width: widget.width, height: _row * 3,
          foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
              border: _focused ? Border.all(color: g.brand, width: 2.5) : null),
          child: ExcludeSemantics(child: ScrollConfiguration(
            // A mouse drags the wheel as a finger does.
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false,
                dragDevices: PointerDeviceKind.values.toSet()),
            child: ListWheelScrollView.useDelegate(
              controller: _wheel, itemExtent: _row, physics: const FixedExtentScrollPhysics(),
              // Nearly flat, as in the approved design.
              diameterRatio: 100, perspective: 0.0001,
              onSelectedItemChanged: _selected,
              childDelegate: _loops ? ListWheelChildLoopingListDelegate(children: items)
                  : ListWheelChildListDelegate(children: items),
            ),
          )),
        ),
      ),
    );
  }
}

class _StepIntent extends Intent {
  const _StepIntent(this.by);

  final int by;
}
