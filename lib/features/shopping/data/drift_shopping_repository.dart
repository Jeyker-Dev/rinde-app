import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/ids/uuid_v4.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/core/sync/sync_row_reader.dart';
import 'package:ahorra_app/features/shopping/data/shopping_mapper.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/product_price.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_errors.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_expense_gateway.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

const _bcvRateKind = 'bcv';
const _usdtRateKind = 'usdt';
const _buyAction = 'buy';
const _unbuyAction = 'unbuy';

/// Offline-first Drift implementation of [ShoppingRepository].
///
/// Every write commits the local table row and its [SyncQueue] entry inside a
/// single Drift transaction so no local edit is persisted without its upload.
class DriftShoppingRepository implements ShoppingRepository {
  DriftShoppingRepository({
    required AppDatabase database,
    required SyncQueue syncQueue,
    ShoppingExpenseGateway? expenseGateway,
    DateTime Function()? now,
  }) : _database = database,
       _syncQueue = syncQueue,
       _expenseGateway = expenseGateway,
       _now = now ?? DateTime.now;

  final AppDatabase _database;
  final SyncQueue _syncQueue;
  final ShoppingExpenseGateway? _expenseGateway;
  final DateTime Function() _now;

  @override
  Stream<List<ShoppingList>> watchOpenLists() => _watchOpenLists();

  @override
  Stream<List<ShoppingList>> watchTemplates() =>
      _watchOpenLists(isTemplate: true);

  @override
  Stream<List<ShoppingList>> watchOpenPurchases() =>
      _watchOpenLists(isTemplate: false);

  Stream<List<ShoppingList>> _watchOpenLists({bool? isTemplate}) {
    final query = _database.select(_database.shoppingLists)
      ..where((table) {
        final openAndVisible =
            table.deletedAt.isNull() &
            table.status.equals(ShoppingListStatus.open.wireValue);
        if (isTemplate == null) return openAndVisible;
        return openAndVisible & table.isTemplate.equals(isTemplate);
      })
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
  Stream<List<PurchaseRecord>> watchPurchaseRecords() {
    final query =
        _database.select(_database.productPrices).join([
            innerJoin(
              _database.shoppingListItems,
              _database.shoppingListItems.id.equalsExp(
                _database.productPrices.listItemId,
              ),
            ),
            innerJoin(
              _database.shoppingLists,
              _database.shoppingLists.id.equalsExp(
                _database.shoppingListItems.listId,
              ),
            ),
          ])
          ..where(
            _database.productPrices.source.equals(
                  ProductPriceSource.purchase.wireValue,
                ) &
                _database.shoppingLists.deletedAt.isNull(),
          )
          ..orderBy([
            OrderingTerm.asc(_database.productPrices.recordedOn),
            OrderingTerm.asc(_database.productPrices.id),
          ]);

    return query.watch().map((rows) {
      return rows
          .map(
            (row) => purchaseRecordFromRows(
              row.readTable(_database.productPrices),
              row.readTable(_database.shoppingListItems),
            ),
          )
          .toList();
    });
  }

  @override
  Stream<Map<String, PurchaseRates>> watchListPurchaseRates(String listId) {
    final query =
        _database.select(_database.productPrices).join([
          innerJoin(
            _database.shoppingListItems,
            _database.shoppingListItems.id.equalsExp(
              _database.productPrices.listItemId,
            ),
          ),
        ])..where(
          _database.shoppingListItems.listId.equals(listId) &
              _database.productPrices.source.equals(
                ProductPriceSource.purchase.wireValue,
              ),
        );

    return query.watch().map((rows) {
      final ratesByItemId = <String, PurchaseRates>{};
      for (final row in rows) {
        final priceRow = row.readTable(_database.productPrices);
        final itemId = priceRow.listItemId;
        if (itemId != null) {
          ratesByItemId[itemId] = PurchaseRates(
            bcvRate: priceRow.bcvRateValue,
            usdtRate: priceRow.usdtRateValue,
          );
        }
      }
      return ratesByItemId;
    });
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
  Future<ShoppingList> createList({required String name}) =>
      _createListRow(name: name, isTemplate: false);

  @override
  Future<ShoppingList> createTemplate({required String name}) =>
      _createListRow(name: name, isTemplate: true);

  Future<ShoppingList> _createListRow({
    required String name,
    required bool isTemplate,
  }) async {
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
              isTemplate: Value(isTemplate),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );

      await _syncQueue.enqueueUpsert(
        entity: shoppingListSyncEntity,
        id: id,
        payload: shoppingListUpsertPayload(
          name: normalizedName,
          isTemplate: isTemplate,
        ),
      );

      return ShoppingList(
        id: id,
        name: normalizedName,
        status: ShoppingListStatus.open,
        isTemplate: isTemplate,
        createdAt: timestamp,
        updatedAt: timestamp,
      );
    });
  }

  @override
  Future<ShoppingList> startPurchaseFromTemplate({
    required String templateId,
  }) async {
    return _database.transaction(() async {
      final templateRow = await (_database.select(
        _database.shoppingLists,
      )..where((table) => table.id.equals(templateId))).getSingleOrNull();
      if (templateRow == null) {
        throw const ShoppingListNotFoundException();
      }
      if (templateRow.deletedAt != null) {
        throw const ShoppingListDeletedException();
      }
      if (!templateRow.isTemplate) {
        throw const ShoppingListNotTemplateException();
      }

      final templateItems =
          await (_database.select(_database.shoppingListItems)
                ..where((table) => table.listId.equals(templateId))
                ..orderBy([
                  (table) => OrderingTerm.asc(table.createdAt),
                  (table) => OrderingTerm.asc(table.id),
                ]))
              .get();

      final newListId = newUuidV4();
      final timestamp = _now().toUtc();

      await _database
          .into(_database.shoppingLists)
          .insert(
            ShoppingListsCompanion.insert(
              id: newListId,
              name: templateRow.name,
              status: ShoppingListStatus.open.wireValue,
              isTemplate: const Value(false),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );

      await _syncQueue.enqueueUpsert(
        entity: shoppingListSyncEntity,
        id: newListId,
        payload: shoppingListUpsertPayload(
          name: templateRow.name,
          isTemplate: false,
        ),
      );

      for (final sourceItem in templateItems) {
        final newItemId = newUuidV4();
        await _database
            .into(_database.shoppingListItems)
            .insert(
              ShoppingListItemsCompanion.insert(
                id: newItemId,
                listId: newListId,
                productId: sourceItem.productId,
                quantity: sourceItem.quantity,
                status: ShoppingItemStatus.pending.wireValue,
                createdAt: timestamp,
                updatedAt: timestamp,
              ),
            );

        await _syncQueue.enqueueUpsert(
          entity: shoppingListItemSyncEntity,
          id: newItemId,
          payload: shoppingListItemUpsertPayload(
            listId: newListId,
            productId: sourceItem.productId,
            quantity: sourceItem.quantity,
          ),
        );
      }

      return ShoppingList(
        id: newListId,
        name: templateRow.name,
        status: ShoppingListStatus.open,
        isTemplate: false,
        createdAt: timestamp,
        updatedAt: timestamp,
      );
    });
  }

  @override
  Future<ShoppingList> setListKind({
    required String listId,
    required bool isTemplate,
  }) async {
    return _database.transaction(() async {
      final existing = await _requireOpenList(listId);
      if (existing.isTemplate == isTemplate) {
        return shoppingListFromRow(existing);
      }

      if (isTemplate) {
        final boughtItems =
            await (_database.select(_database.shoppingListItems)..where(
                  (table) =>
                      table.listId.equals(listId) &
                      table.status.equals(ShoppingItemStatus.bought.wireValue),
                ))
                .get();
        if (boughtItems.isNotEmpty) {
          throw const ListWithBoughtItemsNotTemplateException();
        }
      }

      final timestamp = _now().toUtc();
      await (_database.update(
        _database.shoppingLists,
      )..where((table) => table.id.equals(listId))).write(
        ShoppingListsCompanion(
          isTemplate: Value(isTemplate),
          updatedAt: Value(timestamp),
        ),
      );

      await _syncQueue.enqueueUpsert(
        entity: shoppingListSyncEntity,
        id: listId,
        payload: shoppingListUpsertPayload(
          name: existing.name,
          isTemplate: isTemplate,
        ),
      );

      return shoppingListFromRow(
        existing.copyWith(isTemplate: isTemplate, updatedAt: timestamp),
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
        payload: shoppingListUpsertPayload(
          name: normalizedName,
          isTemplate: existing.isTemplate,
        ),
      );

      return ShoppingList(
        id: existing.id,
        name: normalizedName,
        status: ShoppingListStatus.fromWire(existing.status),
        isTemplate: existing.isTemplate,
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

  @override
  Future<ShoppingListItem> buyItem({
    required String itemId,
    Decimal? price,
    ShoppingCurrency? currency,
  }) async {
    final explicitPrice = validateProductPricePair(price, currency);

    return _database.transaction(() async {
      final existing = await _requireItemOnOpenList(itemId);
      final product = await _requireProduct(existing.productId);
      final (targetPrice, targetCurrency) = _resolveBuyPrice(
        explicitPrice: explicitPrice,
        explicitCurrency: currency,
        product: product,
      );

      final nowUtc = _now().toUtc();
      final todayIso = formatShoppingCalendarDate(caracasShoppingDate(nowUtc));
      final bcvRate = await _findRateInForce(_bcvRateKind, todayIso);
      final usdtRate = await _findRateInForce(_usdtRateKind, todayIso);
      if (bcvRate == null ||
          usdtRate == null ||
          bcvRate.value <= Decimal.zero ||
          usdtRate.value <= Decimal.zero) {
        throw const ShoppingRatesUnavailableException();
      }

      final boughtAt = existing.boughtAt?.toUtc() ?? nowUtc;
      final recordedOnIso = formatShoppingCalendarDate(
        caracasShoppingDate(boughtAt),
      );

      await _upsertPurchasePrice(
        productId: product.id,
        itemId: existing.id,
        price: targetPrice,
        currency: targetCurrency,
        recordedOnIso: recordedOnIso,
        bcvRate: bcvRate,
        usdtRate: usdtRate,
        nowUtc: nowUtc,
      );
      await _syncProductLastPrice(product.id, nowUtc);

      await (_database.update(
        _database.shoppingListItems,
      )..where((table) => table.id.equals(itemId))).write(
        ShoppingListItemsCompanion(
          status: Value(ShoppingItemStatus.bought.wireValue),
          boughtPrice: Value(targetPrice),
          boughtCurrency: Value(targetCurrency.wireValue),
          boughtAt: Value(boughtAt),
          updatedAt: Value(nowUtc),
        ),
      );

      await _syncQueue.enqueueAction(
        entity: shoppingListItemSyncEntity,
        id: itemId,
        action: _buyAction,
        payload: shoppingItemBuyPayload(
          listId: existing.listId,
          price: targetPrice,
          currency: targetCurrency,
          bcvRate: bcvRate.value,
          bcvRateDate: parseCalendarDate(bcvRate.valueDate),
          usdtRate: usdtRate.value,
          usdtRateDate: parseCalendarDate(usdtRate.valueDate),
          boughtAt: boughtAt,
        ),
      );

      return ShoppingListItem(
        id: existing.id,
        listId: existing.listId,
        productId: existing.productId,
        quantity: existing.quantity,
        status: ShoppingItemStatus.bought,
        boughtPrice: targetPrice,
        boughtCurrency: targetCurrency,
        boughtAt: boughtAt,
        createdAt: existing.createdAt.toUtc(),
        updatedAt: nowUtc,
      );
    });
  }

  @override
  Future<ShoppingListItem> unbuyItem({required String itemId}) async {
    return _database.transaction(() async {
      final existing = await _requireItemOnOpenList(itemId);
      if (ShoppingItemStatus.fromWire(existing.status) ==
          ShoppingItemStatus.pending) {
        return shoppingListItemFromRow(existing);
      }

      final nowUtc = _now().toUtc();

      await (_database.delete(
        _database.productPrices,
      )..where((table) => table.listItemId.equals(itemId))).go();
      await _syncProductLastPrice(existing.productId, nowUtc);

      await (_database.update(
        _database.shoppingListItems,
      )..where((table) => table.id.equals(itemId))).write(
        ShoppingListItemsCompanion(
          status: Value(ShoppingItemStatus.pending.wireValue),
          boughtPrice: const Value(null),
          boughtCurrency: const Value(null),
          boughtAt: const Value(null),
          updatedAt: Value(nowUtc),
        ),
      );

      await _syncQueue.enqueueAction(
        entity: shoppingListItemSyncEntity,
        id: itemId,
        action: _unbuyAction,
        payload: shoppingItemUnbuyPayload(listId: existing.listId),
      );

      return ShoppingListItem(
        id: existing.id,
        listId: existing.listId,
        productId: existing.productId,
        quantity: existing.quantity,
        status: ShoppingItemStatus.pending,
        createdAt: existing.createdAt.toUtc(),
        updatedAt: nowUtc,
      );
    });
  }

  @override
  Future<ShoppingList> closeList({
    required String listId,
    required String categoryId,
    DateTime? spentOn,
  }) async {
    if (categoryId.trim().isEmpty) {
      throw const ShoppingExpenseCategoryRequiredException();
    }
    final gateway = _expenseGateway;
    if (gateway == null) {
      throw StateError('ShoppingExpenseGateway is required to close a list.');
    }

    return _database.transaction(() async {
      final listRow = await (_database.select(
        _database.shoppingLists,
      )..where((table) => table.id.equals(listId))).getSingleOrNull();
      if (listRow == null) {
        throw const ShoppingListNotFoundException();
      }
      if (listRow.deletedAt != null) {
        throw const ShoppingListDeletedException();
      }
      if (listRow.isTemplate) {
        throw const ShoppingTemplateCannotBeClosedException();
      }
      if (ShoppingListStatus.fromWire(listRow.status) ==
          ShoppingListStatus.closed) {
        return shoppingListFromRow(listRow);
      }

      final itemRows = await (_database.select(
        _database.shoppingListItems,
      )..where((table) => table.listId.equals(listId))).get();
      final items = itemRows.map(shoppingListItemFromRow).toList();

      final nowUtc = _now().toUtc();
      final targetDate = spentOn == null
          ? caracasShoppingDate(nowUtc)
          : DateTime.utc(spentOn.year, spentOn.month, spentOn.day);
      final spentOnIso = formatShoppingCalendarDate(targetDate);
      final bcvRate = await _findRateInForce(_bcvRateKind, spentOnIso);

      final closeExpense = computeShoppingCloseExpense(
        items: items,
        productsById: const {},
        bcvRate: bcvRate?.value,
      );

      final expenseId = shoppingExpenseIdForList(listRow.id);
      await gateway.createExpense(
        id: expenseId,
        categoryId: categoryId,
        amount: closeExpense.amount,
        currency: closeExpense.currency,
        spentOn: targetDate,
        note: shoppingExpenseNoteForList(listRow.name),
      );

      await (_database.update(
        _database.shoppingLists,
      )..where((table) => table.id.equals(listId))).write(
        ShoppingListsCompanion(
          status: Value(ShoppingListStatus.closed.wireValue),
          closedAt: Value(nowUtc),
          expenseId: Value(expenseId),
          updatedAt: Value(nowUtc),
        ),
      );

      await _syncQueue.enqueueAction(
        entity: shoppingListSyncEntity,
        id: listId,
        action: shoppingListCloseAction,
        payload: shoppingListClosePayload(
          categoryId: categoryId,
          spentOnIso: spentOnIso,
        ),
      );

      return ShoppingList(
        id: listRow.id,
        name: listRow.name,
        status: ShoppingListStatus.closed,
        closedAt: nowUtc,
        expenseId: expenseId,
        deletedAt: null,
        createdAt: listRow.createdAt.toUtc(),
        updatedAt: nowUtc,
      );
    });
  }

  @override
  Future<Product> updateProduct({
    required String productId,
    required String name,
    required ProductUnit unit,
  }) async {
    final normalizedName = normalizeProductName(name);

    return _database.transaction(() async {
      final existing = await _requireProduct(productId);
      if (existing.archivedAt != null) {
        throw const ProductArchivedException();
      }
      await _ensureProductNameAvailable(
        normalizedName,
        exceptProductId: productId,
      );

      final unitChanged = existing.unit != unit.wireValue;
      if (unitChanged && await _productIsInActiveList(productId)) {
        throw const ProductUnitLockedException();
      }

      await (_database.update(
        _database.products,
      )..where((table) => table.id.equals(productId))).write(
        ProductsCompanion(
          name: Value(normalizedName),
          unit: Value(unit.wireValue),
          updatedAt: Value(_now().toUtc()),
        ),
      );

      final updated = await _requireProduct(productId);
      await _syncQueue.enqueueUpsert(
        entity: productSyncEntity,
        id: productId,
        payload: productUpsertPayload(
          name: updated.name,
          unit: ProductUnit.fromWire(updated.unit),
          lastPrice: updated.lastPrice,
          currency: updated.lastPriceCurrency == null
              ? null
              : ShoppingCurrency.fromWire(updated.lastPriceCurrency!),
        ),
      );

      return productFromRow(updated);
    });
  }

  Future<bool> _productIsInActiveList(String productId) async {
    final query =
        _database.select(_database.shoppingListItems).join([
          innerJoin(
            _database.shoppingLists,
            _database.shoppingLists.id.equalsExp(
              _database.shoppingListItems.listId,
            ),
          ),
        ])..where(
          _database.shoppingListItems.productId.equals(productId) &
              _database.shoppingLists.deletedAt.isNull(),
        );

    final rows = await query.get();
    return rows.isNotEmpty;
  }

  Future<void> _ensureProductNameAvailable(
    String normalizedName, {
    String? exceptProductId,
  }) async {
    final lowerName = normalizedName.toLowerCase();
    final existing = await _database.select(_database.products).get();
    final taken = existing.any(
      (row) => row.id != exceptProductId && row.name.toLowerCase() == lowerName,
    );
    if (taken) {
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

  Future<ShoppingListItemRow> _requireItemOnOpenList(String itemId) async {
    final item = await (_database.select(
      _database.shoppingListItems,
    )..where((table) => table.id.equals(itemId))).getSingleOrNull();
    if (item == null) {
      throw const ShoppingListItemNotFoundException();
    }
    await _requireOpenList(item.listId);
    return item;
  }

  Future<ShoppingListItemRow> _requirePendingItemOnOpenList(
    String itemId,
  ) async {
    final item = await _requireItemOnOpenList(itemId);
    if (ShoppingItemStatus.fromWire(item.status) !=
        ShoppingItemStatus.pending) {
      throw const ShoppingItemAlreadyBoughtException();
    }
    return item;
  }

  Future<ProductRow> _requireProduct(String productId) async {
    final product = await (_database.select(
      _database.products,
    )..where((table) => table.id.equals(productId))).getSingleOrNull();
    if (product == null) {
      throw const ProductNotFoundException();
    }
    return product;
  }

  Future<void> _requireActiveProduct(String productId) async {
    final product = await _requireProduct(productId);
    if (product.archivedAt != null) {
      throw const ProductArchivedException();
    }
  }

  (Decimal, ShoppingCurrency) _resolveBuyPrice({
    required Decimal? explicitPrice,
    required ShoppingCurrency? explicitCurrency,
    required ProductRow product,
  }) {
    if (explicitPrice != null && explicitCurrency != null) {
      return (explicitPrice, explicitCurrency);
    }
    if (product.lastPrice == null || product.lastPriceCurrency == null) {
      throw const ProductPriceRequiredException();
    }
    return (
      product.lastPrice!,
      ShoppingCurrency.fromWire(product.lastPriceCurrency!),
    );
  }

  Future<ExchangeRateRow?> _findRateInForce(String kind, String dateIso) {
    return (_database.select(_database.exchangeRates)
          ..where(
            (table) =>
                table.kind.equals(kind) &
                table.valueDate.isSmallerOrEqualValue(dateIso),
          )
          ..orderBy([
            (table) => OrderingTerm.desc(table.valueDate),
            (table) => OrderingTerm.desc(table.fetchedAt),
          ])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<void> _upsertPurchasePrice({
    required String productId,
    required String itemId,
    required Decimal price,
    required ShoppingCurrency currency,
    required String recordedOnIso,
    required ExchangeRateRow bcvRate,
    required ExchangeRateRow usdtRate,
    required DateTime nowUtc,
  }) async {
    final existing = await (_database.select(
      _database.productPrices,
    )..where((table) => table.listItemId.equals(itemId))).getSingleOrNull();

    if (existing != null) {
      await (_database.update(
        _database.productPrices,
      )..where((table) => table.id.equals(existing.id))).write(
        ProductPricesCompanion(
          price: Value(price),
          currency: Value(currency.wireValue),
          recordedOn: Value(recordedOnIso),
          bcvRateValue: Value(bcvRate.value),
          bcvRateDate: Value(bcvRate.valueDate),
          usdtRateValue: Value(usdtRate.value),
          usdtRateDate: Value(usdtRate.valueDate),
          updatedAt: Value(nowUtc),
        ),
      );
      return;
    }

    await _database
        .into(_database.productPrices)
        .insert(
          ProductPricesCompanion.insert(
            id: newUuidV4(),
            productId: productId,
            price: price,
            currency: currency.wireValue,
            recordedOn: recordedOnIso,
            source: ProductPriceSource.purchase.wireValue,
            listItemId: Value(itemId),
            bcvRateValue: bcvRate.value,
            bcvRateDate: bcvRate.valueDate,
            usdtRateValue: usdtRate.value,
            usdtRateDate: usdtRate.valueDate,
            createdAt: nowUtc,
            updatedAt: nowUtc,
          ),
        );
  }

  Future<void> _syncProductLastPrice(String productId, DateTime nowUtc) async {
    final latest =
        await (_database.select(_database.productPrices)
              ..where((table) => table.productId.equals(productId))
              ..orderBy([
                (table) => OrderingTerm.desc(table.recordedOn),
                (table) => OrderingTerm.desc(table.createdAt),
                (table) => OrderingTerm.asc(table.id),
              ])
              ..limit(1))
            .getSingleOrNull();

    await (_database.update(
      _database.products,
    )..where((table) => table.id.equals(productId))).write(
      ProductsCompanion(
        lastPrice: Value(latest?.price),
        lastPriceCurrency: Value(latest?.currency),
        updatedAt: Value(nowUtc),
      ),
    );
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
