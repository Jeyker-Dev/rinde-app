import 'package:ahorra_app/core/db/converters/decimal_text_converter.dart';
import 'package:ahorra_app/core/db/tables/accounts_tables.dart';
import 'package:ahorra_app/core/db/tables/exchange_rates_table.dart';
import 'package:ahorra_app/core/db/tables/expenses_tables.dart';
import 'package:ahorra_app/core/db/tables/goals_tables.dart';
import 'package:ahorra_app/core/db/tables/shopping_tables.dart';
import 'package:ahorra_app/core/db/tables/sync_tables.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Accounts,
    AccountBalances,
    ExchangeRates,
    ExpenseCategories,
    Expenses,
    Goals,
    GoalContributions,
    Products,
    ProductPrices,
    ShoppingLists,
    ShoppingListItems,
    SyncOutbox,
    SyncState,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createShoppingUniqueIndexes();
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(exchangeRates);
        await m.createIndex(ixExchangeRatesKindFetchedAt);
        await m.createIndex(ixExchangeRatesKindValueDate);
      }
      if (from < 3) {
        await m.createTable(expenseCategories);
        await m.createTable(expenses);
        await m.createIndex(ixExpensesSpentOn);
        await m.createTable(syncOutbox);
        await m.createTable(syncState);
      }
      if (from < 4) {
        await m.createTable(goals);
        await m.createTable(goalContributions);
        await m.createIndex(ixGoalContributionsGoalIdContributedOn);
      }
      if (from < 5) {
        await m.createTable(products);
        await m.createTable(shoppingLists);
        await m.createTable(shoppingListItems);
        await m.createTable(productPrices);
        await m.createIndex(ixShoppingListItemsListId);
        await m.createIndex(ixProductPricesProductIdRecordedOn);
        await _createShoppingUniqueIndexes();
      }
      if (from >= 5 && from < 6) {
        await m.addColumn(shoppingLists, shoppingLists.isTemplate);
      }
      if (from < 7) {
        await m.createTable(accounts);
        await m.createTable(accountBalances);
        await m.createIndex(ixAccountsUpdatedAt);
        await m.createIndex(ixAccountBalancesAccountIdRecordedOnCreatedAt);
        await m.createIndex(ixAccountBalancesCreatedAt);
      }
    },
  );

  Future<void> _createShoppingUniqueIndexes() async {
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_products_lower_name '
      'ON products (LOWER(name))',
    );
  }

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'ahorra');
  }
}
