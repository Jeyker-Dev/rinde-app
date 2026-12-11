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
  var now = DateTime.utc(2026, 12, 1, 12);

  setUp(() {
    now = DateTime.utc(2026, 12, 1, 12);
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db, now: () => now);
    repository = DriftShoppingRepository(
      database: db,
      syncQueue: queue,
      now: () => now,
    );
  });

  tearDown(() => db.close());

  Future<void> seedRates({
    required String valueDate,
    required String bcv,
    required String usdt,
  }) async {
    await db
        .into(db.exchangeRates)
        .insert(
          ExchangeRatesCompanion.insert(
            id: 'bcv-$valueDate',
            kind: 'bcv',
            value: Decimal.parse(bcv),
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
            value: Decimal.parse(usdt),
            valueDate: valueDate,
            origin: 'binance_p2p',
            status: 'confirmed',
            fetchedAt: now,
          ),
        );
  }

  test(
    'shoppingListTotalsProvider uses stored purchase rates for bought items and today rates for pending items',
    () async {
      await seedRates(
        valueDate: '2026-12-01',
        bcv: '100.00000000',
        usdt: '120.00000000',
      );
      final coffee = await repository.createProduct(
        name: 'Coffee',
        unit: ProductUnit.kg,
        lastPrice: Decimal.parse('2.00'),
        lastPriceCurrency: ShoppingCurrency.usd,
      );
      final pasta = await repository.createProduct(
        name: 'Pasta',
        unit: ProductUnit.kg,
        lastPrice: Decimal.parse('3.00'),
        lastPriceCurrency: ShoppingCurrency.usd,
      );
      final list = await repository.createList(name: 'Market');
      final boughtItem = await repository.addItem(
        listId: list.id,
        productId: coffee.id,
        quantity: Decimal.parse('1.500'),
      );
      await repository.addItem(
        listId: list.id,
        productId: pasta.id,
        quantity: Decimal.one,
      );
      await repository.buyItem(itemId: boughtItem.id);

      // Today's rates change to BCV 200 / USDT 250.
      final container = ProviderContainer(
        overrides: [
          shoppingRatesBridgeProvider.overrideWithValue(
            ShoppingRatesSnapshot(
              bcvValue: Decimal.parse('200.00'),
              usdtValue: Decimal.parse('250.00'),
              ageText: '1 h ago',
              isStale: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final args = ShoppingListTotalsArgs(
        repository: repository,
        listId: list.id,
      );
      final sub = container.listen(shoppingListTotalsProvider(args), (_, _) {});
      addTearDown(sub.close);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      final state = container.read(shoppingListTotalsProvider(args));
      expect(state.hasValue, isTrue);

      final totals = state.requireValue;
      expect(totals.bought.totalVes, Decimal.parse('300.00'));
      expect(totals.bought.totalUsd, Decimal.parse('3.00'));
      expect(totals.bought.usdtToSell, Decimal.parse('2.50'));

      expect(totals.estimated.totalVes, Decimal.parse('600.00'));
      expect(totals.estimated.totalUsd, Decimal.parse('3.00'));
      expect(totals.estimated.usdtToSell, Decimal.parse('2.40'));

      expect(totals.updated.totalVes, Decimal.parse('900.00'));
      expect(totals.updated.totalUsd, Decimal.parse('6.00'));
      expect(totals.updated.usdtToSell, Decimal.parse('4.90'));
    },
  );
}
