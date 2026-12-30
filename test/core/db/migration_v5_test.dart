import 'package:ahorra_app/core/db/app_database.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens an in-memory database laid out as schema version 4 left it.
NativeDatabase _schemaV4WithExistingData() {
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
        CREATE TABLE goals (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          kind TEXT NOT NULL,
          target_usd TEXT NOT NULL,
          target_date TEXT NULL,
          note TEXT NULL,
          archived_at INTEGER NULL,
          deleted_at INTEGER NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        );
      ''');
      raw.execute('''
        CREATE TABLE goal_contributions (
          id TEXT NOT NULL PRIMARY KEY,
          goal_id TEXT NOT NULL REFERENCES goals(id),
          kind TEXT NOT NULL,
          amount TEXT NOT NULL,
          currency TEXT NOT NULL,
          contributed_on TEXT NOT NULL,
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
      raw.execute(
        'CREATE INDEX ix_goal_contributions_goal_id_contributed_on '
        'ON goal_contributions (goal_id, contributed_on);',
      );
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
        "INSERT INTO exchange_rates VALUES ('rate-1', 'bcv', '220.50', '2026-12-03', 'bcv_html', 'confirmed', 1764763200)",
      );
      raw.execute(
        "INSERT INTO expense_categories VALUES ('cat-1', 'Groceries', NULL, 1764763200, 1764763200)",
      );
      raw.execute(
        "INSERT INTO expenses VALUES ('exp-1', 'cat-1', '42.75', 'usd', '2026-12-03', 'Market', '220.50', '2026-12-03', '305.10', '2026-12-03', NULL, 1764763200, 1764763200)",
      );
      raw.execute(
        "INSERT INTO goals VALUES ('goal-1', 'Emergency', 'savings', '1000.00', NULL, NULL, NULL, NULL, 1764763200, 1764763200)",
      );
      raw.execute(
        "INSERT INTO goal_contributions VALUES ('contrib-1', 'goal-1', 'deposit', '150.00', 'usd', '2026-12-03', NULL, '220.50', '2026-12-03', '305.10', '2026-12-03', NULL, 1764763200, 1764763200)",
      );
      raw.execute(
        "INSERT INTO sync_state VALUES ('changes_cursor', '2026-12-03T12:00:00Z')",
      );
      raw.execute('PRAGMA user_version = 4;');
    },
  );
}

void main() {
  test(
    'upgrading from version 4 preserves expenses and goals data and creates shopping tables',
    () async {
      final database = AppDatabase(_schemaV4WithExistingData());
      addTearDown(database.close);

      expect(database.schemaVersion, greaterThanOrEqualTo(5));

      final expenses = await database.select(database.expenses).get();
      expect(expenses.single.id, 'exp-1');
      expect(expenses.single.amount, Decimal.parse('42.75'));

      final goals = await database.select(database.goals).get();
      expect(goals.single.id, 'goal-1');
      expect(goals.single.targetUsd, Decimal.parse('1000.00'));

      final contributions = await database
          .select(database.goalContributions)
          .get();
      expect(contributions.single.id, 'contrib-1');

      final cursor = await database.select(database.syncState).getSingle();
      expect(cursor.value, '2026-12-03T12:00:00Z');

      final tables = await database
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((row) => row.read<String>('name'))
          .get();
      expect(
        tables,
        containsAll([
          'products',
          'product_prices',
          'shopping_lists',
          'shopping_list_items',
        ]),
      );

      final now = DateTime.utc(2026, 12, 7, 12);
      await database
          .into(database.products)
          .insert(
            ProductsCompanion.insert(
              id: 'prod-1',
              name: 'Pasta',
              unit: 'kg',
              lastPrice: Value(Decimal.parse('2.50')),
              lastPriceCurrency: const Value('usd'),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await database
          .into(database.shoppingLists)
          .insert(
            ShoppingListsCompanion.insert(
              id: 'list-1',
              name: 'Weekly',
              status: 'open',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await database
          .into(database.shoppingListItems)
          .insert(
            ShoppingListItemsCompanion.insert(
              id: 'item-1',
              listId: 'list-1',
              productId: 'prod-1',
              quantity: Decimal.parse('1.500'),
              status: 'pending',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await database
          .into(database.productPrices)
          .insert(
            ProductPricesCompanion.insert(
              id: 'price-1',
              productId: 'prod-1',
              price: Decimal.parse('2.50'),
              currency: 'usd',
              recordedOn: '2026-12-07',
              source: 'manual',
              bcvRateValue: Decimal.parse('220.12345678'),
              bcvRateDate: '2026-12-07',
              usdtRateValue: Decimal.parse('305.87654321'),
              usdtRateDate: '2026-12-07',
              createdAt: now,
              updatedAt: now,
            ),
          );

      final productRow = await database.select(database.products).getSingle();
      expect(productRow.lastPrice, Decimal.parse('2.50'));
      final itemRow = await database
          .select(database.shoppingListItems)
          .getSingle();
      expect(itemRow.quantity, Decimal.parse('1.500'));
      final priceRow = await database
          .select(database.productPrices)
          .getSingle();
      expect(priceRow.bcvRateValue, Decimal.parse('220.12345678'));
    },
  );
}
