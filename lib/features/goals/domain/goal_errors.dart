import 'package:ahorra_app/core/errors/business_rule_exception.dart';

/// Thrown when a goal name is blank or outside the 1..50 character limit.
final class InvalidGoalNameException extends BusinessRuleException {
  const InvalidGoalNameException()
    : super('Goal name must be between 1 and 50 characters.');
}

/// Thrown when a goal target_usd is zero, negative, or rounds to zero at 2 decimals.
final class InvalidGoalTargetException extends BusinessRuleException {
  const InvalidGoalTargetException()
    : super('Goal target amount must be greater than zero.');
}

/// Thrown when a goal note exceeds the 500-character limit.
final class InvalidGoalNoteException extends BusinessRuleException {
  const InvalidGoalNoteException()
    : super('Goal note must be at most 500 characters.');
}

/// Thrown when a contribution amount is zero, negative, or rounds to zero at 2 decimals.
final class InvalidContributionAmountException extends BusinessRuleException {
  const InvalidContributionAmountException()
    : super('Contribution amount must be greater than zero.');
}

/// Thrown when a contribution note exceeds the 500-character limit.
final class InvalidContributionNoteException extends BusinessRuleException {
  const InvalidContributionNoteException()
    : super('Contribution note must be at most 500 characters.');
}
