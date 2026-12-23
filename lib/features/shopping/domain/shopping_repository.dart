import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:decimal/decimal.dart';

/// Offline-first repository port for products, shopping lists, and list items.
abstract interface class ShoppingRepository {
  /// Watches non-deleted open shopping lists ordered newest first, then by id.
  Stream<List<ShoppingList>> watchOpenLists();

  /// Watches open, non-deleted store templates ordered newest first, then by id.
  Stream<List<ShoppingList>> watchTemplates();

  /// Watches open, non-deleted non-template shopping lists ordered newest first,
  /// then by id.
  Stream<List<ShoppingList>> watchOpenPurchases();

  /// Watches a single non-deleted shopping list, emitting `null` if absent or deleted.
  Stream<ShoppingList?> watchList(String listId);

  /// Watches items belonging to [listId] ordered by creation time, then id.
  Stream<List<ShoppingListItem>> watchListItems(String listId);

  /// Watches non-archived catalog products ordered by name, then id.
  Stream<List<Product>> watchActiveProducts();

  /// Watches purchase history records (`source = purchase`) belonging to
  /// non-deleted shopping lists.
  Stream<List<PurchaseRecord>> watchPurchaseRecords();

  /// Watches stored purchase BCV and USDT rates keyed by `listItemId` for
  /// bought items in [listId].
  Stream<Map<String, PurchaseRates>> watchListPurchaseRates(String listId);

  /// Creates a catalog product locally and queues its sync upsert.
  Future<Product> createProduct({
    required String name,
    required ProductUnit unit,
    Decimal? lastPrice,
    ShoppingCurrency? lastPriceCurrency,
  });

  /// Renames a catalog product and optionally changes its unit, queuing its
  /// sync upsert. Throws [ProductUnitLockedException] when the unit would
  /// change while the product is in a non-deleted list or template.
  Future<Product> updateProduct({
    required String productId,
    required String name,
    required ProductUnit unit,
  });

  /// Creates an open shopping list locally and queues its sync upsert.
  Future<ShoppingList> createList({required String name});

  /// Creates an open store template locally and queues its sync upsert.
  Future<ShoppingList> createTemplate({required String name});

  /// Copies a store template's items (product id and quantity, all pending, no
  /// prices or rates) into a new open non-template shopping list inside one
  /// transaction, queuing list and item upserts.
  Future<ShoppingList> startPurchaseFromTemplate({required String templateId});

  /// Turns an open, non-deleted list into a template or a template into a
  /// regular list, queuing its sync upsert. Throws
  /// [ListWithBoughtItemsNotTemplateException] when a list with bought items
  /// would become a template.
  Future<ShoppingList> setListKind({
    required String listId,
    required bool isTemplate,
  });

  /// Renames an open, non-deleted shopping list locally and queues its sync upsert.
  Future<ShoppingList> renameList({
    required String listId,
    required String name,
  });

  /// Adds a pending item to an open shopping list locally and queues its sync upsert.
  Future<ShoppingListItem> addItem({
    required String listId,
    required String productId,
    required Decimal quantity,
  });

  /// Updates the quantity of a pending item locally and queues its sync upsert.
  Future<ShoppingListItem> updateItemQuantity({
    required String itemId,
    required Decimal quantity,
  });

  /// Physically removes a pending item locally and queues its sync delete.
  Future<void> removeItem({required String itemId});

  /// Marks an item bought (or corrects an already-bought item) with an optional
  /// explicit [price] and [currency] pair, recording today's rates and queuing
  /// a sync `buy` action.
  Future<ShoppingListItem> buyItem({
    required String itemId,
    Decimal? price,
    ShoppingCurrency? currency,
  });

  /// Reverts a bought item to pending, restores the product's last price from
  /// remaining purchases (or clears it), and queues a sync `unbuy` action.
  /// Unbuying a pending item is a no-op.
  Future<ShoppingListItem> unbuyItem({required String itemId});

  /// Closes an open list locally by creating a deterministic expense through
  /// the gateway, marking the list closed, and queuing the sync `close` action
  /// in one transaction. Closing an already closed list is a no-op.
  Future<ShoppingList> closeList({
    required String listId,
    required String categoryId,
    DateTime? spentOn,
  });
}
