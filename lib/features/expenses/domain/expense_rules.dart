import 'package:ahorra_app/features/expenses/domain/expense_errors.dart';
import 'package:decimal/decimal.dart';

const expenseAmountScale = 2;
const expenseNoteMaxLength = 500;
const _caracasOffset = Duration(hours: 4);
const _divisionScale = 20;
final Decimal _half = Decimal.parse('0.5');
final RegExp _veGroupedInteger = RegExp(r'^\d{1,3}(\.\d{3})*$');
final RegExp _plainDigits = RegExp(r'^\d+$');

/// Parses user-entered `es-VE` (or dot-decimal) amount text into a positive
/// 2-decimal [Decimal]. Returns `null` when [raw] is blank.
Decimal? parseVeAmount(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  if (trimmed.startsWith('-')) {
    throw const InvalidExpenseAmountException();
  }

  final normalized = _normalizeVeNumberString(trimmed);
  final parsed = Decimal.tryParse(normalized);
  if (parsed == null) {
    throw const InvalidExpenseAmountFormatException();
  }
  return normalizeExpenseAmount(parsed);
}

String _normalizeVeNumberString(String input) {
  final unsigned = input.startsWith('+') ? input.substring(1) : input;
  if (unsigned.isEmpty) {
    throw const InvalidExpenseAmountFormatException();
  }

  final commaCount = ','.allMatches(unsigned).length;
  if (commaCount > 1) {
    throw const InvalidExpenseAmountFormatException();
  }

  if (commaCount == 1) {
    final parts = unsigned.split(',');
    final integerPart = parts[0];
    final fractionPart = parts[1];
    if (fractionPart.isEmpty || !_plainDigits.hasMatch(fractionPart)) {
      throw const InvalidExpenseAmountFormatException();
    }
    if (fractionPart.length > expenseAmountScale) {
      throw const TooManyExpenseDecimalsException();
    }
    final cleanInt = _stripThousandsDots(integerPart);
    return '$cleanInt.$fractionPart';
  }

  final dotCount = '.'.allMatches(unsigned).length;
  if (dotCount == 0) {
    if (!_plainDigits.hasMatch(unsigned)) {
      throw const InvalidExpenseAmountFormatException();
    }
    return unsigned;
  }

  if (dotCount > 1) {
    if (!_veGroupedInteger.hasMatch(unsigned)) {
      throw const InvalidExpenseAmountFormatException();
    }
    return unsigned.replaceAll('.', '');
  }

  // Single dot without comma: accept as decimal input from numeric keyboards.
  final parts = unsigned.split('.');
  final integerPart = parts[0];
  final fractionPart = parts[1];
  if (!_plainDigits.hasMatch(integerPart) ||
      fractionPart.isEmpty ||
      !_plainDigits.hasMatch(fractionPart)) {
    throw const InvalidExpenseAmountFormatException();
  }
  if (fractionPart.length > expenseAmountScale) {
    throw const TooManyExpenseDecimalsException();
  }
  return '$integerPart.$fractionPart';
}

String _stripThousandsDots(String integerPart) {
  if (_plainDigits.hasMatch(integerPart)) {
    return integerPart;
  }
  if (_veGroupedInteger.hasMatch(integerPart)) {
    return integerPart.replaceAll('.', '');
  }
  throw const InvalidExpenseAmountFormatException();
}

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

/// Returns today's calendar date in `America/Caracas` (`UTC-4`) as UTC midnight.
DateTime caracasToday(DateTime utcNow) {
  final shifted = utcNow.toUtc().subtract(_caracasOffset);
  return DateTime.utc(shifted.year, shifted.month, shifted.day);
}

/// Returns the first day of the current month in `America/Caracas` (`UTC-4`).
DateTime caracasMonthStart(DateTime utcNow) {
  final today = caracasToday(utcNow);
  return DateTime.utc(today.year, today.month);
}

/// Divides [numerator] by [denominator] using exact decimal/rational division
/// and rounds the quotient half-to-even to [scale] fractional digits.
Decimal divideHalfEven(
  Decimal numerator,
  Decimal denominator, {
  required int scale,
}) {
  final quotient = (numerator / denominator).toDecimal(
    scaleOnInfinitePrecision: _divisionScale,
  );
  return roundHalfEven(quotient, scale: scale);
}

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
