import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/ids/uuid_v4.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/expenses/data/expense_mapper.dart';
import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expense_rules.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

const _bcvRateKind = 'bcv';
const _usdtRateKind = 'usdt';

/// Offline-first Drift implementation of [ExpensesRepository].
///
/// Every write commits the local table change and its [SyncQueue] entry inside
/// one Drift transaction so no local edit is persisted without its upload.
class DriftExpensesRepository implements ExpensesRepository {
  DriftExpensesRepository({
    required AppDatabase database,
    required SyncQueue syncQueue,
    DateTime Function()? now,
  }) : _database = database,
       _syncQueue = syncQueue,
       _now = now ?? DateTime.now;

  final AppDatabase _database;
  final SyncQueue _syncQueue;
  final DateTime Function() _now;

  @override
  Stream<List<ExpenseCategory>> watchCategories() {
    final query = _database.select(_database.expenseCategories)
      ..where((table) => table.archivedAt.isNull())
      ..orderBy([(table) => OrderingTerm.asc(table.name)]);

    return query.watch().map(
      (rows) => rows.map(expenseCategoryFromRow).toList(),
    );
  }

  @override
  Stream<List<Expense>> watchMonth(int year, int month, {String? categoryId}) {
    final monthStart = formatExpenseDate(DateTime.utc(year, month, 1));
    final nextMonthStart = formatExpenseDate(DateTime.utc(year, month + 1, 1));

    final query = _database.select(_database.expenses)
      ..where((table) {
        final inMonth =
            table.deletedAt.isNull() &
            table.spentOn.isBiggerOrEqualValue(monthStart) &
            table.spentOn.isSmallerThanValue(nextMonthStart);
        if (categoryId == null) return inMonth;
        return inMonth & table.categoryId.equals(categoryId);
      })
      ..orderBy([
        (table) => OrderingTerm.desc(table.spentOn),
        (table) => OrderingTerm.desc(table.createdAt),
      ]);

    return query.watch().map((rows) => rows.map(expenseFromRow).toList());
  }

  @override
  Future<Expense> addExpense({
    String? id,
    required String categoryId,
    required Decimal amount,
    required ExpenseCurrency currency,
    required DateTime spentOn,
    String? note,
  }) async {
    final normalizedAmount = normalizeExpenseAmount(amount);
    final normalizedNote = normalizeExpenseNote(note);
    final spentOnDate = normalizeCalendarDate(spentOn);
    final spentOnIso = formatExpenseDate(spentOnDate);

    return _database.transaction(() async {
      final expenseId = id ?? newUuidV4();
      if (id != null) {
        final existing = await (_database.select(
          _database.expenses,
        )..where((table) => table.id.equals(id))).getSingleOrNull();
        if (existing != null) {
          return expenseFromRow(existing);
        }
      }
      final timestamp = _now().toUtc();
      final bcvRate = await _findRateInForce(_bcvRateKind, spentOnIso);
      final usdtRate = await _findRateInForce(_usdtRateKind, spentOnIso);

      await _database
          .into(_database.expenses)
          .insert(
            ExpensesCompanion.insert(
              id: expenseId,
              categoryId: categoryId,
              amount: normalizedAmount,
              currency: currency.wireValue,
              spentOn: spentOnIso,
              note: Value(normalizedNote),
              bcvRateValue: Value(bcvRate?.value),
              bcvRateDate: Value(bcvRate?.valueDate),
              usdtRateValue: Value(usdtRate?.value),
              usdtRateDate: Value(usdtRate?.valueDate),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );

      await _syncQueue.enqueueUpsert(
        entity: expenseSyncEntity,
        id: expenseId,
        payload: expenseUpsertPayload(
          categoryId: categoryId,
          amount: normalizedAmount,
          currency: currency,
          spentOnIso: spentOnIso,
          note: normalizedNote,
        ),
      );

      return Expense(
        id: expenseId,
        categoryId: categoryId,
        amount: normalizedAmount,
        currency: currency,
        spentOn: spentOnDate,
        note: normalizedNote,
        bcvRateValue: bcvRate?.value,
        bcvRateDate: bcvRate == null
            ? null
            : parseExpenseDate(bcvRate.valueDate),
        usdtRateValue: usdtRate?.value,
        usdtRateDate: usdtRate == null
            ? null
            : parseExpenseDate(usdtRate.valueDate),
      );
    });
  }

  @override
  Future<void> updateExpense(Expense expense) async {
    final normalizedAmount = normalizeExpenseAmount(expense.amount);
    final normalizedNote = normalizeExpenseNote(expense.note);
    final spentOnIso = formatExpenseDate(
      normalizeCalendarDate(expense.spentOn),
    );

    await _database.transaction(() async {
      final updated =
          await (_database.update(_database.expenses)..where(
                (table) =>
                    table.id.equals(expense.id) & table.deletedAt.isNull(),
              ))
              .write(
                ExpensesCompanion(
                  categoryId: Value(expense.categoryId),
                  amount: Value(normalizedAmount),
                  currency: Value(expense.currency.wireValue),
                  spentOn: Value(spentOnIso),
                  note: Value(normalizedNote),
                  updatedAt: Value(_now().toUtc()),
                ),
              );
      if (updated == 0) return;

      await _syncQueue.enqueueUpsert(
        entity: expenseSyncEntity,
        id: expense.id,
        payload: expenseUpsertPayload(
          categoryId: expense.categoryId,
          amount: normalizedAmount,
          currency: expense.currency,
          spentOnIso: spentOnIso,
          note: normalizedNote,
        ),
      );
    });
  }

  @override
  Future<void> deleteExpense(String id) async {
    await _database.transaction(() async {
      final timestamp = _now().toUtc();
      final updated =
          await (_database.update(_database.expenses)..where(
                (table) => table.id.equals(id) & table.deletedAt.isNull(),
              ))
              .write(
                ExpensesCompanion(
                  deletedAt: Value(timestamp),
                  updatedAt: Value(timestamp),
                ),
              );
      if (updated == 0) return;

      await _syncQueue.enqueueDelete(entity: expenseSyncEntity, id: id);
    });
  }

  @override
  Future<void> ensureDefaultCategories() async {
    await _database.transaction(() async {
      final defaultIds = DefaultCategories.all.map((c) => c.id).toList();
      final existingRows = await (_database.select(
        _database.expenseCategories,
      )..where((table) => table.id.isIn(defaultIds))).get();
      final existingIds = existingRows.map((row) => row.id).toSet();
      final timestamp = _now().toUtc();

      for (final category in DefaultCategories.all) {
        if (existingIds.contains(category.id)) continue;

        await _database
            .into(_database.expenseCategories)
            .insert(
              ExpenseCategoriesCompanion.insert(
                id: category.id,
                name: category.name,
                createdAt: timestamp,
                updatedAt: timestamp,
              ),
            );
        await _syncQueue.enqueueUpsert(
          entity: expenseCategorySyncEntity,
          id: category.id,
          payload: {'name': category.name},
        );
      }
    });
  }

  Future<ExchangeRateRow?> _findRateInForce(String kind, String dateIso) {
    return (_database.select(_database.exchangeRates)
          ..where(
            (table) =>
                table.kind.equals(kind) &
                table.valueDate.isSmallerOrEqualValue(dateIso),
          )
          ..orderBy([
            (table) => OrderingTerm.desc(table.valueDate),
            (table) => OrderingTerm.desc(table.fetchedAt),
          ])
          ..limit(1))
        .getSingleOrNull();
  }
}
