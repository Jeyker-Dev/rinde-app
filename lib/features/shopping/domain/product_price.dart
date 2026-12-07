import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:decimal/decimal.dart';

/// Origin of a historical product price entry, matching `ahorra-api`.
enum ProductPriceSource {
  manual('manual'),
  purchase('purchase');

  const ProductPriceSource(this.wireValue);

  final String wireValue;

  /// Parses an API wire string into [ProductPriceSource], rejecting unknown values.
  static ProductPriceSource fromWire(String raw) {
    for (final source in values) {
      if (source.wireValue == raw) return source;
    }
    throw FormatException('Unknown product price source: $raw');
  }
}

/// Pure-Dart domain entity representing a historical product price and the
/// exchange rates in force when it was recorded.
class ProductPrice {
  const ProductPrice({
    required this.id,
    required this.productId,
    required this.price,
    required this.currency,
    required this.recordedOn,
    required this.source,
    this.listItemId,
    required this.bcvRateValue,
    required this.bcvRateDate,
    required this.usdtRateValue,
    required this.usdtRateDate,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String productId;
  final Decimal price;
  final ShoppingCurrency currency;
  final DateTime recordedOn;
  final ProductPriceSource source;
  final String? listItemId;
  final Decimal bcvRateValue;
  final DateTime bcvRateDate;
  final Decimal usdtRateValue;
  final DateTime usdtRateDate;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ProductPrice &&
            id == other.id &&
            productId == other.productId &&
            price == other.price &&
            currency == other.currency &&
            recordedOn == other.recordedOn &&
            source == other.source &&
            listItemId == other.listItemId &&
            bcvRateValue == other.bcvRateValue &&
            bcvRateDate == other.bcvRateDate &&
            usdtRateValue == other.usdtRateValue &&
            usdtRateDate == other.usdtRateDate &&
            createdAt == other.createdAt &&
            updatedAt == other.updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    productId,
    price,
    currency,
    recordedOn,
    source,
    listItemId,
    bcvRateValue,
    bcvRateDate,
    usdtRateValue,
    usdtRateDate,
    createdAt,
    updatedAt,
  );
}
