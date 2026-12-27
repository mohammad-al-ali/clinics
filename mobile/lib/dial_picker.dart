import 'package:material_ui/material_ui.dart';

import 'dial_codes.dart';
import 'kit.dart';
import 'pickers.dart' show foldArabic;
import 'theme.dart';

/// Syria, where the app starts (D101).
final DialCode syriaDialCode = dialCodes.firstWhere((country) => country.code == '963');

/// Asks for a country's calling code in a list that searches by name or by code. Null when closed without one.
Future<DialCode?> askForDialCode(BuildContext context, {required DialCode selected}) =>
    showDialog<DialCode>(context: context, builder: (_) => _DialPicker(selected: selected));

class _DialPicker extends StatefulWidget {
  const _DialPicker({required this.selected});
  final DialCode selected;

  @override
  State<_DialPicker> createState() => _DialPickerState();
}

class _DialPickerState extends State<_DialPicker> {
  String query = '';

  /// Syria and Iraq first, then every country by its Arabic name.
  static final List<DialCode> _all = [
    ...dialCodes.where((country) => country.code == '963' || country.code == '964'),
    ...dialCodes.where((country) => country.code != '963' && country.code != '964'),
  ];

  List<DialCode> get _found {
    final text = foldArabic(query);
    if (text.isEmpty) return _all;
    final digits = text.replaceAll(RegExp('[^0-9]'), '');
    return [
      for (final country in _all)
        if (digits.isNotEmpty && digits.length == text.replaceAll(RegExp(r'[+\s]'), '').length
            ? country.code.startsWith(digits.replaceFirst(RegExp('^00'), ''))
            : foldArabic(country.name).contains(text)) country,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final found = _found;
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400, maxHeight: 560), child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(strings.chooseCountry, style: TextStyle(color: g.ink, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(key: const ValueKey('dial-search'), autofocus: true,
              decoration: InputDecoration(hintText: strings.searchCountry,
                  prefixIcon: const Icon(Icons.search_rounded, size: 22)),
              onChanged: (value) => setState(() => query = value)),
          const SizedBox(height: 8),
          Expanded(child: found.isEmpty
              ? Center(child: Text(strings.noCountryFound, style: TextStyle(color: g.ink2, fontSize: 15)))
              : ListView.builder(itemCount: found.length, itemExtent: 50, itemBuilder: (context, index) {
                  final country = found[index];
                  final chosen = country == widget.selected;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.pop(context, country),
                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Row(children: [
                      Expanded(child: Text(country.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: g.ink, fontSize: 16,
                              fontWeight: chosen ? FontWeight.w800 : FontWeight.w500))),
                      const SizedBox(width: 10),
                      // A calling code reads left to right inside Arabic text.
                      Text('\u200E+${country.code}', textDirection: TextDirection.ltr,
                          style: TextStyle(color: chosen ? g.brandStrong : g.ink2, fontSize: 16,
                              fontWeight: FontWeight.w700)),
                    ])),
                  );
                })),
          Align(alignment: AlignmentDirectional.centerEnd,
              child: TextButton(onPressed: () => Navigator.pop(context), child: Text(strings.cancel))),
        ]),
      )),
    );
  }
}
