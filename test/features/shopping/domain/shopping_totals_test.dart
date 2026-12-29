import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_errors.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 8, 12);

  Product makeProduct({
    required String id,
    required String name,
    Decimal? lastPrice,
    ShoppingCurrency? lastPriceCurrency,
  }) {
    return Product(
      id: id,
      name: name,
      unit: ProductUnit.unit,
      lastPrice: lastPrice,
      lastPriceCurrency: lastPriceCurrency,
      createdAt: now,
      updatedAt: now,
    );
  }

  ShoppingListItem makePendingItem({
    required String id,
    required String productId,
    required Decimal quantity,
  }) {
    return ShoppingListItem(
      id: id,
      listId: 'list-1',
      productId: productId,
      quantity: quantity,
      status: ShoppingItemStatus.pending,
      createdAt: now,
      updatedAt: now,
    );
  }

  ShoppingListItem makeBoughtItem({
    required String id,
    required String productId,
    required Decimal quantity,
    required Decimal boughtPrice,
    required ShoppingCurrency boughtCurrency,
  }) {
    return ShoppingListItem(
      id: id,
      listId: 'list-1',
      productId: productId,
      quantity: quantity,
      status: ShoppingItemStatus.bought,
      boughtPrice: boughtPrice,
      boughtCurrency: boughtCurrency,
      boughtAt: now,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('computeShoppingListTotals', () {
    test(
      'computes estimated (pending priced + unpriced count) and bought totals using BCV and USDT with single half-even rounding',
      () {
        final coffee = makeProduct(
          id: 'p-coffee',
          name: 'Coffee',
          lastPrice: Decimal.parse('2.50'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final bread = makeProduct(
          id: 'p-bread',
          name: 'Bread',
          lastPrice: Decimal.parse('150.00'),
          lastPriceCurrency: ShoppingCurrency.ves,
        );
        final mystery = makeProduct(id: 'p-mystery', name: 'Mystery');
        final cheese = makeProduct(
          id: 'p-cheese',
          name: 'Cheese',
          lastPrice: Decimal.parse('4.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );

        final items = [
          makePendingItem(
            id: 'item-1',
            productId: coffee.id,
            quantity: Decimal.parse('1.500'),
          ),
          makePendingItem(
            id: 'item-2',
            productId: bread.id,
            quantity: Decimal.parse('2.000'),
          ),
          makePendingItem(
            id: 'item-3',
            productId: mystery.id,
            quantity: Decimal.one,
          ),
          makeBoughtItem(
            id: 'item-4',
            productId: cheese.id,
            quantity: Decimal.parse('1.000'),
            boughtPrice: Decimal.parse('3.00'),
            boughtCurrency: ShoppingCurrency.usd,
          ),
        ];

        final totals = computeShoppingListTotals(
          items: items,
          productsById: {
            coffee.id: coffee,
            bread.id: bread,
            mystery.id: mystery,
            cheese.id: cheese,
          },
          bcvRate: Decimal.parse('100.00'),
          usdtRate: Decimal.parse('120.00'),
          purchaseRatesByItemId: {
            'item-4': PurchaseRates(
              bcvRate: Decimal.parse('100.00'),
              usdtRate: Decimal.parse('120.00'),
            ),
          },
        );

        // Pending priced: 2.50 * 1.5 * 100 = 375.00 + 150 * 2 = 300.00 -> 675.00 VES
        expect(totals.estimated.unpricedItems, 1);
        expect(totals.estimated.totalVes, Decimal.parse('675.00'));
        expect(totals.estimated.totalUsd, Decimal.parse('6.75'));
        // 675 / 120 = 5.625 -> half-even rounds to 5.62
        expect(totals.estimated.usdtToSell, Decimal.parse('5.62'));

        // Bought: 3.00 * 1 * 100 = 300.00 VES -> 3.00 USD, 300 / 120 = 2.50 USDT
        expect(totals.bought.totalVes, Decimal.parse('300.00'));
        expect(totals.bought.totalUsd, Decimal.parse('3.00'));
        expect(totals.bought.usdtToSell, Decimal.parse('2.50'));

        // Updated combined: 675 + 300 = 975.00 VES -> 9.75 USD, 975 / 120 = 8.125 -> 8.12 USDT
        expect(totals.updated.totalVes, Decimal.parse('975.00'));
        expect(totals.updated.totalUsd, Decimal.parse('9.75'));
        expect(totals.updated.usdtToSell, Decimal.parse('8.12'));
      },
    );

    test(
      'never rounds intermediate line totals before summing and applies half-even at 2 decimals once',
      () {
        final itemA = makeProduct(
          id: 'p-a',
          name: 'A',
          lastPrice: Decimal.parse('0.10'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final itemB = makeProduct(
          id: 'p-b',
          name: 'B',
          lastPrice: Decimal.parse('0.10'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final itemC = makeProduct(
          id: 'p-c',
          name: 'C',
          lastPrice: Decimal.parse('0.10'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );

        // Each line = 0.10 * 0.150 = 0.015 USD (if rounded per line to 0.02, sum would be 0.06).
        // Exact sum = 0.045 USD -> half-even once -> 0.04 USD.
        final totals = computeShoppingListTotals(
          items: [
            makePendingItem(
              id: 'i-1',
              productId: itemA.id,
              quantity: Decimal.parse('0.150'),
            ),
            makePendingItem(
              id: 'i-2',
              productId: itemB.id,
              quantity: Decimal.parse('0.150'),
            ),
            makePendingItem(
              id: 'i-3',
              productId: itemC.id,
              quantity: Decimal.parse('0.150'),
            ),
          ],
          productsById: {itemA.id: itemA, itemB.id: itemB, itemC.id: itemC},
          bcvRate: Decimal.parse('100.00'),
          usdtRate: Decimal.parse('100.00'),
          purchaseRatesByItemId: const {},
        );

        expect(totals.estimated.totalVes, Decimal.parse('4.50'));
        expect(totals.estimated.totalUsd, Decimal.parse('0.04'));
        expect(totals.estimated.usdtToSell, Decimal.parse('0.04'));
      },
    );

    test(
      'omits Bs and USDT values (never zero) when either rate is missing',
      () {
        final coffee = makeProduct(
          id: 'p-coffee',
          name: 'Coffee',
          lastPrice: Decimal.parse('5.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final bread = makeProduct(
          id: 'p-bread',
          name: 'Bread',
          lastPrice: Decimal.parse('200.00'),
          lastPriceCurrency: ShoppingCurrency.ves,
        );

        final usdOnlyMissingUsdt = computeShoppingListTotals(
          items: [
            makePendingItem(
              id: 'i-1',
              productId: coffee.id,
              quantity: Decimal.parse('2.000'),
            ),
          ],
          productsById: {coffee.id: coffee},
          bcvRate: Decimal.parse('100.00'),
          usdtRate: null,
          purchaseRatesByItemId: const {},
        );

        expect(usdOnlyMissingUsdt.estimated.totalUsd, Decimal.parse('10.00'));
        expect(usdOnlyMissingUsdt.estimated.totalVes, isNull);
        expect(usdOnlyMissingUsdt.estimated.usdtToSell, isNull);

        final mixedMissingBcv = computeShoppingListTotals(
          items: [
            makePendingItem(
              id: 'i-1',
              productId: coffee.id,
              quantity: Decimal.one,
            ),
            makePendingItem(
              id: 'i-2',
              productId: bread.id,
              quantity: Decimal.one,
            ),
          ],
          productsById: {coffee.id: coffee, bread.id: bread},
          bcvRate: null,
          usdtRate: Decimal.parse('120.00'),
          purchaseRatesByItemId: const {},
        );

        expect(mixedMissingBcv.estimated.totalUsd, isNull);
        expect(mixedMissingBcv.estimated.totalVes, isNull);
        expect(mixedMissingBcv.estimated.usdtToSell, isNull);
      },
    );

    test(
      'bought item recorded with BCV 100 and today BCV 200 uses stored rate 100',
      () {
        final coffee = makeProduct(
          id: 'p-coffee',
          name: 'Coffee',
          lastPrice: Decimal.parse('2.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );

        final totals = computeShoppingListTotals(
          items: [
            makeBoughtItem(
              id: 'item-1',
              productId: coffee.id,
              quantity: Decimal.parse('1.500'),
              boughtPrice: Decimal.parse('2.00'),
              boughtCurrency: ShoppingCurrency.usd,
            ),
          ],
          productsById: {coffee.id: coffee},
          bcvRate: Decimal.parse('200.00'),
          usdtRate: Decimal.parse('240.00'),
          purchaseRatesByItemId: {
            'item-1': PurchaseRates(
              bcvRate: Decimal.parse('100.00'),
              usdtRate: Decimal.parse('120.00'),
            ),
          },
        );

        expect(totals.bought.totalVes, Decimal.parse('300.00'));
        expect(totals.bought.totalUsd, Decimal.parse('3.00'));
        expect(totals.bought.usdtToSell, Decimal.parse('2.50'));
      },
    );

    test(
      'pending item still uses today rate while bought uses stored rate',
      () {
        final boughtProd = makeProduct(
          id: 'p-coffee',
          name: 'Coffee',
          lastPrice: Decimal.parse('2.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final pendingProd = makeProduct(
          id: 'p-pasta',
          name: 'Pasta',
          lastPrice: Decimal.parse('3.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );

        final totals = computeShoppingListTotals(
          items: [
            makeBoughtItem(
              id: 'bought-item',
              productId: boughtProd.id,
              quantity: Decimal.one,
              boughtPrice: Decimal.parse('2.00'),
              boughtCurrency: ShoppingCurrency.usd,
            ),
            makePendingItem(
              id: 'pending-item',
              productId: pendingProd.id,
              quantity: Decimal.one,
            ),
          ],
          productsById: {
            boughtProd.id: boughtProd,
            pendingProd.id: pendingProd,
          },
          bcvRate: Decimal.parse('200.00'),
          usdtRate: Decimal.parse('250.00'),
          purchaseRatesByItemId: {
            'bought-item': PurchaseRates(
              bcvRate: Decimal.parse('100.00'),
              usdtRate: Decimal.parse('120.00'),
            ),
          },
        );

        expect(totals.estimated.totalVes, Decimal.parse('600.00'));
        expect(totals.estimated.totalUsd, Decimal.parse('3.00'));
        expect(totals.estimated.usdtToSell, Decimal.parse('2.40'));
        expect(totals.bcvRate, Decimal.parse('200.00'));
        expect(totals.usdtRate, Decimal.parse('250.00'));
        expect(totals.bought.totalVes, Decimal.parse('200.00'));
        expect(totals.bought.totalUsd, Decimal.parse('2.00'));
        expect(totals.bought.usdtToSell, Decimal.parse('1.67'));
      },
    );

    test('mixed-currency bought list uses each purchase rate and rounds once', () {
      final bread = makeProduct(id: 'p-bread', name: 'Bread');
      final milk = makeProduct(id: 'p-milk', name: 'Milk');
      final sugar = makeProduct(id: 'p-sugar', name: 'Sugar');

      // VES: 100 + 150 + 200 = 450.00
      // USD: 100/120 (0.8333...) + 150/180 (0.8333...) + 1.00 = 2.6666... -> 2.67
      // USDT: 100/120 (0.8333...) + 150/180 (0.8333...) + 200/250 (0.80) = 2.4666... -> 2.47
      final totals = computeShoppingListTotals(
        items: [
          makeBoughtItem(
            id: 'i-1',
            productId: bread.id,
            quantity: Decimal.one,
            boughtPrice: Decimal.parse('100.00'),
            boughtCurrency: ShoppingCurrency.ves,
          ),
          makeBoughtItem(
            id: 'i-2',
            productId: milk.id,
            quantity: Decimal.one,
            boughtPrice: Decimal.parse('150.00'),
            boughtCurrency: ShoppingCurrency.ves,
          ),
          makeBoughtItem(
            id: 'i-3',
            productId: sugar.id,
            quantity: Decimal.one,
            boughtPrice: Decimal.parse('1.00'),
            boughtCurrency: ShoppingCurrency.usd,
          ),
        ],
        productsById: {bread.id: bread, milk.id: milk, sugar.id: sugar},
        bcvRate: Decimal.parse('200.00'),
        usdtRate: Decimal.parse('250.00'),
        purchaseRatesByItemId: {
          'i-1': PurchaseRates(
            bcvRate: Decimal.parse('120.00'),
            usdtRate: Decimal.parse('120.00'),
          ),
          'i-2': PurchaseRates(
            bcvRate: Decimal.parse('180.00'),
            usdtRate: Decimal.parse('180.00'),
          ),
          'i-3': PurchaseRates(
            bcvRate: Decimal.parse('200.00'),
            usdtRate: Decimal.parse('250.00'),
          ),
        },
      );

      expect(totals.bought.totalVes, Decimal.parse('450.00'));
      expect(totals.bought.totalUsd, Decimal.parse('2.67'));
      expect(totals.bought.usdtToSell, Decimal.parse('2.47'));
    });

    test(
      'bought item without stored rate makes bought and updated totals null, never 0',
      () {
        final coffee = makeProduct(
          id: 'p-coffee',
          name: 'Coffee',
          lastPrice: Decimal.parse('2.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final pasta = makeProduct(
          id: 'p-pasta',
          name: 'Pasta',
          lastPrice: Decimal.parse('3.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );

        final totals = computeShoppingListTotals(
          items: [
            makeBoughtItem(
              id: 'bought-no-rate',
              productId: coffee.id,
              quantity: Decimal.one,
              boughtPrice: Decimal.parse('2.00'),
              boughtCurrency: ShoppingCurrency.usd,
            ),
            makePendingItem(
              id: 'pending-1',
              productId: pasta.id,
              quantity: Decimal.one,
            ),
          ],
          productsById: {coffee.id: coffee, pasta.id: pasta},
          bcvRate: Decimal.parse('200.00'),
          usdtRate: Decimal.parse('250.00'),
          purchaseRatesByItemId: const {},
        );

        expect(totals.bought.totalUsd, isNull);
        expect(totals.bought.totalVes, isNull);
        expect(totals.bought.usdtToSell, isNull);
        expect(totals.updated.totalUsd, isNull);
        expect(totals.updated.totalVes, isNull);
        expect(totals.updated.usdtToSell, isNull);
        expect(totals.estimated.totalVes, Decimal.parse('600.00'));
        expect(totals.estimated.totalUsd, Decimal.parse('3.00'));
        expect(totals.estimated.usdtToSell, Decimal.parse('2.40'));
      },
    );

    test(
      'updated equals bought (stored) plus estimated (today), summed raw and rounded once',
      () {
        final coffee = makeProduct(
          id: 'p-coffee',
          name: 'Coffee',
          lastPrice: Decimal.parse('2.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final pasta = makeProduct(
          id: 'p-pasta',
          name: 'Pasta',
          lastPrice: Decimal.parse('3.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );

        final mixedRatesTotals = computeShoppingListTotals(
          items: [
            makeBoughtItem(
              id: 'bought-item',
              productId: coffee.id,
              quantity: Decimal.one,
              boughtPrice: Decimal.parse('2.00'),
              boughtCurrency: ShoppingCurrency.usd,
            ),
            makePendingItem(
              id: 'pending-item',
              productId: pasta.id,
              quantity: Decimal.one,
            ),
          ],
          productsById: {coffee.id: coffee, pasta.id: pasta},
          bcvRate: Decimal.parse('200.00'),
          usdtRate: Decimal.parse('250.00'),
          purchaseRatesByItemId: {
            'bought-item': PurchaseRates(
              bcvRate: Decimal.parse('100.00'),
              usdtRate: Decimal.parse('120.00'),
            ),
          },
        );

        // Bought: 200.00 VES, 2.00 USD, 200/120 = 1.6666... -> 1.67 USDT
        // Estimated: 600.00 VES, 3.00 USD, 600/250 = 2.40 USDT
        // Updated raw: 800.00 VES, 5.00 USD, 1.6666... + 2.40 = 4.0666... -> 4.07 USDT
        expect(mixedRatesTotals.updated.totalVes, Decimal.parse('800.00'));
        expect(mixedRatesTotals.updated.totalUsd, Decimal.parse('5.00'));
        expect(mixedRatesTotals.updated.usdtToSell, Decimal.parse('4.07'));

        // Verify intermediate unrounded sum across bought (stored) + pending (today):
        // 100/120 (0.8333...) + 100/120 (0.8333...) = 1.6666... -> 1.67 (not 0.83 + 0.83 = 1.66)
        final bread = makeProduct(
          id: 'p-bread',
          name: 'Bread',
          lastPrice: Decimal.parse('100.00'),
          lastPriceCurrency: ShoppingCurrency.ves,
        );
        final milk = makeProduct(
          id: 'p-milk',
          name: 'Milk',
          lastPrice: Decimal.parse('100.00'),
          lastPriceCurrency: ShoppingCurrency.ves,
        );
        final singleRoundTotals = computeShoppingListTotals(
          items: [
            makeBoughtItem(
              id: 'b-1',
              productId: bread.id,
              quantity: Decimal.one,
              boughtPrice: Decimal.parse('100.00'),
              boughtCurrency: ShoppingCurrency.ves,
            ),
            makePendingItem(
              id: 'p-1',
              productId: milk.id,
              quantity: Decimal.one,
            ),
          ],
          productsById: {bread.id: bread, milk.id: milk},
          bcvRate: Decimal.parse('120.00'),
          usdtRate: Decimal.parse('120.00'),
          purchaseRatesByItemId: {
            'b-1': PurchaseRates(
              bcvRate: Decimal.parse('120.00'),
              usdtRate: Decimal.parse('120.00'),
            ),
          },
        );

        expect(singleRoundTotals.bought.totalUsd, Decimal.parse('0.83'));
        expect(singleRoundTotals.estimated.totalUsd, Decimal.parse('0.83'));
        expect(singleRoundTotals.updated.totalVes, Decimal.parse('200.00'));
        expect(singleRoundTotals.updated.totalUsd, Decimal.parse('1.67'));
        expect(singleRoundTotals.updated.usdtToSell, Decimal.parse('1.67'));
      },
    );

    test(
      'bought totals stay computed from stored rates when today rates are missing while estimated stays null',
      () {
        final coffee = makeProduct(
          id: 'p-coffee',
          name: 'Coffee',
          lastPrice: Decimal.parse('2.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final bread = makeProduct(
          id: 'p-bread',
          name: 'Bread',
          lastPrice: Decimal.parse('150.00'),
          lastPriceCurrency: ShoppingCurrency.ves,
        );

        final totals = computeShoppingListTotals(
          items: [
            makeBoughtItem(
              id: 'b-1',
              productId: coffee.id,
              quantity: Decimal.one,
              boughtPrice: Decimal.parse('2.00'),
              boughtCurrency: ShoppingCurrency.usd,
            ),
            makePendingItem(
              id: 'p-1',
              productId: bread.id,
              quantity: Decimal.one,
            ),
          ],
          productsById: {coffee.id: coffee, bread.id: bread},
          bcvRate: null,
          usdtRate: null,
          purchaseRatesByItemId: {
            'b-1': PurchaseRates(
              bcvRate: Decimal.parse('100.00'),
              usdtRate: Decimal.parse('120.00'),
            ),
          },
        );

        expect(totals.bought.totalUsd, Decimal.parse('2.00'));
        expect(totals.bought.totalVes, Decimal.parse('200.00'));
        expect(totals.bought.usdtToSell, Decimal.parse('1.67'));
        expect(totals.estimated.totalUsd, isNull);
        expect(totals.estimated.totalVes, isNull);
        expect(totals.estimated.usdtToSell, isNull);
        expect(totals.updated.totalUsd, isNull);
        expect(totals.updated.totalVes, isNull);
        expect(totals.updated.usdtToSell, isNull);
      },
    );
  });

  group('computeShoppingCloseExpense', () {
    test(
      'refuses closing when no item is bought even if pending items exist',
      () {
        final coffee = makeProduct(
          id: 'p-coffee',
          name: 'Coffee',
          lastPrice: Decimal.parse('3.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );

        expect(
          () => computeShoppingCloseExpense(
            items: [
              makePendingItem(
                id: 'item-1',
                productId: coffee.id,
                quantity: Decimal.one,
              ),
            ],
            productsById: {coffee.id: coffee},
            bcvRate: Decimal.parse('220.00'),
          ),
          throwsA(isA<NothingBoughtException>()),
        );
      },
    );

    test(
      'uses direct sum and shared currency when all bought items are in USD or VES, ignoring pending items',
      () {
        final a = makeProduct(id: 'p-a', name: 'A');
        final b = makeProduct(id: 'p-b', name: 'B');
        final pending = makeProduct(
          id: 'p-pending',
          name: 'Pending',
          lastPrice: Decimal.parse('99.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );

        // 0.150 * 0.10 = 0.015 + 0.150 * 0.20 = 0.030 => 0.045 -> half-even once -> 0.04 USD.
        final usdResult = computeShoppingCloseExpense(
          items: [
            makeBoughtItem(
              id: 'i-1',
              productId: a.id,
              quantity: Decimal.parse('0.150'),
              boughtPrice: Decimal.parse('0.10'),
              boughtCurrency: ShoppingCurrency.usd,
            ),
            makeBoughtItem(
              id: 'i-2',
              productId: b.id,
              quantity: Decimal.parse('0.150'),
              boughtPrice: Decimal.parse('0.20'),
              boughtCurrency: ShoppingCurrency.usd,
            ),
            makePendingItem(
              id: 'i-3',
              productId: pending.id,
              quantity: Decimal.one,
            ),
          ],
          productsById: {a.id: a, b.id: b, pending.id: pending},
          bcvRate: null,
        );

        expect(usdResult.amount, Decimal.parse('0.04'));
        expect(usdResult.currency, ShoppingCurrency.usd);
        expect(usdResult.boughtCount, 2);

        final vesResult = computeShoppingCloseExpense(
          items: [
            makeBoughtItem(
              id: 'i-4',
              productId: a.id,
              quantity: Decimal.parse('2.000'),
              boughtPrice: Decimal.parse('150.25'),
              boughtCurrency: ShoppingCurrency.ves,
            ),
          ],
          productsById: {a.id: a},
          bcvRate: null,
        );

        expect(vesResult.amount, Decimal.parse('300.50'));
        expect(vesResult.currency, ShoppingCurrency.ves);
        expect(vesResult.boughtCount, 1);
      },
    );

    test(
      'converts USD bought items to Bs using BCV rate and rounds half-even once when currencies are mixed',
      () {
        final coffee = makeProduct(id: 'p-coffee', name: 'Coffee');
        final bread = makeProduct(id: 'p-bread', name: 'Bread');

        // 1.500 * 1.15 * 100.00 = 172.500 + 2.000 * 100.0025 = 200.005 -> 372.505 -> 372.50
        final result = computeShoppingCloseExpense(
          items: [
            makeBoughtItem(
              id: 'i-1',
              productId: coffee.id,
              quantity: Decimal.parse('1.500'),
              boughtPrice: Decimal.parse('1.15'),
              boughtCurrency: ShoppingCurrency.usd,
            ),
            makeBoughtItem(
              id: 'i-2',
              productId: bread.id,
              quantity: Decimal.parse('2.000'),
              boughtPrice: Decimal.parse('100.0025'),
              boughtCurrency: ShoppingCurrency.ves,
            ),
          ],
          productsById: {coffee.id: coffee, bread.id: bread},
          bcvRate: Decimal.parse('100.00'),
        );

        expect(result.amount, Decimal.parse('372.50'));
        expect(result.currency, ShoppingCurrency.ves);
        expect(result.boughtCount, 2);
      },
    );

    test(
      'refuses mixed currencies with CloseRatesUnavailableException when BCV rate is missing',
      () {
        final coffee = makeProduct(id: 'p-coffee', name: 'Coffee');
        final bread = makeProduct(id: 'p-bread', name: 'Bread');

        expect(
          () => computeShoppingCloseExpense(
            items: [
              makeBoughtItem(
                id: 'i-1',
                productId: coffee.id,
                quantity: Decimal.one,
                boughtPrice: Decimal.parse('2.00'),
                boughtCurrency: ShoppingCurrency.usd,
              ),
              makeBoughtItem(
                id: 'i-2',
                productId: bread.id,
                quantity: Decimal.one,
                boughtPrice: Decimal.parse('150.00'),
                boughtCurrency: ShoppingCurrency.ves,
              ),
            ],
            productsById: {coffee.id: coffee, bread.id: bread},
            bcvRate: null,
          ),
          throwsA(isA<CloseRatesUnavailableException>()),
        );
      },
    );
  });

  group('computeShoppingCloseExpense equivalents', () {
    final rate = Decimal.parse('200');

    test('mixed currencies show the total in Bs and USD with one rate', () {
      final result = computeShoppingCloseExpense(
        items: [
          makeBoughtItem(
            id: 'i-usd',
            productId: 'p-a',
            quantity: Decimal.one,
            boughtPrice: Decimal.parse('5'),
            boughtCurrency: ShoppingCurrency.usd,
          ),
          makeBoughtItem(
            id: 'i-ves',
            productId: 'p-b',
            quantity: Decimal.parse('2'),
            boughtPrice: Decimal.parse('1500'),
            boughtCurrency: ShoppingCurrency.ves,
          ),
        ],
        productsById: const {},
        bcvRate: rate,
      );

      // 5 * 200 + 3000 = 4000 Bs, which is 20.00 USD at 200.
      expect(result.currency, ShoppingCurrency.ves);
      expect(result.amount, Decimal.parse('4000.00'));
      expect(result.vesEquivalent, Decimal.parse('4000.00'));
      expect(result.usdEquivalent, Decimal.parse('20.00'));
    });

    test('a single USD total with a rate also shows its Bs value', () {
      final result = computeShoppingCloseExpense(
        items: [
          makeBoughtItem(
            id: 'i-usd',
            productId: 'p-a',
            quantity: Decimal.one,
            boughtPrice: Decimal.parse('5'),
            boughtCurrency: ShoppingCurrency.usd,
          ),
        ],
        productsById: const {},
        bcvRate: rate,
      );

      expect(result.currency, ShoppingCurrency.usd);
      expect(result.usdEquivalent, Decimal.parse('5.00'));
      expect(result.vesEquivalent, Decimal.parse('1000.00'));
    });

    test('without a rate a USD-only total has no Bs value', () {
      final result = computeShoppingCloseExpense(
        items: [
          makeBoughtItem(
            id: 'i-usd',
            productId: 'p-a',
            quantity: Decimal.one,
            boughtPrice: Decimal.parse('5'),
            boughtCurrency: ShoppingCurrency.usd,
          ),
        ],
        productsById: const {},
        bcvRate: null,
      );

      expect(result.usdEquivalent, Decimal.parse('5.00'));
      expect(result.vesEquivalent, isNull);
    });

    test('without a rate a VES-only total has neither equivalent', () {
      final result = computeShoppingCloseExpense(
        items: [
          makeBoughtItem(
            id: 'i-ves',
            productId: 'p-b',
            quantity: Decimal.parse('3'),
            boughtPrice: Decimal.parse('1500'),
            boughtCurrency: ShoppingCurrency.ves,
          ),
        ],
        productsById: const {},
        bcvRate: null,
      );

      expect(result.amount, Decimal.parse('4500.00'));
      expect(result.usdEquivalent, isNull);
      expect(result.vesEquivalent, isNull);
    });
  });
}
