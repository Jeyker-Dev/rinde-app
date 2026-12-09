import 'package:ahorra_app/core/money/decimal_rounding.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:decimal/decimal.dart';

final _hundredRational = Decimal.fromInt(100).toRational();
final _halfRational = Decimal.parse('0.5').toRational();
final _zeroRational = Decimal.zero.toRational();

/// Monetary totals in USD, VES (at BCV), and USDT to sell (at USDT/Bs).
///
/// Any field that cannot be computed without valid today's rates stays `null`
/// (never substituted with zero).
class ShoppingMoneySummary {
  const ShoppingMoneySummary({
    required this.totalUsd,
    required this.totalVes,
    required this.usdtToSell,
  });

  final Decimal? totalUsd;
  final Decimal? totalVes;
  final Decimal? usdtToSell;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShoppingMoneySummary &&
            totalUsd == other.totalUsd &&
            totalVes == other.totalVes &&
            usdtToSell == other.usdtToSell;
  }

  @override
  int get hashCode => Object.hash(totalUsd, totalVes, usdtToSell);
}

/// Estimated totals for pending list items plus the count of unpriced pending items.
class ShoppingEstimatedTotals {
  const ShoppingEstimatedTotals({
    required this.totalUsd,
    required this.totalVes,
    required this.usdtToSell,
    required this.unpricedItems,
  });

  final Decimal? totalUsd;
  final Decimal? totalVes;
  final Decimal? usdtToSell;
  final int unpricedItems;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShoppingEstimatedTotals &&
            totalUsd == other.totalUsd &&
            totalVes == other.totalVes &&
            usdtToSell == other.usdtToSell &&
            unpricedItems == other.unpricedItems;
  }

  @override
  int get hashCode =>
      Object.hash(totalUsd, totalVes, usdtToSell, unpricedItems);
}

/// Estimated, bought, and combined updated totals for a shopping list.
class ShoppingListTotals {
  const ShoppingListTotals({
    required this.estimated,
    required this.bought,
    required this.updated,
    required this.bcvRate,
    required this.usdtRate,
  });

  final ShoppingEstimatedTotals estimated;
  final ShoppingMoneySummary bought;
  final ShoppingMoneySummary updated;
  final Decimal? bcvRate;
  final Decimal? usdtRate;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShoppingListTotals &&
            estimated == other.estimated &&
            bought == other.bought &&
            updated == other.updated &&
            bcvRate == other.bcvRate &&
            usdtRate == other.usdtRate;
  }

  @override
  int get hashCode =>
      Object.hash(estimated, bought, updated, bcvRate, usdtRate);
}

class _RawCurrencyAccumulator {
  Decimal usd = Decimal.zero;
  Decimal ves = Decimal.zero;
  bool hasVes = false;

  void addLine({
    required Decimal price,
    required ShoppingCurrency currency,
    required Decimal quantity,
  }) {
    final line = price * quantity;
    switch (currency) {
      case ShoppingCurrency.usd:
        usd += line;
      case ShoppingCurrency.ves:
        ves += line;
        hasVes = true;
    }
  }
}

/// Pure-Dart calculation of estimated (pending priced items), bought, and
/// combined updated totals for a shopping list using [bcvRate] and [usdtRate].
///
/// Intermediate products and sums remain at full [Decimal] precision; each final
/// output is rounded once half-to-even to 2 decimal places.
ShoppingListTotals computeShoppingListTotals({
  required List<ShoppingListItem> items,
  required Map<String, Product> productsById,
  required Decimal? bcvRate,
  required Decimal? usdtRate,
}) {
  final estimatedRaw = _RawCurrencyAccumulator();
  final boughtRaw = _RawCurrencyAccumulator();
  final updatedRaw = _RawCurrencyAccumulator();
  var unpricedItems = 0;

  for (final item in items) {
    if (item.status == ShoppingItemStatus.bought) {
      final boughtPrice = item.boughtPrice;
      final boughtCurrency = item.boughtCurrency;
      if (boughtPrice != null && boughtCurrency != null) {
        boughtRaw.addLine(
          price: boughtPrice,
          currency: boughtCurrency,
          quantity: item.quantity,
        );
        updatedRaw.addLine(
          price: boughtPrice,
          currency: boughtCurrency,
          quantity: item.quantity,
        );
      }
      continue;
    }

    final product = productsById[item.productId];
    final lastPrice = product?.lastPrice;
    final lastCurrency = product?.lastPriceCurrency;
    if (lastPrice == null || lastCurrency == null) {
      unpricedItems++;
      continue;
    }
    estimatedRaw.addLine(
      price: lastPrice,
      currency: lastCurrency,
      quantity: item.quantity,
    );
    updatedRaw.addLine(
      price: lastPrice,
      currency: lastCurrency,
      quantity: item.quantity,
    );
  }

  final validBcv = bcvRate != null && bcvRate > Decimal.zero ? bcvRate : null;
  final validUsdt = usdtRate != null && usdtRate > Decimal.zero
      ? usdtRate
      : null;

  final estimatedSummary = _summarize(
    estimatedRaw,
    bcvRate: validBcv,
    usdtRate: validUsdt,
  );
  final boughtSummary = _summarize(
    boughtRaw,
    bcvRate: validBcv,
    usdtRate: validUsdt,
  );
  final updatedSummary = _summarize(
    updatedRaw,
    bcvRate: validBcv,
    usdtRate: validUsdt,
  );

  return ShoppingListTotals(
    estimated: ShoppingEstimatedTotals(
      totalUsd: estimatedSummary.totalUsd,
      totalVes: estimatedSummary.totalVes,
      usdtToSell: estimatedSummary.usdtToSell,
      unpricedItems: unpricedItems,
    ),
    bought: boughtSummary,
    updated: updatedSummary,
    bcvRate: validBcv,
    usdtRate: validUsdt,
  );
}

ShoppingMoneySummary _summarize(
  _RawCurrencyAccumulator raw, {
  required Decimal? bcvRate,
  required Decimal? usdtRate,
}) {
  if (bcvRate == null || usdtRate == null) {
    final usdOnly = raw.hasVes && bcvRate == null
        ? null
        : roundHalfEven(
            raw.usd +
                (bcvRate == null
                    ? Decimal.zero
                    : _divideExact(raw.ves, bcvRate)),
            scale: shoppingPriceScale,
          );
    return ShoppingMoneySummary(
      totalUsd: usdOnly,
      totalVes: null,
      usdtToSell: null,
    );
  }

  final totalVesRaw = (raw.usd * bcvRate) + raw.ves;
  return ShoppingMoneySummary(
    totalUsd: _divideRationalHalfEven(totalVesRaw, bcvRate),
    totalVes: roundHalfEven(totalVesRaw, scale: shoppingPriceScale),
    usdtToSell: _divideRationalHalfEven(totalVesRaw, usdtRate),
  );
}

Decimal _divideExact(Decimal numerator, Decimal denominator) {
  return (numerator / denominator).toDecimal(scaleOnInfinitePrecision: 20);
}

Decimal _divideRationalHalfEven(Decimal numerator, Decimal denominator) {
  final scaled =
      (numerator.toRational() / denominator.toRational()) * _hundredRational;
  final truncated = scaled.truncate();
  final truncatedRational = Decimal.fromBigInt(truncated).toRational();
  final fraction = (scaled - truncatedRational).abs();
  final step = scaled < _zeroRational ? -BigInt.one : BigInt.one;

  final BigInt roundedInt;
  if (fraction < _halfRational) {
    roundedInt = truncated;
  } else if (fraction > _halfRational) {
    roundedInt = truncated + step;
  } else {
    roundedInt = truncated.isOdd ? truncated + step : truncated;
  }
  return Decimal.fromBigInt(roundedInt).shift(-shoppingPriceScale);
}
