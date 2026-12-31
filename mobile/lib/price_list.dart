import 'clinic.dart' show foldName;
import 'codes.dart';

/// One procedure's price. The amount stays text (D28).
class PriceItem {
  const PriceItem(this.name, this.price);
  final String name;
  final String price;
}

/// What the clinic asks for each procedure (D109), all in one currency. It only suggests a visit's fee and a treatment's
/// cost: nothing recorded before depends on it.
class PriceList {
  const PriceList({this.currency, this.items = const [], this.version = 0});

  factory PriceList.fromJson(Map json) => PriceList(
    currency: Currency.parse(json['currency']),
    items: [for (final item in json['items'] as List) PriceItem((item as Map)['name'] as String, item['price'] as String)],
    version: json['version'] as int,
  );

  /// Null until the clinic saves its first list.
  final Currency? currency;
  final List<PriceItem> items;
  final int version;

  bool get isEmpty => currency == null || items.isEmpty;

  /// The price of a procedure, or null when it has none.
  String? priceOf(String name) {
    final key = foldName(name);
    return items.where((item) => foldName(item.name) == key).firstOrNull?.price;
  }

  /// This list with one price added or replaced.
  PriceList withPrice(String name, String price) => PriceList(currency: currency, version: version, items: [
    for (final item in items) if (foldName(item.name) != foldName(name)) item,
    PriceItem(name, price),
  ]);

  Map<String, Object?> toJson() => {
    'currency': currency?.wire,
    'items': [for (final item in items) {'name': item.name, 'price': item.price}],
    'version': version,
  };
}
