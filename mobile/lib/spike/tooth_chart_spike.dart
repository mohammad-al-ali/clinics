// Prototype of the patient file's tooth chart (D49), not part of the app yet.
//
// An interactive 2D chart in four steps: the whole mouth at a glance, the quadrant chosen, its
// eight teeth with large touch targets, and the history of the tooth picked. Demo data only.
//   flutter run -d chrome -t lib/spike/tooth_chart_spike.dart
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'kit_spike.dart' show Palette, brands;

void main() => runApp(const ToothChartSpike());

enum ToothState { healthy, done, planned, active, missing }

const _stateLabel = {
  ToothState.healthy: 'سليم', ToothState.done: 'منجز', ToothState.planned: 'مخطط',
  ToothState.active: 'قيد العلاج', ToothState.missing: 'مفقود',
};

/// The four quadrants as the dentist faces the patient: the patient's right is on the viewer's
/// left, and this is never mirrored by right-to-left text.
const _quadrants = <int, List<int>>{
  1: [18, 17, 16, 15, 14, 13, 12, 11],
  2: [21, 22, 23, 24, 25, 26, 27, 28],
  3: [31, 32, 33, 34, 35, 36, 37, 38],
  4: [48, 47, 46, 45, 44, 43, 42, 41],
};
const _quadrantName = {1: 'علوي أيمن', 2: 'علوي أيسر', 3: 'سفلي أيسر', 4: 'سفلي أيمن'};

const _states = <int, ToothState>{
  18: ToothState.missing, 14: ToothState.done, 26: ToothState.done, 27: ToothState.active,
  36: ToothState.done, 44: ToothState.done, 46: ToothState.planned, 47: ToothState.active, 48: ToothState.missing,
};

typedef Event = ({String title, String note, ToothState state});

const _history = <int, List<Event>>{
  46: [
    (title: 'تاج خزفي', note: 'مخطط · 150 \$', state: ToothState.planned),
    (title: 'فحص: نخر في السطح الماضغ', note: '10 أيلول 2026', state: ToothState.healthy),
  ],
  47: [
    (title: 'علاج عصب', note: 'الجلسة 2 من 3', state: ToothState.active),
    (title: 'أشعة', note: '2 تشرين الأول 2026', state: ToothState.healthy),
  ],
  44: [(title: 'حشوة كومبوزيت', note: '12 تشرين الأول 2026', state: ToothState.done)],
  36: [(title: 'حشوة كومبوزيت', note: '3 آب 2026', state: ToothState.done)],
  26: [(title: 'تاج', note: '19 أيار 2026', state: ToothState.done)],
  27: [(title: 'علاج عصب', note: 'الجلسة 1 من 3', state: ToothState.active)],
  14: [(title: 'حشوة', note: '8 كانون الثاني 2026', state: ToothState.done)],
  18: [(title: 'مفقود', note: 'خلع قبل 2024', state: ToothState.missing)],
  48: [(title: 'مفقود', note: 'خلع قبل 2024', state: ToothState.missing)],
};

int _quadrantOf(int tooth) => tooth ~/ 10;

String _toothName(int tooth) {
  const kinds = {1: 'قاطع مركزي', 2: 'قاطع جانبي', 3: 'ناب', 4: 'ضاحك أول', 5: 'ضاحك ثانٍ', 6: 'رحى أولى',
    7: 'رحى ثانية', 8: 'رحى ثالثة'};
  return '${kinds[tooth % 10]} ${_quadrantName[_quadrantOf(tooth)]}';
}

ToothState _stateOf(int tooth) => _states[tooth] ?? ToothState.healthy;

class ToothChartSpike extends StatefulWidget {
  const ToothChartSpike({super.key});

  @override
  State<ToothChartSpike> createState() => _ToothChartSpikeState();
}

class _ToothChartSpikeState extends State<ToothChartSpike> {
  bool dark = false;
  int brand = 0;

  @override
  Widget build(BuildContext context) => ShadApp(
    title: 'مخطط الأسنان',
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    theme: Palette(brands[brand], dark: false).theme,
    darkTheme: Palette(brands[brand], dark: true).theme,
    home: ChartPage(
      palette: Palette(brands[brand], dark: dark),
      brand: brand, onBrand: (v) => setState(() => brand = v), onDark: (v) => setState(() => dark = v),
    ),
  );
}

class ChartPage extends StatefulWidget {
  const ChartPage({super.key, required this.palette, required this.brand, required this.onBrand, required this.onDark});

  final Palette palette;
  final int brand;
  final ValueChanged<int> onBrand;
  final ValueChanged<bool> onDark;

  @override
  State<ChartPage> createState() => _ChartPageState();
}

class _ChartPageState extends State<ChartPage> {
  int tooth = 46;

  Palette get p => widget.palette;

  Color _stateColor(ToothState state) => switch (state) {
    ToothState.done => p.ok,
    ToothState.planned => p.primary,
    ToothState.active => p.warn,
    ToothState.healthy => p.ink3,
    ToothState.missing => p.ink3,
  };

  Color _stateSoft(ToothState state) => switch (state) {
    ToothState.done => p.okSoft,
    ToothState.planned => p.soft,
    ToothState.active => p.warnSoft,
    _ => p.surface,
  };

  @override
  Widget build(BuildContext context) {
    final events = _history[tooth] ?? const <Event>[];
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Stack(children: [
          ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: [
            _top(),
            const SizedBox(height: 12),
            _patient(),
            const SizedBox(height: 12),
            _tabs(),
            const SizedBox(height: 12),
            _chart(),
            const SizedBox(height: 12),
            _detail(events),
          ]),
          PositionedDirectional(start: 20, end: 20, bottom: 16, child: ShadButton(
            width: double.infinity, size: ShadButtonSize.lg,
            leading: const Icon(LucideIcons.plus, size: 18),
            onPressed: () {},
            child: Text('إضافة إجراء للسن $tooth'),
          )),
        ]),
      ))),
    );
  }

  Widget _top() => Row(children: [
    ShadIconButton.outline(icon: const Icon(LucideIcons.chevronRight), onPressed: () {}),
    Expanded(child: Text('ملف المريض', textAlign: TextAlign.center,
        style: TextStyle(color: p.ink, fontSize: 22, fontWeight: FontWeight.w700))),
    ShadIconButton.outline(icon: const Icon(LucideIcons.ellipsis), onPressed: () {}),
  ]);

  Widget _patient() => ShadCard(
    radius: BorderRadius.circular(22), padding: const EdgeInsets.all(14),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 54, height: 54, alignment: Alignment.center,
            decoration: BoxDecoration(color: p.soft, shape: BoxShape.circle),
            child: Text('ن', style: TextStyle(color: p.primary, fontSize: 24, fontWeight: FontWeight.w700, height: 1.2))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('نور سالم', style: TextStyle(color: p.ink, fontSize: 22, fontWeight: FontWeight.w700, height: 1.3)),
          Text('34 سنة · أنثى', style: TextStyle(color: p.ink2, fontSize: 15)),
        ])),
        ShadIconButton.outline(icon: const Icon(LucideIcons.phone), onPressed: () {}),
        const SizedBox(width: 8),
        ShadIconButton.outline(icon: const Icon(LucideIcons.messageCircle), onPressed: () {}),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 6, children: [
        _alert('حساسية البنسلين', const Color(0xffc23a3a), const Color(0xfffbe4e4)),
        _alert('ربو', p.warn, p.warnSoft),
      ]),
    ]),
  );

  Widget _alert(String label, Color fg, Color bg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
    decoration: BoxDecoration(color: p.dark ? fg.withValues(alpha: 0.18) : bg, borderRadius: BorderRadius.circular(999)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(LucideIcons.triangleAlert, size: 15, color: p.dark ? Color.lerp(fg, Colors.white, 0.45) : fg),
      const SizedBox(width: 5),
      Text(label, style: TextStyle(color: p.dark ? Color.lerp(fg, Colors.white, 0.45) : fg, fontSize: 14, fontWeight: FontWeight.w700)),
    ]),
  );

  Widget _tabs() => ShadTabs<String>(
    value: 'teeth',
    tabs: const [
      ShadTab(value: 'summary', child: Text('ملخص')),
      ShadTab(value: 'teeth', child: Text('الأسنان')),
      ShadTab(value: 'visits', child: Text('الزيارات')),
      ShadTab(value: 'account', child: Text('الحساب')),
    ],
  );

  Widget _chart() => ShadCard(
    radius: BorderRadius.circular(22), padding: const EdgeInsets.all(12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('مخطط الأسنان', style: TextStyle(color: p.ink, fontSize: 20, fontWeight: FontWeight.w700, height: 1.4)),
        Text('اضغط على سن لعرض سجله', style: TextStyle(color: p.ink2, fontSize: 14)),
      ])),
      const SizedBox(height: 10),
      _overview(),
      const SizedBox(height: 10),
      _quadrantChips(),
      const SizedBox(height: 10),
      _strip(),
      const SizedBox(height: 10),
      _legend(),
    ]),
  );

  /// The whole mouth at a glance; a tap selects a tooth and brings its quadrant into the strip.
  Widget _overview() => Directionality(textDirection: TextDirection.ltr, child: Container(
    padding: const EdgeInsets.symmetric(vertical: 8),
    decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(14)),
    child: Column(children: [
      _dots([..._quadrants[1]!, ..._quadrants[2]!]),
      const SizedBox(height: 4),
      _dots([..._quadrants[4]!, ..._quadrants[3]!]),
    ]),
  ));

  Widget _dots(List<int> numbers) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
    for (final (i, n) in numbers.indexed) ...[
      if (i == 8) const SizedBox(width: 10),
      Semantics(button: true, label: 'السن $n', child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => tooth = n),
        child: SizedBox(width: 19, height: 26, child: Center(child: Container(
          width: 13, height: 13,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: switch (_stateOf(n)) {
              ToothState.healthy => p.surface,
              ToothState.missing => Colors.transparent,
              final s => _stateColor(s),
            },
            border: Border.all(
              color: n == tooth ? p.ink : _stateOf(n) == ToothState.healthy || _stateOf(n) == ToothState.missing
                  ? p.line : Colors.transparent,
              width: n == tooth ? 2.2 : 1.4,
            ),
          ),
        ))),
      )),
    ],
  ]);

  Widget _quadrantChips() => Row(children: [
    for (final q in [1, 2, 3, 4]) Expanded(child: Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: ShadButton.raw(
        variant: _quadrantOf(tooth) == q ? ShadButtonVariant.primary : ShadButtonVariant.outline,
        size: ShadButtonSize.sm, padding: const EdgeInsets.symmetric(horizontal: 2),
        onPressed: () => setState(() => tooth = q * 10 + 6),
        child: Text('$q ${_quadrantName[q]}', maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5)),
      ),
    )),
  ]);

  /// Eight teeth with 44 px wide targets, left to right as the dentist faces the patient.
  Widget _strip() => Directionality(textDirection: TextDirection.ltr, child: Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [for (final n in _quadrants[_quadrantOf(tooth)]!) _toothCell(n)],
  ));

  Widget _toothCell(int n) {
    final state = _stateOf(n), selected = n == tooth;
    return Semantics(button: true, selected: selected, label: 'السن $n، ${_stateLabel[state]}', child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => tooth = n),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 38, padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: selected ? p.soft : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? p.primary : Colors.transparent, width: 2),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SvgPicture.string(_toothSvg(n, state), width: 30, height: 38),
          const SizedBox(height: 2),
          Text('$n', style: TextStyle(color: selected ? p.primary : p.ink2, fontSize: 16,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w400, height: 1.3)),
          const SizedBox(height: 3),
          Container(width: 7, height: 7, decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: state == ToothState.healthy || state == ToothState.missing ? Colors.transparent : _stateColor(state),
          )),
        ]),
      ),
    ));
  }

  String _toothSvg(int n, ToothState state) {
    String hex(Color c) => '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    final d = n % 10;
    final path = d >= 6
        ? 'M5 9c3-6 9-5 14-3 5-2 11-3 14 3 3 6 1 12 0 17-1 6-2 13-5 13-3 0-3-8-9-8s-6 8-9 8c-3 0-4-7-5-13-1-5-3-11 0-17z'
        : d >= 4
            ? 'M8 8c4-6 12-6 20 0 3 5 1 11 0 16-1 6-2 14-5 14-3 0-3-7-5-7s-2 7-5 7c-3 0-4-8-5-14-1-5-3-11 0-16z'
            : d == 3
                ? 'M11 12c3-7 11-7 14 0 2 6 0 11-1 16-1 6-3 12-6 12s-5-6-6-12c-1-5-3-10-1-16z'
                : 'M9 9c5-5 13-5 18 0 2 4 1 9 0 15-1 8-2 16-5 16-2 0-2-5-4-5s-2 5-4 5c-3 0-4-8-5-16-1-6-2-11 0-15z';
    // A healthy tooth takes its colours from the palette, so it follows the brand colour in both themes.
    final fill = state == ToothState.healthy ? (p.dark ? Color.lerp(p.surface, p.ink, 0.14)! : Colors.white) : _stateSoft(state);
    final line = state == ToothState.healthy ? (p.dark ? Color.lerp(p.surface, p.ink, 0.42)! : Color.lerp(p.line, p.ink3, 0.55)!)
        : state == ToothState.missing ? p.ink3 : _stateColor(state);
    return '<svg width="36" height="44" viewBox="0 0 36 44" fill="none" xmlns="http://www.w3.org/2000/svg">'
        '<path d="$path" fill="${state == ToothState.missing ? 'none' : hex(fill)}" stroke="${hex(line)}" stroke-width="2"'
        '${state == ToothState.missing ? ' stroke-dasharray="3 3"' : ''}/></svg>';
  }

  Widget _legend() => Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
    for (final state in ToothState.values) Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 1),
      decoration: BoxDecoration(
        color: state == ToothState.healthy || state == ToothState.missing ? p.bg : _stateSoft(state),
        borderRadius: BorderRadius.circular(999),
        border: state == ToothState.healthy || state == ToothState.missing ? Border.all(color: p.line) : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: _stateColor(state))),
        const SizedBox(width: 5),
        Text(_stateLabel[state]!, style: TextStyle(color: _stateColor(state), fontSize: 13, fontWeight: FontWeight.w700)),
      ]),
    ),
  ]);

  Widget _detail(List<Event> events) {
    final state = _stateOf(tooth);
    return ShadCard(
      radius: BorderRadius.circular(22), padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(color: state == ToothState.healthy || state == ToothState.missing ? p.bg : _stateSoft(state),
                borderRadius: BorderRadius.circular(999), border: Border.all(color: p.line)),
            child: Text(_stateLabel[state]!, style: TextStyle(color: _stateColor(state), fontSize: 14, fontWeight: FontWeight.w700)),
          ),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('السن $tooth', style: TextStyle(color: p.ink, fontSize: 22, fontWeight: FontWeight.w700, height: 1.3)),
            Text(_toothName(tooth), style: TextStyle(color: p.ink2, fontSize: 14)),
          ]),
        ]),
        const SizedBox(height: 6),
        if (events.isEmpty) Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text('سليم، لا إجراءات مسجلة لهذا السن.', style: TextStyle(color: p.ink2, fontSize: 16)),
        ) else for (final (i, event) in events.indexed) ...[
          if (i > 0) Divider(height: 1, color: p.line),
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
            Text(event.note, style: TextStyle(color: p.ink2, fontSize: 14)),
            const Spacer(),
            Text(event.title, style: TextStyle(color: p.ink, fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(width: 10),
            Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: _stateColor(event.state))),
          ])),
        ],
        const SizedBox(height: 4),
        Row(children: [
          for (final (i, brand) in brands.indexed) Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: InkResponse(
              onTap: () => widget.onBrand(i), radius: 22,
              child: Container(width: 26, height: 26, decoration: BoxDecoration(
                shape: BoxShape.circle, color: Palette(brand, dark: p.dark).primary,
                border: Border.all(color: widget.brand == i ? p.ink : p.line, width: widget.brand == i ? 2.5 : 1),
              )),
            ),
          ),
          const Spacer(),
          Text('داكن', style: TextStyle(color: p.ink2, fontSize: 15)),
          const SizedBox(width: 8),
          ShadSwitch(value: p.dark, onChanged: widget.onDark),
        ]),
      ]),
    );
  }
}
