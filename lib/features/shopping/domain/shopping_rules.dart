import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/core/money/decimal_rounding.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_errors.dart';
import 'package:decimal/decimal.dart';

const shoppingNameMinLength = 1;
const shoppingNameMaxLength = 80;
const shoppingPriceScale = 2;
const shoppingQuantityScale = 3;

/// Trims [rawName] and validates its length is within 1..80 characters.
String normalizeProductName(String rawName) => _normalizeName(
  rawName,
  onInvalid: () => const InvalidProductNameException(),
);

/// Trims [rawName] and validates its length is within 1..80 characters.
String normalizeShoppingListName(String rawName) => _normalizeName(
  rawName,
  onInvalid: () => const InvalidShoppingListNameException(),
);

/// Validates that [price] is strictly positive and rounds half-even to 2 decimals.
Decimal normalizeProductPrice(Decimal price) => _normalizePositiveDecimal(
  price,
  scale: shoppingPriceScale,
  onInvalid: () => const InvalidProductPriceException(),
);

/// Validates optional [price] and [currency] together and normalizes [price] to
/// 2 decimals when present.
Decimal? validateProductPricePair(Decimal? price, ShoppingCurrency? currency) {
  if ((price == null) != (currency == null)) {
    throw const IncompleteProductPriceException();
  }
  if (price == null) return null;
  return normalizeProductPrice(price);
}

/// Validates that [quantity] is strictly positive and rounds half-even to 3 decimals.
Decimal normalizeItemQuantity(Decimal quantity) => _normalizePositiveDecimal(
  quantity,
  scale: shoppingQuantityScale,
  onInvalid: () => const InvalidItemQuantityException(),
);

String _normalizeName(
  String rawName, {
  required BusinessRuleException Function() onInvalid,
}) {
  final trimmed = rawName.trim();
  if (trimmed.length < shoppingNameMinLength ||
      trimmed.length > shoppingNameMaxLength) {
    throw onInvalid();
  }
  return trimmed;
}

Decimal _normalizePositiveDecimal(
  Decimal value, {
  required int scale,
  required BusinessRuleException Function() onInvalid,
}) {
  if (value <= Decimal.zero) {
    throw onInvalid();
  }
  final rounded = roundHalfEven(value, scale: scale);
  if (rounded <= Decimal.zero) {
    throw onInvalid();
  }
  return rounded;
}
