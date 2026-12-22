import 'package:ahorra_app/core/db/converters/decimal_text_converter.dart';
import 'package:drift/drift.dart';

/// Local copy of the API `products` resource.
@DataClassName('ProductRow')
class Products extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// `unit`, `kg`, or `l`, as the API spells it.
  TextColumn get unit => text()();
  TextColumn get lastPrice =>
      text().map(const DecimalTextConverter()).nullable()();

  /// `usd` or `ves`, nullable when [lastPrice] is unset.
  TextColumn get lastPriceCurrency => text().nullable()();
  DateTimeColumn get archivedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local copy of the API `shopping_lists` resource.
@DataClassName('ShoppingListRow')
class ShoppingLists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// `open` or `closed`, as the API spells it.
  TextColumn get status => text()();
  BoolColumn get isTemplate => boolean().withDefault(const Constant(false))();
  DateTimeColumn get closedAt => dateTime().nullable()();
  TextColumn get expenseId => text().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local copy of the API `shopping_list_items` resource.
@DataClassName('ShoppingListItemRow')
@TableIndex(name: 'ix_shopping_list_items_list_id', columns: {#listId})
class ShoppingListItems extends Table {
  TextColumn get id => text()();
  TextColumn get listId => text().references(ShoppingLists, #id)();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get quantity => text().map(const DecimalTextConverter())();

  /// `pending` or `bought`, as the API spells it.
  TextColumn get status => text()();
  TextColumn get boughtPrice =>
      text().map(const DecimalTextConverter()).nullable()();

  /// `usd` or `ves`, nullable while item is pending.
  TextColumn get boughtCurrency => text().nullable()();
  DateTimeColumn get boughtAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {listId, productId},
  ];
}

/// Local copy of the API `product_prices` resource.
///
/// Rates are stored alongside each historical price entry so history is never
/// recalculated when rates change.
@DataClassName('ProductPriceRow')
@TableIndex(
  name: 'ix_product_prices_product_id_recorded_on',
  columns: {#productId, #recordedOn},
)
class ProductPrices extends Table {
  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get price => text().map(const DecimalTextConverter())();

  /// `usd` or `ves`, as the API spells it.
  TextColumn get currency => text()();

  /// Calendar date `YYYY-MM-DD`, without time.
  TextColumn get recordedOn => text()();

  /// `manual` or `purchase`, as the API spells it.
  TextColumn get source => text()();
  TextColumn get listItemId =>
      text().nullable().references(ShoppingListItems, #id)();
  TextColumn get bcvRateValue => text().map(const DecimalTextConverter())();
  TextColumn get bcvRateDate => text()();
  TextColumn get usdtRateValue => text().map(const DecimalTextConverter())();
  TextColumn get usdtRateDate => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
