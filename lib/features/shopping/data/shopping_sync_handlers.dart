import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_entity_handler.dart';
import 'package:ahorra_app/core/sync/sync_row_reader.dart';
import 'package:ahorra_app/features/shopping/data/shopping_mapper.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/product_price.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:drift/drift.dart';

const _productsChangesKey = 'products';
const _productsPathPrefix = '/products';
const _productPricesChangesKey = 'product_prices';
const _shoppingListsChangesKey = 'shopping_lists';
const _shoppingListsPathPrefix = '/shopping/lists';
const _shoppingListItemsChangesKey = 'shopping_list_items';

/// Sync handler for `products` rows returned by `ahorra-api`.
class ProductSyncHandler implements SyncEntityHandler {
  ProductSyncHandler(this._database);

  final AppDatabase _database;

  @override
  String get entity => productSyncEntity;

  @override
  String get changesKey => _productsChangesKey;

  @override
  String resourcePath(String id) => '$_productsPathPrefix/$id';

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) {
    final unit = ProductUnit.fromWire(readRequiredString(row, 'unit'));
    final lastPrice = readOptionalDecimal(row, 'last_price');
    final rawCurrency = readOptionalString(row, 'last_price_currency');
    final currency = rawCurrency == null
        ? null
        : ShoppingCurrency.fromWire(rawCurrency);

    if ((lastPrice == null) != (currency == null)) {
      throw const FormatException(
        'Product last_price and last_price_currency must be set together.',
      );
    }

    return _database
        .into(_database.products)
        .insertOnConflictUpdate(
          ProductsCompanion.insert(
            id: readRequiredString(row, 'id'),
            name: readRequiredString(row, 'name'),
            unit: unit.wireValue,
            lastPrice: Value(lastPrice),
            lastPriceCurrency: Value(currency?.wireValue),
            archivedAt: Value(readOptionalTimestamp(row, 'archived_at')),
            createdAt: readRequiredTimestamp(row, 'created_at'),
            updatedAt: readRequiredTimestamp(row, 'updated_at'),
          ),
        );
  }
}

/// Sync handler for `shopping_lists` rows returned by `ahorra-api`.
class ShoppingListSyncHandler implements SyncEntityHandler {
  ShoppingListSyncHandler(this._database);

  final AppDatabase _database;

  @override
  String get entity => shoppingListSyncEntity;

  @override
  String get changesKey => _shoppingListsChangesKey;

  @override
  String resourcePath(String id) => '$_shoppingListsPathPrefix/$id';

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) {
    final status = ShoppingListStatus.fromWire(
      readRequiredString(row, 'status'),
    );
    final isTemplate = readOptionalBool(row, 'is_template') ?? false;
    final closedAt = readOptionalTimestamp(row, 'closed_at');
    final expenseId = readOptionalString(row, 'expense_id');

    if (status == ShoppingListStatus.closed &&
        (closedAt == null || expenseId == null)) {
      throw const FormatException(
        'Closed shopping list requires closed_at and expense_id.',
      );
    }
    if (status == ShoppingListStatus.open &&
        (closedAt != null || expenseId != null)) {
      throw const FormatException(
        'Open shopping list cannot have closed_at or expense_id.',
      );
    }

    return _database
        .into(_database.shoppingLists)
        .insertOnConflictUpdate(
          ShoppingListsCompanion.insert(
            id: readRequiredString(row, 'id'),
            name: readRequiredString(row, 'name'),
            status: status.wireValue,
            isTemplate: Value(isTemplate),
            closedAt: Value(closedAt),
            expenseId: Value(expenseId),
            deletedAt: Value(readOptionalTimestamp(row, 'deleted_at')),
            createdAt: readRequiredTimestamp(row, 'created_at'),
            updatedAt: readRequiredTimestamp(row, 'updated_at'),
          ),
        );
  }
}

/// Sync handler for `shopping_list_items` rows returned by `ahorra-api`.
///
/// Extra presentation fields returned by `/shopping/lists/{list_id}/items/{id}`
/// (such as `product_name` and `product_unit`) are ignored.
class ShoppingListItemSyncHandler implements OutboxPathSyncEntityHandler {
  ShoppingListItemSyncHandler(this._database);

  final AppDatabase _database;

  @override
  String get entity => shoppingListItemSyncEntity;

  @override
  String get changesKey => _shoppingListItemsChangesKey;

  @override
  String resourcePath(String id) {
    throw UnsupportedError(
      'ShoppingListItemSyncHandler requires a listId; use resolveResourcePath.',
    );
  }

  /// Builds the nested API path `/shopping/lists/<listId>/items/<itemId>`.
  static String resourcePathFor({
    required String listId,
    required String itemId,
  }) => '$_shoppingListsPathPrefix/$listId/items/$itemId';

  @override
  Future<String> resolveResourcePath(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final existing = await (_database.select(
      _database.shoppingListItems,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    final payloadListId = payload['list_id'];
    final listId =
        existing?.listId ?? (payloadListId is String ? payloadListId : null);
    if (listId == null || listId.isEmpty) {
      throw StateError(
        'Missing list_id for shopping list item $id '
        '(checked shopping_list_items table and outbox payload).',
      );
    }
    return resourcePathFor(listId: listId, itemId: id);
  }

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) {
    final status = ShoppingItemStatus.fromWire(
      readRequiredString(row, 'status'),
    );
    final boughtPrice = readOptionalDecimal(row, 'bought_price');
    final rawCurrency = readOptionalString(row, 'bought_currency');
    final boughtCurrency = rawCurrency == null
        ? null
        : ShoppingCurrency.fromWire(rawCurrency);
    final boughtAt = readOptionalTimestamp(row, 'bought_at');

    if (status == ShoppingItemStatus.bought &&
        (boughtPrice == null || boughtCurrency == null || boughtAt == null)) {
      throw const FormatException(
        'Bought shopping list item requires bought_price, bought_currency, and bought_at.',
      );
    }
    if (status == ShoppingItemStatus.pending &&
        (boughtPrice != null || boughtCurrency != null || boughtAt != null)) {
      throw const FormatException(
        'Pending shopping list item cannot set bought_* fields.',
      );
    }

    return _database
        .into(_database.shoppingListItems)
        .insertOnConflictUpdate(
          ShoppingListItemsCompanion.insert(
            id: readRequiredString(row, 'id'),
            listId: readRequiredString(row, 'list_id'),
            productId: readRequiredString(row, 'product_id'),
            quantity: readRequiredDecimal(row, 'quantity'),
            status: status.wireValue,
            boughtPrice: Value(boughtPrice),
            boughtCurrency: Value(boughtCurrency?.wireValue),
            boughtAt: Value(boughtAt),
            createdAt: readRequiredTimestamp(row, 'created_at'),
            updatedAt: readRequiredTimestamp(row, 'updated_at'),
          ),
        );
  }
}

/// Pull-only sync handler for `product_prices` rows returned by `ahorra-api`.
class ProductPriceSyncHandler implements SyncEntityHandler {
  ProductPriceSyncHandler(this._database);

  final AppDatabase _database;

  @override
  String get entity => productPriceSyncEntity;

  @override
  String get changesKey => _productPricesChangesKey;

  @override
  String resourcePath(String id) {
    throw UnsupportedError(
      'Product prices are pull-only and created by the server.',
    );
  }

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) {
    final currency = ShoppingCurrency.fromWire(
      readRequiredString(row, 'currency'),
    );
    final source = ProductPriceSource.fromWire(
      readRequiredString(row, 'source'),
    );
    final listItemId = readOptionalString(row, 'list_item_id');

    if (source == ProductPriceSource.purchase && listItemId == null) {
      throw const FormatException(
        'Purchase product price requires list_item_id.',
      );
    }
    if (source == ProductPriceSource.manual && listItemId != null) {
      throw const FormatException(
        'Manual product price cannot set list_item_id.',
      );
    }

    return _database
        .into(_database.productPrices)
        .insertOnConflictUpdate(
          ProductPricesCompanion.insert(
            id: readRequiredString(row, 'id'),
            productId: readRequiredString(row, 'product_id'),
            price: readRequiredDecimal(row, 'price'),
            currency: currency.wireValue,
            recordedOn: readRequiredIsoDate(row, 'recorded_on'),
            source: source.wireValue,
            listItemId: Value(listItemId),
            bcvRateValue: readRequiredDecimal(row, 'bcv_rate_value'),
            bcvRateDate: readRequiredIsoDate(row, 'bcv_rate_date'),
            usdtRateValue: readRequiredDecimal(row, 'usdt_rate_value'),
            usdtRateDate: readRequiredIsoDate(row, 'usdt_rate_date'),
            createdAt: readRequiredTimestamp(row, 'created_at'),
            updatedAt: readRequiredTimestamp(row, 'updated_at'),
          ),
        );
  }
}
