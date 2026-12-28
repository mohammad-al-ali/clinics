import 'package:material_ui/material_ui.dart';

import 'l10n/app_strings.dart';
import 'theme.dart';

/// «1:30» of a twelve-hour clock, as on the time wheel. Show it with [dayPart] (D76).
String clockDigits(TimeOfDay time) =>
    '${time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod}:${'${time.minute}'.padLeft(2, '0')}';

/// «صباحًا» before noon, otherwise «مساءً».
String dayPart(BuildContext context, TimeOfDay time) =>
    time.hour < 12 ? Strings.of(context).morning : Strings.of(context).evening;

/// «1:30 مساءً», the one way the app writes a time in a line of text.
String clockText(BuildContext context, TimeOfDay time) => '${clockDigits(time)} ${dayPart(context, time)}';

String displayTime(BuildContext context, DateTime at) => clockText(context, TimeOfDay.fromDateTime(at));

List<String> get _weekdays => [
  appStrings.weekdayMonday, appStrings.weekdayTuesday, appStrings.weekdayWednesday, appStrings.weekdayThursday,
  appStrings.weekdayFriday, appStrings.weekdaySaturday, appStrings.weekdaySunday,
];

/// «الثلاثاء 15/12/2026»: the weekday and a numeric day, month, and year (D68).
String fullDate(DateTime day) => '${_weekdays[day.weekday - 1]} ${longDate(day)}';

/// «15/12/2026», for dates without a weekday, such as a birth date.
String longDate(DateTime day) =>
    '${'${day.day}'.padLeft(2, '0')}/${'${day.month}'.padLeft(2, '0')}/${day.year}';

Future<T?> open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(GlassPageRoute(builder: (_) => page));

/// A small rounded label, such as a status or a reason. Never color alone: it always has text.
/// The [tone] sets its colours in both themes.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.icon, this.tone = GlassTone.neutral});

  final String text;
  final IconData? icon;
  final GlassTone tone;

  @override
  Widget build(BuildContext context) => GlassTag(text, icon: icon, tone: tone);
}

/// «ناقص»: sex or birth date is missing, as after a quick booking (D24).
class IncompleteTag extends StatelessWidget {
  const IncompleteTag({super.key});

  @override
  Widget build(BuildContext context) => Tag(Strings.of(context).incompleteTag, tone: GlassTone.warn);
}
