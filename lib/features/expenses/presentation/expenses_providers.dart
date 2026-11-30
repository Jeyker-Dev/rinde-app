import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expense_rules.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Current exchange-rate snapshot needed by the Expenses screen without coupling
/// `features/expenses` to `features/rates`.
class ExpensesRatesSnapshot {
  const ExpensesRatesSnapshot({
    this.bcvValue,
    this.usdtValue,
    required this.ageText,
    required this.isStale,
  });

  final Decimal? bcvValue;
  final Decimal? usdtValue;
  final String ageText;
  final bool isStale;
}

/// Injectable clock for initializing the default Caracas month.
final expensesClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Selected calendar month (stored as UTC first-of-month).
class SelectedExpenseMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => caracasMonthStart(ref.watch(expensesClockProvider)());

  void previousMonth() {
    state = DateTime.utc(state.year, state.month - 1);
  }

  void nextMonth() {
    state = DateTime.utc(state.year, state.month + 1);
  }
}

final selectedExpenseMonthProvider =
    NotifierProvider.autoDispose<SelectedExpenseMonthNotifier, DateTime>(
      SelectedExpenseMonthNotifier.new,
    );

/// Selected category id filter (`null` means All).
class SelectedExpenseCategoryNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? categoryId) {
    state = categoryId;
  }
}

final selectedExpenseCategoryProvider =
    NotifierProvider.autoDispose<SelectedExpenseCategoryNotifier, String?>(
      SelectedExpenseCategoryNotifier.new,
    );

/// Watches active expense categories from Drift via [ExpensesRepository].
final expenseCategoriesProvider = StreamProvider.autoDispose
    .family<List<ExpenseCategory>, ExpensesRepository>(
      (ref, repository) => repository.watchCategories(),
    );

/// Watches expenses for a specific month and optional category filter from Drift.
final monthExpensesProvider = StreamProvider.autoDispose
    .family<
      List<Expense>,
      ({ExpensesRepository repository, int year, int month, String? categoryId})
    >(
      (ref, args) => args.repository.watchMonth(
        args.year,
        args.month,
        categoryId: args.categoryId,
      ),
    );
