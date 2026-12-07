import 'package:decimal/decimal.dart';

/// Supported measurement units for catalog products, matching `ahorra-api`.
enum ProductUnit {
  unit('unit'),
  kg('kg'),
  l('l');

  const ProductUnit(this.wireValue);

  final String wireValue;

  /// Parses an API wire string into [ProductUnit], rejecting unknown values.
  static ProductUnit fromWire(String raw) {
    for (final unit in values) {
      if (unit.wireValue == raw) return unit;
    }
    throw FormatException('Unknown product unit: $raw');
  }
}

/// Currencies supported for product and shopping prices, matching `ahorra-api`.
enum ShoppingCurrency {
  usd('usd'),
  ves('ves');

  const ShoppingCurrency(this.wireValue);

  final String wireValue;

  /// Parses an API wire string into [ShoppingCurrency], rejecting unknown values.
  static ShoppingCurrency fromWire(String raw) {
    for (final currency in values) {
      if (currency.wireValue == raw) return currency;
    }
    throw FormatException('Unknown shopping currency: $raw');
  }
}

/// Pure-Dart domain entity representing a catalog product.
class Product {
  const Product({
    required this.id,
    required this.name,
    required this.unit,
    this.lastPrice,
    this.lastPriceCurrency,
    this.archivedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final ProductUnit unit;
  final Decimal? lastPrice;
  final ShoppingCurrency? lastPriceCurrency;
  final DateTime? archivedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Product &&
            id == other.id &&
            name == other.name &&
            unit == other.unit &&
            lastPrice == other.lastPrice &&
            lastPriceCurrency == other.lastPriceCurrency &&
            archivedAt == other.archivedAt &&
            createdAt == other.createdAt &&
            updatedAt == other.updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    unit,
    lastPrice,
    lastPriceCurrency,
    archivedAt,
    createdAt,
    updatedAt,
  );
}
