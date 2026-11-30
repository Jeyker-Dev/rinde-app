import 'package:ahorra_app/core/errors/business_rule_exception.dart';

/// Thrown when an expense amount is zero, negative, or rounds to zero at 2 decimals.
final class InvalidExpenseAmountException extends BusinessRuleException {
  const InvalidExpenseAmountException()
    : super('Amount must be greater than zero.');
}

/// Thrown when an expense amount text cannot be parsed as a decimal number.
final class InvalidExpenseAmountFormatException extends BusinessRuleException {
  const InvalidExpenseAmountFormatException() : super('Enter a valid amount.');
}

/// Thrown when an expense amount has more than two fractional digits.
final class TooManyExpenseDecimalsException extends BusinessRuleException {
  const TooManyExpenseDecimalsException()
    : super('Use at most 2 decimal places.');
}

/// Thrown when an expense note exceeds the maximum allowed character length.
final class ExpenseNoteTooLongException extends BusinessRuleException {
  const ExpenseNoteTooLongException()
    : super('Note must be at most 500 characters.');
}
