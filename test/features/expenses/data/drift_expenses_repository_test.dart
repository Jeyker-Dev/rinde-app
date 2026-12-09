import 'dart:convert';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/expenses/data/drift_expenses_repository.dart';
import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_errors.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SyncQueue queue;
  late DriftExpensesRepository repository;
  var now = DateTime.utc(2026, 11, 28, 12);

  setUp(() {
    now = DateTime.utc(2026, 11, 28, 12);
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db, now: () => now);
    repository = DriftExpensesRepository(
      database: db,
      syncQueue: queue,
      now: () => now,
    );
  });
  tearDown(() => db.close());

  Future<List<SyncOutboxRow>> outbox() => (db.select(
    db.syncOutbox,
  )..orderBy([(t) => OrderingTerm.asc(t.seq)])).get();

  Future<void> insertRate({
    required String id,
    required String kind,
    required String value,
    required String valueDate,
    required DateTime fetchedAt,
  }) {
    return db
        .into(db.exchangeRates)
        .insert(
          ExchangeRatesCompanion.insert(
            id: id,
            kind: kind,
            value: Decimal.parse(value),
            valueDate: valueDate,
            origin: 'manual',
            status: 'confirmed',
            fetchedAt: fetchedAt,
          ),
        );
  }

  Future<void> seedCategory({
    String id = DefaultCategories.groceriesId,
    String name = 'Groceries',
    DateTime? archivedAt,
  }) {
    return db
        .into(db.expenseCategories)
        .insert(
          ExpenseCategoriesCompanion.insert(
            id: id,
            name: name,
            archivedAt: Value(archivedAt),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  group('addExpense', () {
    test(
      'saves row, rate preview in force for spentOn, and one API-compliant upsert',
      () async {
        await seedCategory();
        await insertRate(
          id: 'bcv-older',
          kind: 'bcv',
          value: '215.00',
          valueDate: '2026-11-10',
          fetchedAt: DateTime.utc(2026, 11, 10, 12),
        );
        await insertRate(
          id: 'bcv-in-force-early',
          kind: 'bcv',
          value: '220.10',
          valueDate: '2026-11-14',
          fetchedAt: DateTime.utc(2026, 11, 14, 10),
        );
        await insertRate(
          id: 'bcv-in-force-latest',
          kind: 'bcv',
          value: '220.50',
          valueDate: '2026-11-14',
          fetchedAt: DateTime.utc(2026, 11, 14, 18),
        );
        await insertRate(
          id: 'bcv-future',
          kind: 'bcv',
          value: '225.00',
          valueDate: '2026-11-16',
          fetchedAt: DateTime.utc(2026, 11, 16, 9),
        );
        await insertRate(
          id: 'usdt-in-force',
          kind: 'usdt',
          value: '301.75',
          valueDate: '2026-11-15',
          fetchedAt: DateTime.utc(2026, 11, 15, 8),
        );
        await insertRate(
          id: 'usdt-future',
          kind: 'usdt',
          value: '310.00',
          valueDate: '2026-11-16',
          fetchedAt: DateTime.utc(2026, 11, 16, 8),
        );

        final created = await repository.addExpense(
          categoryId: DefaultCategories.groceriesId,
          amount: Decimal.parse('12.505'),
          currency: ExpenseCurrency.usd,
          spentOn: DateTime.utc(2026, 11, 15, 22, 30),
          note: '  Weekly market  ',
        );

        expect(created.amount, Decimal.parse('12.50'));
        expect(created.currency, ExpenseCurrency.usd);
        expect(created.spentOn, DateTime.utc(2026, 11, 15));
        expect(created.note, 'Weekly market');
        expect(created.bcvRateValue, Decimal.parse('220.50'));
        expect(created.bcvRateDate, DateTime.utc(2026, 11, 14));
        expect(created.usdtRateValue, Decimal.parse('301.75'));
        expect(created.usdtRateDate, DateTime.utc(2026, 11, 15));

        final savedRows = await db.select(db.expenses).get();
        expect(savedRows, hasLength(1));
        expect(savedRows.single.id, created.id);
        expect(savedRows.single.amount, Decimal.parse('12.50'));
        expect(savedRows.single.spentOn, '2026-11-15');
        expect(savedRows.single.bcvRateValue, Decimal.parse('220.50'));
        expect(savedRows.single.bcvRateDate, '2026-11-14');
        expect(savedRows.single.usdtRateValue, Decimal.parse('301.75'));
        expect(savedRows.single.usdtRateDate, '2026-11-15');

        final queued = await outbox();
        expect(queued, hasLength(1));
        expect(queued.single.entity, 'expense');
        expect(queued.single.entityId, created.id);
        expect(queued.single.operation, 'upsert');
        final payload =
            jsonDecode(queued.single.payload) as Map<String, dynamic>;
        expect(payload, {
          'category_id': DefaultCategories.groceriesId,
          'amount': '12.50',
          'currency': 'usd',
          'spent_on': '2026-11-15',
          'note': 'Weekly market',
        });
        expect(payload['amount'], isA<String>());
      },
    );

    test(
      'rounds half even to 2 decimals, leaves missing rates null, and trims blank notes to null',
      () async {
        await seedCategory();

        final oddTie = await repository.addExpense(
          categoryId: DefaultCategories.groceriesId,
          amount: Decimal.parse('1.015'),
          currency: ExpenseCurrency.ves,
          spentOn: DateTime.utc(2026, 11, 15),
          note: '   ',
        );

        expect(oddTie.amount, Decimal.parse('1.02'));
        expect(oddTie.note, isNull);
        expect(oddTie.bcvRateValue, isNull);
        expect(oddTie.bcvRateDate, isNull);
        expect(oddTie.usdtRateValue, isNull);
        expect(oddTie.usdtRateDate, isNull);

        final queued = await outbox();
        final payload =
            jsonDecode(queued.single.payload) as Map<String, dynamic>;
        expect(payload['amount'], '1.02');
        expect(payload['currency'], 'ves');
        expect(payload['note'], isNull);
      },
    );

    test(
      'rejects zero, negative, and overlong note without writing row or queue entry',
      () async {
        await seedCategory();

        await expectLater(
          () => repository.addExpense(
            categoryId: DefaultCategories.groceriesId,
            amount: Decimal.zero,
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 15),
          ),
          throwsA(isA<InvalidExpenseAmountException>()),
        );

        await expectLater(
          () => repository.addExpense(
            categoryId: DefaultCategories.groceriesId,
            amount: Decimal.parse('-5.00'),
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 15),
          ),
          throwsA(isA<InvalidExpenseAmountException>()),
        );

        await expectLater(
          () => repository.addExpense(
            categoryId: DefaultCategories.groceriesId,
            amount: Decimal.parse('0.005'),
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 15),
          ),
          throwsA(isA<InvalidExpenseAmountException>()),
        );

        await expectLater(
          () => repository.addExpense(
            categoryId: DefaultCategories.groceriesId,
            amount: Decimal.parse('10.00'),
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 15),
            note: 'a' * 501,
          ),
          throwsA(isA<ExpenseNoteTooLongException>()),
        );

        expect(await db.select(db.expenses).get(), isEmpty);
        expect(await outbox(), isEmpty);

        final maxNoteExpense = await repository.addExpense(
          categoryId: DefaultCategories.groceriesId,
          amount: Decimal.parse('10'),
          currency: ExpenseCurrency.usd,
          spentOn: DateTime.utc(2026, 11, 15),
          note: ' ${'a' * 500} ',
        );
        expect(maxNoteExpense.note, 'a' * 500);
      },
    );

    test(
      'supports explicit deterministic id and is idempotent when the same id already exists',
      () async {
        await seedCategory();
        await insertRate(
          id: 'bcv-1',
          kind: 'bcv',
          value: '220.00',
          valueDate: '2026-11-15',
          fetchedAt: DateTime.utc(2026, 11, 15, 10),
        );

        const explicitId = '1afd7707-7bb1-5299-a613-c59599cb519f';
        final first = await repository.addExpense(
          id: explicitId,
          categoryId: DefaultCategories.groceriesId,
          amount: Decimal.parse('14.00'),
          currency: ExpenseCurrency.usd,
          spentOn: DateTime.utc(2026, 11, 15),
          note: 'Shopping list: Weekly',
        );
        final second = await repository.addExpense(
          id: explicitId,
          categoryId: DefaultCategories.groceriesId,
          amount: Decimal.parse('14.00'),
          currency: ExpenseCurrency.usd,
          spentOn: DateTime.utc(2026, 11, 15),
          note: 'Shopping list: Weekly',
        );

        expect(first.id, explicitId);
        expect(second.id, explicitId);
        expect(await db.select(db.expenses).get(), hasLength(1));
        expect(await outbox(), hasLength(1));
      },
    );
  });

  group('updateExpense', () {
    test(
      'updates local row without recalculating rates and replaces queued upsert payload',
      () async {
        await seedCategory();
        await seedCategory(id: DefaultCategories.servicesId, name: 'Services');
        await insertRate(
          id: 'bcv-initial',
          kind: 'bcv',
          value: '220.00',
          valueDate: '2026-11-15',
          fetchedAt: DateTime.utc(2026, 11, 15, 10),
        );

        final created = await repository.addExpense(
          categoryId: DefaultCategories.groceriesId,
          amount: Decimal.parse('10.00'),
          currency: ExpenseCurrency.usd,
          spentOn: DateTime.utc(2026, 11, 15),
          note: 'Initial',
        );

        // Add a newer rate to confirm updateExpense does not recalculate rates.
        await insertRate(
          id: 'bcv-newer',
          kind: 'bcv',
          value: '250.00',
          valueDate: '2026-11-15',
          fetchedAt: DateTime.utc(2026, 11, 15, 15),
        );

        now = now.add(const Duration(minutes: 5));
        await repository.updateExpense(
          Expense(
            id: created.id,
            categoryId: DefaultCategories.servicesId,
            amount: Decimal.parse('15.25'),
            currency: ExpenseCurrency.ves,
            spentOn: DateTime.utc(2026, 11, 16),
            note: 'Updated note',
          ),
        );

        final saved = await db.select(db.expenses).getSingle();
        expect(saved.categoryId, DefaultCategories.servicesId);
        expect(saved.amount, Decimal.parse('15.25'));
        expect(saved.currency, 'ves');
        expect(saved.spentOn, '2026-11-16');
        expect(saved.note, 'Updated note');
        expect(saved.bcvRateValue, Decimal.parse('220.00'));

        final queued = await outbox();
        expect(queued, hasLength(1));
        expect(queued.single.entity, 'expense');
        expect(queued.single.entityId, created.id);
        expect(jsonDecode(queued.single.payload), {
          'category_id': DefaultCategories.servicesId,
          'amount': '15.25',
          'currency': 'ves',
          'spent_on': '2026-11-16',
          'note': 'Updated note',
        });
      },
    );

    test('rejects invalid updates without modifying row or queue', () async {
      await seedCategory();
      final created = await repository.addExpense(
        categoryId: DefaultCategories.groceriesId,
        amount: Decimal.parse('10.00'),
        currency: ExpenseCurrency.usd,
        spentOn: DateTime.utc(2026, 11, 15),
      );

      await expectLater(
        () => repository.updateExpense(
          Expense(
            id: created.id,
            categoryId: DefaultCategories.groceriesId,
            amount: Decimal.zero,
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 15),
          ),
        ),
        throwsA(isA<InvalidExpenseAmountException>()),
      );

      final saved = await db.select(db.expenses).getSingle();
      expect(saved.amount, Decimal.parse('10.00'));
    });
  });

  group('deleteExpense', () {
    test('hides expense from watchMonth and queues a delete', () async {
      await seedCategory();
      final created = await repository.addExpense(
        categoryId: DefaultCategories.groceriesId,
        amount: Decimal.parse('20.00'),
        currency: ExpenseCurrency.usd,
        spentOn: DateTime.utc(2026, 11, 15),
      );

      now = now.add(const Duration(minutes: 1));
      await repository.deleteExpense(created.id);

      final monthExpenses = await repository.watchMonth(2026, 11).first;
      expect(monthExpenses, isEmpty);

      final saved = await db.select(db.expenses).getSingle();
      expect(saved.deletedAt, isNotNull);

      final queued = await outbox();
      expect(
        queued.where(
          (row) =>
              row.entity == 'expense' &&
              row.entityId == created.id &&
              row.operation == 'delete',
        ),
        hasLength(1),
      );
    });
  });

  group('ensureDefaultCategories and watchCategories', () {
    test(
      'creates the four fixed categories once even when called twice',
      () async {
        await repository.ensureDefaultCategories();
        await repository.ensureDefaultCategories();

        final categories = await repository.watchCategories().first;
        expect(categories.map((c) => c.name), [
          'Groceries',
          'Health',
          'Services',
          'Transport',
        ]);
        expect(
          categories.map((c) => c.id).toSet(),
          DefaultCategories.all.map((c) => c.id).toSet(),
        );

        final queued = await outbox();
        expect(queued, hasLength(4));
        for (final spec in DefaultCategories.all) {
          final match = queued.where(
            (row) =>
                row.entity == 'expense_category' &&
                row.entityId == spec.id &&
                row.operation == 'upsert',
          );
          expect(match, hasLength(1));
          expect(jsonDecode(match.single.payload), {'name': spec.name});
        }
      },
    );

    test('watchCategories excludes archived categories', () async {
      await seedCategory(id: DefaultCategories.groceriesId, name: 'Groceries');
      await seedCategory(
        id: DefaultCategories.servicesId,
        name: 'Services',
        archivedAt: now,
      );

      final categories = await repository.watchCategories().first;
      expect(categories.map((c) => c.id), [DefaultCategories.groceriesId]);
    });
  });

  group('watchMonth', () {
    test(
      'filters by month and category and orders by spentOn desc then createdAt desc',
      () async {
        await seedCategory(
          id: DefaultCategories.groceriesId,
          name: 'Groceries',
        );
        await seedCategory(
          id: DefaultCategories.transportId,
          name: 'Transport',
        );

        now = DateTime.utc(2026, 11, 10, 9);
        final novEarlyDay = await repository.addExpense(
          categoryId: DefaultCategories.groceriesId,
          amount: Decimal.parse('5.00'),
          currency: ExpenseCurrency.usd,
          spentOn: DateTime.utc(2026, 11, 10),
        );

        now = DateTime.utc(2026, 11, 20, 10);
        final novSameDayFirst = await repository.addExpense(
          categoryId: DefaultCategories.groceriesId,
          amount: Decimal.parse('10.00'),
          currency: ExpenseCurrency.usd,
          spentOn: DateTime.utc(2026, 11, 20),
        );

        now = DateTime.utc(2026, 11, 20, 11);
        final novSameDaySecond = await repository.addExpense(
          categoryId: DefaultCategories.transportId,
          amount: Decimal.parse('7.00'),
          currency: ExpenseCurrency.usd,
          spentOn: DateTime.utc(2026, 11, 20),
        );

        now = DateTime.utc(2026, 12, 1, 9);
        await repository.addExpense(
          categoryId: DefaultCategories.groceriesId,
          amount: Decimal.parse('99.00'),
          currency: ExpenseCurrency.usd,
          spentOn: DateTime.utc(2026, 12, 1),
        );

        final allNov = await repository.watchMonth(2026, 11).first;
        expect(allNov.map((e) => e.id), [
          novSameDaySecond.id,
          novSameDayFirst.id,
          novEarlyDay.id,
        ]);

        final groceriesNov = await repository
            .watchMonth(2026, 11, categoryId: DefaultCategories.groceriesId)
            .first;
        expect(groceriesNov.map((e) => e.id), [
          novSameDayFirst.id,
          novEarlyDay.id,
        ]);
      },
    );
  });
}
