import 'dart:convert';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/shopping/data/drift_shopping_repository.dart';
import 'package:ahorra_app/features/shopping/data/shopping_mapper.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_errors.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SyncQueue queue;
  late DriftShoppingRepository repository;
  var now = DateTime.utc(2026, 12, 7, 12);

  setUp(() {
    now = DateTime.utc(2026, 12, 7, 12);
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db, now: () => now);
    repository = DriftShoppingRepository(
      database: db,
      syncQueue: queue,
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
        expect(jsonDecode(queued[1].payload), {'name': 'Supermarket'});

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
      expect(jsonDecode(queued.single.payload), {'name': 'New Name'});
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
}
