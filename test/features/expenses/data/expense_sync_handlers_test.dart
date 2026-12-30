import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_api.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/expenses/data/drift_expenses_repository.dart';
import 'package:ahorra_app/features/expenses/data/expense_sync_handlers.dart';
import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSyncApi implements SyncApi {
  final Map<String, SyncResponse> responses = {};
  Map<String, dynamic> changes = {
    'next_cursor': '2026-11-28T13:00:00Z',
    'expense_categories': <dynamic>[],
    'expenses': <dynamic>[],
    'tombstones': <dynamic>[],
  };

  @override
  Future<SyncResponse> put(String path, Map<String, dynamic> body) async =>
      responses['PUT $path'] ?? SyncResponse(200, body);

  @override
  Future<SyncResponse> post(String path, Map<String, dynamic> body) async =>
      responses['POST $path'] ?? SyncResponse(200, body);

  @override
  Future<SyncResponse> patch(String path, Map<String, dynamic> body) async =>
      responses['PATCH $path'] ?? SyncResponse(200, body);

  @override
  Future<SyncResponse> delete(String path) async =>
      responses['DELETE $path'] ?? const SyncResponse(204, {});

  @override
  Future<Map<String, dynamic>> changesSince(String? since) async => changes;
}

void main() {
  late AppDatabase db;
  late ExpenseCategorySyncHandler categoryHandler;
  late ExpenseSyncHandler expenseHandler;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    categoryHandler = ExpenseCategorySyncHandler(db);
    expenseHandler = ExpenseSyncHandler(db);
  });
  tearDown(() => db.close());

  test(
    'ExpenseCategorySyncHandler upserts server category rows and ignores extra keys',
    () async {
      expect(categoryHandler.entity, 'expense_category');
      expect(categoryHandler.changesKey, 'expense_categories');
      expect(
        categoryHandler.resourcePath('cat-1'),
        '/expenses/categories/cat-1',
      );

      await categoryHandler.applyServerRow({
        'id': DefaultCategories.groceriesId,
        'name': 'Groceries',
        'archived_at': null,
        'created_at': '2026-11-28T10:00:00Z',
        'updated_at': '2026-11-28T10:00:00Z',
        'extra_ignored': true,
      });

      await categoryHandler.applyServerRow({
        'id': DefaultCategories.groceriesId,
        'name': 'Groceries & Market',
        'archived_at': '2026-11-28T12:00:00Z',
        'created_at': '2026-11-28T10:00:00Z',
        'updated_at': '2026-11-28T12:00:00Z',
      });

      final row = await db.select(db.expenseCategories).getSingle();
      expect(row.id, DefaultCategories.groceriesId);
      expect(row.name, 'Groceries & Market');
      expect(row.archivedAt?.toUtc(), DateTime.utc(2026, 11, 28, 12));
      expect(row.createdAt.toUtc(), DateTime.utc(2026, 11, 28, 10));
      expect(row.updatedAt.toUtc(), DateTime.utc(2026, 11, 28, 12));
    },
  );

  test(
    'ExpenseSyncHandler preserves exact decimal strings and replaces local rate preview',
    () async {
      expect(expenseHandler.entity, 'expense');
      expect(expenseHandler.changesKey, 'expenses');
      expect(expenseHandler.resourcePath('exp-1'), '/expenses/exp-1');

      final now = DateTime.utc(2026, 11, 28, 12);
      final queue = SyncQueue(db, now: () => now);
      final repository = DriftExpensesRepository(
        database: db,
        syncQueue: queue,
        now: () => now,
      );

      await db
          .into(db.exchangeRates)
          .insert(
            ExchangeRatesCompanion.insert(
              id: 'bcv-preview',
              kind: 'bcv',
              value: Decimal.parse('219.00'),
              valueDate: '2026-11-27',
              origin: 'manual',
              status: 'confirmed',
              fetchedAt: DateTime.utc(2026, 11, 27, 12),
            ),
          );
      await repository.ensureDefaultCategories();

      final localExpense = await repository.addExpense(
        categoryId: DefaultCategories.groceriesId,
        amount: Decimal.parse('45.50'),
        currency: ExpenseCurrency.usd,
        spentOn: DateTime.utc(2026, 11, 28),
        note: 'Lunch',
      );
      expect(localExpense.bcvRateValue, Decimal.parse('219.00'));

      await expenseHandler.applyServerRow({
        'id': localExpense.id,
        'category_id': DefaultCategories.groceriesId,
        'category_name': 'Groceries',
        'amount': '45.50',
        'currency': 'usd',
        'spent_on': '2026-11-28',
        'note': 'Lunch',
        'bcv_rate_value': '220.12345678',
        'bcv_rate_date': '2026-11-28',
        'usdt_rate_value': '305.87654321',
        'usdt_rate_date': '2026-11-28',
        'deleted_at': null,
        'created_at': '2026-11-28T12:00:00Z',
        'updated_at': '2026-11-28T12:05:00Z',
      });

      final stored = await db.select(db.expenses).getSingle();
      expect(stored.amount, Decimal.parse('45.50'));
      expect(stored.bcvRateValue, Decimal.parse('220.12345678'));
      expect(stored.bcvRateDate, '2026-11-28');
      expect(stored.usdtRateValue, Decimal.parse('305.87654321'));
      expect(stored.usdtRateDate, '2026-11-28');
      expect(stored.deletedAt, isNull);

      await expenseHandler.applyServerRow({
        'id': localExpense.id,
        'category_id': DefaultCategories.groceriesId,
        'amount': '45.50',
        'currency': 'usd',
        'spent_on': '2026-11-28',
        'note': 'Lunch',
        'bcv_rate_value': '220.12345678',
        'bcv_rate_date': '2026-11-28',
        'usdt_rate_value': '305.87654321',
        'usdt_rate_date': '2026-11-28',
        'deleted_at': '2026-11-28T12:10:00Z',
        'created_at': '2026-11-28T12:00:00Z',
        'updated_at': '2026-11-28T12:10:00Z',
      });

      expect(await repository.watchMonth(2026, 11).first, isEmpty);
    },
  );

  test(
    'SyncEngine pulls categories before expenses satisfying foreign key constraint',
    () async {
      final api = _FakeSyncApi()
        ..changes = {
          'next_cursor': '2026-11-28T13:00:00Z',
          'expense_categories': [
            {
              'id': 'cat-server-1',
              'name': 'Coffee',
              'archived_at': null,
              'created_at': '2026-11-28T10:00:00Z',
              'updated_at': '2026-11-28T10:00:00Z',
            },
          ],
          'expenses': [
            {
              'id': 'exp-server-1',
              'category_id': 'cat-server-1',
              'category_name': 'Coffee',
              'amount': '3.75',
              'currency': 'usd',
              'spent_on': '2026-11-28',
              'note': 'Espresso',
              'bcv_rate_value': '220.12345678',
              'bcv_rate_date': '2026-11-28',
              'usdt_rate_value': '300.00000001',
              'usdt_rate_date': '2026-11-28',
              'deleted_at': null,
              'created_at': '2026-11-28T11:00:00Z',
              'updated_at': '2026-11-28T11:00:00Z',
            },
          ],
          'tombstones': <dynamic>[],
        };

      final engine = SyncEngine(
        database: db,
        api: api,
        handlers: [categoryHandler, expenseHandler],
        now: () => DateTime.utc(2026, 11, 28, 13),
      );

      final result = await engine.sync();

      expect(result.offline, isFalse);
      final savedExpense = await db.select(db.expenses).getSingle();
      expect(savedExpense.id, 'exp-server-1');
      expect(savedExpense.bcvRateValue, Decimal.parse('220.12345678'));
      expect(savedExpense.usdtRateValue, Decimal.parse('300.00000001'));
    },
  );
}
