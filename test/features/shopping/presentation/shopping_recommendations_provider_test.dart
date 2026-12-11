import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/shopping/data/drift_shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SyncQueue queue;
  late DriftShoppingRepository repository;
  var now = DateTime.utc(2026, 12, 8, 12);

  setUp(() {
    now = DateTime.utc(2026, 12, 8, 12);
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db, now: () => now);
    repository = DriftShoppingRepository(
      database: db,
      syncQueue: queue,
      now: () => now,
    );
  });

  tearDown(() => db.close());

  Future<void> seedRates({required String valueDate}) async {
    await db
        .into(db.exchangeRates)
        .insert(
          ExchangeRatesCompanion.insert(
            id: 'bcv-$valueDate',
            kind: 'bcv',
            value: Decimal.parse('100.00000000'),
            valueDate: valueDate,
            origin: 'bcv_html',
            status: 'confirmed',
            fetchedAt: now,
          ),
        );
    await db
        .into(db.exchangeRates)
        .insert(
          ExchangeRatesCompanion.insert(
            id: 'usdt-$valueDate',
            kind: 'usdt',
            value: Decimal.parse('120.00000000'),
            valueDate: valueDate,
            origin: 'binance_p2p',
            status: 'confirmed',
            fetchedAt: now,
          ),
        );
  }

  test(
    'combines purchases, active products, and rates into recommendations and totals',
    () async {
      final milk = await repository.createProduct(
        name: 'Milk',
        unit: ProductUnit.l,
        lastPrice: Decimal.parse('2.50'),
        lastPriceCurrency: ShoppingCurrency.usd,
      );
      final bread = await repository.createProduct(
        name: 'Bread',
        unit: ProductUnit.unit,
        lastPrice: Decimal.parse('150.00'),
        lastPriceCurrency: ShoppingCurrency.ves,
      );

      final list1 = await repository.createList(name: 'Week 1');
      final list2 = await repository.createList(name: 'Week 2');

      now = DateTime.utc(2026, 12, 1, 12);
      await seedRates(valueDate: '2026-12-01');
      final m1 = await repository.addItem(
        listId: list1.id,
        productId: milk.id,
        quantity: Decimal.parse('1.000'),
      );
      final b1 = await repository.addItem(
        listId: list1.id,
        productId: bread.id,
        quantity: Decimal.parse('2.000'),
      );
      await repository.buyItem(itemId: m1.id);
      await repository.buyItem(itemId: b1.id);

      now = DateTime.utc(2026, 12, 8, 12);
      await seedRates(valueDate: '2026-12-08');
      final m2 = await repository.addItem(
        listId: list2.id,
        productId: milk.id,
        quantity: Decimal.parse('2.000'),
      );
      final b2 = await repository.addItem(
        listId: list2.id,
        productId: bread.id,
        quantity: Decimal.parse('2.000'),
      );
      await repository.buyItem(itemId: m2.id);
      await repository.buyItem(itemId: b2.id);

      final container = ProviderContainer(
        overrides: [
          shoppingRatesBridgeProvider.overrideWithValue(
            ShoppingRatesSnapshot(
              bcvValue: Decimal.parse('100.00'),
              usdtValue: Decimal.parse('120.00'),
              ageText: '1 h ago',
              isStale: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final args = ShoppingRecommendationsArgs(
        repository: repository,
        today: DateTime.utc(2026, 12, 8),
      );
      final sub = container.listen(
        shoppingRecommendationsProvider(args),
        (_, _) {},
      );
      addTearDown(sub.close);

      // Pump streams until data arrives.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final state = container.read(shoppingRecommendationsProvider(args));
      expect(state.hasValue, isTrue);

      final data = state.requireValue;
      // Milk avg qty = 1.500, Bread avg qty = 2.000.
      // 1.5 * 2.50 * 100 = 375.00 + 2 * 150.00 = 300.00 -> 675.00 VES.
      expect(data.items.map((r) => r.productName), ['Bread', 'Milk']);
      expect(data.totals.estimated.totalVes, Decimal.parse('675.00'));
      expect(data.totals.estimated.totalUsd, Decimal.parse('6.75'));
      expect(data.totals.estimated.usdtToSell, Decimal.parse('5.62'));
    },
  );

  test('keeps totals null (never zero) when a rate is missing', () async {
    final bread = await repository.createProduct(
      name: 'Bread',
      unit: ProductUnit.unit,
      lastPrice: Decimal.parse('150.00'),
      lastPriceCurrency: ShoppingCurrency.ves,
    );
    final list1 = await repository.createList(name: 'Week 1');
    final list2 = await repository.createList(name: 'Week 2');

    now = DateTime.utc(2026, 12, 1, 12);
    await seedRates(valueDate: '2026-12-01');
    final b1 = await repository.addItem(
      listId: list1.id,
      productId: bread.id,
      quantity: Decimal.parse('2.000'),
    );
    await repository.buyItem(itemId: b1.id);

    now = DateTime.utc(2026, 12, 8, 12);
    await seedRates(valueDate: '2026-12-08');
    final b2 = await repository.addItem(
      listId: list2.id,
      productId: bread.id,
      quantity: Decimal.parse('2.000'),
    );
    await repository.buyItem(itemId: b2.id);

    final container = ProviderContainer(
      overrides: [
        shoppingRatesBridgeProvider.overrideWithValue(
          const ShoppingRatesSnapshot(
            bcvValue: null,
            usdtValue: null,
            ageText: 'No data',
            isStale: false,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    final args = ShoppingRecommendationsArgs(
      repository: repository,
      today: DateTime.utc(2026, 12, 8),
    );
    final sub = container.listen(
      shoppingRecommendationsProvider(args),
      (_, _) {},
    );
    addTearDown(sub.close);

    await Future<void>.delayed(const Duration(milliseconds: 50));
    final state = container.read(shoppingRecommendationsProvider(args));
    expect(state.hasValue, isTrue);

    final data = state.requireValue;
    expect(data.items, hasLength(1));
    expect(data.totals.estimated.totalUsd, isNull);
    expect(data.totals.estimated.totalVes, isNull);
    expect(data.totals.estimated.usdtToSell, isNull);
  });

  test(
    'computes non-null totals when rates are older than 12 h (stale) but positive',
    () async {
      final bread = await repository.createProduct(
        name: 'Bread',
        unit: ProductUnit.unit,
        lastPrice: Decimal.parse('150.00'),
        lastPriceCurrency: ShoppingCurrency.ves,
      );
      final list1 = await repository.createList(name: 'Week 1');
      final list2 = await repository.createList(name: 'Week 2');

      now = DateTime.utc(2026, 12, 1, 12);
      await seedRates(valueDate: '2026-12-01');
      final b1 = await repository.addItem(
        listId: list1.id,
        productId: bread.id,
        quantity: Decimal.parse('2.000'),
      );
      await repository.buyItem(itemId: b1.id);

      now = DateTime.utc(2026, 12, 8, 12);
      await seedRates(valueDate: '2026-12-08');
      final b2 = await repository.addItem(
        listId: list2.id,
        productId: bread.id,
        quantity: Decimal.parse('2.000'),
      );
      await repository.buyItem(itemId: b2.id);

      final container = ProviderContainer(
        overrides: [
          shoppingRatesBridgeProvider.overrideWithValue(
            ShoppingRatesSnapshot(
              bcvValue: Decimal.parse('100.00'),
              usdtValue: Decimal.parse('120.00'),
              bcvValueDate: DateTime.utc(2026, 12, 7),
              usdtValueDate: DateTime.utc(2026, 12, 7),
              ageText: '14 h ago',
              isStale: true,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final args = ShoppingRecommendationsArgs(
        repository: repository,
        today: DateTime.utc(2026, 12, 8),
      );
      final sub = container.listen(
        shoppingRecommendationsProvider(args),
        (_, _) {},
      );
      addTearDown(sub.close);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      final state = container.read(shoppingRecommendationsProvider(args));
      expect(state.hasValue, isTrue);

      final data = state.requireValue;
      expect(data.items, hasLength(1));
      expect(data.rates.hasMissingRate, isFalse);
      expect(data.rates.hasUsableRates, isTrue);
      expect(
        data.rates.olderRateDateNote(DateTime.utc(2026, 12, 8)),
        'rate from 07/12',
      );
      expect(data.rates.olderRateDateNote(DateTime.utc(2026, 12, 7)), isNull);
      final mixedDatesSnapshot = ShoppingRatesSnapshot(
        bcvValue: Decimal.parse('100.00'),
        usdtValue: Decimal.parse('120.00'),
        bcvValueDate: DateTime.utc(2026, 12, 6),
        usdtValueDate: DateTime.utc(2026, 12, 7),
        ageText: '14 h ago',
        isStale: true,
      );
      expect(
        mixedDatesSnapshot.olderRateDateNote(DateTime.utc(2026, 12, 8)),
        'BCV rate from 06/12 · USDT rate from 07/12',
      );
      expect(
        mixedDatesSnapshot.olderRateDateNote(DateTime.utc(2026, 12, 7)),
        'BCV rate from 06/12',
      );
      expect(data.totals.estimated.totalVes, Decimal.parse('300.00'));
      expect(data.totals.estimated.totalUsd, Decimal.parse('3.00'));
      expect(data.totals.estimated.usdtToSell, Decimal.parse('2.50'));
    },
  );
}
