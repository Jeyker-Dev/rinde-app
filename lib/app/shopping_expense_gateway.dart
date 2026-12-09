import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_expense_gateway.dart';
import 'package:decimal/decimal.dart';

/// Composition-root adapter bridging `features/expenses` into `features/shopping`
/// without introducing cross-feature imports.
class AppShoppingExpenseGateway implements ShoppingExpenseGateway {
  const AppShoppingExpenseGateway(this._expensesRepository);

  final ExpensesRepository _expensesRepository;

  @override
  Stream<List<ShoppingExpenseCategory>> watchActiveCategories() {
    return _expensesRepository.watchCategories().map(
      (categories) => [
        for (final category in categories)
          if (!category.isArchived)
            ShoppingExpenseCategory(id: category.id, name: category.name),
      ],
    );
  }

  @override
  Future<void> createExpense({
    required String id,
    required String categoryId,
    required Decimal amount,
    required ShoppingCurrency currency,
    required DateTime spentOn,
    required String note,
  }) async {
    await _expensesRepository.addExpense(
      id: id,
      categoryId: categoryId,
      amount: amount,
      currency: switch (currency) {
        ShoppingCurrency.usd => ExpenseCurrency.usd,
        ShoppingCurrency.ves => ExpenseCurrency.ves,
      },
      spentOn: spentOn,
      note: note,
    );
  }
}
