import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'clinic.dart';
import 'clinic_lists.dart';
import 'kit.dart';
import 'pickers.dart';

/// One shared field for every list a person picks from, searches, or adds to: it offers the built-in names and
/// the ones this clinic typed before; typing narrows them, and text that matches none is taken as it is.
/// [remember] then keeps a new name, so it is offered next time.
class ListField extends StatefulWidget {
  const ListField({super.key, required this.store, required this.controller, required this.label,
    required this.listTitle, this.kind, this.builtIn = const [], this.placeholder, this.icon, this.enabled = true,
    this.maxLength = 80, this.onChanged, this.below});

  final ClinicStore store;
  final TextEditingController controller;
  final String label;
  final String listTitle;

  /// The clinic's own list of this field; null when new names are not kept.
  final ListKind? kind;

  /// The names every clinic starts with.
  final List<String> builtIn;
  final String? placeholder;
  final IconData? icon;
  final bool enabled;
  final int maxLength;

  /// The value changed, by typing or by choosing.
  final VoidCallback? onChanged;
  final Widget? below;

  /// Keeps [text] in the clinic's list when it is new. Call it after a save; a failure only means the name is
  /// not offered next time.
  static Future<void> remember(ClinicStore store, ListKind kind, String text,
      {List<String> builtIn = const []}) async {
    final name = text.trim();
    if (name.isEmpty) return;
    final key = foldArabic(name);
    if (builtIn.any((known) => foldArabic(known) == key)) return;
    try {
      // A name the clinic removed stays removed: only adding it in «إدارة القوائم» brings it back.
      if ((await store.clinicList(kind)).hides(name)) return;
      await store.addToClinicList(kind, name);
    } on Exception {
      // Not kept this time.
    }
  }

  @override
  State<ListField> createState() => _ListFieldState();
}

class _ListFieldState extends State<ListField> {
  /// The clinic's own names; loaded once, the first time the list is needed.
  Future<ClinicList>? _own;

  Future<ClinicList> _load() async {
    final kind = widget.kind;
    if (kind == null) return const ClinicList();
    try {
      return await widget.store.clinicList(kind);
    } on Exception {
      return const ClinicList();
    }
  }

  Future<List<String>> _options(String typed) async {
    final own = await (_own ??= _load());
    // The clinic's own names come first: they are the ones it uses.
    final all = own.keep([...own.added, ...widget.builtIn]);
    final seen = {for (final name in all) foldArabic(name)};
    final key = foldArabic(typed);
    // A value that is already one of the names shows the whole list, so another is chosen without clearing.
    if (key.isEmpty || seen.contains(key)) return all;
    return [for (final name in all) if (foldArabic(name).contains(key)) name];
  }

  bool get _isNew {
    final key = foldArabic(widget.controller.text);
    return widget.kind != null && key.isNotEmpty && _known != null && !_known!.contains(key);
  }

  bool _focused = false;

  /// The folded names of the last full list, to tell a new entry from a known one.
  Set<String>? _known;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshKnown());
  }

  @override
  void didUpdateWidget(ListField old) {
    super.didUpdateWidget(old);
    if (!identical(old.builtIn, widget.builtIn)) unawaited(_refreshKnown());
  }

  Future<void> _refreshKnown() async {
    final all = await _options('');
    // A removed name is not new: typing it does not keep it again.
    final hidden = (await _own)?.hidden ?? const <String>[];
    if (mounted) setState(() => _known = {for (final name in [...all, ...hidden]) foldArabic(name)});
  }

  void _changed() {
    setState(() {});
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false, skipTraversal: true,
    onFocusChange: (has) => setState(() => _focused = has),
    child: SuggestField<String>(
    controller: widget.controller,
    label: widget.label,
    listTitle: widget.listTitle,
    placeholder: widget.placeholder,
    icon: widget.icon,
    enabled: widget.enabled,
    maxLength: widget.maxLength,
    options: _options,
    textOf: (name) => name,
    onTyped: (_) => _changed(),
    onChosen: (_) => _changed(),
    // The note about a new name waits until the typing is over, so nothing moves under the fingers.
    below: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_isNew && !_focused) FieldHint(context.strings.listNewEntryHint, icon: Icons.add_circle_outline_rounded),
      ?widget.below,
    ]),
  ));
}
