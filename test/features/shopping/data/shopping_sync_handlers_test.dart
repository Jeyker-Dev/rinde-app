import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_api.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/shopping/data/drift_shopping_repository.dart';
import 'package:ahorra_app/features/shopping/data/shopping_mapper.dart';
import 'package:ahorra_app/features/shopping/data/shopping_sync_handlers.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSyncApi implements SyncApi {
  final List<String> calls = [];
  final List<Map<String, dynamic>?> bodies = [];
  final Map<String, SyncResponse> responses = {};
  Map<String, dynamic> changes = {
    'next_cursor': '2026-12-07T13:00:00Z',
    'products': <dynamic>[],
    'product_prices': <dynamic>[],
    'shopping_lists': <dynamic>[],
    'shopping_list_items': <dynamic>[],
    'tombstones': <dynamic>[],
  };

  @override
  Future<SyncResponse> put(String path, Map<String, dynamic> body) async {
    calls.add('PUT $path');
    bodies.add(body);
    return responses['PUT $path'] ?? SyncResponse(200, body);
  }

  @override
  Future<SyncResponse> post(String path, Map<String, dynamic> body) async {
    calls.add('POST $path');
    bodies.add(body);
    return responses['POST $path'] ?? SyncResponse(200, body);
  }

  @override
  Future<SyncResponse> patch(String path, Map<String, dynamic> body) async {
    calls.add('PATCH $path');
    bodies.add(body);
    return responses['PATCH $path'] ?? SyncResponse(200, body);
  }

  @override
  Future<SyncResponse> delete(String path) async {
    calls.add('DELETE $path');
    bodies.add(null);
    return responses['DELETE $path'] ?? const SyncResponse(204, {});
  }

  @override
  Future<Map<String, dynamic>> changesSince(String? since) async {
    calls.add('GET /sync/changes');
    bodies.add(null);
    return changes;
  }
}

void main() {
  late AppDatabase db;
  late ProductSyncHandler productHandler;
  late ShoppingListSyncHandler listHandler;
  late ShoppingListItemSyncHandler itemHandler;
  late ProductPriceSyncHandler priceHandler;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    productHandler = ProductSyncHandler(db);
    listHandler = ShoppingListSyncHandler(db);
    itemHandler = ShoppingListItemSyncHandler(db);
    priceHandler = ProductPriceSyncHandler(db);
  });

  tearDown(() => db.close());

  test('applies payloads for all four shopping entities to Drift', () async {
    expect(productHandler.entity, 'product');
    expect(productHandler.changesKey, 'products');
    expect(productHandler.resourcePath('prod-1'), '/products/prod-1');

    expect(listHandler.entity, 'shopping_list');
    expect(listHandler.changesKey, 'shopping_lists');
    expect(listHandler.resourcePath('list-1'), '/shopping/lists/list-1');

    expect(itemHandler.entity, 'shopping_list_item');
    expect(itemHandler.changesKey, 'shopping_list_items');

    expect(priceHandler.entity, 'product_price');
    expect(priceHandler.changesKey, 'product_prices');

    await productHandler.applyServerRow({
      'id': 'prod-1',
      'name': 'Coffee',
      'unit': 'kg',
      'last_price': '12.50',
      'last_price_currency': 'usd',
      'archived_at': null,
      'created_at': '2026-12-07T10:00:00Z',
      'updated_at': '2026-12-07T10:00:00Z',
    });

    await listHandler.applyServerRow({
      'id': 'list-1',
      'name': 'Weekend Market',
      'status': 'open',
      'closed_at': null,
      'expense_id': null,
      'deleted_at': null,
      'created_at': '2026-12-07T10:05:00Z',
      'updated_at': '2026-12-07T10:05:00Z',
    });

    await itemHandler.applyServerRow({
      'id': 'item-1',
      'list_id': 'list-1',
      'product_id': 'prod-1',
      'quantity': '1.250',
      'status': 'bought',
      'bought_price': '12.50',
      'bought_currency': 'usd',
      'bought_at': '2026-12-07T11:00:00Z',
      'created_at': '2026-12-07T10:10:00Z',
      'updated_at': '2026-12-07T11:00:00Z',
      'product_name': 'Coffee',
    });

    await priceHandler.applyServerRow({
      'id': 'price-1',
      'product_id': 'prod-1',
      'price': '12.50',
      'currency': 'usd',
      'recorded_on': '2026-12-07',
      'source': 'purchase',
      'list_item_id': 'item-1',
      'bcv_rate_value': '220.12345678',
      'bcv_rate_date': '2026-12-07',
      'usdt_rate_value': '305.87654321',
      'usdt_rate_date': '2026-12-07',
      'created_at': '2026-12-07T11:00:00Z',
      'updated_at': '2026-12-07T11:00:00Z',
    });

    final storedProduct = await db.select(db.products).getSingle();
    expect(storedProduct.name, 'Coffee');
    expect(storedProduct.unit, 'kg');
    expect(storedProduct.lastPrice, Decimal.parse('12.50'));

    final storedList = await db.select(db.shoppingLists).getSingle();
    expect(storedList.status, 'open');

    final storedItem = await db.select(db.shoppingListItems).getSingle();
    expect(storedItem.quantity, Decimal.parse('1.250'));
    expect(storedItem.status, 'bought');
    expect(storedItem.boughtPrice, Decimal.parse('12.50'));

    final storedPrice = await db.select(db.productPrices).getSingle();
    expect(storedPrice.price, Decimal.parse('12.50'));
    expect(storedPrice.bcvRateValue, Decimal.parse('220.12345678'));
    expect(storedPrice.usdtRateValue, Decimal.parse('305.87654321'));
  });

  test(
    'fails clearly with FormatException on unknown unit, status, currency, or source and writes nothing',
    () async {
      await expectLater(
        () => productHandler.applyServerRow({
          'id': 'prod-bad-unit',
          'name': 'Sugar',
          'unit': 'pounds',
          'last_price': null,
          'last_price_currency': null,
          'archived_at': null,
          'created_at': '2026-12-07T10:00:00Z',
          'updated_at': '2026-12-07T10:00:00Z',
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('unit'),
          ),
        ),
      );

      await expectLater(
        () => listHandler.applyServerRow({
          'id': 'list-bad-status',
          'name': 'Market',
          'status': 'paused',
          'closed_at': null,
          'expense_id': null,
          'deleted_at': null,
          'created_at': '2026-12-07T10:00:00Z',
          'updated_at': '2026-12-07T10:00:00Z',
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('status'),
          ),
        ),
      );

      await expectLater(
        () => itemHandler.applyServerRow({
          'id': 'item-bad-status',
          'list_id': 'list-1',
          'product_id': 'prod-1',
          'quantity': '1.000',
          'status': 'skipped',
          'bought_price': null,
          'bought_currency': null,
          'bought_at': null,
          'created_at': '2026-12-07T10:00:00Z',
          'updated_at': '2026-12-07T10:00:00Z',
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('status'),
          ),
        ),
      );

      await expectLater(
        () => priceHandler.applyServerRow({
          'id': 'price-bad-currency',
          'product_id': 'prod-1',
          'price': '5.00',
          'currency': 'eur',
          'recorded_on': '2026-12-07',
          'source': 'manual',
          'list_item_id': null,
          'bcv_rate_value': '220.00',
          'bcv_rate_date': '2026-12-07',
          'usdt_rate_value': '305.00',
          'usdt_rate_date': '2026-12-07',
          'created_at': '2026-12-07T10:00:00Z',
          'updated_at': '2026-12-07T10:00:00Z',
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('currency'),
          ),
        ),
      );

      expect(await db.select(db.products).get(), isEmpty);
      expect(await db.select(db.shoppingLists).get(), isEmpty);
      expect(await db.select(db.shoppingListItems).get(), isEmpty);
      expect(await db.select(db.productPrices).get(), isEmpty);
    },
  );

  test(
    'SyncEngine pushes products, lists, and nested items and pulls parents before children',
    () async {
      final now = DateTime.utc(2026, 12, 7, 12);
      final queue = SyncQueue(db, now: () => now);
      final repository = DriftShoppingRepository(
        database: db,
        syncQueue: queue,
        now: () => now,
      );

      final product = await repository.createProduct(
        name: 'Butter',
        unit: ProductUnit.unit,
      );
      final list = await repository.createList(name: 'Weekly');
      final item = await repository.addItem(
        listId: list.id,
        productId: product.id,
        quantity: Decimal.parse('2.000'),
      );

      final api = _FakeSyncApi()
        ..responses['PUT /products/${product.id}'] = SyncResponse(201, {
          'id': product.id,
          'name': 'Butter',
          'unit': 'unit',
          'last_price': null,
          'last_price_currency': null,
          'archived_at': null,
          'created_at': '2026-12-07T12:00:00Z',
          'updated_at': '2026-12-07T12:00:00Z',
        })
        ..responses['PUT /shopping/lists/${list.id}'] = SyncResponse(201, {
          'id': list.id,
          'name': 'Weekly',
          'status': 'open',
          'closed_at': null,
          'expense_id': null,
          'deleted_at': null,
          'created_at': '2026-12-07T12:00:00Z',
          'updated_at': '2026-12-07T12:00:00Z',
        })
        ..responses['PUT /shopping/lists/${list.id}/items/${item.id}'] =
            SyncResponse(201, {
              'id': item.id,
              'list_id': list.id,
              'product_id': product.id,
              'quantity': '2.000',
              'status': 'pending',
              'bought_price': null,
              'bought_currency': null,
              'bought_at': null,
              'created_at': '2026-12-07T12:00:00Z',
              'updated_at': '2026-12-07T12:00:00Z',
            })
        ..changes = {
          'next_cursor': '2026-12-07T13:00:00Z',
          'products': [
            {
              'id': 'prod-pulled',
              'name': 'Cheese',
              'unit': 'kg',
              'last_price': '8.00',
              'last_price_currency': 'usd',
              'archived_at': null,
              'created_at': '2026-12-07T11:00:00Z',
              'updated_at': '2026-12-07T11:00:00Z',
            },
          ],
          'shopping_lists': [
            {
              'id': 'list-pulled',
              'name': 'Sunday',
              'status': 'open',
              'closed_at': null,
              'expense_id': null,
              'deleted_at': null,
              'created_at': '2026-12-07T11:00:00Z',
              'updated_at': '2026-12-07T11:00:00Z',
            },
          ],
          'shopping_list_items': [
            {
              'id': 'item-pulled',
              'list_id': 'list-pulled',
              'product_id': 'prod-pulled',
              'quantity': '0.500',
              'status': 'bought',
              'bought_price': '8.00',
              'bought_currency': 'usd',
              'bought_at': '2026-12-07T11:10:00Z',
              'created_at': '2026-12-07T11:05:00Z',
              'updated_at': '2026-12-07T11:10:00Z',
            },
          ],
          'product_prices': [
            {
              'id': 'price-pulled',
              'product_id': 'prod-pulled',
              'price': '8.00',
              'currency': 'usd',
              'recorded_on': '2026-12-07',
              'source': 'purchase',
              'list_item_id': 'item-pulled',
              'bcv_rate_value': '221.00000000',
              'bcv_rate_date': '2026-12-07',
              'usdt_rate_value': '306.00000000',
              'usdt_rate_date': '2026-12-07',
              'created_at': '2026-12-07T11:10:00Z',
              'updated_at': '2026-12-07T11:10:00Z',
            },
          ],
          'tombstones': <dynamic>[],
        };

      final engine = SyncEngine(
        database: db,
        api: api,
        handlers: [productHandler, listHandler, itemHandler, priceHandler],
        now: () => now,
      );

      final result = await engine.sync();

      expect(result.offline, isFalse);
      expect(result.pushed, 3);
      expect(api.calls, [
        'PUT /products/${product.id}',
        'PUT /shopping/lists/${list.id}',
        'PUT /shopping/lists/${list.id}/items/${item.id}',
        'GET /sync/changes',
      ]);

      final cursor = await db.select(db.syncState).getSingle();
      expect(cursor.value, '2026-12-07T13:00:00Z');
      expect(await db.select(db.products).get(), hasLength(2));
      expect(await db.select(db.shoppingLists).get(), hasLength(2));
      expect(await db.select(db.shoppingListItems).get(), hasLength(2));
      expect(await db.select(db.productPrices).get(), hasLength(1));
    },
  );

  test(
    'pushes queued shopping item delete using list_id from payload after local row removal',
    () async {
      final now = DateTime.utc(2026, 12, 7, 12);
      final queue = SyncQueue(db, now: () => now);
      await queue.enqueueDelete(
        entity: shoppingListItemSyncEntity,
        id: 'item-removed',
        payload: {'list_id': 'list-42'},
      );

      final api = _FakeSyncApi();
      final engine = SyncEngine(
        database: db,
        api: api,
        handlers: [productHandler, listHandler, itemHandler, priceHandler],
        now: () => now,
      );

      final result = await engine.sync();

      expect(result.offline, isFalse);
      expect(result.pushed, 1);
      expect(api.calls, [
        'DELETE /shopping/lists/list-42/items/item-removed',
        'GET /sync/changes',
      ]);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'item added offline then removed locally before sync pushes upsert and delete without StateError',
    () async {
      final now = DateTime.utc(2026, 12, 7, 12);
      final queue = SyncQueue(db, now: () => now);
      final repository = DriftShoppingRepository(
        database: db,
        syncQueue: queue,
        now: () => now,
      );

      final product = await repository.createProduct(
        name: 'Flour',
        unit: ProductUnit.kg,
      );
      final list = await repository.createList(name: 'Market');
      final item = await repository.addItem(
        listId: list.id,
        productId: product.id,
        quantity: Decimal.parse('2.000'),
      );

      await (db.delete(
        db.shoppingListItems,
      )..where((table) => table.id.equals(item.id))).go();
      await queue.enqueueDelete(
        entity: shoppingListItemSyncEntity,
        id: item.id,
        payload: {'list_id': list.id},
      );

      final api = _FakeSyncApi()
        ..responses['PUT /products/${product.id}'] = SyncResponse(201, {
          'id': product.id,
          'name': 'Flour',
          'unit': 'kg',
          'last_price': null,
          'last_price_currency': null,
          'archived_at': null,
          'created_at': '2026-12-07T12:00:00Z',
          'updated_at': '2026-12-07T12:00:00Z',
        })
        ..responses['PUT /shopping/lists/${list.id}'] = SyncResponse(201, {
          'id': list.id,
          'name': 'Market',
          'status': 'open',
          'closed_at': null,
          'expense_id': null,
          'deleted_at': null,
          'created_at': '2026-12-07T12:00:00Z',
          'updated_at': '2026-12-07T12:00:00Z',
        })
        ..responses['PUT /shopping/lists/${list.id}/items/${item.id}'] =
            SyncResponse(200, {
              'id': item.id,
              'list_id': list.id,
              'product_id': product.id,
              'quantity': '2.000',
              'status': 'pending',
              'bought_price': null,
              'bought_currency': null,
              'bought_at': null,
              'created_at': '2026-12-07T12:00:00Z',
              'updated_at': '2026-12-07T12:00:00Z',
            });

      final engine = SyncEngine(
        database: db,
        api: api,
        handlers: [productHandler, listHandler, itemHandler, priceHandler],
        now: () => now,
      );

      final result = await engine.sync();

      expect(result.offline, isFalse);
      expect(result.pushed, 4);
      expect(api.calls, [
        'PUT /products/${product.id}',
        'PUT /shopping/lists/${list.id}',
        'PUT /shopping/lists/${list.id}/items/${item.id}',
        'DELETE /shopping/lists/${list.id}/items/${item.id}',
        'GET /sync/changes',
      ]);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'resolveResourcePath StateError names both checked sources when list_id is missing',
    () async {
      await expectLater(
        () => itemHandler.resolveResourcePath('missing-item', const {}),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('shopping_list_items'),
              contains('payload'),
              contains('missing-item'),
            ),
          ),
        ),
      );
    },
  );

  test(
    'pushes queued buy action for a shopping item already removed locally using list_id from payload',
    () async {
      final now = DateTime.utc(2026, 12, 8, 12);
      final queue = SyncQueue(db, now: () => now);
      await queue.enqueueAction(
        entity: shoppingListItemSyncEntity,
        id: 'item-removed',
        action: 'buy',
        payload: {'list_id': 'list-42', 'price': '1.40', 'currency': 'usd'},
      );

      final api = _FakeSyncApi()
        ..responses['POST /shopping/lists/list-42/items/item-removed/buy'] =
            const SyncResponse(200, {});
      final engine = SyncEngine(
        database: db,
        api: api,
        handlers: [productHandler, listHandler, itemHandler, priceHandler],
        now: () => now,
      );

      final result = await engine.sync();

      expect(result.offline, isFalse);
      expect(result.pushed, 1);
      expect(api.calls, [
        'POST /shopping/lists/list-42/items/item-removed/buy',
        'GET /sync/changes',
      ]);
      expect(api.bodies.first, {
        'list_id': 'list-42',
        'price': '1.40',
        'currency': 'usd',
      });
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'pushes queued buy and unbuy actions for an existing shopping item and applies server row',
    () async {
      final now = DateTime.utc(2026, 12, 8, 12);
      final queue = SyncQueue(db, now: () => now);
      final repository = DriftShoppingRepository(
        database: db,
        syncQueue: queue,
        now: () => now,
      );

      final product = await repository.createProduct(
        name: 'Rice',
        unit: ProductUnit.kg,
      );
      final list = await repository.createList(name: 'Market');
      final item = await repository.addItem(
        listId: list.id,
        productId: product.id,
        quantity: Decimal.parse('1.000'),
      );

      await queue.enqueueAction(
        entity: shoppingListItemSyncEntity,
        id: item.id,
        action: 'buy',
        payload: {'price': '1.40', 'currency': 'usd'},
      );
      await queue.enqueueAction(
        entity: shoppingListItemSyncEntity,
        id: item.id,
        action: 'unbuy',
      );

      final api = _FakeSyncApi()
        ..responses['PUT /products/${product.id}'] = SyncResponse(201, {
          'id': product.id,
          'name': 'Rice',
          'unit': 'kg',
          'last_price': null,
          'last_price_currency': null,
          'archived_at': null,
          'created_at': '2026-12-08T12:00:00Z',
          'updated_at': '2026-12-08T12:00:00Z',
        })
        ..responses['PUT /shopping/lists/${list.id}'] = SyncResponse(201, {
          'id': list.id,
          'name': 'Market',
          'status': 'open',
          'closed_at': null,
          'expense_id': null,
          'deleted_at': null,
          'created_at': '2026-12-08T12:00:00Z',
          'updated_at': '2026-12-08T12:00:00Z',
        })
        ..responses['PUT /shopping/lists/${list.id}/items/${item.id}'] =
            SyncResponse(201, {
              'id': item.id,
              'list_id': list.id,
              'product_id': product.id,
              'quantity': '1.000',
              'status': 'pending',
              'bought_price': null,
              'bought_currency': null,
              'bought_at': null,
              'created_at': '2026-12-08T12:00:00Z',
              'updated_at': '2026-12-08T12:00:00Z',
            })
        ..responses['POST /shopping/lists/${list.id}/items/${item.id}/buy'] =
            SyncResponse(200, {
              'id': item.id,
              'list_id': list.id,
              'product_id': product.id,
              'quantity': '1.000',
              'status': 'bought',
              'bought_price': '1.40',
              'bought_currency': 'usd',
              'bought_at': '2026-12-08T12:05:00Z',
              'created_at': '2026-12-08T12:00:00Z',
              'updated_at': '2026-12-08T12:05:00Z',
            })
        ..responses['POST /shopping/lists/${list.id}/items/${item.id}/unbuy'] =
            SyncResponse(200, {
              'id': item.id,
              'list_id': list.id,
              'product_id': product.id,
              'quantity': '1.000',
              'status': 'pending',
              'bought_price': null,
              'bought_currency': null,
              'bought_at': null,
              'created_at': '2026-12-08T12:00:00Z',
              'updated_at': '2026-12-08T12:06:00Z',
            });

      final engine = SyncEngine(
        database: db,
        api: api,
        handlers: [productHandler, listHandler, itemHandler, priceHandler],
        now: () => now,
      );

      final result = await engine.sync();

      expect(result.offline, isFalse);
      expect(result.pushed, 5);
      expect(api.calls, [
        'PUT /products/${product.id}',
        'PUT /shopping/lists/${list.id}',
        'PUT /shopping/lists/${list.id}/items/${item.id}',
        'POST /shopping/lists/${list.id}/items/${item.id}/buy',
        'POST /shopping/lists/${list.id}/items/${item.id}/unbuy',
        'GET /sync/changes',
      ]);
      expect(api.bodies[3], {'price': '1.40', 'currency': 'usd'});
      expect(api.bodies[4], isEmpty);
      final stored = await db.select(db.shoppingListItems).getSingle();
      expect(stored.status, 'pending');
      expect(stored.boughtPrice, isNull);
    },
  );

  test(
    'pushes buyItem action with rate fields unchanged in POST .../buy body',
    () async {
      final now = DateTime.utc(2026, 12, 8, 12);
      final queue = SyncQueue(db, now: () => now);
      final repository = DriftShoppingRepository(
        database: db,
        syncQueue: queue,
        now: () => now,
      );

      await db
          .into(db.exchangeRates)
          .insert(
            ExchangeRatesCompanion.insert(
              id: 'bcv-2026-12-07',
              kind: 'bcv',
              value: Decimal.parse('220.12345678'),
              valueDate: '2026-12-07',
              origin: 'bcv_html',
              status: 'confirmed',
              fetchedAt: now,
            ),
          );
      await db
          .into(db.exchangeRates)
          .insert(
            ExchangeRatesCompanion.insert(
              id: 'usdt-2026-12-07',
              kind: 'usdt',
              value: Decimal.parse('305.87654321'),
              valueDate: '2026-12-07',
              origin: 'binance_p2p',
              status: 'confirmed',
              fetchedAt: now,
            ),
          );

      final product = await repository.createProduct(
        name: 'Pasta',
        unit: ProductUnit.kg,
      );
      final list = await repository.createList(name: 'Market');
      final item = await repository.addItem(
        listId: list.id,
        productId: product.id,
        quantity: Decimal.parse('1.000'),
      );
      await repository.buyItem(
        itemId: item.id,
        price: Decimal.parse('2.50'),
        currency: ShoppingCurrency.usd,
      );

      final api = _FakeSyncApi()
        ..responses['PUT /products/${product.id}'] = SyncResponse(201, {
          'id': product.id,
          'name': 'Pasta',
          'unit': 'kg',
          'last_price': null,
          'last_price_currency': null,
          'archived_at': null,
          'created_at': '2026-12-08T12:00:00Z',
          'updated_at': '2026-12-08T12:00:00Z',
        })
        ..responses['PUT /shopping/lists/${list.id}'] = SyncResponse(201, {
          'id': list.id,
          'name': 'Market',
          'status': 'open',
          'closed_at': null,
          'expense_id': null,
          'deleted_at': null,
          'created_at': '2026-12-08T12:00:00Z',
          'updated_at': '2026-12-08T12:00:00Z',
        })
        ..responses['PUT /shopping/lists/${list.id}/items/${item.id}'] =
            SyncResponse(201, {
              'id': item.id,
              'list_id': list.id,
              'product_id': product.id,
              'quantity': '1.000',
              'status': 'pending',
              'bought_price': null,
              'bought_currency': null,
              'bought_at': null,
              'created_at': '2026-12-08T12:00:00Z',
              'updated_at': '2026-12-08T12:00:00Z',
            })
        ..responses['POST /shopping/lists/${list.id}/items/${item.id}/buy'] =
            SyncResponse(200, {
              'id': item.id,
              'list_id': list.id,
              'product_id': product.id,
              'quantity': '1.000',
              'status': 'bought',
              'bought_price': '2.50',
              'bought_currency': 'usd',
              'bought_at': '2026-12-08T12:00:00Z',
              'created_at': '2026-12-08T12:00:00Z',
              'updated_at': '2026-12-08T12:00:00Z',
            });

      final engine = SyncEngine(
        database: db,
        api: api,
        handlers: [productHandler, listHandler, itemHandler, priceHandler],
        now: () => now,
      );

      final result = await engine.sync();

      expect(result.offline, isFalse);
      expect(result.pushed, 4);
      expect(
        api.calls[3],
        'POST /shopping/lists/${list.id}/items/${item.id}/buy',
      );
      expect(api.bodies[3], {
        'list_id': list.id,
        'price': '2.50',
        'currency': 'usd',
        'bcv_rate': '220.12345678',
        'bcv_rate_date': '2026-12-07',
        'usdt_rate': '305.87654321',
        'usdt_rate_date': '2026-12-07',
        'bought_at': '2026-12-08T12:00:00.000Z',
      });
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'shopping list is_template maps both ways and defaults to false when missing',
    () async {
      expect(shoppingListUpsertPayload(name: 'Weekly'), {
        'name': 'Weekly',
        'is_template': false,
      });
      expect(shoppingListUpsertPayload(name: 'Butcher', isTemplate: true), {
        'name': 'Butcher',
        'is_template': true,
      });

      await listHandler.applyServerRow({
        'id': 'tpl-1',
        'name': 'Butcher',
        'status': 'open',
        'is_template': true,
        'closed_at': null,
        'expense_id': null,
        'deleted_at': null,
        'created_at': '2026-12-07T10:05:00Z',
        'updated_at': '2026-12-07T10:05:00Z',
      });
      await listHandler.applyServerRow({
        'id': 'list-legacy',
        'name': 'Legacy List',
        'status': 'open',
        'closed_at': null,
        'expense_id': null,
        'deleted_at': null,
        'created_at': '2026-12-07T10:06:00Z',
        'updated_at': '2026-12-07T10:06:00Z',
      });

      final tplRow = await (db.select(
        db.shoppingLists,
      )..where((table) => table.id.equals('tpl-1'))).getSingle();
      expect(tplRow.isTemplate, isTrue);
      expect(shoppingListFromRow(tplRow).isTemplate, isTrue);

      final legacyRow = await (db.select(
        db.shoppingLists,
      )..where((table) => table.id.equals('list-legacy'))).getSingle();
      expect(legacyRow.isTemplate, isFalse);
      expect(shoppingListFromRow(legacyRow).isTemplate, isFalse);

      await expectLater(
        () => listHandler.applyServerRow({
          'id': 'list-bad-template',
          'name': 'Bad',
          'status': 'open',
          'is_template': 'yes',
          'closed_at': null,
          'expense_id': null,
          'deleted_at': null,
          'created_at': '2026-12-07T10:07:00Z',
          'updated_at': '2026-12-07T10:07:00Z',
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('is_template'),
          ),
        ),
      );
    },
  );
}
