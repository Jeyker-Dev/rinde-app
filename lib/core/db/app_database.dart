import 'package:ahorra_app/core/db/converters/decimal_text_converter.dart';
import 'package:ahorra_app/core/db/tables/exchange_rates_table.dart';
import 'package:ahorra_app/core/db/tables/expenses_tables.dart';
import 'package:ahorra_app/core/db/tables/goals_tables.dart';
import 'package:ahorra_app/core/db/tables/sync_tables.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    ExchangeRates,
    ExpenseCategories,
    Expenses,
    Goals,
    GoalContributions,
    SyncOutbox,
    SyncState,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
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
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'ahorra');
  }
}
