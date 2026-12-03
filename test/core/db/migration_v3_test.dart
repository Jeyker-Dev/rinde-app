import 'package:ahorra_app/core/db/app_database.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens an in-memory database laid out exactly as schema version 2 left it.
NativeDatabase _schemaV2WithOneRate() {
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
      raw.execute(
        "INSERT INTO exchange_rates VALUES ('rate-1', 'bcv', '220.50', '2026-11-25', 'bcv_html', 'confirmed', 1764072000)",
      );
      raw.execute('PRAGMA user_version = 2;');
    },
  );
}

void main() {
  test(
    'upgrading from version 2 keeps rates and adds expenses and sync tables',
    () async {
      final database = AppDatabase(_schemaV2WithOneRate());
      addTearDown(database.close);

      expect(database.schemaVersion, greaterThanOrEqualTo(3));

      final rates = await database.select(database.exchangeRates).get();
      expect(rates.single.id, 'rate-1');
      expect(rates.single.value, Decimal.parse('220.50'));

      final tables = await database
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((row) => row.read<String>('name'))
          .get();
      expect(
        tables,
        containsAll([
          'expense_categories',
          'expenses',
          'sync_outbox',
          'sync_state',
        ]),
      );
    },
  );

  test(
    'stores an expense amount and its saved rates as exact decimals',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final now = DateTime.utc(2026, 11, 28, 12);

      await database
          .into(database.expenseCategories)
          .insert(
            ExpenseCategoriesCompanion.insert(
              id: 'cat-1',
              name: 'Groceries',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await database
          .into(database.expenses)
          .insert(
            ExpensesCompanion.insert(
              id: 'exp-1',
              categoryId: 'cat-1',
              amount: Decimal.parse('11110.00'),
              currency: 'ves',
              spentOn: '2026-11-28',
              bcvRateValue: Value(Decimal.parse('220.12345678')),
              bcvRateDate: const Value('2026-11-28'),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final row = await database.select(database.expenses).getSingle();
      expect(row.amount, Decimal.parse('11110.00'));
      expect(row.bcvRateValue, Decimal.parse('220.12345678'));
      expect(row.usdtRateValue, isNull);
      expect(row.deletedAt, isNull);
    },
  );

  test('sync outbox keeps entries in insertion order', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final now = DateTime.utc(2026, 11, 28, 12);

    for (final id in ['a', 'b', 'c']) {
      await database
          .into(database.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              entity: 'expense',
              entityId: id,
              operation: 'upsert',
              payload: '{}',
              createdAt: now,
            ),
          );
    }

    final ids =
        await (database.select(database.syncOutbox)
              ..orderBy([(t) => OrderingTerm.asc(t.seq)]))
            .map((row) => row.entityId)
            .get();
    expect(ids, ['a', 'b', 'c']);
  });
}
