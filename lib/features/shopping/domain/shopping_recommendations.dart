import 'package:ahorra_app/core/money/decimal_rounding.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:decimal/decimal.dart';

const defaultRecommendationDaysAhead = 7;
const minRecommendationPurchaseDates = 2;
const recommendationIntervalScale = 1;
const _roundedDaysScale = 0;

/// Pure-Dart purchase history input for computing shopping recommendations.
class PurchaseRecord {
  const PurchaseRecord({
    required this.productId,
    required this.recordedOn,
    required this.quantity,
  });

  final String productId;
  final DateTime recordedOn;
  final Decimal quantity;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PurchaseRecord &&
            productId == other.productId &&
            recordedOn == other.recordedOn &&
            quantity == other.quantity;
  }

  @override
  int get hashCode => Object.hash(productId, recordedOn, quantity);
}

/// Recommended catalog product due for purchase within the lookahead horizon.
class ShoppingRecommendation {
  const ShoppingRecommendation({
    required this.productId,
    required this.productName,
    required this.unit,
    this.lastPrice,
    this.lastPriceCurrency,
    required this.avgIntervalDays,
    required this.lastPurchasedOn,
    required this.nextDue,
    required this.suggestedQuantity,
  });

  final String productId;
  final String productName;
  final ProductUnit unit;
  final Decimal? lastPrice;
  final ShoppingCurrency? lastPriceCurrency;
  final Decimal avgIntervalDays;
  final DateTime lastPurchasedOn;
  final DateTime nextDue;
  final Decimal suggestedQuantity;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShoppingRecommendation &&
            productId == other.productId &&
            productName == other.productName &&
            unit == other.unit &&
            lastPrice == other.lastPrice &&
            lastPriceCurrency == other.lastPriceCurrency &&
            avgIntervalDays == other.avgIntervalDays &&
            lastPurchasedOn == other.lastPurchasedOn &&
            nextDue == other.nextDue &&
            suggestedQuantity == other.suggestedQuantity;
  }

  @override
  int get hashCode => Object.hash(
    productId,
    productName,
    unit,
    lastPrice,
    lastPriceCurrency,
    avgIntervalDays,
    lastPurchasedOn,
    nextDue,
    suggestedQuantity,
  );
}

class _ProductPurchaseAccumulator {
  final Set<DateTime> distinctDates = {};
  final List<Decimal> quantities = [];
}

/// Pure-Dart calculation of products due within [daysAhead] days from [today].
///
/// Mirrors `ahorra-api`'s recommendation rule: non-archived products with at
/// least 2 distinct purchase dates compute `avgIntervalDays` (mean of
/// consecutive day gaps rounded half-to-even to 1 decimal), `nextDue` by adding
/// half-even rounded interval days to the latest purchase date, and
/// `suggestedQuantity` as the mean of purchased quantities (3 decimals).
List<ShoppingRecommendation> computeShoppingRecommendations({
  required List<PurchaseRecord> purchases,
  required Map<String, Product> productsById,
  required DateTime today,
  int daysAhead = defaultRecommendationDaysAhead,
}) {
  final normalizedToday = _calendarDate(today);
  final cutoff = _addCalendarDays(normalizedToday, daysAhead);

  final grouped = <String, _ProductPurchaseAccumulator>{};
  for (final purchase in purchases) {
    final product = productsById[purchase.productId];
    if (product == null || product.archivedAt != null) {
      continue;
    }
    final acc = grouped.putIfAbsent(
      purchase.productId,
      _ProductPurchaseAccumulator.new,
    );
    acc.distinctDates.add(_calendarDate(purchase.recordedOn));
    acc.quantities.add(purchase.quantity);
  }

  final recommendations = <ShoppingRecommendation>[];
  for (final entry in grouped.entries) {
    final product = productsById[entry.key]!;
    final recommendation = _buildRecommendation(
      product: product,
      acc: entry.value,
      cutoff: cutoff,
    );
    if (recommendation != null) {
      recommendations.add(recommendation);
    }
  }

  recommendations.sort(_compareRecommendations);
  return recommendations;
}

ShoppingRecommendation? _buildRecommendation({
  required Product product,
  required _ProductPurchaseAccumulator acc,
  required DateTime cutoff,
}) {
  if (acc.distinctDates.length < minRecommendationPurchaseDates ||
      acc.quantities.isEmpty) {
    return null;
  }

  final sortedDates = acc.distinctDates.toList()..sort();
  var gapSum = Decimal.zero;
  for (var i = 1; i < sortedDates.length; i++) {
    final gapDays = sortedDates[i].difference(sortedDates[i - 1]).inDays;
    gapSum += Decimal.fromInt(gapDays);
  }
  final gapCount = Decimal.fromInt(sortedDates.length - 1);

  final roundedDays = divideHalfEven(
    gapSum,
    gapCount,
    scale: _roundedDaysScale,
  ).toBigInt().toInt();
  final lastPurchasedOn = sortedDates.last;
  final nextDue = _addCalendarDays(lastPurchasedOn, roundedDays);
  if (nextDue.isAfter(cutoff)) {
    return null;
  }

  final avgIntervalDays = divideHalfEven(
    gapSum,
    gapCount,
    scale: recommendationIntervalScale,
  );
  final quantitySum = acc.quantities.fold<Decimal>(
    Decimal.zero,
    (sum, quantity) => sum + quantity,
  );
  final suggestedQuantity = divideHalfEven(
    quantitySum,
    Decimal.fromInt(acc.quantities.length),
    scale: shoppingQuantityScale,
  );

  return ShoppingRecommendation(
    productId: product.id,
    productName: product.name,
    unit: product.unit,
    lastPrice: product.lastPrice,
    lastPriceCurrency: product.lastPriceCurrency,
    avgIntervalDays: avgIntervalDays,
    lastPurchasedOn: lastPurchasedOn,
    nextDue: nextDue,
    suggestedQuantity: suggestedQuantity,
  );
}

int _compareRecommendations(
  ShoppingRecommendation a,
  ShoppingRecommendation b,
) {
  final dueComparison = a.nextDue.compareTo(b.nextDue);
  if (dueComparison != 0) return dueComparison;
  final nameComparison = a.productName.compareTo(b.productName);
  if (nameComparison != 0) return nameComparison;
  return a.productId.compareTo(b.productId);
}

DateTime _calendarDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

DateTime _addCalendarDays(DateTime date, int days) =>
    DateTime.utc(date.year, date.month, date.day + days);
