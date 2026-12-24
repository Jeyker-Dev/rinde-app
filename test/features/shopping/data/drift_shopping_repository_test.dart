import 'dart:convert';

import 'package:ahorra_app/app/shopping_expense_gateway.dart';
import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/ids/uuid_v5.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/expenses/data/drift_expenses_repository.dart';
import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/shopping/data/drift_shopping_repository.dart';
import 'package:ahorra_app/features/shopping/data/shopping_mapper.dart';
import 'package:ahorra_app/features/shopping/data/shopping_sync_handlers.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_errors.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SyncQueue queue;
  late DriftExpensesRepository expensesRepository;
  late DriftShoppingRepository repository;
  var now = DateTime.utc(2026, 12, 7, 12);

  setUp(() {
    now = DateTime.utc(2026, 12, 7, 12);
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db, now: () => now);
    expensesRepository = DriftExpensesRepository(
      database: db,
      syncQueue: queue,
      now: () => now,
    );
    repository = DriftShoppingRepository(
      database: db,
      syncQueue: queue,
      expenseGateway: AppShoppingExpenseGateway(expensesRepository),
      now: () => now,
    );
  });

  tearDown(() => db.close());

  Future<List<SyncOutboxRow>> outbox() => (db.select(
    db.syncOutbox,
  )..orderBy([(t) => OrderingTerm.asc(t.seq)])).get();

  group('products', () {
    test(
      'creates a product with only name and unit (no price) and enqueues sync',
      () async {
        final product = await repository.createProduct(
          name: '  Rice  ',
          unit: ProductUnit.kg,
        );

        expect(product.name, 'Rice');
        expect(product.unit, ProductUnit.kg);
        expect(product.lastPrice, isNull);
        expect(product.lastPriceCurrency, isNull);
        expect(product.archivedAt, isNull);

        final activeProducts = await repository.watchActiveProducts().first;
        expect(activeProducts, hasLength(1));
        expect(activeProducts.single.id, product.id);
        expect(activeProducts.single.name, 'Rice');

        final queued = await outbox();
        expect(queued, hasLength(1));
        expect(queued.single.entity, 'product');
        expect(queued.single.entityId, product.id);
        expect(queued.single.operation, 'upsert');
        expect(jsonDecode(queued.single.payload), {
          'name': 'Rice',
          'unit': 'kg',
          'last_price': null,
          'currency': null,
        });
      },
    );

    test(
      'rejects creating a product whose name differs only in case from an existing one',
      () async {
        await repository.createProduct(
          name: 'Coffee Beans',
          unit: ProductUnit.kg,
        );

        await expectLater(
          () => repository.createProduct(
            name: '  coffee beans  ',
            unit: ProductUnit.unit,
          ),
          throwsA(isA<ProductNameTakenException>()),
        );

        expect(await db.select(db.products).get(), hasLength(1));
        expect(await outbox(), hasLength(1));
      },
    );

    test('watchActiveProducts excludes archived products', () async {
      final active = await repository.createProduct(
        name: 'Milk',
        unit: ProductUnit.l,
      );
      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              id: 'prod-archived',
              name: 'Old Yogurt',
              unit: 'unit',
              archivedAt: Value(now),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final visible = await repository.watchActiveProducts().first;
      expect(visible.map((p) => p.id), [active.id]);
    });

    test(
      'updateProduct renames and changes unit when not in any list, queuing sync',
      () async {
        final product = await repository.createProduct(
          name: 'Rice',
          unit: ProductUnit.kg,
        );

        final updated = await repository.updateProduct(
          productId: product.id,
          name: '  Parboiled Rice ',
          unit: ProductUnit.unit,
        );

        expect(updated.name, 'Parboiled Rice');
        expect(updated.unit, ProductUnit.unit);
        final queued = await outbox();
        expect(queued.last.entity, 'product');
        expect(queued.last.entityId, product.id);
        expect(queued.last.operation, 'upsert');
        expect(jsonDecode(queued.last.payload), {
          'name': 'Parboiled Rice',
          'unit': 'unit',
          'last_price': null,
          'currency': null,
        });
      },
    );

    test(
      'updateProduct keeps the same name for itself without a name conflict',
      () async {
        final product = await repository.createProduct(
          name: 'Milk',
          unit: ProductUnit.l,
        );

        final updated = await repository.updateProduct(
          productId: product.id,
          name: 'milk',
          unit: ProductUnit.l,
        );

        expect(updated.name, 'milk');
      },
    );

    test(
      'updateProduct rejects a name already used by another product',
      () async {
        await repository.createProduct(name: 'Coffee', unit: ProductUnit.kg);
        final bread = await repository.createProduct(
          name: 'Bread',
          unit: ProductUnit.unit,
        );

        await expectLater(
          () => repository.updateProduct(
            productId: bread.id,
            name: ' coffee ',
            unit: ProductUnit.unit,
          ),
          throwsA(isA<ProductNameTakenException>()),
        );

        final stored = await repository.watchActiveProducts().first;
        expect(stored.firstWhere((p) => p.id == bread.id).name, 'Bread');
      },
    );

    test(
      'updateProduct rejects a unit change while the product is in an open list',
      () async {
        final product = await repository.createProduct(
          name: 'Flour',
          unit: ProductUnit.kg,
        );
        final list = await repository.createList(name: 'Bakery');
        await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.parse('2'),
        );
        final queuedBefore = await outbox();

        await expectLater(
          () => repository.updateProduct(
            productId: product.id,
            name: 'Flour',
            unit: ProductUnit.unit,
          ),
          throwsA(isA<ProductUnitLockedException>()),
        );

        final stored = await repository.watchActiveProducts().first;
        expect(stored.single.unit, ProductUnit.kg);
        expect(await outbox(), hasLength(queuedBefore.length));
      },
    );

    test('updateProduct allows renaming a product that is in a list', () async {
      final product = await repository.createProduct(
        name: 'Flour',
        unit: ProductUnit.kg,
      );
      final list = await repository.createList(name: 'Bakery');
      await repository.addItem(
        listId: list.id,
        productId: product.id,
        quantity: Decimal.parse('2'),
      );

      final updated = await repository.updateProduct(
        productId: product.id,
        name: 'Wheat flour',
        unit: ProductUnit.kg,
      );

      expect(updated.name, 'Wheat flour');
      expect(updated.unit, ProductUnit.kg);
    });
  });

  group('shopping lists and items', () {
    test(
      'creates an open list, adds an item, enqueues sync, and does not change product last_price',
      () async {
        final product = await repository.createProduct(
          name: 'Olive Oil',
          unit: ProductUnit.l,
          lastPrice: Decimal.parse('9.50'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final list = await repository.createList(name: '  Supermarket  ');

        expect(list.name, 'Supermarket');
        expect(list.status, ShoppingListStatus.open);
        expect(list.closedAt, isNull);
        expect(list.expenseId, isNull);

        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.parse('1.5'),
        );

        expect(item.listId, list.id);
        expect(item.productId, product.id);
        expect(item.quantity, Decimal.parse('1.500'));
        expect(item.status, ShoppingItemStatus.pending);
        expect(item.boughtPrice, isNull);
        expect(item.boughtCurrency, isNull);
        expect(item.boughtAt, isNull);

        final openLists = await repository.watchOpenLists().first;
        expect(openLists.map((l) => l.id), [list.id]);

        final items = await repository.watchListItems(list.id).first;
        expect(items.map((i) => i.id), [item.id]);

        final storedProduct = (await db.select(db.products).get()).single;
        expect(storedProduct.lastPrice, Decimal.parse('9.50'));
        expect(storedProduct.lastPriceCurrency, 'usd');

        final queued = await outbox();
        expect(queued, hasLength(3));
        expect(queued[1].entity, 'shopping_list');
        expect(queued[1].entityId, list.id);
        expect(jsonDecode(queued[1].payload), {
          'name': 'Supermarket',
          'is_template': false,
        });

        expect(queued[2].entity, 'shopping_list_item');
        expect(queued[2].entityId, item.id);
        expect(queued[2].operation, 'upsert');
        expect(jsonDecode(queued[2].payload), {
          'list_id': list.id,
          'product_id': product.id,
          'quantity': '1.500',
        });
      },
    );

    test(
      'rejects adding the same product twice to the same list without writing',
      () async {
        final product = await repository.createProduct(
          name: 'Eggs',
          unit: ProductUnit.unit,
        );
        final list = await repository.createList(name: 'Morning Run');

        await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.parse('12'),
        );

        await expectLater(
          () => repository.addItem(
            listId: list.id,
            productId: product.id,
            quantity: Decimal.parse('6'),
          ),
          throwsA(isA<DuplicateListItemException>()),
        );

        expect(await db.select(db.shoppingListItems).get(), hasLength(1));
        expect(await outbox(), hasLength(3));
      },
    );

    test('watchOpenLists excludes closed and deleted lists', () async {
      final open = await repository.createList(name: 'Open List');
      await db
          .into(db.shoppingLists)
          .insert(
            ShoppingListsCompanion.insert(
              id: 'list-closed',
              name: 'Closed List',
              status: 'closed',
              closedAt: Value(now),
              expenseId: const Value('exp-1'),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.shoppingLists)
          .insert(
            ShoppingListsCompanion.insert(
              id: 'list-deleted',
              name: 'Deleted List',
              status: 'open',
              deletedAt: Value(now),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final visible = await repository.watchOpenLists().first;
      expect(visible.map((l) => l.id), [open.id]);
    });

    test(
      'shoppingListItemUpsertPayload includes list_id alongside product_id and quantity',
      () {
        final payload = shoppingListItemUpsertPayload(
          listId: 'list-123',
          productId: 'prod-456',
          quantity: Decimal.parse('2.5'),
        );

        expect(payload, {
          'list_id': 'list-123',
          'product_id': 'prod-456',
          'quantity': '2.500',
        });
      },
    );

    test(
      'watchList streams a single non-deleted list and null when missing or deleted',
      () async {
        final list = await repository.createList(name: 'Weekly');

        expect(
          await repository.watchList(list.id).first,
          isA<ShoppingList>().having((l) => l.name, 'name', 'Weekly'),
        );
        expect(await repository.watchList('missing-list').first, isNull);

        await (db.update(db.shoppingLists)..where((t) => t.id.equals(list.id)))
            .write(ShoppingListsCompanion(deletedAt: Value(now)));

        expect(await repository.watchList(list.id).first, isNull);
      },
    );

    test('renames an open list and enqueues sync upsert', () async {
      final list = await repository.createList(name: 'Old Name');
      final renamed = await repository.renameList(
        listId: list.id,
        name: '  New Name  ',
      );

      expect(renamed.id, list.id);
      expect(renamed.name, 'New Name');
      expect((await repository.watchList(list.id).first)?.name, 'New Name');

      final queued = await outbox();
      expect(queued, hasLength(1));
      expect(queued.single.entity, 'shopping_list');
      expect(queued.single.entityId, list.id);
      expect(queued.single.operation, 'upsert');
      expect(jsonDecode(queued.single.payload), {
        'name': 'New Name',
        'is_template': false,
      });
    });

    test(
      'refuses renaming a closed or deleted list with named exceptions',
      () async {
        await db
            .into(db.shoppingLists)
            .insert(
              ShoppingListsCompanion.insert(
                id: 'list-closed',
                name: 'Closed',
                status: 'closed',
                closedAt: Value(now),
                expenseId: const Value('exp-1'),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await db
            .into(db.shoppingLists)
            .insert(
              ShoppingListsCompanion.insert(
                id: 'list-deleted',
                name: 'Deleted',
                status: 'open',
                deletedAt: Value(now),
                createdAt: now,
                updatedAt: now,
              ),
            );

        await expectLater(
          () => repository.renameList(listId: 'list-closed', name: 'Edited'),
          throwsA(isA<ShoppingListClosedException>()),
        );
        await expectLater(
          () => repository.renameList(listId: 'list-deleted', name: 'Edited'),
          throwsA(isA<ShoppingListDeletedException>()),
        );
        await expectLater(
          () => repository.renameList(listId: 'missing', name: 'Edited'),
          throwsA(isA<ShoppingListNotFoundException>()),
        );
        expect(await outbox(), isEmpty);
      },
    );

    test(
      'updates pending item quantity with 3 decimals and refuses non-positive or bought items',
      () async {
        final product = await repository.createProduct(
          name: 'Rice',
          unit: ProductUnit.kg,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.parse('1'),
        );

        final updated = await repository.updateItemQuantity(
          itemId: item.id,
          quantity: Decimal.parse('2.3456'),
        );
        expect(updated.quantity, Decimal.parse('2.346'));

        await expectLater(
          () => repository.updateItemQuantity(
            itemId: item.id,
            quantity: Decimal.zero,
          ),
          throwsA(isA<InvalidItemQuantityException>()),
        );
        await expectLater(
          () => repository.updateItemQuantity(
            itemId: item.id,
            quantity: Decimal.parse('-1'),
          ),
          throwsA(isA<InvalidItemQuantityException>()),
        );

        await (db.update(
          db.shoppingListItems,
        )..where((t) => t.id.equals(item.id))).write(
          ShoppingListItemsCompanion(
            status: const Value('bought'),
            boughtPrice: Value(Decimal.parse('3.50')),
            boughtCurrency: const Value('usd'),
            boughtAt: Value(now),
          ),
        );

        await expectLater(
          () => repository.updateItemQuantity(
            itemId: item.id,
            quantity: Decimal.parse('3'),
          ),
          throwsA(isA<ShoppingItemAlreadyBoughtException>()),
        );
      },
    );

    test(
      'removes a pending item physically and queues sync delete; refuses bought item',
      () async {
        final rice = await repository.createProduct(
          name: 'Rice',
          unit: ProductUnit.kg,
        );
        final milk = await repository.createProduct(
          name: 'Milk',
          unit: ProductUnit.l,
        );
        final list = await repository.createList(name: 'Market');
        final pendingItem = await repository.addItem(
          listId: list.id,
          productId: rice.id,
          quantity: Decimal.parse('2'),
        );
        final boughtItem = await repository.addItem(
          listId: list.id,
          productId: milk.id,
          quantity: Decimal.parse('1'),
        );

        await (db.update(
          db.shoppingListItems,
        )..where((t) => t.id.equals(boughtItem.id))).write(
          ShoppingListItemsCompanion(
            status: const Value('bought'),
            boughtPrice: Value(Decimal.parse('2.00')),
            boughtCurrency: const Value('usd'),
            boughtAt: Value(now),
          ),
        );

        await expectLater(
          () => repository.removeItem(itemId: boughtItem.id),
          throwsA(isA<ShoppingItemAlreadyBoughtException>()),
        );

        await repository.removeItem(itemId: pendingItem.id);

        final remaining = await repository.watchListItems(list.id).first;
        expect(remaining.map((i) => i.id), [boughtItem.id]);

        final queuedDeletes = (await outbox())
            .where((row) => row.operation == 'delete')
            .toList();
        expect(queuedDeletes, hasLength(1));
        expect(queuedDeletes.single.entity, 'shopping_list_item');
        expect(queuedDeletes.single.entityId, pendingItem.id);
        expect(jsonDecode(queuedDeletes.single.payload), {'list_id': list.id});
      },
    );

    test(
      'refuses item quantity update or removal when item is missing or parent list is closed or deleted',
      () async {
        final product = await repository.createProduct(
          name: 'Coffee',
          unit: ProductUnit.kg,
        );
        final list = await repository.createList(name: 'Closed Soon');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.one,
        );

        await expectLater(
          () => repository.updateItemQuantity(
            itemId: 'missing-item',
            quantity: Decimal.parse('2'),
          ),
          throwsA(isA<ShoppingListItemNotFoundException>()),
        );
        await expectLater(
          () => repository.removeItem(itemId: 'missing-item'),
          throwsA(isA<ShoppingListItemNotFoundException>()),
        );

        await (db.update(
          db.shoppingLists,
        )..where((t) => t.id.equals(list.id))).write(
          ShoppingListsCompanion(
            status: const Value('closed'),
            closedAt: Value(now),
            expenseId: const Value('exp-1'),
          ),
        );

        await expectLater(
          () => repository.updateItemQuantity(
            itemId: item.id,
            quantity: Decimal.parse('2'),
          ),
          throwsA(isA<ShoppingListClosedException>()),
        );
        await expectLater(
          () => repository.removeItem(itemId: item.id),
          throwsA(isA<ShoppingListClosedException>()),
        );

        await (db.update(
          db.shoppingLists,
        )..where((t) => t.id.equals(list.id))).write(
          ShoppingListsCompanion(
            status: const Value('open'),
            closedAt: const Value(null),
            expenseId: const Value(null),
            deletedAt: Value(now),
          ),
        );

        await expectLater(
          () => repository.updateItemQuantity(
            itemId: item.id,
            quantity: Decimal.parse('2'),
          ),
          throwsA(isA<ShoppingListDeletedException>()),
        );
        await expectLater(
          () => repository.removeItem(itemId: item.id),
          throwsA(isA<ShoppingListDeletedException>()),
        );
      },
    );
  });

  group('buyItem and unbuyItem', () {
    Future<void> seedTodayRates({
      String bcv = '220.00000000',
      String usdt = '300.00000000',
      String valueDate = '2026-12-07',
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
      'buy with explicit price and currency sets item to bought, writes product_prices row with today rates, updates last_price, and enqueues buy action',
      () async {
        await seedTodayRates();
        final product = await repository.createProduct(
          name: 'Rice',
          unit: ProductUnit.kg,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.parse('2.000'),
        );

        final bought = await repository.buyItem(
          itemId: item.id,
          price: Decimal.parse('1.455'),
          currency: ShoppingCurrency.usd,
        );

        expect(bought.status, ShoppingItemStatus.bought);
        expect(bought.boughtPrice, Decimal.parse('1.46'));
        expect(bought.boughtCurrency, ShoppingCurrency.usd);
        expect(bought.boughtAt, now);

        final storedProduct = await (db.select(
          db.products,
        )..where((t) => t.id.equals(product.id))).getSingle();
        expect(storedProduct.lastPrice, Decimal.parse('1.46'));
        expect(storedProduct.lastPriceCurrency, 'usd');

        final prices = await db.select(db.productPrices).get();
        expect(prices, hasLength(1));
        expect(prices.single.productId, product.id);
        expect(prices.single.listItemId, item.id);
        expect(prices.single.source, 'purchase');
        expect(prices.single.price, Decimal.parse('1.46'));
        expect(prices.single.currency, 'usd');
        expect(prices.single.recordedOn, '2026-12-07');
        expect(prices.single.bcvRateValue, Decimal.parse('220.00000000'));
        expect(prices.single.bcvRateDate, '2026-12-07');
        expect(prices.single.usdtRateValue, Decimal.parse('300.00000000'));
        expect(prices.single.usdtRateDate, '2026-12-07');

        final queuedActions = (await outbox())
            .where((row) => row.operation == 'action:buy')
            .toList();
        expect(queuedActions, hasLength(1));
        expect(queuedActions.single.entity, 'shopping_list_item');
        expect(queuedActions.single.entityId, item.id);
        final decodedPayload =
            jsonDecode(queuedActions.single.payload) as Map<String, dynamic>;
        final boughtAt = decodedPayload.remove('bought_at');
        expect(boughtAt, isA<String>());
        expect(DateTime.parse(boughtAt as String).isUtc, isTrue);
        expect(decodedPayload, {
          'list_id': list.id,
          'price': '1.46',
          'currency': 'usd',
          'bcv_rate': '220',
          'bcv_rate_date': '2026-12-07',
          'usdt_rate': '300',
          'usdt_rate_date': '2026-12-07',
        });

        // Nested path resolves offline using local row or payload list_id.
        final handler = ShoppingListItemSyncHandler(db);
        expect(
          await handler.resolveResourcePath(item.id, decodedPayload),
          '/shopping/lists/${list.id}/items/${item.id}',
        );
        await (db.delete(
          db.productPrices,
        )..where((t) => t.listItemId.equals(item.id))).go();
        await (db.delete(
          db.shoppingListItems,
        )..where((t) => t.id.equals(item.id))).go();
        expect(
          await handler.resolveResourcePath(item.id, decodedPayload),
          '/shopping/lists/${list.id}/items/${item.id}',
        );
      },
    );

    test(
      'buy without explicit price uses product last_price when present',
      () async {
        await seedTodayRates();
        final product = await repository.createProduct(
          name: 'Flour',
          unit: ProductUnit.kg,
          lastPrice: Decimal.parse('1.25'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.parse('3'),
        );

        final bought = await repository.buyItem(itemId: item.id);

        expect(bought.status, ShoppingItemStatus.bought);
        expect(bought.boughtPrice, Decimal.parse('1.25'));
        expect(bought.boughtCurrency, ShoppingCurrency.usd);
        expect(await db.select(db.productPrices).get(), hasLength(1));
      },
    );

    test(
      'buy with no price and a product with no last_price is refused with ProductPriceRequiredException and writes nothing',
      () async {
        await seedTodayRates();
        final product = await repository.createProduct(
          name: 'Butter',
          unit: ProductUnit.unit,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.one,
        );

        await expectLater(
          () => repository.buyItem(itemId: item.id),
          throwsA(isA<ProductPriceRequiredException>()),
        );
        await expectLater(
          () =>
              repository.buyItem(itemId: item.id, price: Decimal.parse('2.00')),
          throwsA(isA<IncompleteProductPriceException>()),
        );

        final storedItem = await (db.select(
          db.shoppingListItems,
        )..where((t) => t.id.equals(item.id))).getSingle();
        expect(storedItem.status, 'pending');
        expect(storedItem.boughtPrice, isNull);
        expect(await db.select(db.productPrices).get(), isEmpty);
        expect(
          (await outbox()).where((r) => r.operation.startsWith('action:')),
          isEmpty,
        );
      },
    );

    test(
      'buy with no rates today is refused with ShoppingRatesUnavailableException and writes nothing',
      () async {
        final product = await repository.createProduct(
          name: 'Sugar',
          unit: ProductUnit.kg,
          lastPrice: Decimal.parse('1.80'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.one,
        );

        await expectLater(
          () => repository.buyItem(
            itemId: item.id,
            price: Decimal.parse('1.90'),
            currency: ShoppingCurrency.usd,
          ),
          throwsA(isA<ShoppingRatesUnavailableException>()),
        );

        // Also refuse if only one of the two rates exists.
        await db
            .into(db.exchangeRates)
            .insert(
              ExchangeRatesCompanion.insert(
                id: 'bcv-only',
                kind: 'bcv',
                value: Decimal.parse('220.00'),
                valueDate: '2026-12-07',
                origin: 'bcv_html',
                status: 'confirmed',
                fetchedAt: now,
              ),
            );
        await expectLater(
          () => repository.buyItem(
            itemId: item.id,
            price: Decimal.parse('1.90'),
            currency: ShoppingCurrency.usd,
          ),
          throwsA(isA<ShoppingRatesUnavailableException>()),
        );

        final storedItem = await (db.select(
          db.shoppingListItems,
        )..where((t) => t.id.equals(item.id))).getSingle();
        expect(storedItem.status, 'pending');
        expect(await db.select(db.productPrices).get(), isEmpty);
        expect(
          (await outbox()).where((r) => r.operation.startsWith('action:')),
          isEmpty,
        );
      },
    );

    test(
      'buy with rates stored only for yesterday (or earlier value_date <= today) succeeds and stores each rate real value_date',
      () async {
        // BCV is from 2 days ago, USDT is from yesterday; today is 2026-12-07.
        await db
            .into(db.exchangeRates)
            .insert(
              ExchangeRatesCompanion.insert(
                id: 'bcv-2026-12-05',
                kind: 'bcv',
                value: Decimal.parse('215.00000000'),
                valueDate: '2026-12-05',
                origin: 'bcv_html',
                status: 'confirmed',
                fetchedAt: now.subtract(const Duration(days: 2)),
              ),
            );
        await db
            .into(db.exchangeRates)
            .insert(
              ExchangeRatesCompanion.insert(
                id: 'usdt-2026-12-06',
                kind: 'usdt',
                value: Decimal.parse('295.00000000'),
                valueDate: '2026-12-06',
                origin: 'binance_p2p',
                status: 'confirmed',
                fetchedAt: now.subtract(const Duration(days: 1)),
              ),
            );

        final product = await repository.createProduct(
          name: 'Coffee',
          unit: ProductUnit.kg,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.one,
        );

        final bought = await repository.buyItem(
          itemId: item.id,
          price: Decimal.parse('5.00'),
          currency: ShoppingCurrency.usd,
        );

        expect(bought.status, ShoppingItemStatus.bought);

        final prices = await db.select(db.productPrices).get();
        expect(prices, hasLength(1));
        expect(prices.single.recordedOn, '2026-12-07');
        expect(prices.single.bcvRateValue, Decimal.parse('215.00000000'));
        expect(prices.single.bcvRateDate, '2026-12-05');
        expect(prices.single.usdtRateValue, Decimal.parse('295.00000000'));
        expect(prices.single.usdtRateDate, '2026-12-06');

        final queuedActions = (await outbox())
            .where((row) => row.operation == 'action:buy')
            .toList();
        expect(queuedActions, hasLength(1));
        final decodedPayload =
            jsonDecode(queuedActions.single.payload) as Map<String, dynamic>;
        final boughtAt = decodedPayload.remove('bought_at');
        expect(boughtAt, isA<String>());
        expect(DateTime.parse(boughtAt as String).isUtc, isTrue);
        expect(decodedPayload, {
          'list_id': list.id,
          'price': '5.00',
          'currency': 'usd',
          'bcv_rate': '215',
          'bcv_rate_date': prices.single.bcvRateDate,
          'usdt_rate': '295',
          'usdt_rate_date': prices.single.usdtRateDate,
        });
      },
    );

    test(
      'buy with rates stored only for yesterday enqueues payload with yesterday dates matching product_prices',
      () async {
        await seedTodayRates(
          bcv: '218.12345678',
          usdt: '299.87654321',
          valueDate: '2026-12-06',
        );

        final product = await repository.createProduct(
          name: 'Tea',
          unit: ProductUnit.unit,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.one,
        );

        await repository.buyItem(
          itemId: item.id,
          price: Decimal.parse('3.25'),
          currency: ShoppingCurrency.usd,
        );

        final prices = await db.select(db.productPrices).get();
        expect(prices, hasLength(1));
        expect(prices.single.bcvRateDate, '2026-12-06');
        expect(prices.single.usdtRateDate, '2026-12-06');

        final queuedActions = (await outbox())
            .where((row) => row.operation == 'action:buy')
            .toList();
        expect(queuedActions, hasLength(1));
        final decodedPayload =
            jsonDecode(queuedActions.single.payload) as Map<String, dynamic>;
        final boughtAt = decodedPayload.remove('bought_at');
        expect(boughtAt, isA<String>());
        expect(DateTime.parse(boughtAt as String).isUtc, isTrue);
        expect(decodedPayload, {
          'list_id': list.id,
          'price': '3.25',
          'currency': 'usd',
          'bcv_rate': '218.12345678',
          'bcv_rate_date': '2026-12-06',
          'usdt_rate': '299.87654321',
          'usdt_rate_date': '2026-12-06',
        });
      },
    );

    test(
      'buy with a non-positive stored rate is refused with ShoppingRatesUnavailableException and writes nothing',
      () async {
        await seedTodayRates(bcv: '0.00000000', usdt: '300.00000000');
        final product = await repository.createProduct(
          name: 'Salt',
          unit: ProductUnit.kg,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.one,
        );

        await expectLater(
          () => repository.buyItem(
            itemId: item.id,
            price: Decimal.parse('1.00'),
            currency: ShoppingCurrency.usd,
          ),
          throwsA(isA<ShoppingRatesUnavailableException>()),
        );

        await (db.update(
          db.exchangeRates,
        )..where((t) => t.id.equals('bcv-2026-12-07'))).write(
          ExchangeRatesCompanion(value: Value(Decimal.parse('220.00000000'))),
        );
        await (db.update(
          db.exchangeRates,
        )..where((t) => t.id.equals('usdt-2026-12-07'))).write(
          ExchangeRatesCompanion(value: Value(Decimal.parse('-10.00000000'))),
        );

        await expectLater(
          () => repository.buyItem(
            itemId: item.id,
            price: Decimal.parse('1.00'),
            currency: ShoppingCurrency.usd,
          ),
          throwsA(isA<ShoppingRatesUnavailableException>()),
        );

        final storedItem = await (db.select(
          db.shoppingListItems,
        )..where((t) => t.id.equals(item.id))).getSingle();
        expect(storedItem.status, 'pending');
        expect(await db.select(db.productPrices).get(), isEmpty);
        expect(
          (await outbox()).where((r) => r.operation.startsWith('action:')),
          isEmpty,
        );
      },
    );

    test(
      'buying an already-bought item corrects the same purchase row and keeps original bought_at',
      () async {
        await seedTodayRates();
        final product = await repository.createProduct(
          name: 'Cheese',
          unit: ProductUnit.kg,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.one,
        );

        final originalBoughtAt = now;
        await repository.buyItem(
          itemId: item.id,
          price: Decimal.parse('8.00'),
          currency: ShoppingCurrency.usd,
        );
        final firstPriceId = (await db.select(db.productPrices).getSingle()).id;

        now = DateTime.utc(2026, 12, 8, 15);
        await seedTodayRates(
          bcv: '225.00000000',
          usdt: '310.00000000',
          valueDate: '2026-12-08',
        );

        final corrected = await repository.buyItem(
          itemId: item.id,
          price: Decimal.parse('1900.00'),
          currency: ShoppingCurrency.ves,
        );

        expect(corrected.status, ShoppingItemStatus.bought);
        expect(corrected.boughtPrice, Decimal.parse('1900.00'));
        expect(corrected.boughtCurrency, ShoppingCurrency.ves);
        expect(corrected.boughtAt, originalBoughtAt);

        final prices = await db.select(db.productPrices).get();
        expect(prices, hasLength(1));
        expect(prices.single.id, firstPriceId);
        expect(prices.single.price, Decimal.parse('1900.00'));
        expect(prices.single.currency, 'ves');
        expect(prices.single.recordedOn, '2026-12-07');
        expect(prices.single.bcvRateValue, Decimal.parse('225.00000000'));
        expect(prices.single.bcvRateDate, '2026-12-08');
        expect(prices.single.usdtRateValue, Decimal.parse('310.00000000'));
        expect(prices.single.usdtRateDate, '2026-12-08');

        final queuedBuys = (await outbox())
            .where((row) => row.operation == 'action:buy')
            .toList();
        expect(queuedBuys, hasLength(2));
        expect(jsonDecode(queuedBuys.last.payload) as Map<String, dynamic>, {
          'list_id': list.id,
          'price': '1900.00',
          'currency': 'ves',
          'bcv_rate': '225',
          'bcv_rate_date': '2026-12-08',
          'usdt_rate': '310',
          'usdt_rate_date': '2026-12-08',
          'bought_at': '2026-12-07T12:00:00.000Z',
        });

        final storedProduct = await (db.select(
          db.products,
        )..where((t) => t.id.equals(product.id))).getSingle();
        expect(storedProduct.lastPrice, Decimal.parse('1900.00'));
        expect(storedProduct.lastPriceCurrency, 'ves');
      },
    );

    test(
      'unbuy returns item to pending, restores product last_price to remaining purchase or clears it when none remain, and enqueues unbuy action',
      () async {
        await seedTodayRates();
        final product = await repository.createProduct(
          name: 'Milk',
          unit: ProductUnit.l,
        );
        final list1 = await repository.createList(name: 'List 1');
        final list2 = await repository.createList(name: 'List 2');
        final item1 = await repository.addItem(
          listId: list1.id,
          productId: product.id,
          quantity: Decimal.one,
        );
        final item2 = await repository.addItem(
          listId: list2.id,
          productId: product.id,
          quantity: Decimal.one,
        );

        await repository.buyItem(
          itemId: item1.id,
          price: Decimal.parse('2.10'),
          currency: ShoppingCurrency.usd,
        );
        now = DateTime.utc(2026, 12, 8, 12);
        await seedTodayRates(valueDate: '2026-12-08');
        await repository.buyItem(
          itemId: item2.id,
          price: Decimal.parse('2.40'),
          currency: ShoppingCurrency.usd,
        );

        // Unbuy latest purchase -> restores to item1's price (2.10 usd).
        final unbought2 = await repository.unbuyItem(itemId: item2.id);
        expect(unbought2.status, ShoppingItemStatus.pending);
        expect(unbought2.boughtPrice, isNull);
        expect(unbought2.boughtCurrency, isNull);
        expect(unbought2.boughtAt, isNull);

        var storedProduct = await (db.select(
          db.products,
        )..where((t) => t.id.equals(product.id))).getSingle();
        expect(storedProduct.lastPrice, Decimal.parse('2.10'));
        expect(storedProduct.lastPriceCurrency, 'usd');

        // Unbuy remaining purchase -> clears last_price.
        await repository.unbuyItem(itemId: item1.id);
        storedProduct = await (db.select(
          db.products,
        )..where((t) => t.id.equals(product.id))).getSingle();
        expect(storedProduct.lastPrice, isNull);
        expect(storedProduct.lastPriceCurrency, isNull);
        expect(await db.select(db.productPrices).get(), isEmpty);

        final unbuyActions = (await outbox())
            .where((row) => row.operation == 'action:unbuy')
            .toList();
        expect(unbuyActions, hasLength(2));
        final payload =
            jsonDecode(unbuyActions.first.payload) as Map<String, dynamic>;
        expect(payload, {'list_id': list2.id});

        final handler = ShoppingListItemSyncHandler(db);
        expect(
          await handler.resolveResourcePath(item2.id, payload),
          '/shopping/lists/${list2.id}/items/${item2.id}',
        );
      },
    );

    test('unbuying a pending item is a no-op', () async {
      final product = await repository.createProduct(
        name: 'Pasta',
        unit: ProductUnit.unit,
        lastPrice: Decimal.parse('1.50'),
        lastPriceCurrency: ShoppingCurrency.usd,
      );
      final list = await repository.createList(name: 'Market');
      final item = await repository.addItem(
        listId: list.id,
        productId: product.id,
        quantity: Decimal.one,
      );

      final result = await repository.unbuyItem(itemId: item.id);
      expect(result.status, ShoppingItemStatus.pending);

      final storedProduct = await (db.select(
        db.products,
      )..where((t) => t.id.equals(product.id))).getSingle();
      expect(storedProduct.lastPrice, Decimal.parse('1.50'));
      expect(
        (await outbox()).where((r) => r.operation == 'action:unbuy'),
        isEmpty,
      );
    });

    test(
      'buyItem and unbuyItem refuse closed or deleted lists with named exceptions',
      () async {
        await seedTodayRates();
        final product = await repository.createProduct(
          name: 'Oil',
          unit: ProductUnit.l,
          lastPrice: Decimal.parse('4.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.one,
        );

        await (db.update(
          db.shoppingLists,
        )..where((t) => t.id.equals(list.id))).write(
          ShoppingListsCompanion(
            status: const Value('closed'),
            closedAt: Value(now),
            expenseId: const Value('exp-1'),
          ),
        );

        await expectLater(
          () => repository.buyItem(itemId: item.id),
          throwsA(isA<ShoppingListClosedException>()),
        );
        await expectLater(
          () => repository.unbuyItem(itemId: item.id),
          throwsA(isA<ShoppingListClosedException>()),
        );
      },
    );
  });

  group('closeList', () {
    Future<void> seedRates({
      String bcv = '220.00000000',
      String usdt = '300.00000000',
      String valueDate = '2026-12-07',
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

    Future<void> seedGroceriesCategory() {
      return db
          .into(db.expenseCategories)
          .insert(
            ExpenseCategoriesCompanion.insert(
              id: DefaultCategories.groceriesId,
              name: 'Groceries',
              createdAt: now,
              updatedAt: now,
            ),
          );
    }

    test(
      'closing with two bought items in USD creates deterministic expense in USD, closes list, removes from open lists, streams into expenses, and queues expense upsert before close action',
      () async {
        await seedRates();
        await seedGroceriesCategory();

        final rice = await repository.createProduct(
          name: 'Rice',
          unit: ProductUnit.kg,
        );
        final oil = await repository.createProduct(
          name: 'Oil',
          unit: ProductUnit.l,
        );
        final extra = await repository.createProduct(
          name: 'Pending Sauce',
          unit: ProductUnit.unit,
          lastPrice: Decimal.parse('50.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final list = await repository.createList(name: 'Weekly Market');
        final item1 = await repository.addItem(
          listId: list.id,
          productId: rice.id,
          quantity: Decimal.parse('2.000'),
        );
        final item2 = await repository.addItem(
          listId: list.id,
          productId: oil.id,
          quantity: Decimal.parse('1.500'),
        );
        await repository.addItem(
          listId: list.id,
          productId: extra.id,
          quantity: Decimal.one,
        );

        await repository.buyItem(
          itemId: item1.id,
          price: Decimal.parse('1.40'),
          currency: ShoppingCurrency.usd,
        );
        await repository.buyItem(
          itemId: item2.id,
          price: Decimal.parse('4.00'),
          currency: ShoppingCurrency.usd,
        );

        final expectedExpenseId = uuidV5(
          '6f3e2c7d-9b5a-4e82-8f1c-3d4e5a6b7c8d',
          list.id,
        );

        final closed = await repository.closeList(
          listId: list.id,
          categoryId: DefaultCategories.groceriesId,
        );

        expect(closed.status, ShoppingListStatus.closed);
        expect(closed.closedAt, now);
        expect(closed.expenseId, expectedExpenseId);

        // Leaves open lists stream.
        expect(await repository.watchOpenLists().first, isEmpty);

        // Appears in expenses Drift stream with USD sum (2*1.40 + 1.5*4.00 = 8.80).
        final monthExpenses = await expensesRepository
            .watchMonth(2026, 12)
            .first;
        expect(monthExpenses, hasLength(1));
        expect(monthExpenses.single.id, expectedExpenseId);
        expect(monthExpenses.single.categoryId, DefaultCategories.groceriesId);
        expect(monthExpenses.single.amount, Decimal.parse('8.80'));
        expect(monthExpenses.single.currency, ExpenseCurrency.usd);
        expect(monthExpenses.single.spentOn, DateTime.utc(2026, 12, 7));
        expect(monthExpenses.single.note, 'Shopping list: Weekly Market');
        expect(
          monthExpenses.single.bcvRateValue,
          Decimal.parse('220.00000000'),
        );
        expect(
          monthExpenses.single.usdtRateValue,
          Decimal.parse('300.00000000'),
        );

        // Outbox order: expense upsert precedes shopping_list action:close.
        final queued = await outbox();
        final expenseUpsertIndex = queued.indexWhere(
          (row) =>
              row.entity == 'expense' &&
              row.entityId == expectedExpenseId &&
              row.operation == 'upsert',
        );
        final closeActionIndex = queued.indexWhere(
          (row) =>
              row.entity == 'shopping_list' &&
              row.entityId == list.id &&
              row.operation == 'action:close',
        );
        expect(expenseUpsertIndex, greaterThanOrEqualTo(0));
        expect(closeActionIndex, greaterThan(expenseUpsertIndex));

        final closeAction = queued[closeActionIndex];
        expect(jsonDecode(closeAction.payload), {
          'category_id': DefaultCategories.groceriesId,
          'spent_on': '2026-12-07',
        });

        final listHandler = ShoppingListSyncHandler(db);
        expect(listHandler.resourcePath(list.id), '/shopping/lists/${list.id}');

        // Closing again does not create a second expense or second close action.
        final secondClose = await repository.closeList(
          listId: list.id,
          categoryId: DefaultCategories.groceriesId,
        );
        expect(secondClose.expenseId, expectedExpenseId);
        expect(await db.select(db.expenses).get(), hasLength(1));
        expect(
          (await outbox()).where((r) => r.operation == 'action:close'),
          hasLength(1),
        );
      },
    );

    test(
      'mixed currencies use Bs, converting USD items with BCV rate in force on spent_on and rounding once',
      () async {
        await seedRates(bcv: '220.00000000', valueDate: '2026-12-07');
        await seedGroceriesCategory();

        final coffee = await repository.createProduct(
          name: 'Coffee',
          unit: ProductUnit.kg,
        );
        final bread = await repository.createProduct(
          name: 'Bread',
          unit: ProductUnit.unit,
        );
        final list = await repository.createList(name: 'Mixed Market');
        final item1 = await repository.addItem(
          listId: list.id,
          productId: coffee.id,
          quantity: Decimal.parse('1.500'),
        );
        final item2 = await repository.addItem(
          listId: list.id,
          productId: bread.id,
          quantity: Decimal.parse('1.000'),
        );

        await repository.buyItem(
          itemId: item1.id,
          price: Decimal.parse('1.15'),
          currency: ShoppingCurrency.usd,
        );
        await repository.buyItem(
          itemId: item2.id,
          price: Decimal.parse('100.00'),
          currency: ShoppingCurrency.ves,
        );

        // Next day with a different BCV rate: closing with spentOn = 2026-12-06 uses rate in force on 2026-12-06.
        await seedRates(bcv: '100.00000000', valueDate: '2026-12-06');
        now = DateTime.utc(2026, 12, 8, 12);

        final closed = await repository.closeList(
          listId: list.id,
          categoryId: DefaultCategories.groceriesId,
          spentOn: DateTime.utc(2026, 12, 6),
        );

        final expense = await (db.select(
          db.expenses,
        )..where((t) => t.id.equals(closed.expenseId!))).getSingle();
        // 1.500 * 1.15 * 100.00 + 100.00 = 172.50 + 100.00 = 272.50 VES
        expect(expense.amount, Decimal.parse('272.50'));
        expect(expense.currency, 'ves');
        expect(expense.spentOn, '2026-12-06');
        expect(expense.bcvRateValue, Decimal.parse('100.00000000'));
      },
    );

    test(
      'refuses close with no bought items, empty category, missing rate on mixed currencies, or deleted list and writes nothing',
      () async {
        await seedRates();
        await seedGroceriesCategory();

        final rice = await repository.createProduct(
          name: 'Rice',
          unit: ProductUnit.kg,
        );
        final bread = await repository.createProduct(
          name: 'Bread',
          unit: ProductUnit.unit,
        );
        final emptyList = await repository.createList(name: 'No Bought');
        await repository.addItem(
          listId: emptyList.id,
          productId: rice.id,
          quantity: Decimal.one,
        );

        await expectLater(
          () => repository.closeList(
            listId: emptyList.id,
            categoryId: DefaultCategories.groceriesId,
          ),
          throwsA(isA<NothingBoughtException>()),
        );

        await expectLater(
          () => repository.closeList(listId: emptyList.id, categoryId: '   '),
          throwsA(isA<ShoppingExpenseCategoryRequiredException>()),
        );

        // Mixed currencies on a date before any rate exists -> refused.
        final item1 = await repository.addItem(
          listId: emptyList.id,
          productId: bread.id,
          quantity: Decimal.one,
        );
        final riceItem = (await repository.watchListItems(emptyList.id).first)
            .firstWhere((i) => i.productId == rice.id);
        await repository.buyItem(
          itemId: riceItem.id,
          price: Decimal.parse('2.00'),
          currency: ShoppingCurrency.usd,
        );
        await repository.buyItem(
          itemId: item1.id,
          price: Decimal.parse('100.00'),
          currency: ShoppingCurrency.ves,
        );

        await expectLater(
          () => repository.closeList(
            listId: emptyList.id,
            categoryId: DefaultCategories.groceriesId,
            spentOn: DateTime.utc(2026, 12, 1),
          ),
          throwsA(isA<CloseRatesUnavailableException>()),
        );

        // Deleted list -> ShoppingListDeletedException.
        await (db.update(db.shoppingLists)
              ..where((t) => t.id.equals(emptyList.id)))
            .write(ShoppingListsCompanion(deletedAt: Value(now)));
        await expectLater(
          () => repository.closeList(
            listId: emptyList.id,
            categoryId: DefaultCategories.groceriesId,
          ),
          throwsA(isA<ShoppingListDeletedException>()),
        );

        expect(await db.select(db.expenses).get(), isEmpty);
        expect(
          (await outbox()).where((r) => r.operation == 'action:close'),
          isEmpty,
        );
      },
    );

    test(
      'a closed list refuses rename, addItem, updateItemQuantity, removeItem, buyItem, and unbuyItem with ShoppingListClosedException',
      () async {
        await seedRates();
        await seedGroceriesCategory();

        final rice = await repository.createProduct(
          name: 'Rice',
          unit: ProductUnit.kg,
        );
        final beans = await repository.createProduct(
          name: 'Beans',
          unit: ProductUnit.kg,
        );
        final extra = await repository.createProduct(
          name: 'Extra',
          unit: ProductUnit.unit,
        );
        final list = await repository.createList(name: 'Closed Market');
        final boughtItem = await repository.addItem(
          listId: list.id,
          productId: rice.id,
          quantity: Decimal.one,
        );
        final pendingItem = await repository.addItem(
          listId: list.id,
          productId: beans.id,
          quantity: Decimal.one,
        );
        await repository.buyItem(
          itemId: boughtItem.id,
          price: Decimal.parse('2.00'),
          currency: ShoppingCurrency.usd,
        );

        await repository.closeList(
          listId: list.id,
          categoryId: DefaultCategories.groceriesId,
        );

        await expectLater(
          () => repository.renameList(listId: list.id, name: 'Edited'),
          throwsA(isA<ShoppingListClosedException>()),
        );
        await expectLater(
          () => repository.addItem(
            listId: list.id,
            productId: extra.id,
            quantity: Decimal.one,
          ),
          throwsA(isA<ShoppingListClosedException>()),
        );
        await expectLater(
          () => repository.updateItemQuantity(
            itemId: pendingItem.id,
            quantity: Decimal.parse('2'),
          ),
          throwsA(isA<ShoppingListClosedException>()),
        );
        await expectLater(
          () => repository.removeItem(itemId: pendingItem.id),
          throwsA(isA<ShoppingListClosedException>()),
        );
        await expectLater(
          () => repository.buyItem(
            itemId: pendingItem.id,
            price: Decimal.parse('3.00'),
            currency: ShoppingCurrency.usd,
          ),
          throwsA(isA<ShoppingListClosedException>()),
        );
        await expectLater(
          () => repository.unbuyItem(itemId: boughtItem.id),
          throwsA(isA<ShoppingListClosedException>()),
        );
      },
    );
  });

  group('watchPurchaseRecords', () {
    Future<void> seedRates({String valueDate = '2026-12-07'}) async {
      await db
          .into(db.exchangeRates)
          .insert(
            ExchangeRatesCompanion.insert(
              id: 'bcv-$valueDate',
              kind: 'bcv',
              value: Decimal.parse('220.00000000'),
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
              value: Decimal.parse('300.00000000'),
              valueDate: valueDate,
              origin: 'binance_p2p',
              status: 'confirmed',
              fetchedAt: now,
            ),
          );
    }

    test(
      'streams purchase records with recordedOn date and item quantity, ignoring manual prices, unbought items, and deleted lists',
      () async {
        await seedRates(valueDate: '2026-12-07');
        final milk = await repository.createProduct(
          name: 'Milk',
          unit: ProductUnit.l,
          lastPrice: Decimal.parse('2.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );

        // Manual price entry must be ignored.
        await db
            .into(db.productPrices)
            .insert(
              ProductPricesCompanion.insert(
                id: 'manual-price-1',
                productId: milk.id,
                price: Decimal.parse('1.80'),
                currency: 'usd',
                recordedOn: '2026-12-01',
                source: 'manual',
                bcvRateValue: Decimal.parse('220.00000000'),
                bcvRateDate: '2026-12-01',
                usdtRateValue: Decimal.parse('300.00000000'),
                usdtRateDate: '2026-12-01',
                createdAt: now,
                updatedAt: now,
              ),
            );

        final activeList = await repository.createList(name: 'Active');
        final item1 = await repository.addItem(
          listId: activeList.id,
          productId: milk.id,
          quantity: Decimal.parse('2.500'),
        );
        await repository.buyItem(itemId: item1.id);

        final deletedList = await repository.createList(name: 'Deleted');
        final itemDeleted = await repository.addItem(
          listId: deletedList.id,
          productId: milk.id,
          quantity: Decimal.parse('99.000'),
        );
        now = DateTime.utc(2026, 12, 8, 12);
        await seedRates(valueDate: '2026-12-08');
        await repository.buyItem(itemId: itemDeleted.id);

        final initial = await repository.watchPurchaseRecords().first;
        expect(initial, [
          PurchaseRecord(
            productId: milk.id,
            recordedOn: DateTime.utc(2026, 12, 7),
            quantity: Decimal.parse('2.500'),
          ),
          PurchaseRecord(
            productId: milk.id,
            recordedOn: DateTime.utc(2026, 12, 8),
            quantity: Decimal.parse('99.000'),
          ),
        ]);

        // Soft-deleting deletedList removes its purchases from the stream.
        await (db.update(db.shoppingLists)
              ..where((t) => t.id.equals(deletedList.id)))
            .write(ShoppingListsCompanion(deletedAt: Value(now)));

        final afterDelete = await repository.watchPurchaseRecords().first;
        expect(afterDelete, [
          PurchaseRecord(
            productId: milk.id,
            recordedOn: DateTime.utc(2026, 12, 7),
            quantity: Decimal.parse('2.500'),
          ),
        ]);

        // Unbuying item1 removes its purchase from the stream.
        await repository.unbuyItem(itemId: item1.id);
        final afterUnbuy = await repository.watchPurchaseRecords().first;
        expect(afterUnbuy, isEmpty);
      },
    );
  });

  group('watchListPurchaseRates', () {
    Future<void> seedRatesOn({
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
      'returns stored rates for bought items of one list and omits pending items, manual prices, and other lists',
      () async {
        now = DateTime.utc(2026, 12, 1, 12);
        await seedRatesOn(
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
        final bread = await repository.createProduct(
          name: 'Bread',
          unit: ProductUnit.unit,
          lastPrice: Decimal.parse('150.00'),
          lastPriceCurrency: ShoppingCurrency.ves,
        );
        final milk = await repository.createProduct(
          name: 'Milk',
          unit: ProductUnit.l,
          lastPrice: Decimal.parse('3.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );

        // Manual price row must never appear in purchase rates map.
        await db
            .into(db.productPrices)
            .insert(
              ProductPricesCompanion.insert(
                id: 'manual-1',
                productId: coffee.id,
                price: Decimal.parse('1.50'),
                currency: 'usd',
                recordedOn: '2026-12-01',
                source: 'manual',
                bcvRateValue: Decimal.parse('90.00000000'),
                bcvRateDate: '2026-12-01',
                usdtRateValue: Decimal.parse('110.00000000'),
                usdtRateDate: '2026-12-01',
                createdAt: now,
                updatedAt: now,
              ),
            );

        final list1 = await repository.createList(name: 'List 1');
        final list2 = await repository.createList(name: 'List 2');

        final boughtDay1 = await repository.addItem(
          listId: list1.id,
          productId: coffee.id,
          quantity: Decimal.one,
        );
        final boughtDay2 = await repository.addItem(
          listId: list1.id,
          productId: bread.id,
          quantity: Decimal.one,
        );
        final pendingItem = await repository.addItem(
          listId: list1.id,
          productId: milk.id,
          quantity: Decimal.one,
        );
        final otherListBought = await repository.addItem(
          listId: list2.id,
          productId: coffee.id,
          quantity: Decimal.one,
        );

        await repository.buyItem(itemId: boughtDay1.id);

        now = DateTime.utc(2026, 12, 8, 12);
        await seedRatesOn(
          valueDate: '2026-12-08',
          bcv: '200.00000000',
          usdt: '250.00000000',
        );
        await repository.buyItem(itemId: boughtDay2.id);
        await repository.buyItem(itemId: otherListBought.id);

        final ratesMap = await repository
            .watchListPurchaseRates(list1.id)
            .first;
        expect(ratesMap.keys, unorderedEquals([boughtDay1.id, boughtDay2.id]));
        expect(ratesMap.containsKey(pendingItem.id), isFalse);
        expect(ratesMap.containsKey(otherListBought.id), isFalse);
        expect(
          ratesMap[boughtDay1.id],
          PurchaseRates(
            bcvRate: Decimal.parse('100.00000000'),
            usdtRate: Decimal.parse('120.00000000'),
          ),
        );
        expect(
          ratesMap[boughtDay2.id],
          PurchaseRates(
            bcvRate: Decimal.parse('200.00000000'),
            usdtRate: Decimal.parse('250.00000000'),
          ),
        );

        await repository.unbuyItem(itemId: boughtDay1.id);
        final afterUnbuy = await repository
            .watchListPurchaseRates(list1.id)
            .first;
        expect(afterUnbuy.keys, [boughtDay2.id]);
      },
    );
  });

  group('setListKind', () {
    test(
      'turns a template into a regular list and back, queuing sync each time',
      () async {
        final template = await repository.createTemplate(name: 'Butcher');

        final asList = await repository.setListKind(
          listId: template.id,
          isTemplate: false,
        );
        expect(asList.isTemplate, isFalse);
        expect(asList.name, 'Butcher');

        final asTemplate = await repository.setListKind(
          listId: template.id,
          isTemplate: true,
        );
        expect(asTemplate.isTemplate, isTrue);

        final queued = await outbox();
        expect(queued.last.entity, 'shopping_list');
        expect(queued.last.entityId, template.id);
        expect(
          jsonDecode(queued.last.payload),
          containsPair('is_template', true),
        );
      },
    );

    test(
      'rejects turning a list with bought items into a template and keeps it a list',
      () async {
        final product = await repository.createProduct(
          name: 'Milk',
          unit: ProductUnit.l,
          lastPrice: Decimal.parse('1.2'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.one,
        );
        for (final kind in ['bcv', 'usdt']) {
          await db
              .into(db.exchangeRates)
              .insert(
                ExchangeRatesCompanion.insert(
                  id: '$kind-2026-12-07',
                  kind: kind,
                  value: Decimal.parse(kind == 'bcv' ? '220' : '300'),
                  valueDate: '2026-12-07',
                  origin: kind == 'bcv' ? 'bcv_html' : 'binance_p2p',
                  status: 'confirmed',
                  fetchedAt: now,
                ),
              );
        }
        await repository.buyItem(
          itemId: item.id,
          price: Decimal.one,
          currency: ShoppingCurrency.usd,
        );
        final queuedBefore = await outbox();

        await expectLater(
          () => repository.setListKind(listId: list.id, isTemplate: true),
          throwsA(isA<ListWithBoughtItemsNotTemplateException>()),
        );

        final stored = await db.select(db.shoppingLists).getSingle();
        expect(stored.isTemplate, isFalse);
        expect(await outbox(), hasLength(queuedBefore.length));
      },
    );
  });

  group('store templates', () {
    test(
      'createTemplate creates an open template and queues is_template true',
      () async {
        final template = await repository.createTemplate(name: '  Butcher  ');

        expect(template.name, 'Butcher');
        expect(template.status, ShoppingListStatus.open);
        expect(template.isTemplate, isTrue);
        expect(template.closedAt, isNull);
        expect(template.expenseId, isNull);

        final queued = await outbox();
        expect(queued, hasLength(1));
        expect(queued.single.entity, 'shopping_list');
        expect(queued.single.entityId, template.id);
        expect(queued.single.operation, 'upsert');
        expect(jsonDecode(queued.single.payload), {
          'name': 'Butcher',
          'is_template': true,
        });
      },
    );

    test(
      'watchTemplates returns only open non-deleted templates and watchOpenPurchases excludes templates',
      () async {
        final purchase = await repository.createList(name: 'Weekly Market');
        final template = await repository.createTemplate(name: 'Butcher');
        await db
            .into(db.shoppingLists)
            .insert(
              ShoppingListsCompanion.insert(
                id: 'tpl-deleted',
                name: 'Deleted Template',
                status: 'open',
                isTemplate: const Value(true),
                deletedAt: Value(now),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await db
            .into(db.shoppingLists)
            .insert(
              ShoppingListsCompanion.insert(
                id: 'list-closed',
                name: 'Closed Purchase',
                status: 'closed',
                closedAt: Value(now),
                expenseId: const Value('exp-closed'),
                createdAt: now,
                updatedAt: now,
              ),
            );

        final templates = await repository.watchTemplates().first;
        expect(templates.map((list) => list.id), [template.id]);

        final openPurchases = await repository.watchOpenPurchases().first;
        expect(openPurchases.map((list) => list.id), [purchase.id]);
      },
    );

    test(
      'startPurchaseFromTemplate copies every item as pending into a new open list and leaves template unchanged',
      () async {
        final meat = await repository.createProduct(
          name: 'Steak',
          unit: ProductUnit.kg,
          lastPrice: Decimal.parse('11.50'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final chicken = await repository.createProduct(
          name: 'Chicken',
          unit: ProductUnit.kg,
        );
        final template = await repository.createTemplate(name: 'Butcher Shop');
        final tplMeat = await repository.addItem(
          listId: template.id,
          productId: meat.id,
          quantity: Decimal.parse('2.500'),
        );
        now = now.add(const Duration(minutes: 1));
        final tplChicken = await repository.addItem(
          listId: template.id,
          productId: chicken.id,
          quantity: Decimal.parse('1.250'),
        );
        final outboxBefore = await outbox();

        now = now.add(const Duration(minutes: 5));
        final purchase = await repository.startPurchaseFromTemplate(
          templateId: template.id,
        );

        expect(purchase.id, isNot(template.id));
        expect(purchase.name, 'Butcher Shop');
        expect(purchase.status, ShoppingListStatus.open);
        expect(purchase.isTemplate, isFalse);
        expect(purchase.closedAt, isNull);
        expect(purchase.expenseId, isNull);

        final copiedItems = await repository.watchListItems(purchase.id).first;
        expect(copiedItems, hasLength(2));
        final copiedByProduct = {
          for (final item in copiedItems) item.productId: item,
        };
        final copiedMeat = copiedByProduct[meat.id]!;
        final copiedChicken = copiedByProduct[chicken.id]!;
        expect(copiedMeat.id, isNot(tplMeat.id));
        expect(copiedMeat.listId, purchase.id);
        expect(copiedMeat.quantity, Decimal.parse('2.500'));
        expect(copiedMeat.status, ShoppingItemStatus.pending);
        expect(copiedMeat.boughtPrice, isNull);
        expect(copiedMeat.boughtCurrency, isNull);
        expect(copiedMeat.boughtAt, isNull);
        expect(copiedChicken.id, isNot(tplChicken.id));
        expect(copiedChicken.listId, purchase.id);
        expect(copiedChicken.quantity, Decimal.parse('1.250'));
        expect(copiedChicken.status, ShoppingItemStatus.pending);
        expect(copiedChicken.boughtPrice, isNull);
        expect(copiedChicken.boughtCurrency, isNull);
        expect(copiedChicken.boughtAt, isNull);

        final templateItemsAfter = await repository
            .watchListItems(template.id)
            .first;
        expect(templateItemsAfter, [tplMeat, tplChicken]);
        final templateAfter = await repository.watchList(template.id).first;
        expect(templateAfter?.isTemplate, isTrue);
        expect(templateAfter?.status, ShoppingListStatus.open);

        final newOutbox = (await outbox()).sublist(outboxBefore.length);
        expect(newOutbox, hasLength(3));
        expect(newOutbox[0].entity, 'shopping_list');
        expect(newOutbox[0].entityId, purchase.id);
        expect(newOutbox[0].operation, 'upsert');
        expect(jsonDecode(newOutbox[0].payload), {
          'name': 'Butcher Shop',
          'is_template': false,
        });
        final itemOutboxById = {
          for (final entry in newOutbox.sublist(1)) entry.entityId: entry,
        };
        expect(itemOutboxById.keys, {copiedMeat.id, copiedChicken.id});
        expect(itemOutboxById[copiedMeat.id]!.entity, 'shopping_list_item');
        expect(jsonDecode(itemOutboxById[copiedMeat.id]!.payload), {
          'list_id': purchase.id,
          'product_id': meat.id,
          'quantity': '2.500',
        });
        expect(itemOutboxById[copiedChicken.id]!.entity, 'shopping_list_item');
        expect(jsonDecode(itemOutboxById[copiedChicken.id]!.payload), {
          'list_id': purchase.id,
          'product_id': chicken.id,
          'quantity': '1.250',
        });
      },
    );

    test(
      'startPurchaseFromTemplate rejects a non-template list and writes nothing',
      () async {
        final regularList = await repository.createList(name: 'Normal');

        await expectLater(
          () =>
              repository.startPurchaseFromTemplate(templateId: regularList.id),
          throwsA(isA<ShoppingListNotTemplateException>()),
        );

        expect(await db.select(db.shoppingLists).get(), hasLength(1));
        expect(await outbox(), hasLength(1));
      },
    );

    test(
      'closeList on a template throws ShoppingTemplateCannotBeClosedException and writes nothing',
      () async {
        final template = await repository.createTemplate(name: 'Bakery');
        final outboxBefore = await outbox();

        await expectLater(
          () => repository.closeList(
            listId: template.id,
            categoryId: DefaultCategories.groceriesId,
          ),
          throwsA(isA<ShoppingTemplateCannotBeClosedException>()),
        );

        final stored = await repository.watchList(template.id).first;
        expect(stored?.status, ShoppingListStatus.open);
        expect(stored?.isTemplate, isTrue);
        expect(stored?.expenseId, isNull);
        expect(await db.select(db.expenses).get(), isEmpty);
        expect(await outbox(), hasLength(outboxBefore.length));
      },
    );

    test(
      'renameList on a template preserves isTemplate locally and in sync payload',
      () async {
        final template = await repository.createTemplate(name: 'Old Store');

        final renamed = await repository.renameList(
          listId: template.id,
          name: 'New Store',
        );

        expect(renamed.isTemplate, isTrue);
        expect(renamed.name, 'New Store');

        final queued = await outbox();
        expect(jsonDecode(queued.last.payload), {
          'name': 'New Store',
          'is_template': true,
        });
      },
    );
  });
}
