import 'package:ahorra_app/core/db/app_database.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens an in-memory database laid out as schema version 3 left it.
NativeDatabase _schemaV3WithExpenseData() {
  return NativeDatabase.memory(
    setup: (raw) {
      raw.execute('''
        CREATE TABLE exchange_rates (
          id TEXT NOT NULL PRIMARY KEY,
          kind TEXT NOT NULL,
          value TEXT NOT NULL,
          value_date TEXT NOT NULL,
          origin TEXT NOT NULL,
          status TEXT NOT NULL,
          fetched_at INTEGER NOT NULL
        );
      ''');
      raw.execute('''
        CREATE TABLE expense_categories (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          archived_at INTEGER NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        );
      ''');
      raw.execute('''
        CREATE TABLE expenses (
          id TEXT NOT NULL PRIMARY KEY,
          category_id TEXT NOT NULL REFERENCES expense_categories(id),
          amount TEXT NOT NULL,
          currency TEXT NOT NULL,
          spent_on TEXT NOT NULL,
          note TEXT NULL,
          bcv_rate_value TEXT NULL,
          bcv_rate_date TEXT NULL,
          usdt_rate_value TEXT NULL,
          usdt_rate_date TEXT NULL,
          deleted_at INTEGER NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        );
      ''');
      raw.execute('CREATE INDEX ix_expenses_spent_on ON expenses (spent_on);');
      raw.execute('''
        CREATE TABLE sync_outbox (
          seq INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          entity TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          operation TEXT NOT NULL,
          payload TEXT NOT NULL,
          attempts INTEGER NOT NULL DEFAULT 0,
          next_attempt_at INTEGER NULL,
          last_error TEXT NULL,
          created_at INTEGER NOT NULL
        );
      ''');
      raw.execute('''
        CREATE TABLE sync_state (
          key TEXT NOT NULL PRIMARY KEY,
          value TEXT NOT NULL
        );
      ''');

      raw.execute(
        "INSERT INTO exchange_rates VALUES ('rate-1', 'bcv', '220.50', '2026-11-30', 'bcv_html', 'confirmed', 1764504000)",
      );
      raw.execute(
        "INSERT INTO expense_categories VALUES ('cat-1', 'Groceries', NULL, 1764504000, 1764504000)",
      );
      raw.execute(
        "INSERT INTO expenses VALUES ('exp-1', 'cat-1', '42.75', 'usd', '2026-11-30', 'Market', '220.50', '2026-11-30', '305.10', '2026-11-30', NULL, 1764504000, 1764504000)",
      );
      raw.execute(
        "INSERT INTO sync_state VALUES ('changes_cursor', '2026-11-30T12:00:00Z')",
      );
      raw.execute('PRAGMA user_version = 3;');
    },
  );
}

void main() {
  test(
    'upgrading from version 3 preserves expenses data and creates goals tables',
    () async {
      final database = AppDatabase(_schemaV3WithExpenseData());
      addTearDown(database.close);

      expect(database.schemaVersion, greaterThanOrEqualTo(4));

      final categories = await database
          .select(database.expenseCategories)
          .get();
      expect(categories.single.id, 'cat-1');
      expect(categories.single.name, 'Groceries');

      final expenses = await database.select(database.expenses).get();
      expect(expenses.single.id, 'exp-1');
      expect(expenses.single.amount, Decimal.parse('42.75'));
      expect(expenses.single.bcvRateValue, Decimal.parse('220.50'));
      expect(expenses.single.usdtRateValue, Decimal.parse('305.10'));

      final cursor = await database.select(database.syncState).getSingle();
      expect(cursor.value, '2026-11-30T12:00:00Z');

      final tables = await database
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((row) => row.read<String>('name'))
          .get();
      expect(tables, containsAll(['goals', 'goal_contributions']));

      final now = DateTime.utc(2026, 12, 3, 12);
      await database
          .into(database.goals)
          .insert(
            GoalsCompanion.insert(
              id: 'goal-1',
              name: 'Emergency',
              kind: 'savings',
              targetUsd: Decimal.parse('1000.00'),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await database
          .into(database.goalContributions)
          .insert(
            GoalContributionsCompanion.insert(
              id: 'contrib-1',
              goalId: 'goal-1',
              kind: 'deposit',
              amount: Decimal.parse('150.25'),
              currency: 'usd',
              contributedOn: '2026-12-03',
              bcvRateValue: Value(Decimal.parse('220.12345678')),
              bcvRateDate: const Value('2026-12-03'),
              usdtRateValue: Value(Decimal.parse('305.87654321')),
              usdtRateDate: const Value('2026-12-03'),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final goalRow = await database.select(database.goals).getSingle();
      expect(goalRow.targetUsd, Decimal.parse('1000.00'));
      expect(goalRow.kind, 'savings');

      final contribRow = await database
          .select(database.goalContributions)
          .getSingle();
      expect(contribRow.amount, Decimal.parse('150.25'));
      expect(contribRow.bcvRateValue, Decimal.parse('220.12345678'));
    },
  );
}
