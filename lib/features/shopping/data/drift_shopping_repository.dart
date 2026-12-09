import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/ids/uuid_v4.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/shopping/data/shopping_mapper.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_errors.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

/// Offline-first Drift implementation of [ShoppingRepository].
///
/// Every write commits the local table row and its [SyncQueue] entry inside a
/// single Drift transaction so no local edit is persisted without its upload.
class DriftShoppingRepository implements ShoppingRepository {
  DriftShoppingRepository({
    required AppDatabase database,
    required SyncQueue syncQueue,
    DateTime Function()? now,
  }) : _database = database,
       _syncQueue = syncQueue,
       _now = now ?? DateTime.now;

  final AppDatabase _database;
  final SyncQueue _syncQueue;
  final DateTime Function() _now;

  @override
  Stream<List<ShoppingList>> watchOpenLists() {
    final query = _database.select(_database.shoppingLists)
      ..where(
        (table) =>
            table.deletedAt.isNull() &
            table.status.equals(ShoppingListStatus.open.wireValue),
      )
      ..orderBy([
        (table) => OrderingTerm.desc(table.createdAt),
        (table) => OrderingTerm.asc(table.id),
      ]);

    return query.watch().map((rows) => rows.map(shoppingListFromRow).toList());
  }

  @override
  Stream<ShoppingList?> watchList(String listId) {
    final query = _database.select(_database.shoppingLists)
      ..where((table) => table.id.equals(listId) & table.deletedAt.isNull());

    return query.watchSingleOrNull().map(
      (row) => row == null ? null : shoppingListFromRow(row),
    );
  }

  @override
  Stream<List<ShoppingListItem>> watchListItems(String listId) {
    final query = _database.select(_database.shoppingListItems)
      ..where((table) => table.listId.equals(listId))
      ..orderBy([
        (table) => OrderingTerm.asc(table.createdAt),
        (table) => OrderingTerm.asc(table.id),
      ]);

    return query.watch().map(
      (rows) => rows.map(shoppingListItemFromRow).toList(),
    );
  }

  @override
  Stream<List<Product>> watchActiveProducts() {
    final query = _database.select(_database.products)
      ..where((table) => table.archivedAt.isNull())
      ..orderBy([
        (table) => OrderingTerm.asc(table.name),
        (table) => OrderingTerm.asc(table.id),
      ]);

    return query.watch().map((rows) => rows.map(productFromRow).toList());
  }

  @override
  Future<Product> createProduct({
    required String name,
    required ProductUnit unit,
    Decimal? lastPrice,
    ShoppingCurrency? lastPriceCurrency,
  }) async {
    final normalizedName = normalizeProductName(name);
    final normalizedPrice = validateProductPricePair(
      lastPrice,
      lastPriceCurrency,
    );

    return _database.transaction(() async {
      await _ensureProductNameAvailable(normalizedName);

      final id = newUuidV4();
      final timestamp = _now().toUtc();

      await _database
          .into(_database.products)
          .insert(
            ProductsCompanion.insert(
              id: id,
              name: normalizedName,
              unit: unit.wireValue,
              lastPrice: Value(normalizedPrice),
              lastPriceCurrency: Value(lastPriceCurrency?.wireValue),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );

      await _syncQueue.enqueueUpsert(
        entity: productSyncEntity,
        id: id,
        payload: productUpsertPayload(
          name: normalizedName,
          unit: unit,
          lastPrice: normalizedPrice,
          currency: lastPriceCurrency,
        ),
      );

      return Product(
        id: id,
        name: normalizedName,
        unit: unit,
        lastPrice: normalizedPrice,
        lastPriceCurrency: lastPriceCurrency,
        createdAt: timestamp,
        updatedAt: timestamp,
      );
    });
  }

  @override
  Future<ShoppingList> createList({required String name}) async {
    final normalizedName = normalizeShoppingListName(name);

    return _database.transaction(() async {
      final id = newUuidV4();
      final timestamp = _now().toUtc();

      await _database
          .into(_database.shoppingLists)
          .insert(
            ShoppingListsCompanion.insert(
              id: id,
              name: normalizedName,
              status: ShoppingListStatus.open.wireValue,
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );

      await _syncQueue.enqueueUpsert(
        entity: shoppingListSyncEntity,
        id: id,
        payload: shoppingListUpsertPayload(name: normalizedName),
      );

      return ShoppingList(
        id: id,
        name: normalizedName,
        status: ShoppingListStatus.open,
        createdAt: timestamp,
        updatedAt: timestamp,
      );
    });
  }

  @override
  Future<ShoppingList> renameList({
    required String listId,
    required String name,
  }) async {
    final normalizedName = normalizeShoppingListName(name);

    return _database.transaction(() async {
      final existing = await _requireOpenList(listId);
      final timestamp = _now().toUtc();

      await (_database.update(
        _database.shoppingLists,
      )..where((table) => table.id.equals(listId))).write(
        ShoppingListsCompanion(
          name: Value(normalizedName),
          updatedAt: Value(timestamp),
        ),
      );

      await _syncQueue.enqueueUpsert(
        entity: shoppingListSyncEntity,
        id: listId,
        payload: shoppingListUpsertPayload(name: normalizedName),
      );

      return ShoppingList(
        id: existing.id,
        name: normalizedName,
        status: ShoppingListStatus.fromWire(existing.status),
        closedAt: existing.closedAt?.toUtc(),
        expenseId: existing.expenseId,
        deletedAt: existing.deletedAt?.toUtc(),
        createdAt: existing.createdAt.toUtc(),
        updatedAt: timestamp,
      );
    });
  }

  @override
  Future<ShoppingListItem> addItem({
    required String listId,
    required String productId,
    required Decimal quantity,
  }) async {
    final normalizedQuantity = normalizeItemQuantity(quantity);

    return _database.transaction(() async {
      await _requireOpenList(listId);
      await _requireActiveProduct(productId);
      await _ensureItemAbsent(listId: listId, productId: productId);

      final id = newUuidV4();
      final timestamp = _now().toUtc();

      await _database
          .into(_database.shoppingListItems)
          .insert(
            ShoppingListItemsCompanion.insert(
              id: id,
              listId: listId,
              productId: productId,
              quantity: normalizedQuantity,
              status: ShoppingItemStatus.pending.wireValue,
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );

      await _syncQueue.enqueueUpsert(
        entity: shoppingListItemSyncEntity,
        id: id,
        payload: shoppingListItemUpsertPayload(
          listId: listId,
          productId: productId,
          quantity: normalizedQuantity,
        ),
      );

      return ShoppingListItem(
        id: id,
        listId: listId,
        productId: productId,
        quantity: normalizedQuantity,
        status: ShoppingItemStatus.pending,
        createdAt: timestamp,
        updatedAt: timestamp,
      );
    });
  }

  @override
  Future<ShoppingListItem> updateItemQuantity({
    required String itemId,
    required Decimal quantity,
  }) async {
    final normalizedQuantity = normalizeItemQuantity(quantity);

    return _database.transaction(() async {
      final existing = await _requirePendingItemOnOpenList(itemId);
      final timestamp = _now().toUtc();

      await (_database.update(
        _database.shoppingListItems,
      )..where((table) => table.id.equals(itemId))).write(
        ShoppingListItemsCompanion(
          quantity: Value(normalizedQuantity),
          updatedAt: Value(timestamp),
        ),
      );

      await _syncQueue.enqueueUpsert(
        entity: shoppingListItemSyncEntity,
        id: itemId,
        payload: shoppingListItemUpsertPayload(
          listId: existing.listId,
          productId: existing.productId,
          quantity: normalizedQuantity,
        ),
      );

      return ShoppingListItem(
        id: existing.id,
        listId: existing.listId,
        productId: existing.productId,
        quantity: normalizedQuantity,
        status: ShoppingItemStatus.pending,
        createdAt: existing.createdAt.toUtc(),
        updatedAt: timestamp,
      );
    });
  }

  @override
  Future<void> removeItem({required String itemId}) async {
    await _database.transaction(() async {
      final existing = await _requirePendingItemOnOpenList(itemId);

      await (_database.delete(
        _database.shoppingListItems,
      )..where((table) => table.id.equals(itemId))).go();

      await _syncQueue.enqueueDelete(
        entity: shoppingListItemSyncEntity,
        id: itemId,
        payload: {'list_id': existing.listId},
      );
    });
  }

  Future<void> _ensureProductNameAvailable(String normalizedName) async {
    final lowerName = normalizedName.toLowerCase();
    final existing = await _database.select(_database.products).get();
    if (existing.any((row) => row.name.toLowerCase() == lowerName)) {
      throw const ProductNameTakenException();
    }
  }

  Future<ShoppingListRow> _requireOpenList(String listId) async {
    final list = await (_database.select(
      _database.shoppingLists,
    )..where((table) => table.id.equals(listId))).getSingleOrNull();
    if (list == null) {
      throw const ShoppingListNotFoundException();
    }
    if (list.deletedAt != null) {
      throw const ShoppingListDeletedException();
    }
    if (ShoppingListStatus.fromWire(list.status) != ShoppingListStatus.open) {
      throw const ShoppingListClosedException();
    }
    return list;
  }

  Future<ShoppingListItemRow> _requirePendingItemOnOpenList(
    String itemId,
  ) async {
    final item = await (_database.select(
      _database.shoppingListItems,
    )..where((table) => table.id.equals(itemId))).getSingleOrNull();
    if (item == null) {
      throw const ShoppingListItemNotFoundException();
    }
    await _requireOpenList(item.listId);
    if (ShoppingItemStatus.fromWire(item.status) !=
        ShoppingItemStatus.pending) {
      throw const ShoppingItemAlreadyBoughtException();
    }
    return item;
  }

  Future<void> _requireActiveProduct(String productId) async {
    final product = await (_database.select(
      _database.products,
    )..where((table) => table.id.equals(productId))).getSingleOrNull();
    if (product == null) {
      throw const ProductNotFoundException();
    }
    if (product.archivedAt != null) {
      throw const ProductArchivedException();
    }
  }

  Future<void> _ensureItemAbsent({
    required String listId,
    required String productId,
  }) async {
    final existing =
        await (_database.select(_database.shoppingListItems)..where(
              (table) =>
                  table.listId.equals(listId) &
                  table.productId.equals(productId),
            ))
            .getSingleOrNull();
    if (existing != null) {
      throw const DuplicateListItemException();
    }
  }
}
