import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final timestamp = DateTime.utc(2026, 11, 22, 14);
  final today = DateTime.utc(2026, 11, 22);

  Product makeProduct({
    required String id,
    required String name,
    ProductUnit unit = ProductUnit.unit,
    Decimal? lastPrice,
    ShoppingCurrency? lastPriceCurrency,
    DateTime? archivedAt,
  }) {
    return Product(
      id: id,
      name: name,
      unit: unit,
      lastPrice: lastPrice,
      lastPriceCurrency: lastPriceCurrency,
      archivedAt: archivedAt,
      createdAt: timestamp,
      updatedAt: timestamp,
    );
  }

  PurchaseRecord purchase(
    String productId,
    DateTime date, {
    String quantity = '1.000',
  }) {
    return PurchaseRecord(
      productId: productId,
      recordedOn: date,
      quantity: Decimal.parse(quantity),
    );
  }

  group('computeShoppingRecommendations rules', () {
    test('excludes products with fewer than 2 distinct purchase dates', () {
      final rice = makeProduct(id: 'p-rice', name: 'Rice');

      final recommendations = computeShoppingRecommendations(
        purchases: [purchase(rice.id, DateTime.utc(2026, 11, 20))],
        productsById: {rice.id: rice},
        today: today,
      );

      expect(recommendations, isEmpty);
    });

    test('counts duplicate same-day purchases once for dates and intervals', () {
      final beans = makeProduct(id: 'p-beans', name: 'Beans');

      // Same-day Nov 20 purchases only count as 1 distinct date -> excluded.
      final singleDateRecommendations = computeShoppingRecommendations(
        purchases: [
          purchase(beans.id, DateTime.utc(2026, 11, 20), quantity: '2'),
          purchase(beans.id, DateTime.utc(2026, 11, 20), quantity: '4'),
        ],
        productsById: {beans.id: beans},
        today: today,
      );
      expect(singleDateRecommendations, isEmpty);

      // Nov 10 + two purchases on Nov 20 -> 2 distinct dates, interval = 10.0,
      // nextDue = Nov 30 (outside +7 = Nov 29), let's test Nov 15 + two on Nov 20 -> gap 5 -> due Nov 25.
      final recommendations = computeShoppingRecommendations(
        purchases: [
          purchase(beans.id, DateTime.utc(2026, 11, 15), quantity: '1.000'),
          purchase(beans.id, DateTime.utc(2026, 11, 20), quantity: '2.000'),
          purchase(beans.id, DateTime.utc(2026, 11, 20), quantity: '3.000'),
        ],
        productsById: {beans.id: beans},
        today: today,
      );

      expect(recommendations, hasLength(1));
      expect(recommendations.single.avgIntervalDays, Decimal.parse('5.0'));
      expect(recommendations.single.lastPurchasedOn, DateTime.utc(2026, 11, 20));
      expect(recommendations.single.nextDue, DateTime.utc(2026, 11, 25));
      expect(recommendations.single.suggestedQuantity, Decimal.parse('2.000'));
    });

    test('rounds avg_interval_days to 1 decimal and next_due days with ROUND_HALF_EVEN', () {
      // 8.5 -> even integer 8 (Nov 18 + 8 = Nov 26).
      final evenHalf = makeProduct(id: 'p-even', name: 'Even Half');
      // 7.5 -> even integer 8 (Nov 18 + 8 = Nov 26).
      final oddHalf = makeProduct(id: 'p-odd', name: 'Odd Half');

      final recommendations = computeShoppingRecommendations(
        purchases: [
          // Gaps: 10 and 7 -> avg 8.5 -> roundHalfEven 8.
          purchase(evenHalf.id, DateTime.utc(2026, 11, 1)),
          purchase(evenHalf.id, DateTime.utc(2026, 11, 11)),
          purchase(evenHalf.id, DateTime.utc(2026, 11, 18)),
          // Gaps: 8 and 7 -> avg 7.5 -> roundHalfEven 8.
          purchase(oddHalf.id, DateTime.utc(2026, 11, 3)),
          purchase(oddHalf.id, DateTime.utc(2026, 11, 11)),
          purchase(oddHalf.id, DateTime.utc(2026, 11, 18)),
        ],
        productsById: {evenHalf.id: evenHalf, oddHalf.id: oddHalf},
        today: today,
      );

      expect(recommendations, hasLength(2));
      expect(recommendations[0].avgIntervalDays, Decimal.parse('8.5'));
      expect(recommendations[0].nextDue, DateTime.utc(2026, 11, 26));
      expect(recommendations[1].avgIntervalDays, Decimal.parse('7.5'));
      expect(recommendations[1].nextDue, DateTime.utc(2026, 11, 26));
    });

    test('includes next_due == today + 7 and excludes next_due == today + 8', () {
      final onBoundary = makeProduct(id: 'p-in', name: 'Included');
      final pastBoundary = makeProduct(id: 'p-out', name: 'Excluded');

      // today = Nov 22 -> cutoff = Nov 29.
      // onBoundary: Nov 10, Nov 19 (gap 9) -> nextDue = Nov 28? Wait: Nov 11, Nov 20 (gap 9) -> Nov 29 (== today + 7).
      // pastBoundary: Nov 10, Nov 20 (gap 10) -> Nov 30 (== today + 8).
      final recommendations = computeShoppingRecommendations(
        purchases: [
          purchase(onBoundary.id, DateTime.utc(2026, 11, 11)),
          purchase(onBoundary.id, DateTime.utc(2026, 11, 20)),
          purchase(pastBoundary.id, DateTime.utc(2026, 11, 10)),
          purchase(pastBoundary.id, DateTime.utc(2026, 11, 20)),
        ],
        productsById: {onBoundary.id: onBoundary, pastBoundary.id: pastBoundary},
        today: today,
      );

      expect(recommendations.map((r) => r.productId), [onBoundary.id]);
      expect(recommendations.single.nextDue, DateTime.utc(2026, 11, 29));
    });

    test('excludes archived products', () {
      final archived = makeProduct(
        id: 'p-archived',
        name: 'Old Sugar',
        archivedAt: DateTime.utc(2026, 11, 21),
      );

      final recommendations = computeShoppingRecommendations(
        purchases: [
          purchase(archived.id, DateTime.utc(2026, 11, 1)),
          purchase(archived.id, DateTime.utc(2026, 11, 10)),
        ],
        productsById: {archived.id: archived},
        today: today,
      );

      expect(recommendations, isEmpty);
    });

    test('sorts by next_due ascending, then product name, then product id', () {
      final laterMilk = makeProduct(id: 'p-1', name: 'Milk');
      final breadB = makeProduct(id: 'p-b', name: 'Bread');
      final breadA = makeProduct(id: 'p-a', name: 'Bread');
      final apples = makeProduct(id: 'p-z', name: 'Apples');

      final recommendations = computeShoppingRecommendations(
        purchases: [
          // Apples: Nov 15, Nov 20 -> gap 5 -> due Nov 25
          purchase(apples.id, DateTime.utc(2026, 11, 15)),
          purchase(apples.id, DateTime.utc(2026, 11, 20)),
          // Bread (p-b): Nov 15, Nov 20 -> gap 5 -> due Nov 25
          purchase(breadB.id, DateTime.utc(2026, 11, 15)),
          purchase(breadB.id, DateTime.utc(2026, 11, 20)),
          // Bread (p-a): Nov 15, Nov 20 -> gap 5 -> due Nov 25
          purchase(breadA.id, DateTime.utc(2026, 11, 15)),
          purchase(breadA.id, DateTime.utc(2026, 11, 20)),
          // Milk: Nov 11, Nov 18 -> gap 7 -> due Nov 25? Make it due Nov 24: Nov 16, Nov 20 -> due Nov 24.
          purchase(laterMilk.id, DateTime.utc(2026, 11, 16)),
          purchase(laterMilk.id, DateTime.utc(2026, 11, 20)),
        ],
        productsById: {
          laterMilk.id: laterMilk,
          breadB.id: breadB,
          breadA.id: breadA,
          apples.id: apples,
        },
        today: today,
      );

      expect(recommendations.map((r) => r.productId).toList(), [
        laterMilk.id, // Nov 24
        apples.id, // Nov 25, Apples
        breadA.id, // Nov 25, Bread, p-a
        breadB.id, // Nov 25, Bread, p-b
      ]);
    });

    test('suggested_quantity is the mean of purchase quantities rounded half-even to 3 decimals', () {
      final oats = makeProduct(id: 'p-oats', name: 'Oats');

      // (1.000 + 2.000 + 2.000) / 3 = 1.666666... -> 1.667
      final recommendations = computeShoppingRecommendations(
        purchases: [
          purchase(oats.id, DateTime.utc(2026, 11, 1), quantity: '1.000'),
          purchase(oats.id, DateTime.utc(2026, 11, 10), quantity: '2.000'),
          purchase(oats.id, DateTime.utc(2026, 11, 18), quantity: '2.000'),
        ],
        productsById: {oats.id: oats},
        today: today,
      );

      expect(recommendations.single.suggestedQuantity, Decimal.parse('1.667'));
    });
  });

  group('ahorra-api parity (service_test.py Rule 13)', () {
    test('computes intervals, threshold, quantity, and totals matching ahorra-api', () {
      final pDue = makeProduct(
        id: 'p-due',
        name: 'Milk',
        unit: ProductUnit.kg,
        lastPrice: Decimal.parse('2.00'),
        lastPriceCurrency: ShoppingCurrency.usd,
      );
      final pNotDue = makeProduct(
        id: 'p-not-due',
        name: 'Coffee',
        unit: ProductUnit.kg,
        lastPrice: Decimal.parse('8.00'),
        lastPriceCurrency: ShoppingCurrency.usd,
      );
      final pArchived = makeProduct(
        id: 'p-archived',
        name: 'Old',
        unit: ProductUnit.kg,
        lastPrice: Decimal.parse('1.00'),
        lastPriceCurrency: ShoppingCurrency.usd,
        archivedAt: timestamp,
      );

      // Deleted-list purchase (Nov 11, qty 99.000) is excluded by data query before
      // entering computeShoppingRecommendations.
      final purchases = [
        purchase(pDue.id, DateTime.utc(2026, 11, 1), quantity: '2.000'),
        purchase(pDue.id, DateTime.utc(2026, 11, 11), quantity: '3.000'),
        purchase(pDue.id, DateTime.utc(2026, 11, 18), quantity: '4.000'),
        purchase(pNotDue.id, DateTime.utc(2026, 11, 1), quantity: '1.000'),
        purchase(pNotDue.id, DateTime.utc(2026, 11, 21), quantity: '1.000'),
        purchase(pArchived.id, DateTime.utc(2026, 11, 1), quantity: '1.000'),
        purchase(pArchived.id, DateTime.utc(2026, 11, 10), quantity: '1.000'),
      ];

      final productsById = {
        pDue.id: pDue,
        pNotDue.id: pNotDue,
        pArchived.id: pArchived,
      };

      final items = computeShoppingRecommendations(
        purchases: purchases,
        productsById: productsById,
        today: today,
      );

      expect(items, hasLength(1));
      final rec = items.single;
      expect(rec.productId, pDue.id);
      expect(rec.avgIntervalDays, Decimal.parse('8.5'));
      expect(rec.lastPurchasedOn, DateTime.utc(2026, 11, 18));
      expect(rec.nextDue, DateTime.utc(2026, 11, 26));
      expect(rec.suggestedQuantity, Decimal.parse('3.000'));

      final pendingItems = items
          .map(
            (r) => ShoppingListItem(
              id: r.productId,
              listId: 'recommendations',
              productId: r.productId,
              quantity: r.suggestedQuantity,
              status: ShoppingItemStatus.pending,
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          )
          .toList();

      final totals = computeShoppingListTotals(
        items: pendingItems,
        productsById: productsById,
        bcvRate: Decimal.parse('900.00000000'),
        usdtRate: Decimal.parse('950.00000000'),
        purchaseRatesByItemId: const {},
      );

      expect(totals.estimated.totalUsd, Decimal.parse('6.00'));
      expect(totals.estimated.totalVes, Decimal.parse('5400.00'));
    });
  });
}
