import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:decimal/decimal.dart';

/// Offline-first repository port for expenses and expense categories.
abstract interface class ExpensesRepository {
  /// Watches non-archived categories sorted by name.
  Stream<List<ExpenseCategory>> watchCategories();

  /// Watches non-deleted expenses in [year]/[month], optionally filtered by [categoryId],
  /// ordered by `spentOn` descending then `createdAt` descending.
  Stream<List<Expense>> watchMonth(int year, int month, {String? categoryId});

  /// Records a new expense locally with the rate preview in force for [spentOn]
  /// and queues its upload. When [id] is provided, creation is idempotent and
  /// reuses any existing row with the same [id].
  Future<Expense> addExpense({
    String? id,
    required String categoryId,
    required Decimal amount,
    required ExpenseCurrency currency,
    required DateTime spentOn,
    String? note,
  });

  /// Updates an existing expense locally without recalculating saved rates
  /// and queues its upload.
  Future<void> updateExpense(Expense expense);

  /// Soft-deletes an expense locally and queues its deletion.
  Future<void> deleteExpense(String id);

  /// Seeds any missing default categories locally and queues their uploads.
  Future<void> ensureDefaultCategories();
}
