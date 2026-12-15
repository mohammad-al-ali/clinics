import 'package:material_ui/material_ui.dart';

import 'l10n/strings.dart';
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

const _weekdays = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

/// «الثلاثاء 15/12/2026»: the weekday and a numeric day, month, and year (D68).
String fullDate(DateTime day) => '${_weekdays[day.weekday - 1]} ${longDate(day)}';

/// «15/12/2026», for dates without a weekday, such as a birth date.
String longDate(DateTime day) =>
    '${'${day.day}'.padLeft(2, '0')}/${'${day.month}'.padLeft(2, '0')}/${day.year}';

Future<T?> open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(GlassPageRoute(builder: (_) => page));

class ReadingColumn extends StatelessWidget {
  const ReadingColumn({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListView(padding: const EdgeInsets.all(20), children: children),
      ),
    ),
  );
}

/// Centers page content and caps it at the widest supported reading width.
class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.padding, required this.child});

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 1200),
    child: Padding(padding: padding, child: child),
  ));
}

class Surface extends StatelessWidget {
  const Surface({super.key, required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => GlassSurface(padding: padding, child: child);
}

/// A round icon button for use on a [PageHeader].
class HeaderAction extends StatelessWidget {
  const HeaderAction({super.key, required this.tooltip, required this.icon, required this.onPressed});

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return IconButton(
      tooltip: tooltip, icon: Icon(icon), onPressed: onPressed,
      style: IconButton.styleFrom(backgroundColor: g.onBrand, foregroundColor: g.fillEnd,
        minimumSize: const Size(44, 44)),
    );
  }
}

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
  Widget build(BuildContext context) => const Tag('ناقص', tone: GlassTone.warn);
}
