// Colour comparison for the owner (D62), not part of the app.
//
// The same screen twice: «النموذج», the stronger colours of the staff prototype (each brand with its
// own chroma), and «الزجاج», the app's current tokens (one low chroma for every hue, with the glass
// gradient on the header). Light and dark, five brand colours. Demo data only:
//   flutter run -d chrome -t lib/spike/colors_spike.dart
import 'package:glass_ui/glass_ui.dart' show GlassTokens;
import 'package:material_ui/material_ui.dart';

import 'kit_spike.dart' show Palette, brands;

void main() => runApp(const ColorsSpike());

/// Everything the sample screen paints with.
typedef Scheme = ({Color bg, Color bgEnd, Color surface, Color ink, Color ink2, Color primary, Color soft,
  List<Color> hero, Color onHero, Color ok, Color okSoft, Color warn, Color warnSoft});

Scheme prototype(int brand, bool dark) {
  final p = Palette(brands[brand], dark: dark);
  return (bg: p.bg, bgEnd: Color.lerp(p.bg, p.soft, dark ? 0.25 : 0.6)!, surface: p.surface, ink: p.ink,
    ink2: p.ink2, primary: p.primary, soft: p.soft, hero: [p.hero, Color.lerp(p.hero, Colors.black, 0.12)!],
    onHero: Colors.white, ok: p.ok, okSoft: p.okSoft, warn: p.warn, warnSoft: p.warnSoft);
}

Scheme glass(int brand, bool dark) {
  final g = GlassTokens.from(brightness: dark ? Brightness.dark : Brightness.light, hue: brands[brand].hue);
  return (bg: g.background, bgEnd: Color.lerp(g.background, g.brandSoft, dark ? 0.25 : 0.6)!, surface: g.surface,
    ink: g.ink, ink2: g.ink2, primary: dark ? g.brand : g.brandStrong, soft: g.brandSoft,
    hero: [g.fillStart, g.fillEnd], onHero: g.onBrand, ok: g.ok, okSoft: g.okSoft, warn: g.warn,
    warnSoft: g.warnSoft);
}

class ColorsSpike extends StatefulWidget {
  const ColorsSpike({super.key});

  @override
  State<ColorsSpike> createState() => _ColorsSpikeState();
}

class _ColorsSpikeState extends State<ColorsSpike> {
  bool dark = false;
  int brand = 0, shown = 0;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(fontFamily: 'Tajawal', brightness: dark ? Brightness.dark : Brightness.light),
    home: Scaffold(
      backgroundColor: dark ? const Color(0xff0b0d12) : const Color(0xffeceef2),
      body: SafeArea(child: LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 760;
        final controls = _controls(wide);
        final a = _Sample(title: 'النموذج', scheme: prototype(brand, dark));
        final b = _Sample(title: 'الزجاج', scheme: glass(brand, dark));
        return Column(children: [
          controls,
          Expanded(child: wide
              ? Row(children: [Expanded(child: a), Expanded(child: b)])
              : shown == 0 ? a : b),
        ]);
      })),
    ),
  );

  Widget _controls(bool wide) {
    final ink = dark ? Colors.white : Colors.black87;
    return Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 6), child: Wrap(
      spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (!wide) SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [ButtonSegment(value: 0, label: Text('النموذج')), ButtonSegment(value: 1, label: Text('الزجاج'))],
          selected: {shown},
          onSelectionChanged: (v) => setState(() => shown = v.first),
        ),
        for (final (i, b) in brands.indexed) Tooltip(message: b.name, child: InkResponse(
          onTap: () => setState(() => brand = i), radius: 22,
          child: Container(width: 30, height: 30, decoration: BoxDecoration(shape: BoxShape.circle,
              color: Palette(b, dark: dark).hero,
              border: Border.all(color: brand == i ? ink : Colors.transparent, width: 2.5))),
        )),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text('داكن', style: TextStyle(color: ink, fontSize: 16)),
          Switch(value: dark, onChanged: (v) => setState(() => dark = v)),
        ]),
      ],
    ));
  }
}

/// A small screen in the floating style: a coloured header, count tiles, cards, the main pill.
class _Sample extends StatelessWidget {
  const _Sample({required this.title, required this.scheme});

  final String title;
  final Scheme scheme;

  BoxDecoration _card(Scheme s, {bool selected = false}) => BoxDecoration(
    color: s.surface, borderRadius: BorderRadius.circular(24),
    border: Border.all(width: 2, color: selected ? s.primary : Colors.transparent),
    boxShadow: [BoxShadow(color: s.primary.withValues(alpha: 0.12), blurRadius: 28, offset: const Offset(0, 12))],
  );

  @override
  Widget build(BuildContext context) {
    final s = scheme;
    return Container(
      margin: const EdgeInsets.all(8),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [s.bg, s.bgEnd])),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 100), children: [
          Text(title, style: TextStyle(color: s.ink2, fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(26),
                gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: s.hero),
                boxShadow: [BoxShadow(color: s.hero.first.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10))]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('مواعيد العيادة', style: TextStyle(color: s.onHero, fontSize: 26, fontWeight: FontWeight.w700)),
              Text('الخميس، 3 كانون الأول', style: TextStyle(color: s.onHero.withValues(alpha: 0.85), fontSize: 16)),
              const SizedBox(height: 12),
              Row(children: [
                for (final (i, d) in const ['س', 'ح', 'ن', 'ث', 'ر', 'خ', 'ج'].indexed) Expanded(child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2), padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
                      color: i == 5 ? s.onHero : s.onHero.withValues(alpha: 0.12)),
                  child: Column(children: [
                    Text(d, style: TextStyle(color: i == 5 ? s.hero.last : s.onHero, fontSize: 13)),
                    Text('${28 + i > 30 ? i - 2 : 28 + i}', style: TextStyle(
                        color: i == 5 ? s.hero.last : s.onHero, fontSize: 16, fontWeight: FontWeight.w700)),
                  ]),
                )),
              ]),
            ]),
          ),
          const SizedBox(height: 14),
          Row(children: [
            for (final (i, t) in [('الكل', '8', Icons.event_note_rounded, const Color(0xff4c9ff0)),
              ('وصلوا', '3', Icons.check_circle_rounded, const Color(0xff27bfae)),
              ('ينتظرون', '5', Icons.schedule_rounded, const Color(0xfff2ae2e))].indexed) Expanded(child: Container(
              margin: EdgeInsetsDirectional.only(end: i < 2 ? 10 : 0),
              padding: const EdgeInsets.all(12),
              decoration: _card(s, selected: i == 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(t.$3, color: t.$4, size: 28),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: Text(t.$1, style: TextStyle(color: s.ink2, fontSize: 15))),
                  Text(t.$2, style: TextStyle(color: s.ink, fontSize: 20, fontWeight: FontWeight.w700)),
                ]),
              ]),
            )),
          ]),
          const SizedBox(height: 14),
          for (final (name, time, arrived) in const [('رنا يوسف', '09:30', true), ('سامر خليل', '10:15', false),
            ('ليلى حسن', '11:00', false)]) Container(
            margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(14), decoration: _card(s),
            child: Row(children: [
              Container(width: 58, padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(color: s.soft, borderRadius: BorderRadius.circular(16)),
                  child: Text(time, textAlign: TextAlign.center,
                      style: TextStyle(color: s.primary, fontSize: 16, fontWeight: FontWeight.w700))),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: TextStyle(color: s.ink, fontSize: 19, fontWeight: FontWeight.w700)),
                Text('تنظيف وفحص', style: TextStyle(color: s.ink2, fontSize: 15)),
              ])),
              Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(color: arrived ? s.okSoft : s.warnSoft, borderRadius: BorderRadius.circular(999)),
                  child: Text(arrived ? 'وصل' : 'ينتظر', style: TextStyle(color: arrived ? s.ok : s.warn,
                      fontSize: 13, fontWeight: FontWeight.w700))),
            ]),
          ),
        ]),
        PositionedDirectional(start: 24, end: 24, bottom: 16, child: Container(
          height: 58,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(999),
              gradient: LinearGradient(colors: s.hero),
              boxShadow: [BoxShadow(color: s.hero.first.withValues(alpha: 0.38), blurRadius: 24, offset: const Offset(0, 10))]),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.add_rounded, color: s.onHero),
            const SizedBox(width: 8),
            Text('موعد جديد', style: TextStyle(color: s.onHero, fontSize: 19, fontWeight: FontWeight.w700)),
          ]),
        )),
      ]),
    );
  }
}
