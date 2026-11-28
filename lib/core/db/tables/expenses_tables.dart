import 'package:ahorra_app/core/db/converters/decimal_text_converter.dart';
import 'package:drift/drift.dart';

/// Local copy of the API `expense_categories` resource. Colors are not stored:
/// the app derives them from the id (see `core/ui`).
@DataClassName('ExpenseCategoryRow')
class ExpenseCategories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  DateTimeColumn get archivedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local copy of the API `expenses` resource.
///
/// The rate columns hold the app's preview until the server confirms the
/// rates in force for `spentOn`; after a sync they hold the server's values
/// and are never recalculated.
@DataClassName('ExpenseRow')
@TableIndex(name: 'ix_expenses_spent_on', columns: {#spentOn})
class Expenses extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId => text().references(ExpenseCategories, #id)();
  TextColumn get amount => text().map(const DecimalTextConverter())();

  /// `usd` or `ves`, as the API spells it.
  TextColumn get currency => text()();

  /// Calendar date `YYYY-MM-DD`, without time.
  TextColumn get spentOn => text()();
  TextColumn get note => text().nullable()();
  TextColumn get bcvRateValue =>
      text().map(const DecimalTextConverter()).nullable()();
  TextColumn get bcvRateDate => text().nullable()();
  TextColumn get usdtRateValue =>
      text().map(const DecimalTextConverter()).nullable()();
  TextColumn get usdtRateDate => text().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
