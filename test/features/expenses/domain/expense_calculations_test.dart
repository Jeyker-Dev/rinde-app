import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_calculations.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

Expense _expense({
  required String id,
  required String categoryId,
  required String amount,
  required ExpenseCurrency currency,
  required DateTime spentOn,
  String? bcvRateValue,
  String? note,
}) {
  return Expense(
    id: id,
    categoryId: categoryId,
    amount: Decimal.parse(amount),
    currency: currency,
    spentOn: spentOn,
    note: note,
    bcvRateValue: bcvRateValue == null ? null : Decimal.parse(bcvRateValue),
    bcvRateDate: bcvRateValue == null ? null : spentOn,
  );
}

void main() {
  const categories = [
    ExpenseCategory(
      id: DefaultCategories.groceriesId,
      name: 'Groceries',
      isArchived: false,
    ),
    ExpenseCategory(
      id: DefaultCategories.servicesId,
      name: 'Services',
      isArchived: false,
    ),
    ExpenseCategory(
      id: DefaultCategories.healthId,
      name: 'Health',
      isArchived: false,
    ),
    ExpenseCategory(
      id: DefaultCategories.transportId,
      name: 'Transport',
      isArchived: false,
    ),
  ];

  group('expenseUsdValue', () {
    test('returns USD expense amount as is', () {
      final usd = _expense(
        id: 'e1',
        categoryId: DefaultCategories.servicesId,
        amount: '25.00',
        currency: ExpenseCurrency.usd,
        spentOn: DateTime.utc(2026, 11, 9),
      );

      expect(expenseUsdValue(usd), Decimal.parse('25.00'));
    });

    test(
      'converts VES expense using its saved BCV rate rounded half-even to 2 decimals',
      () {
        // 11110.00 / 220.00 = 50.50
        final exact = _expense(
          id: 'e1',
          categoryId: DefaultCategories.groceriesId,
          amount: '11110.00',
          currency: ExpenseCurrency.ves,
          spentOn: DateTime.utc(2026, 11, 12),
          bcvRateValue: '220.00',
        );
        expect(expenseUsdValue(exact), Decimal.parse('50.50'));

        // 2.50 / 100.00 = 0.025 -> half-even to 0.02
        final halfToEvenDown = _expense(
          id: 'e2',
          categoryId: DefaultCategories.groceriesId,
          amount: '2.50',
          currency: ExpenseCurrency.ves,
          spentOn: DateTime.utc(2026, 11, 12),
          bcvRateValue: '100.00',
        );
        expect(expenseUsdValue(halfToEvenDown), Decimal.parse('0.02'));

        // 7.50 / 100.00 = 0.075 -> half-even to 0.08
        final halfToEvenUp = _expense(
          id: 'e3',
          categoryId: DefaultCategories.groceriesId,
          amount: '7.50',
          currency: ExpenseCurrency.ves,
          spentOn: DateTime.utc(2026, 11, 12),
          bcvRateValue: '100.00',
        );
        expect(expenseUsdValue(halfToEvenUp), Decimal.parse('0.08'));

        // Repeating decimal: 100.00 / 3.00 = 33.3333... -> 33.33
        final repeating = _expense(
          id: 'e4',
          categoryId: DefaultCategories.groceriesId,
          amount: '100.00',
          currency: ExpenseCurrency.ves,
          spentOn: DateTime.utc(2026, 11, 12),
          bcvRateValue: '3.00',
        );
        expect(expenseUsdValue(repeating), Decimal.parse('33.33'));
      },
    );

    test('returns null when VES expense has no saved BCV rate', () {
      final pending = _expense(
        id: 'e1',
        categoryId: DefaultCategories.groceriesId,
        amount: '500.00',
        currency: ExpenseCurrency.ves,
        spentOn: DateTime.utc(2026, 11, 12),
      );

      expect(expenseUsdValue(pending), isNull);
    });
  });

  group('summarizeMonthExpenses', () {
    test(
      'computes month USD total, category totals and shares as is, and Bs totals at today rates',
      () {
        final expenses = [
          _expense(
            id: 'e1',
            categoryId: DefaultCategories.groceriesId,
            amount: '11110.00',
            currency: ExpenseCurrency.ves,
            spentOn: DateTime.utc(2026, 11, 12),
            bcvRateValue: '220.00',
            note: 'Supermarket run',
          ),
          _expense(
            id: 'e2',
            categoryId: DefaultCategories.healthId,
            amount: '4400.00',
            currency: ExpenseCurrency.ves,
            spentOn: DateTime.utc(2026, 11, 10),
            bcvRateValue: '220.00',
            note: 'Pharmacy',
          ),
          _expense(
            id: 'e3',
            categoryId: DefaultCategories.servicesId,
            amount: '25.00',
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 9),
            note: 'Internet',
          ),
          _expense(
            id: 'e4',
            categoryId: DefaultCategories.transportId,
            amount: '1100.00',
            currency: ExpenseCurrency.ves,
            spentOn: DateTime.utc(2026, 11, 6),
            bcvRateValue: '220.00',
          ),
          // Historical expense saved at an older BCV rate (215.00 -> $15.00),
          // never recalculated with today's 220.00 rate.
          _expense(
            id: 'e5',
            categoryId: DefaultCategories.servicesId,
            amount: '3225.00',
            currency: ExpenseCurrency.ves,
            spentOn: DateTime.utc(2026, 11, 3),
            bcvRateValue: '215.00',
            note: 'Electricity',
          ),
        ];

        final summary = summarizeMonthExpenses(
          expenses: expenses,
          categories: categories,
          todayBcvRate: Decimal.parse('220.00'),
          todayUsdtRate: Decimal.parse('300.00'),
        );

        expect(summary.totalUsd, Decimal.parse('115.50'));
        expect(summary.totalBcvBs, Decimal.parse('25410.00'));
        expect(summary.totalUsdtBs, Decimal.parse('34650.00'));
        expect(summary.pendingRateCount, 0);

        expect(
          summary.byCategory.map(
            (c) => (c.categoryName, c.totalUsd, c.sharePercent),
          ),
          [
            ('Groceries', Decimal.parse('50.50'), Decimal.parse('43.7')),
            ('Services', Decimal.parse('40.00'), Decimal.parse('34.6')),
            ('Health', Decimal.parse('20.00'), Decimal.parse('17.3')),
            ('Transport', Decimal.parse('5.00'), Decimal.parse('4.3')),
          ],
        );
      },
    );

    test(
      'excludes rate-pending VES expenses from USD and Bs totals and reports count',
      () {
        final expenses = [
          _expense(
            id: 'e1',
            categoryId: DefaultCategories.groceriesId,
            amount: '20.00',
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 12),
          ),
          _expense(
            id: 'e2',
            categoryId: DefaultCategories.groceriesId,
            amount: '880.00',
            currency: ExpenseCurrency.ves,
            spentOn: DateTime.utc(2026, 11, 11),
            bcvRateValue: null,
          ),
          _expense(
            id: 'e3',
            categoryId: DefaultCategories.servicesId,
            amount: '440.00',
            currency: ExpenseCurrency.ves,
            spentOn: DateTime.utc(2026, 11, 10),
            bcvRateValue: null,
          ),
        ];

        final summary = summarizeMonthExpenses(
          expenses: expenses,
          categories: categories,
          todayBcvRate: Decimal.parse('220.00'),
          todayUsdtRate: null,
        );

        expect(summary.totalUsd, Decimal.parse('20.00'));
        expect(summary.totalBcvBs, Decimal.parse('4400.00'));
        expect(summary.totalUsdtBs, isNull);
        expect(summary.pendingRateCount, 2);
        expect(summary.byCategory, hasLength(1));
        expect(summary.byCategory.single.totalUsd, Decimal.parse('20.00'));
        expect(summary.byCategory.single.sharePercent, Decimal.parse('100.0'));
      },
    );

    test('groups expenses by calendar day newest first', () {
      final d12a = _expense(
        id: 'e1',
        categoryId: DefaultCategories.groceriesId,
        amount: '10.00',
        currency: ExpenseCurrency.usd,
        spentOn: DateTime.utc(2026, 11, 12),
      );
      final d12b = _expense(
        id: 'e2',
        categoryId: DefaultCategories.servicesId,
        amount: '5.00',
        currency: ExpenseCurrency.usd,
        spentOn: DateTime.utc(2026, 11, 12),
      );
      final d10 = _expense(
        id: 'e3',
        categoryId: DefaultCategories.healthId,
        amount: '15.00',
        currency: ExpenseCurrency.usd,
        spentOn: DateTime.utc(2026, 11, 10),
      );

      final groups = groupExpensesByDay([d10, d12a, d12b]);

      expect(groups.map((g) => g.date), [
        DateTime.utc(2026, 11, 12),
        DateTime.utc(2026, 11, 10),
      ]);
      expect(groups.first.expenses.map((e) => e.id), ['e1', 'e2']);
      expect(groups.last.expenses.map((e) => e.id), ['e3']);
    });
  });
}
