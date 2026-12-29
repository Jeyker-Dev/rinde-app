import 'package:ahorra_app/core/money/decimal_rounding.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_errors.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:decimal/decimal.dart';

final _hundredRational = Decimal.fromInt(100).toRational();
final _halfRational = Decimal.parse('0.5').toRational();
final _zeroRational = Decimal.zero.toRational();

/// Exchange rates recorded when a shopping list item was purchased.
class PurchaseRates {
  const PurchaseRates({required this.bcvRate, required this.usdtRate});

  final Decimal bcvRate;
  final Decimal usdtRate;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PurchaseRates &&
            bcvRate == other.bcvRate &&
            usdtRate == other.usdtRate;
  }

  @override
  int get hashCode => Object.hash(bcvRate, usdtRate);
}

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

/// Expense amount and currency computed when closing a shopping list.
///
/// [usdEquivalent] and [vesEquivalent] are the bought total shown in both
/// currencies for the close preview. They are null when the rate needed to
/// convert is missing.
class ShoppingCloseExpense {
  const ShoppingCloseExpense({
    required this.amount,
    required this.currency,
    required this.boughtCount,
    this.usdEquivalent,
    this.vesEquivalent,
  });

  final Decimal amount;
  final ShoppingCurrency currency;
  final int boughtCount;
  final Decimal? usdEquivalent;
  final Decimal? vesEquivalent;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShoppingCloseExpense &&
            amount == other.amount &&
            currency == other.currency &&
            boughtCount == other.boughtCount &&
            usdEquivalent == other.usdEquivalent &&
            vesEquivalent == other.vesEquivalent;
  }

  @override
  int get hashCode =>
      Object.hash(amount, currency, boughtCount, usdEquivalent, vesEquivalent);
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

class _AccumulatedListTotals {
  final estimated = _RawCurrencyAccumulator();
  final bought = _RawCurrencyAccumulator();
  final updated = _RawCurrencyAccumulator();
  final Set<ShoppingCurrency> boughtCurrencies = {};
  int boughtCount = 0;
  int unpricedItems = 0;
}

_AccumulatedListTotals _accumulateListItems({
  required List<ShoppingListItem> items,
  required Map<String, Product> productsById,
}) {
  final acc = _AccumulatedListTotals();

  for (final item in items) {
    if (item.status == ShoppingItemStatus.bought) {
      final boughtPrice = item.boughtPrice;
      final boughtCurrency = item.boughtCurrency;
      if (boughtPrice != null && boughtCurrency != null) {
        acc.boughtCount++;
        acc.boughtCurrencies.add(boughtCurrency);
        acc.bought.addLine(
          price: boughtPrice,
          currency: boughtCurrency,
          quantity: item.quantity,
        );
        acc.updated.addLine(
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
      acc.unpricedItems++;
      continue;
    }
    acc.estimated.addLine(
      price: lastPrice,
      currency: lastCurrency,
      quantity: item.quantity,
    );
    acc.updated.addLine(
      price: lastPrice,
      currency: lastCurrency,
      quantity: item.quantity,
    );
  }

  return acc;
}

/// Pure-Dart calculation of the expense amount and currency for closing a list.
///
/// Pending items are ignored. Throws [NothingBoughtException] when no item is
/// bought. If all bought items share one currency, returns that currency and
/// the direct sum rounded half-to-even once to 2 decimals. If currencies are
/// mixed, converts USD items to VES using [bcvRate] and rounds once; throws
/// [CloseRatesUnavailableException] when [bcvRate] is missing or non-positive.
ShoppingCloseExpense computeShoppingCloseExpense({
  required List<ShoppingListItem> items,
  required Map<String, Product> productsById,
  required Decimal? bcvRate,
}) {
  final acc = _accumulateListItems(items: items, productsById: productsById);
  if (acc.boughtCount == 0 || acc.boughtCurrencies.isEmpty) {
    throw const NothingBoughtException();
  }

  final validBcv = bcvRate != null && bcvRate > Decimal.zero ? bcvRate : null;

  if (acc.boughtCurrencies.length == 1) {
    final currency = acc.boughtCurrencies.first;
    final rawTotal = currency == ShoppingCurrency.usd
        ? acc.bought.usd
        : acc.bought.ves;
    final equivalents = _closeEquivalents(acc.bought, validBcv);
    return ShoppingCloseExpense(
      amount: roundHalfEven(rawTotal, scale: shoppingPriceScale),
      currency: currency,
      boughtCount: acc.boughtCount,
      usdEquivalent: equivalents.usd,
      vesEquivalent: equivalents.ves,
    );
  }

  if (validBcv == null) {
    throw const CloseRatesUnavailableException();
  }

  final equivalents = _closeEquivalents(acc.bought, validBcv);
  return ShoppingCloseExpense(
    amount: equivalents.ves!,
    currency: ShoppingCurrency.ves,
    boughtCount: acc.boughtCount,
    usdEquivalent: equivalents.usd,
    vesEquivalent: equivalents.ves,
  );
}

typedef _CloseEquivalents = ({Decimal? usd, Decimal? ves});

/// USD and Bs for a bought total. Without a usable BCV rate only a USD-only
/// total can be shown in USD, and Bs is never shown.
_CloseEquivalents _closeEquivalents(
  _RawCurrencyAccumulator bought,
  Decimal? validBcv,
) {
  if (validBcv == null) {
    return (
      usd: bought.hasVes
          ? null
          : roundHalfEven(bought.usd, scale: shoppingPriceScale),
      ves: null,
    );
  }
  final summary = _summarize(bought, bcvRate: validBcv, usdtRate: validBcv);
  return (usd: summary.totalUsd, ves: summary.totalVes);
}

class _BoughtWithRatesAccumulator {
  Decimal usd = Decimal.zero;
  Decimal ves = Decimal.zero;
  final Map<Decimal, Decimal> vesByBcv = {};
  final Map<Decimal, Decimal> vesByUsdt = {};
  int count = 0;
  bool hasMissingRate = false;
}

void _addToBucket(Map<Decimal, Decimal> buckets, Decimal rate, Decimal amount) {
  if (amount == Decimal.zero) return;
  buckets[rate] = (buckets[rate] ?? Decimal.zero) + amount;
}

_BoughtWithRatesAccumulator _accumulateBoughtWithRates({
  required List<ShoppingListItem> items,
  required Map<String, PurchaseRates> purchaseRatesByItemId,
}) {
  final acc = _BoughtWithRatesAccumulator();

  for (final item in items) {
    if (item.status != ShoppingItemStatus.bought) continue;
    final boughtPrice = item.boughtPrice;
    final boughtCurrency = item.boughtCurrency;
    if (boughtPrice == null || boughtCurrency == null) continue;

    acc.count++;
    final rates = purchaseRatesByItemId[item.id];
    if (rates == null ||
        rates.bcvRate <= Decimal.zero ||
        rates.usdtRate <= Decimal.zero) {
      acc.hasMissingRate = true;
      continue;
    }

    final line = boughtPrice * item.quantity;
    switch (boughtCurrency) {
      case ShoppingCurrency.usd:
        final lineVes = line * rates.bcvRate;
        acc.usd += line;
        acc.ves += lineVes;
        _addToBucket(acc.vesByUsdt, rates.usdtRate, lineVes);
      case ShoppingCurrency.ves:
        acc.ves += line;
        _addToBucket(acc.vesByBcv, rates.bcvRate, line);
        _addToBucket(acc.vesByUsdt, rates.usdtRate, line);
    }
  }

  return acc;
}

ShoppingMoneySummary _summarizeBought(_BoughtWithRatesAccumulator bought) {
  return ShoppingMoneySummary(
    totalUsd: _sumAndRoundHalfEven(
      base: bought.usd,
      ratiosByDivisor: bought.vesByBcv,
    ),
    totalVes: roundHalfEven(bought.ves, scale: shoppingPriceScale),
    usdtToSell: _sumAndRoundHalfEven(
      base: Decimal.zero,
      ratiosByDivisor: bought.vesByUsdt,
    ),
  );
}

ShoppingMoneySummary _summarizeUpdated({
  required _BoughtWithRatesAccumulator bought,
  required _RawCurrencyAccumulator estimated,
  required Decimal? validBcv,
  required Decimal? validUsdt,
}) {
  final hasEstimated = estimated.usd != Decimal.zero || estimated.hasVes;
  if (!hasEstimated) {
    return _summarizeBought(bought);
  }

  if (validBcv == null || validUsdt == null) {
    if (estimated.hasVes && validBcv == null) {
      return const ShoppingMoneySummary(
        totalUsd: null,
        totalVes: null,
        usdtToSell: null,
      );
    }
    final combinedVesByBcv = Map<Decimal, Decimal>.of(bought.vesByBcv);
    if (estimated.hasVes && validBcv != null) {
      _addToBucket(combinedVesByBcv, validBcv, estimated.ves);
    }
    return ShoppingMoneySummary(
      totalUsd: _sumAndRoundHalfEven(
        base: bought.usd + estimated.usd,
        ratiosByDivisor: combinedVesByBcv,
      ),
      totalVes: null,
      usdtToSell: null,
    );
  }

  final estimatedVesRaw = (estimated.usd * validBcv) + estimated.ves;
  final combinedVes = bought.ves + estimatedVesRaw;
  final combinedVesByBcv = Map<Decimal, Decimal>.of(bought.vesByBcv);
  _addToBucket(combinedVesByBcv, validBcv, estimated.ves);
  final combinedVesByUsdt = Map<Decimal, Decimal>.of(bought.vesByUsdt);
  _addToBucket(combinedVesByUsdt, validUsdt, estimatedVesRaw);

  return ShoppingMoneySummary(
    totalUsd: _sumAndRoundHalfEven(
      base: bought.usd + estimated.usd,
      ratiosByDivisor: combinedVesByBcv,
    ),
    totalVes: roundHalfEven(combinedVes, scale: shoppingPriceScale),
    usdtToSell: _sumAndRoundHalfEven(
      base: Decimal.zero,
      ratiosByDivisor: combinedVesByUsdt,
    ),
  );
}

/// Pure-Dart calculation of estimated (pending priced items), bought (each
/// purchase's stored rates), and combined updated totals for a shopping list.
///
/// Intermediate products and sums remain at full [Decimal] precision; each final
/// output is rounded once half-to-even to 2 decimal places.
ShoppingListTotals computeShoppingListTotals({
  required List<ShoppingListItem> items,
  required Map<String, Product> productsById,
  required Decimal? bcvRate,
  required Decimal? usdtRate,
  required Map<String, PurchaseRates> purchaseRatesByItemId,
}) {
  final acc = _accumulateListItems(items: items, productsById: productsById);
  final boughtAcc = _accumulateBoughtWithRates(
    items: items,
    purchaseRatesByItemId: purchaseRatesByItemId,
  );

  final validBcv = bcvRate != null && bcvRate > Decimal.zero ? bcvRate : null;
  final validUsdt = usdtRate != null && usdtRate > Decimal.zero
      ? usdtRate
      : null;

  final estimatedSummary = _summarize(
    acc.estimated,
    bcvRate: validBcv,
    usdtRate: validUsdt,
  );

  const missingSummary = ShoppingMoneySummary(
    totalUsd: null,
    totalVes: null,
    usdtToSell: null,
  );

  final ShoppingMoneySummary boughtSummary;
  final ShoppingMoneySummary updatedSummary;
  if (boughtAcc.hasMissingRate) {
    boughtSummary = missingSummary;
    updatedSummary = missingSummary;
  } else if (boughtAcc.count == 0) {
    boughtSummary = _summarize(
      acc.bought,
      bcvRate: validBcv,
      usdtRate: validUsdt,
    );
    updatedSummary = _summarize(
      acc.updated,
      bcvRate: validBcv,
      usdtRate: validUsdt,
    );
  } else {
    boughtSummary = _summarizeBought(boughtAcc);
    updatedSummary = _summarizeUpdated(
      bought: boughtAcc,
      estimated: acc.estimated,
      validBcv: validBcv,
      validUsdt: validUsdt,
    );
  }

  return ShoppingListTotals(
    estimated: ShoppingEstimatedTotals(
      totalUsd: estimatedSummary.totalUsd,
      totalVes: estimatedSummary.totalVes,
      usdtToSell: estimatedSummary.usdtToSell,
      unpricedItems: acc.unpricedItems,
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
  return _sumAndRoundHalfEven(
    base: Decimal.zero,
    ratiosByDivisor: {denominator: numerator},
  );
}

Decimal _sumAndRoundHalfEven({
  required Decimal base,
  required Map<Decimal, Decimal> ratiosByDivisor,
}) {
  var total = base.toRational();
  for (final entry in ratiosByDivisor.entries) {
    total += entry.value.toRational() / entry.key.toRational();
  }
  final scaled = total * _hundredRational;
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
