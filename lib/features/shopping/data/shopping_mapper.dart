import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_row_reader.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/product_price.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:decimal/decimal.dart';

const productSyncEntity = 'product';
const productPriceSyncEntity = 'product_price';
const shoppingListSyncEntity = 'shopping_list';
const shoppingListItemSyncEntity = 'shopping_list_item';

/// Maps a Drift [ProductRow] to a domain [Product].
Product productFromRow(ProductRow row) {
  return Product(
    id: row.id,
    name: row.name,
    unit: ProductUnit.fromWire(row.unit),
    lastPrice: row.lastPrice,
    lastPriceCurrency: row.lastPriceCurrency == null
        ? null
        : ShoppingCurrency.fromWire(row.lastPriceCurrency!),
    archivedAt: row.archivedAt?.toUtc(),
    createdAt: row.createdAt.toUtc(),
    updatedAt: row.updatedAt.toUtc(),
  );
}

/// Maps a Drift [ProductPriceRow] to a domain [ProductPrice].
ProductPrice productPriceFromRow(ProductPriceRow row) {
  return ProductPrice(
    id: row.id,
    productId: row.productId,
    price: row.price,
    currency: ShoppingCurrency.fromWire(row.currency),
    recordedOn: parseCalendarDate(row.recordedOn),
    source: ProductPriceSource.fromWire(row.source),
    listItemId: row.listItemId,
    bcvRateValue: row.bcvRateValue,
    bcvRateDate: parseCalendarDate(row.bcvRateDate),
    usdtRateValue: row.usdtRateValue,
    usdtRateDate: parseCalendarDate(row.usdtRateDate),
    createdAt: row.createdAt.toUtc(),
    updatedAt: row.updatedAt.toUtc(),
  );
}

/// Maps a Drift [ShoppingListRow] to a domain [ShoppingList].
ShoppingList shoppingListFromRow(ShoppingListRow row) {
  return ShoppingList(
    id: row.id,
    name: row.name,
    status: ShoppingListStatus.fromWire(row.status),
    isTemplate: row.isTemplate,
    closedAt: row.closedAt?.toUtc(),
    expenseId: row.expenseId,
    deletedAt: row.deletedAt?.toUtc(),
    createdAt: row.createdAt.toUtc(),
    updatedAt: row.updatedAt.toUtc(),
  );
}

/// Maps a Drift [ShoppingListItemRow] to a domain [ShoppingListItem].
ShoppingListItem shoppingListItemFromRow(ShoppingListItemRow row) {
  return ShoppingListItem(
    id: row.id,
    listId: row.listId,
    productId: row.productId,
    quantity: row.quantity,
    status: ShoppingItemStatus.fromWire(row.status),
    boughtPrice: row.boughtPrice,
    boughtCurrency: row.boughtCurrency == null
        ? null
        : ShoppingCurrency.fromWire(row.boughtCurrency!),
    boughtAt: row.boughtAt?.toUtc(),
    createdAt: row.createdAt.toUtc(),
    updatedAt: row.updatedAt.toUtc(),
  );
}

/// Maps a joined [ProductPriceRow] and [ShoppingListItemRow] to a domain [PurchaseRecord].
PurchaseRecord purchaseRecordFromRows(
  ProductPriceRow priceRow,
  ShoppingListItemRow itemRow,
) {
  return PurchaseRecord(
    productId: priceRow.productId,
    recordedOn: parseCalendarDate(priceRow.recordedOn),
    quantity: itemRow.quantity,
  );
}

/// Builds the JSON payload expected by `PUT /products/{id}`.
Map<String, dynamic> productUpsertPayload({
  required String name,
  required ProductUnit unit,
  required Decimal? lastPrice,
  required ShoppingCurrency? currency,
}) {
  return {
    'name': name,
    'unit': unit.wireValue,
    'last_price': lastPrice?.toStringAsFixed(shoppingPriceScale),
    'currency': currency?.wireValue,
  };
}

/// Builds the JSON payload expected by `PUT /shopping/lists/{id}`.
Map<String, dynamic> shoppingListUpsertPayload({
  required String name,
  bool isTemplate = false,
}) {
  return {'name': name, 'is_template': isTemplate};
}

/// Builds the JSON payload expected by
/// `PUT /shopping/lists/{list_id}/items/{item_id}` (with `list_id` preserved
/// for offline path resolution).
Map<String, dynamic> shoppingListItemUpsertPayload({
  required String listId,
  required String productId,
  required Decimal quantity,
}) {
  return {
    'list_id': listId,
    'product_id': productId,
    'quantity': quantity.toStringAsFixed(shoppingQuantityScale),
  };
}

/// Builds the JSON payload expected by
/// `POST /shopping/lists/{list_id}/items/{item_id}/buy` (with `list_id`
/// preserved for offline path resolution).
Map<String, dynamic> shoppingItemBuyPayload({
  required String listId,
  required Decimal price,
  required ShoppingCurrency currency,
  required Decimal bcvRate,
  required DateTime bcvRateDate,
  required Decimal usdtRate,
  required DateTime usdtRateDate,
  required DateTime boughtAt,
}) {
  return {
    'list_id': listId,
    'price': price.toStringAsFixed(shoppingPriceScale),
    'currency': currency.wireValue,
    'bcv_rate': bcvRate.toString(),
    'bcv_rate_date': formatShoppingCalendarDate(bcvRateDate),
    'usdt_rate': usdtRate.toString(),
    'usdt_rate_date': formatShoppingCalendarDate(usdtRateDate),
    'bought_at': boughtAt.toUtc().toIso8601String(),
  };
}

/// Builds the JSON payload expected by
/// `POST /shopping/lists/{list_id}/items/{item_id}/unbuy` (with `list_id`
/// preserved for offline path resolution).
Map<String, dynamic> shoppingItemUnbuyPayload({required String listId}) {
  return {'list_id': listId};
}

/// Builds the JSON payload expected by `POST /shopping/lists/{list_id}/close`.
Map<String, dynamic> shoppingListClosePayload({
  required String categoryId,
  required String spentOnIso,
}) {
  return {'category_id': categoryId, 'spent_on': spentOnIso};
}
