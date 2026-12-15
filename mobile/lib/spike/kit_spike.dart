// Trial of a ready-made component kit (D54), not part of the app.
//
// The home screen from the Figma file, built with shadcn_ui components, fl_chart charts and
// flutter_animate motion, in Arabic, with light and dark themes and a brand colour chosen at
// run time. Run it alone:
//   flutter run -d chrome -t lib/spike/kit_spike.dart
import 'package:fl_chart/fl_chart.dart';
import 'package:glass_ui/glass_ui.dart' show oklch;
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() => runApp(const KitSpike());

typedef Brand = ({String name, double hue, double chroma});

/// The brand colours a user may pick. Each is one OKLCH hue and chroma; every other colour of
/// both themes is derived from it.
const brands = <Brand>[
  (name: 'أزرق ملكي', hue: 266, chroma: 0.20),
  (name: 'أخضر زمردي', hue: 165, chroma: 0.10),
  (name: 'بنفسجي', hue: 300, chroma: 0.18),
  (name: 'وردي', hue: 8, chroma: 0.17),
  (name: 'فيروزي', hue: 205, chroma: 0.09),
];

class Palette {
  Palette(Brand brand, {required this.dark})
      : bg = dark ? oklch(0.16, 0.03, brand.hue) : oklch(0.972, 0.006, brand.hue),
        surface = dark ? oklch(0.21, 0.035, brand.hue) : Colors.white,
        ink = dark ? oklch(0.96, 0.01, brand.hue) : oklch(0.22, 0.03, brand.hue),
        ink2 = dark ? oklch(0.80, 0.025, brand.hue) : oklch(0.45, 0.03, brand.hue),
        ink3 = dark ? oklch(0.66, 0.03, brand.hue) : oklch(0.58, 0.025, brand.hue),
        line = dark ? oklch(0.30, 0.035, brand.hue) : oklch(0.92, 0.012, brand.hue),
        primary = dark ? oklch(0.78, brand.chroma * 0.65, brand.hue) : oklch(0.46, brand.chroma, brand.hue),
        soft = dark ? oklch(0.30, brand.chroma * 0.45, brand.hue) : oklch(0.94, brand.chroma * 0.22, brand.hue),
        hero = oklch(dark ? 0.50 : 0.46, brand.chroma, brand.hue),
        ok = dark ? const Color(0xff4bddae) : const Color(0xff0b8f69),
        okSoft = dark ? const Color(0xff12372e) : const Color(0xffddf5ec),
        warn = dark ? const Color(0xfff0b95a) : const Color(0xff9a6408),
        warnSoft = dark ? const Color(0xff3a2c12) : const Color(0xfffbefd5);

  final bool dark;
  final Color bg, surface, ink, ink2, ink3, line, primary, soft, hero, ok, okSoft, warn, warnSoft;

  ShadThemeData get theme => ShadThemeData(
    brightness: dark ? Brightness.dark : Brightness.light,
    radius: const BorderRadius.all(Radius.circular(14)),
    textTheme: ShadTextTheme(family: 'Tajawal'),
    colorScheme: ShadColorScheme(
      background: bg, foreground: ink,
      card: surface, cardForeground: ink,
      popover: surface, popoverForeground: ink,
      primary: dark ? primary : hero, primaryForeground: dark ? bg : Colors.white,
      secondary: soft, secondaryForeground: primary,
      muted: line, mutedForeground: ink2,
      accent: soft, accentForeground: ink,
      destructive: const Color(0xffd64545), destructiveForeground: Colors.white,
      border: line, input: line, ring: primary, selection: soft,
    ),
  );
}

class KitSpike extends StatefulWidget {
  const KitSpike({super.key});

  @override
  State<KitSpike> createState() => _KitSpikeState();
}

class _KitSpikeState extends State<KitSpike> {
  bool dark = false;
  int brand = 0;

  @override
  Widget build(BuildContext context) => ShadApp(
    title: 'تجربة مكتبة الواجهات',
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    theme: Palette(brands[brand], dark: false).theme,
    darkTheme: Palette(brands[brand], dark: true).theme,
    home: HomeSpike(
      palette: Palette(brands[brand], dark: dark),
      brand: brand,
      onBrand: (value) => setState(() => brand = value),
      onDark: (value) => setState(() => dark = value),
    ),
  );
}

typedef _Row = ({String time, String name, String reason, String status});

const _rows = <_Row>[
  (time: '09:30', name: 'نور سالم', reason: 'تنظيف', status: 'وصلت'),
  (time: '10:15', name: 'عمر عادل', reason: 'فحص', status: 'بالانتظار'),
  (time: '11:00', name: 'ليلى حداد', reason: 'حشوة، السن 36', status: 'التالي'),
  (time: '12:30', name: 'رنا يوسف', reason: 'متابعة تقويم', status: 'بالانتظار'),
  (time: '13:15', name: 'سامر خوري', reason: 'علاج عصب', status: 'بالانتظار'),
];

class HomeSpike extends StatefulWidget {
  const HomeSpike({super.key, required this.palette, required this.brand, required this.onBrand,
    required this.onDark});

  final Palette palette;
  final int brand;
  final ValueChanged<int> onBrand;
  final ValueChanged<bool> onDark;

  @override
  State<HomeSpike> createState() => _HomeSpikeState();
}

class _HomeSpikeState extends State<HomeSpike> {
  String filter = 'all';

  Palette get p => widget.palette;

  /// One page-load sequence: sections rise in order. Skipped when the system asks for less motion.
  Widget _appear(int order, Widget child) => MediaQuery.disableAnimationsOf(context)
      ? child
      : child.animate(delay: (70 * order).ms).fadeIn(duration: 320.ms)
          .slideY(begin: 0.06, end: 0, duration: 320.ms, curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    final shown = _rows.where((row) => filter == 'all' || (filter == 'waiting') == (row.status != 'وصلت')).toList();
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Stack(children: [
          ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 116), children: [
            _appear(0, _header()),
            const SizedBox(height: 12),
            _appear(1, _appearance()),
            const SizedBox(height: 14),
            _appear(2, _hero()),
            const SizedBox(height: 14),
            _appear(3, _stats()),
            const SizedBox(height: 18),
            _appear(4, _day(shown)),
            const SizedBox(height: 18),
            _appear(5, _week()),
          ]),
          PositionedDirectional(start: 20, end: 20, bottom: 16, child: _nav()),
        ]),
      ))),
    );
  }

  Widget _header() => Row(children: [
    Container(
      width: 44, height: 44, alignment: Alignment.center,
      decoration: BoxDecoration(color: p.soft, shape: BoxShape.circle),
      child: Text('س', style: TextStyle(color: p.primary, fontWeight: FontWeight.w700, fontSize: 20, height: 1.2)),
    ),
    const SizedBox(width: 12),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('صباح الخير', style: TextStyle(color: p.ink2, fontSize: 14, height: 1.3)),
      Text('د. سامر الخطيب', style: TextStyle(color: p.ink, fontSize: 22, fontWeight: FontWeight.w700, height: 1.3)),
    ])),
    ShadIconButton.outline(icon: const Icon(LucideIcons.bell), onPressed: () {}),
  ]);

  /// Trial-only controls: the brand colour and the theme, as the user setting will offer them.
  Widget _appearance() => Row(children: [
    for (var i = 0; i < brands.length; i++) Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Semantics(button: true, selected: widget.brand == i, label: brands[i].name, child: Tooltip(
        message: brands[i].name,
        child: InkResponse(
          onTap: () => widget.onBrand(i),
          radius: 24,
          child: Container(
            width: 30, height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: oklch(p.dark ? 0.70 : 0.50, brands[i].chroma, brands[i].hue),
              border: Border.all(color: widget.brand == i ? p.ink : p.line, width: widget.brand == i ? 2.5 : 1),
            ),
          ),
        ),
      )),
    ),
    const Spacer(),
    Text('داكن', style: TextStyle(color: p.ink2, fontSize: 15)),
    const SizedBox(width: 8),
    ShadSwitch(value: p.dark, onChanged: widget.onDark),
  ]);

  Widget _hero() => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Container(
      color: p.hero,
      child: Stack(children: [
        PositionedDirectional(end: -50, top: -60, child: _bubble(150)),
        PositionedDirectional(end: 60, bottom: -40, child: _bubble(90)),
        Padding(padding: const EdgeInsets.all(16), child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999)),
              child: const Text('الموعد التالي بعد 25 دقيقة', style: TextStyle(color: Colors.white, fontSize: 13)),
            ),
            const Text('ليلى حداد', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700, height: 1.5)),
            Text('11:00، حشوة، السن 36', style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 15)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ShadButton(
                size: ShadButtonSize.sm, backgroundColor: Colors.white, foregroundColor: p.hero,
                leading: const Icon(LucideIcons.check, size: 16), onPressed: () {},
                child: const Text('وصلت'),
              ),
              ShadButton.ghost(
                size: ShadButtonSize.sm, foregroundColor: Colors.white, onPressed: () {},
                child: const Text('فتح الملف'),
              ),
            ]),
          ])),
          const SizedBox(width: 8),
          SvgPicture.string(_tooth, width: 88, height: 100),
        ])),
      ]),
    ),
  );

  Widget _bubble(double size) => Container(width: size, height: size,
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), shape: BoxShape.circle));

  Widget _stats() => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Expanded(child: _tile('مواعيد اليوم', '8', SizedBox(height: 30, child: BarChart(BarChartData(
      alignment: BarChartAlignment.spaceBetween, maxY: 26,
      titlesData: const FlTitlesData(show: false), gridData: const FlGridData(show: false),
      borderData: FlBorderData(show: false), barTouchData: const BarTouchData(enabled: false),
      barGroups: [
        for (final (i, value) in [18.0, 26.0, 14.0, 22.0, 12.0, 16.0, 10.0].indexed)
          BarChartGroupData(x: i, barRods: [BarChartRodData(toY: value, width: 7,
              color: i == 1 ? p.primary : p.soft, borderRadius: BorderRadius.circular(3))]),
      ],
    ))))),
    const SizedBox(width: 10),
    Expanded(child: _tile('بالانتظار', '3', SizedBox(height: 30, child: Stack(children: [
      for (final (i, face) in [('ل', p.ok, p.okSoft), ('ع', p.primary, p.soft), ('ر', p.warn, p.warnSoft)].indexed)
        PositionedDirectional(start: i * 18.0, child: Container(
          width: 28, height: 28, alignment: Alignment.center,
          decoration: BoxDecoration(color: face.$3, shape: BoxShape.circle,
              border: Border.all(color: p.surface, width: 2)),
          child: Text(face.$1, style: TextStyle(color: face.$2, fontSize: 13, fontWeight: FontWeight.w700, height: 1.2)),
        )),
    ])))),
    const SizedBox(width: 10),
    Expanded(child: _tile('مقبوض اليوم', '450 \$', SizedBox(height: 30, child: LineChart(LineChartData(
      minY: 0, maxY: 10,
      titlesData: const FlTitlesData(show: false), gridData: const FlGridData(show: false),
      borderData: FlBorderData(show: false), lineTouchData: const LineTouchData(enabled: false),
      lineBarsData: [LineChartBarData(
        spots: const [FlSpot(0, 2), FlSpot(1, 3.5), FlSpot(2, 3), FlSpot(3, 6), FlSpot(4, 5), FlSpot(5, 8), FlSpot(6, 8.6)],
        isCurved: true, color: p.ok, barWidth: 2.4, dotData: const FlDotData(show: false),
        belowBarData: BarAreaData(show: true, color: p.ok.withValues(alpha: 0.14)),
      )],
    ))))),
  ]));

  Widget _tile(String label, String value, Widget drawing) => ShadCard(
    padding: const EdgeInsets.all(12), radius: BorderRadius.circular(18),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink2, fontSize: 13)),
      // Numbers and currency read left to right even inside Arabic text.
      Directionality(textDirection: TextDirection.ltr, child: Text(value,
          style: TextStyle(color: p.ink, fontSize: 24, fontWeight: FontWeight.w700, height: 1.4))),
      const SizedBox(height: 4),
      drawing,
    ]),
  );

  Widget _day(List<_Row> rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Row(children: [
      Expanded(child: Text('جدول اليوم', style: TextStyle(color: p.ink, fontSize: 20, fontWeight: FontWeight.w700))),
      ShadButton.link(size: ShadButtonSize.sm, onPressed: () {}, child: const Text('عرض الكل')),
    ]),
    const SizedBox(height: 6),
    ShadTabs<String>(
      value: filter,
      onChanged: (value) => setState(() => filter = value),
      tabs: const [
        ShadTab(value: 'all', child: Text('الكل')),
        ShadTab(value: 'waiting', child: Text('بالانتظار')),
        ShadTab(value: 'arrived', child: Text('وصلوا')),
      ],
    ),
    const SizedBox(height: 10),
    ShadCard(
      padding: EdgeInsets.zero, radius: BorderRadius.circular(20), clipBehavior: Clip.antiAlias,
      child: Column(children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
          _appointment(row),
        ],
        if (rows.isEmpty) Padding(padding: const EdgeInsets.all(20),
            child: Text('لا مواعيد بهذه الحالة اليوم.', style: TextStyle(color: p.ink2, fontSize: 15))),
      ]),
    ),
  ]);

  Widget _appointment(_Row row) {
    final next = row.status == 'التالي';
    final (fg, bg) = switch (row.status) {
      'وصلت' => (p.ok, p.okSoft),
      'التالي' => (p.primary, p.surface),
      _ => (p.warn, p.warnSoft),
    };
    return Container(
      color: next ? p.soft : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        Directionality(textDirection: TextDirection.ltr, child: Text(row.time, style: TextStyle(
            color: next ? p.primary : p.ink2, fontSize: 17, fontWeight: FontWeight.w700))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(row.name, style: TextStyle(color: p.ink, fontSize: 17, fontWeight: FontWeight.w700, height: 1.4)),
          Text(row.reason, style: TextStyle(color: p.ink2, fontSize: 14, height: 1.4)),
        ])),
        ShadBadge(backgroundColor: bg, hoverBackgroundColor: bg, foregroundColor: fg, child: Text(row.status)),
      ]),
    );
  }

  Widget _week() {
    // fl_chart draws x from left to right and does not mirror for RTL, so the week is given
    // in reverse: Saturday ends up on the right, where an Arabic reader starts.
    const days = ['ج', 'خ', 'ر', 'ث', 'ن', 'ح', 'س'];
    const counts = [0.0, 8.0, 5.0, 11.0, 7.0, 9.0, 6.0];
    return ShadCard(
      radius: BorderRadius.circular(20),
      title: const Text('مواعيد الأسبوع'),
      description: const Text('46 موعدًا هذا الأسبوع، أكثر من الأسبوع الماضي بـ 6.'),
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: SizedBox(height: 150, child: BarChart(BarChartData(
          maxY: 12, alignment: BarChartAlignment.spaceAround,
          gridData: FlGridData(drawVerticalLine: false, horizontalInterval: 4,
              getDrawingHorizontalLine: (_) => FlLine(color: p.line, strokeWidth: 1)),
          borderData: FlBorderData(show: false),
          barTouchData: const BarTouchData(enabled: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(), rightTitles: const AxisTitles(), leftTitles: const AxisTitles(),
            bottomTitles: AxisTitles(sideTitles: SideTitles(
              showTitles: true, reservedSize: 28,
              getTitlesWidget: (value, meta) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(days[value.toInt()], style: TextStyle(color: p.ink2, fontSize: 14)),
              ),
            )),
          ),
          barGroups: [
            for (final (i, value) in counts.indexed)
              BarChartGroupData(x: i, barRods: [BarChartRodData(
                toY: value, width: 18, color: i == 1 ? p.primary : p.soft,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
              )]),
          ],
        ))),
      ),
    );
  }

  Widget _nav() => Container(
    height: 64,
    padding: const EdgeInsets.symmetric(horizontal: 18),
    decoration: BoxDecoration(
      color: p.surface, borderRadius: BorderRadius.circular(32), border: Border.all(color: p.line),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: p.dark ? 0.45 : 0.10), blurRadius: 28,
          offset: const Offset(0, 10))],
    ),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      _navItem(LucideIcons.house, 'الرئيسية', true),
      _navItem(LucideIcons.calendar, 'المواعيد', false),
      Semantics(button: true, label: 'موعد جديد', child: InkResponse(
        onTap: () {},
        child: Container(width: 48, height: 48,
            decoration: BoxDecoration(color: p.hero, shape: BoxShape.circle),
            child: const Icon(LucideIcons.plus, color: Colors.white)),
      )),
      _navItem(LucideIcons.users, 'المرضى', false),
      _navItem(LucideIcons.layoutGrid, 'المزيد', false),
    ]),
  );

  Widget _navItem(IconData icon, String label, bool selected) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(icon, size: 22, color: selected ? p.primary : p.ink3),
      Text(label, style: TextStyle(color: selected ? p.primary : p.ink3, fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w400, height: 1.5)),
    ],
  );
}

/// An original drawing, not a licensed asset. Replace it with final artwork.
const _tooth = '''
<svg width="92" height="104" viewBox="0 0 92 104" fill="none" xmlns="http://www.w3.org/2000/svg">
<path d="M46 14C33 6 12 9 12 32c0 14 6 20 9 36 2 12 5 26 12 26 8 0 6-22 13-22s5 22 13 22c7 0 10-14 12-26 3-16 9-22 9-36C80 9 59 6 46 14z" fill="#FFFFFF"/>
<path d="M46 14c9-5 22-6 29 2 6 7 5 18 2 27-2 7-5 13-6 21-2 12-4 30-11 30 5-6 6-20 8-30 2-9 6-15 7-24 2-12-4-22-16-24-5-1-9 0-13-2z" fill="#DCE6FF"/>
<path d="M80 6l2.2 5.8L88 14l-5.8 2.2L80 22l-2.2-5.8L72 14l5.8-2.2z" fill="#FFD66B"/>
<path d="M10 72l1.5 4 4 1.5-4 1.5-1.5 4-1.5-4-4-1.5 4-1.5z" fill="#FFFFFF" fill-opacity="0.85"/>
<circle cx="74" cy="82" r="12" fill="#12B886"/>
<path d="M68.5 82l4 4 7-8" stroke="#FFFFFF" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''';
