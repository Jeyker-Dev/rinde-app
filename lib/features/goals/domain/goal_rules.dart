import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/features/goals/domain/goal_errors.dart';
import 'package:decimal/decimal.dart';

const goalNameMinLength = 1;
const goalNameMaxLength = 50;
const goalNoteMaxLength = 500;
const goalAmountScale = 2;
const _divisionScale = 20;
final Decimal _half = Decimal.parse('0.5');
final RegExp _veGroupedInteger = RegExp(r'^\d{1,3}(\.\d{3})*$');
final RegExp _plainDigits = RegExp(r'^\d+$');

/// Trims [rawName] and validates its length is within 1..50 characters.
String normalizeGoalName(String rawName) {
  final trimmed = rawName.trim();
  if (trimmed.length < goalNameMinLength ||
      trimmed.length > goalNameMaxLength) {
    throw const InvalidGoalNameException();
  }
  return trimmed;
}

/// Parses user-entered `es-VE` (or dot-decimal) USD target text into a positive
/// 2-decimal [Decimal].
Decimal parseGoalTargetUsd(String raw) => _parsePositiveMoneyInput(
  raw,
  onInvalid: () => const InvalidGoalTargetException(),
  onInvalidFormat: () => const InvalidGoalTargetFormatException(),
);

/// Parses user-entered `es-VE` (or dot-decimal) contribution amount text into a
/// positive 2-decimal [Decimal].
Decimal parseContributionAmount(String raw) => _parsePositiveMoneyInput(
  raw,
  onInvalid: () => const InvalidContributionAmountException(),
  onInvalidFormat: () => const InvalidContributionAmountFormatException(),
);

Decimal _parsePositiveMoneyInput(
  String raw, {
  required BusinessRuleException Function() onInvalid,
  required BusinessRuleException Function() onInvalidFormat,
}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.startsWith('-')) {
    throw onInvalid();
  }

  final normalized = _normalizeVeDecimalInput(
    trimmed,
    onInvalidFormat: onInvalidFormat,
  );
  final parsed = Decimal.tryParse(normalized);
  if (parsed == null) {
    throw onInvalidFormat();
  }
  return _normalizePositiveMoney(parsed, onInvalid: onInvalid);
}

String _normalizeVeDecimalInput(
  String input, {
  required BusinessRuleException Function() onInvalidFormat,
}) {
  final unsigned = input.startsWith('+') ? input.substring(1) : input;
  if (unsigned.isEmpty) {
    throw onInvalidFormat();
  }

  final commaCount = ','.allMatches(unsigned).length;
  if (commaCount > 1) {
    throw onInvalidFormat();
  }

  if (commaCount == 1) {
    final parts = unsigned.split(',');
    final integerPart = parts[0];
    final fractionPart = parts[1];
    if (fractionPart.isEmpty || !_plainDigits.hasMatch(fractionPart)) {
      throw onInvalidFormat();
    }
    if (fractionPart.length > goalAmountScale) {
      throw onInvalidFormat();
    }
    final cleanInt = _stripThousandsDots(
      integerPart,
      onInvalidFormat: onInvalidFormat,
    );
    return '$cleanInt.$fractionPart';
  }

  final dotCount = '.'.allMatches(unsigned).length;
  if (dotCount == 0) {
    if (!_plainDigits.hasMatch(unsigned)) {
      throw onInvalidFormat();
    }
    return unsigned;
  }

  if (dotCount > 1) {
    if (!_veGroupedInteger.hasMatch(unsigned)) {
      throw onInvalidFormat();
    }
    return unsigned.replaceAll('.', '');
  }

  final parts = unsigned.split('.');
  final integerPart = parts[0];
  final fractionPart = parts[1];
  if (!_plainDigits.hasMatch(integerPart) ||
      fractionPart.isEmpty ||
      !_plainDigits.hasMatch(fractionPart) ||
      fractionPart.length > goalAmountScale) {
    throw onInvalidFormat();
  }
  return '$integerPart.$fractionPart';
}

String _stripThousandsDots(
  String integerPart, {
  required BusinessRuleException Function() onInvalidFormat,
}) {
  if (_plainDigits.hasMatch(integerPart)) {
    return integerPart;
  }
  if (_veGroupedInteger.hasMatch(integerPart)) {
    return integerPart.replaceAll('.', '');
  }
  throw onInvalidFormat();
}

/// Validates that [amount] is strictly positive and rounds half-even to 2 decimals.
Decimal normalizeGoalTargetUsd(Decimal amount) => _normalizePositiveMoney(
  amount,
  onInvalid: () => const InvalidGoalTargetException(),
);

/// Validates that [amount] is strictly positive and rounds half-even to 2 decimals.
Decimal normalizeContributionAmount(Decimal amount) => _normalizePositiveMoney(
  amount,
  onInvalid: () => const InvalidContributionAmountException(),
);

/// Trims [note], turns blank strings into `null`, and enforces [goalNoteMaxLength].
String? normalizeGoalNote(String? note) => _normalizeOptionalNote(
  note,
  onTooLong: () => const InvalidGoalNoteException(),
);

/// Trims [note], turns blank strings into `null`, and enforces [goalNoteMaxLength].
String? normalizeContributionNote(String? note) => _normalizeOptionalNote(
  note,
  onTooLong: () => const InvalidContributionNoteException(),
);

/// Normalizes a calendar date to UTC midnight, discarding any time component.
DateTime normalizeGoalCalendarDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

Decimal _normalizePositiveMoney(
  Decimal amount, {
  required BusinessRuleException Function() onInvalid,
}) {
  if (amount <= Decimal.zero) {
    throw onInvalid();
  }
  final rounded = roundHalfEven(amount, scale: goalAmountScale);
  if (rounded <= Decimal.zero) {
    throw onInvalid();
  }
  return rounded;
}

String? _normalizeOptionalNote(
  String? note, {
  required BusinessRuleException Function() onTooLong,
}) {
  if (note == null) return null;
  final trimmed = note.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.length > goalNoteMaxLength) {
    throw onTooLong();
  }
  return trimmed;
}

/// Divides [numerator] by [denominator] using exact rational division and
/// rounds the quotient half-to-even to [scale] fractional digits.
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
