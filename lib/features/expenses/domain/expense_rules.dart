import 'package:ahorra_app/features/expenses/domain/expense_errors.dart';
import 'package:decimal/decimal.dart';

const expenseAmountScale = 2;
const expenseNoteMaxLength = 500;
final Decimal _half = Decimal.parse('0.5');

/// Validates that [amount] is strictly positive and rounds it to 2 decimals
/// using round-half-even (matching `ahorra-api`).
Decimal normalizeExpenseAmount(Decimal amount) {
  if (amount <= Decimal.zero) {
    throw const InvalidExpenseAmountException();
  }
  final rounded = roundHalfEven(amount, scale: expenseAmountScale);
  if (rounded <= Decimal.zero) {
    throw const InvalidExpenseAmountException();
  }
  return rounded;
}

/// Trims [note], turns blank strings into `null`, and enforces [expenseNoteMaxLength].
String? normalizeExpenseNote(String? note) {
  if (note == null) return null;
  final trimmed = note.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.length > expenseNoteMaxLength) {
    throw const ExpenseNoteTooLongException();
  }
  return trimmed;
}

/// Normalizes a calendar date to UTC midnight, discarding any time component.
DateTime normalizeCalendarDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

/// Rounds [value] to [scale] fractional digits using bankers' rounding (half to even).
Decimal roundHalfEven(Decimal value, {required int scale}) {
  final shifted = value.shift(scale);
  final truncated = shifted.truncate();
  final fraction = (shifted - truncated).abs();

  if (fraction < _half) {
    return truncated.shift(-scale);
  }
  final step = value < Decimal.zero ? -Decimal.one : Decimal.one;
  if (fraction > _half) {
    return (truncated + step).shift(-scale);
  }
  final isOdd = truncated.toBigInt().isOdd;
  return (isOdd ? truncated + step : truncated).shift(-scale);
}
