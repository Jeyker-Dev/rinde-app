import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expense_rules.dart';
import 'package:decimal/decimal.dart';

const _sharePercentScale = 1;
final Decimal _hundred = Decimal.fromInt(100);

/// Per-category USD total and percentage share for a month summary.
class CategoryExpenseBreakdown {
  const CategoryExpenseBreakdown({
    required this.categoryId,
    required this.categoryName,
    required this.totalUsd,
    required this.sharePercent,
  });

  final String categoryId;
  final String categoryName;
  final Decimal totalUsd;
  final Decimal sharePercent;
}

/// Aggregated monthly totals in USD and Bs (converted at today's rates) plus category shares.
class MonthExpensesSummary {
  const MonthExpensesSummary({
    required this.totalUsd,
    required this.totalBcvBs,
    required this.totalUsdtBs,
    required this.pendingRateCount,
    required this.byCategory,
  });

  final Decimal totalUsd;
  final Decimal? totalBcvBs;
  final Decimal? totalUsdtBs;
  final int pendingRateCount;
  final List<CategoryExpenseBreakdown> byCategory;
}

/// Expenses grouped under a single calendar day.
class ExpenseDayGroup {
  const ExpenseDayGroup({required this.date, required this.expenses});

  final DateTime date;
  final List<Expense> expenses;
}

/// Converts [expense] to USD using its saved `bcvRateValue` (never today's rate),
/// rounded half-even to 2 decimals. Returns `null` when a VES expense has no saved rate.
Decimal? expenseUsdValue(Expense expense) {
  if (expense.currency == ExpenseCurrency.usd) {
    return roundHalfEven(expense.amount, scale: expenseAmountScale);
  }
  final savedRate = expense.bcvRateValue;
  if (savedRate == null || savedRate <= Decimal.zero) {
    return null;
  }
  return divideHalfEven(expense.amount, savedRate, scale: expenseAmountScale);
}

/// Computes the month USD total, per-category breakdown, pending-rate count, and
/// Bs equivalents at [todayBcvRate] and [todayUsdtRate].
MonthExpensesSummary summarizeMonthExpenses({
  required List<Expense> expenses,
  required List<ExpenseCategory> categories,
  required Decimal? todayBcvRate,
  required Decimal? todayUsdtRate,
}) {
  final categoryNames = {
    for (final category in categories) category.id: category.name,
  };
  final totalsByCategory = <String, Decimal>{};
  var totalUsd = Decimal.zero;
  var pendingRateCount = 0;

  for (final expense in expenses) {
    final usd = expenseUsdValue(expense);
    if (usd == null) {
      pendingRateCount++;
      continue;
    }
    totalUsd += usd;
    totalsByCategory[expense.categoryId] =
        (totalsByCategory[expense.categoryId] ?? Decimal.zero) + usd;
  }

  final byCategory = <CategoryExpenseBreakdown>[];
  if (totalUsd > Decimal.zero) {
    for (final entry in totalsByCategory.entries) {
      if (entry.value <= Decimal.zero) continue;
      final share = divideHalfEven(
        entry.value * _hundred,
        totalUsd,
        scale: _sharePercentScale,
      );
      byCategory.add(
        CategoryExpenseBreakdown(
          categoryId: entry.key,
          categoryName: categoryNames[entry.key] ?? 'Other',
          totalUsd: entry.value,
          sharePercent: share,
        ),
      );
    }
    byCategory.sort((a, b) {
      final amountOrder = b.totalUsd.compareTo(a.totalUsd);
      if (amountOrder != 0) return amountOrder;
      return a.categoryName.compareTo(b.categoryName);
    });
  }

  return MonthExpensesSummary(
    totalUsd: totalUsd,
    totalBcvBs: _convertTotalToBs(totalUsd, todayBcvRate),
    totalUsdtBs: _convertTotalToBs(totalUsd, todayUsdtRate),
    pendingRateCount: pendingRateCount,
    byCategory: byCategory,
  );
}

/// Groups [expenses] by normalized calendar date, ordered newest day first.
List<ExpenseDayGroup> groupExpensesByDay(List<Expense> expenses) {
  final byDay = <DateTime, List<Expense>>{};
  for (final expense in expenses) {
    final day = normalizeCalendarDate(expense.spentOn);
    (byDay[day] ??= []).add(expense);
  }
  final sortedDays = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final day in sortedDays)
      ExpenseDayGroup(date: day, expenses: byDay[day]!),
  ];
}

Decimal? _convertTotalToBs(Decimal totalUsd, Decimal? rate) {
  if (rate == null || rate <= Decimal.zero) return null;
  return roundHalfEven(totalUsd * rate, scale: expenseAmountScale);
}
