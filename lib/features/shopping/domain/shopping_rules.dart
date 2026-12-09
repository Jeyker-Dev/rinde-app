import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/core/ids/uuid_v5.dart';
import 'package:ahorra_app/core/money/decimal_rounding.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_errors.dart';
import 'package:decimal/decimal.dart';

const shoppingNameMinLength = 1;
const shoppingNameMaxLength = 80;
const shoppingPriceScale = 2;
const shoppingQuantityScale = 3;
const shoppingExpenseNamespace = '6f3e2c7d-9b5a-4e82-8f1c-3d4e5a6b7c8d';
const shoppingListCloseAction = 'close';
const _caracasOffset = Duration(hours: 4);
final RegExp _plainDigits = RegExp(r'^\d+$');
final RegExp _veGroupedInteger = RegExp(r'^\d{1,3}(\.\d{3})*$');

/// Deterministic UUID v5 for the expense created by closing [listId].
String shoppingExpenseIdForList(String listId) =>
    uuidV5(shoppingExpenseNamespace, listId);

/// Standard note recorded on the expense created when closing [listName].
String shoppingExpenseNoteForList(String listName) =>
    'Shopping list: $listName';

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

/// Parses user-entered `es-VE` (or dot-decimal) quantity text into a positive
/// 3-decimal [Decimal].
Decimal parseItemQuantity(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.startsWith('-')) {
    throw const InvalidItemQuantityException();
  }
  final normalized = _normalizeDecimalInput(
    trimmed,
    onInvalidFormat: () => const InvalidItemQuantityFormatException(),
  );
  final parsed = Decimal.tryParse(normalized);
  if (parsed == null) {
    throw const InvalidItemQuantityFormatException();
  }
  return normalizeItemQuantity(parsed);
}

/// Parses user-entered `es-VE` (or dot-decimal) unit price text into a positive
/// 2-decimal [Decimal].
Decimal parseProductPrice(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw const ProductPriceRequiredException();
  }
  if (trimmed.startsWith('-')) {
    throw const InvalidProductPriceException();
  }
  final normalized = _normalizeDecimalInput(
    trimmed,
    maxFractionDigits: shoppingPriceScale,
    onInvalidFormat: () => const InvalidProductPriceFormatException(),
  );
  final parsed = Decimal.tryParse(normalized);
  if (parsed == null) {
    throw const InvalidProductPriceFormatException();
  }
  return normalizeProductPrice(parsed);
}

/// Returns today's calendar date in `America/Caracas` (`UTC-4`) as UTC midnight.
DateTime caracasShoppingDate(DateTime utcNow) {
  final shifted = utcNow.toUtc().subtract(_caracasOffset);
  return DateTime.utc(shifted.year, shifted.month, shifted.day);
}

/// Formats a calendar [date] as `YYYY-MM-DD`.
String formatShoppingCalendarDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

String _normalizeDecimalInput(
  String input, {
  int? maxFractionDigits,
  required BusinessRuleException Function() onInvalidFormat,
}) {
  final unsigned = input.startsWith('+') ? input.substring(1) : input;
  if (unsigned.isEmpty) {
    throw onInvalidFormat();
  }

  final commaCount = ','.allMatches(unsigned).length;
  if (commaCount > 1) {
    throw onInvalidFormat();
  }

  if (commaCount == 1) {
    final parts = unsigned.split(',');
    final integerPart = parts[0];
    final fractionPart = parts[1];
    if (fractionPart.isEmpty || !_plainDigits.hasMatch(fractionPart)) {
      throw onInvalidFormat();
    }
    if (maxFractionDigits != null && fractionPart.length > maxFractionDigits) {
      throw onInvalidFormat();
    }
    final cleanInt = _stripThousandsDots(
      integerPart,
      onInvalidFormat: onInvalidFormat,
    );
    return '$cleanInt.$fractionPart';
  }

  final dotCount = '.'.allMatches(unsigned).length;
  if (dotCount == 0) {
    if (!_plainDigits.hasMatch(unsigned)) {
      throw onInvalidFormat();
    }
    return unsigned;
  }

  if (dotCount > 1) {
    if (!_veGroupedInteger.hasMatch(unsigned)) {
      throw onInvalidFormat();
    }
    return unsigned.replaceAll('.', '');
  }

  final parts = unsigned.split('.');
  final integerPart = parts[0];
  final fractionPart = parts[1];
  if (!_plainDigits.hasMatch(integerPart) ||
      fractionPart.isEmpty ||
      !_plainDigits.hasMatch(fractionPart)) {
    throw onInvalidFormat();
  }
  if (maxFractionDigits != null && fractionPart.length > maxFractionDigits) {
    throw onInvalidFormat();
  }
  return '$integerPart.$fractionPart';
}

String _stripThousandsDots(
  String integerPart, {
  required BusinessRuleException Function() onInvalidFormat,
}) {
  if (_plainDigits.hasMatch(integerPart)) {
    return integerPart;
  }
  if (_veGroupedInteger.hasMatch(integerPart)) {
    return integerPart.replaceAll('.', '');
  }
  throw onInvalidFormat();
}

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
