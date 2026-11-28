import 'package:decimal/decimal.dart';

/// Currencies supported for expenses, matching `ahorra-api` wire values.
enum ExpenseCurrency {
  usd('usd'),
  ves('ves');

  const ExpenseCurrency(this.wireValue);

  final String wireValue;

  static ExpenseCurrency fromWire(String raw) {
    for (final currency in values) {
      if (currency.wireValue == raw) return currency;
    }
    throw FormatException('Unknown expense currency: $raw');
  }
}

/// Pure-Dart domain entity representing a recorded expense and its saved rates.
class Expense {
  const Expense({
    required this.id,
    required this.categoryId,
    required this.amount,
    required this.currency,
    required this.spentOn,
    this.note,
    this.bcvRateValue,
    this.bcvRateDate,
    this.usdtRateValue,
    this.usdtRateDate,
  });

  final String id;
  final String categoryId;
  final Decimal amount;
  final ExpenseCurrency currency;
  final DateTime spentOn;
  final String? note;
  final Decimal? bcvRateValue;
  final DateTime? bcvRateDate;
  final Decimal? usdtRateValue;
  final DateTime? usdtRateDate;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Expense &&
            id == other.id &&
            categoryId == other.categoryId &&
            amount == other.amount &&
            currency == other.currency &&
            spentOn == other.spentOn &&
            note == other.note &&
            bcvRateValue == other.bcvRateValue &&
            bcvRateDate == other.bcvRateDate &&
            usdtRateValue == other.usdtRateValue &&
            usdtRateDate == other.usdtRateDate;
  }

  @override
  int get hashCode => Object.hash(
    id,
    categoryId,
    amount,
    currency,
    spentOn,
    note,
    bcvRateValue,
    bcvRateDate,
    usdtRateValue,
    usdtRateDate,
  );
}
