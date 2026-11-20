import 'package:flutter/material.dart';

import 'theme.dart';

String displayTime(BuildContext context, DateTime at) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(at), alwaysUse24HourFormat: true,
    );

const _months = ['كانون الثاني', 'شباط', 'آذار', 'نيسان', 'أيار', 'حزيران', 'تموز', 'آب', 'أيلول',
  'تشرين الأول', 'تشرين الثاني', 'كانون الأول'];
const _weekdays = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

/// «الجمعة، 20 تشرين الثاني 2026»: the month names used in Syria and Iraq, and Western digits
/// as everywhere else in the app. The server's assistant answers use the same names.
String fullDate(DateTime day) => '${_weekdays[day.weekday - 1]}، ${day.day} ${_months[day.month - 1]} ${day.year}';

/// «12 نيسان 1992», for dates without a weekday, such as a birth date.
String longDate(DateTime day) => '${day.day} ${_months[day.month - 1]} ${day.year}';

Future<T?> open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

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
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
      boxShadow: cardShadow),
    child: Material(type: MaterialType.transparency,
      child: Padding(padding: padding, child: child)),
  );
}

class HeaderAction extends StatelessWidget {
  const HeaderAction({super.key, required this.tooltip, required this.icon, required this.onPressed});

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip, icon: Icon(icon), onPressed: onPressed,
    style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: primary,
      minimumSize: const Size(44, 44)),
  );
}

/// A small rounded label, such as a status or a reason. Never color alone: it always has text.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.icon, this.background = neutralSoft, this.foreground = neutralText,
    this.border});

  final String text;
  final IconData? icon;
  final Color background;
  final Color foreground;
  final Color? border;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999),
        border: border == null ? null : Border.all(color: border!)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 14, color: foreground), const SizedBox(width: 4)],
        Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: foreground, fontSize: 12, fontWeight: FontWeight.w700))),
      ]),
    ),
  );
}

/// «ناقص»: sex or birth date is missing, as after a quick booking (D24).
class IncompleteTag extends StatelessWidget {
  const IncompleteTag({super.key});

  @override
  Widget build(BuildContext context) => const Tag('ناقص', background: cautionSoft, foreground: caution,
      border: Color(0xfff5c27a));
}
