import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'brand_mark.dart';

import 'clinic.dart';
import 'floating.dart';
import 'l10n/app_strings.dart';
import 'theme.dart';

// The pieces that make up a screen of the approved design (D65): the brand header with the account
// photo, the coloured tiles that overlap it, and the rows and states used below it.

extension StringsContext on BuildContext {
  /// The interface texts in the user's language (D66).
  Strings get strings => Strings.of(this);
}

/// The side margin for the available width.
double pageGutter(double width) => switch (windowClass(width)) {
  WindowClass.compact => 16, WindowClass.medium => 24, WindowClass.expanded => 32,
};

/// A scrolling page under a brand header. [overlap] sits half on the header, half below it.
class HeaderPage extends StatelessWidget {
  const HeaderPage({super.key, required this.header, required this.children, this.overlap, this.maxWidth = 1200,
    this.bodyGutter, this.watermark = false});

  /// A large faint tooth, tilted, behind the header: it breaks the flat colour of the home page.
  final bool watermark;

  final Widget header;
  final Widget? overlap;
  final List<Widget> children;
  final double maxWidth;

  /// A side margin for [children] alone, instead of the page's. A tab that needs the full width, such as the
  /// tooth chart on a phone, takes less and pads the rest of its content itself.
  final double? bodyGutter;

  /// How far [overlap] rises into the header.
  static const _rise = 46.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final g = context.glass;
    final gutter = pageGutter(box.maxWidth);
    Widget column(EdgeInsets padding, Widget child) => Center(child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth), child: Padding(padding: padding, child: child)));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // White clock and battery over the brand colour.
      value: SystemUiOverlayStyle.light,
      child: ListView(padding: EdgeInsets.zero, children: [
        _Overlap(by: _rise, children: [
          DecoratedBox(
            decoration: BoxDecoration(gradient: g.fill,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(34))),
            child: Stack(children: [
              if (watermark) Positioned.fill(child: ClipRRect(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(34)),
                child: OverflowBox(maxWidth: double.infinity, maxHeight: double.infinity,
                  alignment: const AlignmentDirectional(1.25, -0.1),
                  child: Transform.rotate(angle: -0.38,
                      child: ToothShape(size: 300, color: g.onBrand.withValues(alpha: 0.09)))),
              )),
              SafeArea(bottom: false, child: column(
                EdgeInsets.fromLTRB(gutter, 14, gutter, overlap == null ? 22 : 18 + _rise),
                IconTheme.merge(data: IconThemeData(color: g.onBrand), child: DefaultTextStyle.merge(
                    style: TextStyle(color: g.onBrand), child: header)),
              )),
            ]),
          ),
          if (overlap case final child?) column(EdgeInsets.symmetric(horizontal: gutter), child),
        ]),
        SafeArea(top: false, child: column(
            EdgeInsets.fromLTRB(bodyGutter ?? gutter, overlap == null ? 16 : 0, bodyGutter ?? gutter, 24),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children))),
      ]),
    );
  });
}

/// The title row of a header: the account photo, two lines of text, then round buttons.
class HeaderBar extends StatelessWidget {
  const HeaderBar({super.key, required this.title, this.overline, this.subtitle, this.leading, this.actions = const []});

  final String title;

  /// A small line above the title, such as a greeting.
  final String? overline;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final small = TextStyle(color: g.onBrand.withValues(alpha: 0.88), fontSize: 14, height: 1.4);
    return ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Row(children: [
      if (leading != null) ...[leading!, const SizedBox(width: 12)],
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (overline != null) Text(overline!, style: small),
        Semantics(header: true, child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(
            color: g.onBrand, fontSize: 20, fontWeight: FontWeight.w700, height: 1.35))),
        if (subtitle != null) Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
      ])),
      for (final action in actions) ...[const SizedBox(width: 8), action],
    ]));
  }
}

/// A round button on the brand header, named by its tooltip.
class HeaderButton extends StatelessWidget {
  const HeaderButton({super.key, required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Pressable(radius: 22, onTap: onTap, child: Tooltip(message: tooltip, child: Container(
      width: 44, height: 44,
      decoration: BoxDecoration(color: g.onBrand.withValues(alpha: 0.18), shape: BoxShape.circle),
      child: Icon(icon, size: 23, color: g.onBrand),
    )));
  }
}

/// The letters shown for an account without a photo: the first letters of the first and last names,
/// without a title such as «د.» or the article, so «د. محمد العلي» gives «م ع».
String initialsOf(String name) {
  final words = [for (final word in name.trim().split(RegExp(r'\s+')))
    if (word.isNotEmpty && !word.endsWith('.')) word];
  if (words.isEmpty) return appStrings.unknownInitial;
  String first(String word) =>
      (word.startsWith('ال') && word.characters.length > 3 ? word.characters.skip(2) : word.characters).first; // i18n-ignore: article stripped from a name
  // The space keeps Arabic letters from joining.
  return words.length == 1 ? first(words.first) : '${first(words.first)} ${first(words.last)}';
}

/// The signed-in account's picture on the brand header, in a white ring; the initials without one.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.store, this.size = 46});

  final ClinicStore store;
  final double size;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final initials = Center(child: Text(initialsOf(store.me.name), maxLines: 1, textScaler: TextScaler.noScaling,
        style: TextStyle(color: g.onBrand, fontSize: size * 0.33, fontWeight: FontWeight.w700, height: 1.2)));
    return ExcludeSemantics(child: Container(
      width: size, height: size, padding: EdgeInsets.all(size > 60 ? 3 : 2),
      decoration: BoxDecoration(shape: BoxShape.circle, color: g.onBrand.withValues(alpha: 0.22),
          border: Border.all(color: g.onBrand.withValues(alpha: 0.9), width: size > 60 ? 3 : 2)),
      child: ClipOval(child: ValueListenableBuilder(valueListenable: store.photo, builder: (context, bytes, _) =>
          bytes == null ? initials : Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true,
              cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
              errorBuilder: (_, _, _) => initials))),
    ));
  }
}

/// A filled icon on a soft square.
class IconBubble extends StatelessWidget {
  const IconBubble(this.icon, {super.key, this.tone = GlassTone.brand, this.size = 38, this.onTile = false});

  final IconData icon;
  final GlassTone tone;
  final double size;

  /// On a tile of the same tone the square takes the card colour instead.
  final bool onTile;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final colors = g.tone(tone);
    return Container(width: size, height: size, alignment: Alignment.center,
      decoration: BoxDecoration(color: onTile ? g.surface : colors.background,
          borderRadius: BorderRadius.circular(size * 0.36)),
      child: Icon(icon, size: size * 0.56, color: colors.foreground));
  }
}

/// A coloured number tile, such as today's appointments.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.icon, required this.value, required this.label, required this.tone,
    this.extra, this.onTap});

  final IconData icon;
  final String value;
  final String label;

  /// A second, smaller value, such as the dollars beside the pounds.
  final String? extra;
  final GlassTone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final colors = g.tone(tone);
    return Pressable(radius: 22, onTap: onTap, child: Container(
      // The soft tones are translucent in the dark theme and the tile lies over the header.
      decoration: floating(g, radius: 22, color: Color.alphaBlend(colors.background, g.surface)),
      padding: const EdgeInsets.fromLTRB(11, 11, 11, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconBubble(icon, tone: tone, onTile: true),
        const SizedBox(height: 8),
        FittedBox(fit: BoxFit.scaleDown, child: Text(value, maxLines: 1, style: TextStyle(color: colors.foreground,
            fontSize: 20, fontWeight: FontWeight.w700, height: 1.3))),
        if (extra != null) FittedBox(fit: BoxFit.scaleDown, child: Text(extra!, maxLines: 1,
            style: TextStyle(color: colors.foreground, fontSize: 14, fontWeight: FontWeight.w700, height: 1.3))),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: g.ink2, fontSize: 13)),
      ]),
    ));
  }
}

/// A heading above a group of cards, with an optional link at the end.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 6),
      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Row(children: [
        Expanded(child: Semantics(header: true, child: Text(text,
            style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700)))),
        if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
      ])),
    );
  }
}

/// An empty, finished, or failed state: an icon, a line, a hint, and a way on.
class StateCard extends StatelessWidget {
  const StateCard({super.key, required this.icon, required this.title, this.hint, this.tone = GlassTone.brand,
    this.action, this.onAction});

  final IconData icon;
  final String title;
  final String? hint;
  final GlassTone tone;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Container(
      width: double.infinity,
      decoration: floating(g),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(children: [
        IconBubble(icon, tone: tone, size: 56),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center,
            style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700)),
        if (hint != null) Text(hint!, textAlign: TextAlign.center, style: TextStyle(color: g.ink2, fontSize: 14.5)),
        if (action != null) Padding(padding: const EdgeInsets.only(top: 16), child: SizedBox(width: 220,
            child: PillButton(action!, filled: true, height: 48, onTap: onAction))),
      ]),
    );
  }
}

/// One row of a settings card. A chevron shows only when the row opens something.
class SettingRow extends StatelessWidget {
  const SettingRow({super.key, required this.icon, required this.title, this.subtitle, this.trailing, this.onTap,
    this.tone = GlassTone.brand});

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final GlassTone tone;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Pressable(radius: 18, onTap: onTap, child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Row(children: [
        IconBubble(icon, tone: tone),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700)),
          if (subtitle != null) Text(subtitle!, style: TextStyle(color: g.ink2, fontSize: 13.5)),
        ])),
        ?trailing,
        // Mirrors with the text direction: it points left, forward, in Arabic.
        if (trailing == null && onTap != null) Icon(Icons.chevron_right_rounded, color: g.ink3),
      ])),
    ));
  }
}

/// A card of [SettingRow]s with hairlines between them.
class SettingCard extends StatelessWidget {
  const SettingCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: floating(context.glass),
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      for (final (index, child) in children.indexed) ...[
        if (index > 0) Divider(height: 1, indent: 14, endIndent: 14, color: context.glass.stroke),
        child,
      ],
    ]),
  );
}

/// Stacks its children downwards, each one starting [by] pixels before the previous one ends. Unlike a
/// translated child, the overlapping part still takes taps.
class _Overlap extends MultiChildRenderObjectWidget {
  const _Overlap({required this.by, required super.children});

  final double by;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderOverlap(by);

  @override
  void updateRenderObject(BuildContext context, _RenderOverlap renderObject) => renderObject.by = by;
}

class _OverlapData extends ContainerBoxParentData<RenderBox> {}

class _RenderOverlap extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _OverlapData>, RenderBoxContainerDefaultsMixin<RenderBox, _OverlapData> {
  _RenderOverlap(this._by);

  double _by;
  set by(double value) {
    if (value == _by) return;
    _by = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _OverlapData) child.parentData = _OverlapData();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    var y = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (child != firstChild) y -= _by;
      child.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      (child.parentData! as _OverlapData).offset = Offset(0, y);
      y += child.size.height;
    }
    size = constraints.constrain(Size(width, y));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// The bar at the foot of a form: one pill to save, always in reach, with a failure above it. It steps aside
/// while the keyboard is open, so pass `null` for the bottom bar then. Without [onSave] the pill is off.
class SaveBar extends StatelessWidget {
  const SaveBar({super.key, required this.label, required this.busy, required this.onSave, this.error});

  final String label;
  final bool busy;
  final VoidCallback? onSave;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return SafeArea(child: DecoratedBox(
      decoration: BoxDecoration(color: g.surface, border: Border(top: BorderSide(color: g.stroke))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        // Without the height factor the bar would take the whole height of the page.
        child: Center(heightFactor: 1, child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!, error: true)),
            PillButton(busy ? context.strings.saving : label, filled: true,
                icon: busy ? null : Icons.check_circle_rounded, onTap: busy ? null : onSave),
          ]),
        )),
      ),
    ));
  }
}

/// One answer among a few, such as the sex: a pill that fills with the brand tint when chosen.
class ChoicePill extends StatelessWidget {
  const ChoicePill({super.key, required this.label, required this.selected, required this.onTap, this.height = 52});

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Pressable(radius: height / 2, selected: selected, onTap: onTap, child: Container(
      height: height, alignment: Alignment.center,
      decoration: floating(g, radius: height / 2, selected: selected, color: selected ? g.brandSoft : null),
      child: Text(label, style: TextStyle(color: selected ? g.brandStrong : g.ink2, fontSize: 17,
          fontWeight: FontWeight.w700)),
    ));
  }
}
