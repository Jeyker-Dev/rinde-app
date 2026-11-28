import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expense_rules.dart';
import 'package:decimal/decimal.dart';

const expenseCategorySyncEntity = 'expense_category';
const expenseSyncEntity = 'expense';

/// Formats a calendar [date] as `YYYY-MM-DD`.
String formatExpenseDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Parses a `YYYY-MM-DD` calendar date into UTC midnight.
DateTime parseExpenseDate(String raw) {
  final parts = raw.split('-');
  if (parts.length != 3) {
    throw FormatException('Invalid calendar date: $raw');
  }
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) {
    throw FormatException('Invalid calendar date: $raw');
  }
  return DateTime.utc(year, month, day);
}

/// Maps a Drift [ExpenseCategoryRow] to a domain [ExpenseCategory].
ExpenseCategory expenseCategoryFromRow(ExpenseCategoryRow row) {
  return ExpenseCategory(
    id: row.id,
    name: row.name,
    isArchived: row.archivedAt != null,
  );
}

/// Maps a Drift [ExpenseRow] to a domain [Expense].
Expense expenseFromRow(ExpenseRow row) {
  return Expense(
    id: row.id,
    categoryId: row.categoryId,
    amount: row.amount,
    currency: ExpenseCurrency.fromWire(row.currency),
    spentOn: parseExpenseDate(row.spentOn),
    note: row.note,
    bcvRateValue: row.bcvRateValue,
    bcvRateDate: row.bcvRateDate == null
        ? null
        : parseExpenseDate(row.bcvRateDate!),
    usdtRateValue: row.usdtRateValue,
    usdtRateDate: row.usdtRateDate == null
        ? null
        : parseExpenseDate(row.usdtRateDate!),
  );
}

/// Builds the exact JSON payload expected by `PUT /expenses/{id}` (S5).
Map<String, dynamic> expenseUpsertPayload({
  required String categoryId,
  required Decimal amount,
  required ExpenseCurrency currency,
  required String spentOnIso,
  required String? note,
}) {
  return {
    'category_id': categoryId,
    'amount': amount.toStringAsFixed(expenseAmountScale),
    'currency': currency.wireValue,
    'spent_on': spentOnIso,
    'note': note,
  };
}
