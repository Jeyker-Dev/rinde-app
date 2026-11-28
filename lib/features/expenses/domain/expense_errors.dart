import 'package:ahorra_app/core/errors/business_rule_exception.dart';

/// Thrown when an expense amount is zero, negative, or rounds to zero at 2 decimals.
final class InvalidExpenseAmountException extends BusinessRuleException {
  const InvalidExpenseAmountException()
    : super('Amount must be greater than zero.');
}

/// Thrown when an expense note exceeds the maximum allowed character length.
final class ExpenseNoteTooLongException extends BusinessRuleException {
  const ExpenseNoteTooLongException()
    : super('Note must be at most 500 characters.');
}
