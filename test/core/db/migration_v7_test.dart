import 'package:ahorra_app/core/db/app_database.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens an in-memory database laid out as schema version 6 left it.
NativeDatabase _schemaV6WithExistingData() {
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
        CREATE TABLE products (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          unit TEXT NOT NULL,
          last_price TEXT NULL,
          last_price_currency TEXT NULL,
          archived_at INTEGER NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        );
      ''');
      raw.execute(
        'CREATE UNIQUE INDEX uq_products_lower_name ON products (LOWER(name));',
      );
      raw.execute('''
        CREATE TABLE shopping_lists (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          status TEXT NOT NULL,
          is_template INTEGER NOT NULL DEFAULT 0,
          closed_at INTEGER NULL,
          expense_id TEXT NULL,
          deleted_at INTEGER NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        );
      ''');
      raw.execute('''
        CREATE TABLE shopping_list_items (
          id TEXT NOT NULL PRIMARY KEY,
          list_id TEXT NOT NULL REFERENCES shopping_lists(id),
          product_id TEXT NOT NULL REFERENCES products(id),
          quantity TEXT NOT NULL,
          status TEXT NOT NULL,
          bought_price TEXT NULL,
          bought_currency TEXT NULL,
          bought_at INTEGER NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          UNIQUE (list_id, product_id)
        );
      ''');
      raw.execute(
        'CREATE INDEX ix_shopping_list_items_list_id '
        'ON shopping_list_items (list_id);',
      );
      raw.execute('''
        CREATE TABLE product_prices (
          id TEXT NOT NULL PRIMARY KEY,
          product_id TEXT NOT NULL REFERENCES products(id),
          price TEXT NOT NULL,
          currency TEXT NOT NULL,
          recorded_on TEXT NOT NULL,
          source TEXT NOT NULL,
          list_item_id TEXT NULL REFERENCES shopping_list_items(id),
          bcv_rate_value TEXT NOT NULL,
          bcv_rate_date TEXT NOT NULL,
          usdt_rate_value TEXT NOT NULL,
          usdt_rate_date TEXT NOT NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        );
      ''');
      raw.execute(
        'CREATE INDEX ix_product_prices_product_id_recorded_on '
        'ON product_prices (product_id, recorded_on);',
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
        "INSERT INTO shopping_lists VALUES ('list-v6', 'Weekly Market', 'open', 0, NULL, NULL, NULL, 1764763200, 1764763200)",
      );
      raw.execute('PRAGMA user_version = 6;');
    },
  );
}

void main() {
  test(
    'upgrading from version 6 preserves existing data and creates accounts tables and indexes',
    () async {
      final database = AppDatabase(_schemaV6WithExistingData());
      addTearDown(database.close);

      expect(database.schemaVersion, 7);

      final existingList = await database
          .select(database.shoppingLists)
          .getSingle();
      expect(existingList.id, 'list-v6');
      expect(existingList.name, 'Weekly Market');

      final tables = await database
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((row) => row.read<String>('name'))
          .get();
      expect(tables, containsAll(['accounts', 'account_balances']));

      final indexes = await database
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .map((row) => row.read<String>('name'))
          .get();
      expect(
        indexes,
        containsAll([
          'ix_accounts_updated_at',
          'ix_account_balances_account_id_recorded_on_created_at',
          'ix_account_balances_created_at',
        ]),
      );

      final now = DateTime.utc(2026, 12, 30, 12);
      await database
          .into(database.accounts)
          .insert(
            AccountsCompanion.insert(
              id: 'acc-1',
              name: 'Wallet',
              kind: 'cash',
              currency: 'usd',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await database
          .into(database.accountBalances)
          .insert(
            AccountBalancesCompanion.insert(
              id: 'bal-1',
              accountId: 'acc-1',
              amount: Decimal.parse('120.50'),
              currency: 'usd',
              recordedOn: '2026-12-30',
              bcvRateValue: Value(Decimal.parse('220.12345678')),
              bcvRateDate: const Value('2026-12-30'),
              usdtRateValue: Value(Decimal.parse('305.87654321')),
              usdtRateDate: const Value('2026-12-30'),
              createdAt: now,
            ),
          );

      final accountRow = await database.select(database.accounts).getSingle();
      expect(accountRow.id, 'acc-1');
      expect(accountRow.currency, 'usd');

      final balanceRow = await database
          .select(database.accountBalances)
          .getSingle();
      expect(balanceRow.amount, Decimal.parse('120.50'));
      expect(balanceRow.bcvRateValue, Decimal.parse('220.12345678'));
      expect(balanceRow.usdtRateValue, Decimal.parse('305.87654321'));
    },
  );
}
