import 'package:ahorra_app/core/errors/business_rule_exception.dart';

/// Thrown when an account name is blank or outside the 1..50 character limit.
final class InvalidAccountNameException extends BusinessRuleException {
  const InvalidAccountNameException()
    : super('Account name must be between 1 and 50 characters.');
}

/// Thrown when an account balance amount is negative.
final class InvalidAccountBalanceAmountException extends BusinessRuleException {
  const InvalidAccountBalanceAmountException()
    : super('Account balance cannot be negative.');
}

/// Thrown when a recorded balance currency does not match its account currency.
final class AccountCurrencyMismatchException extends BusinessRuleException {
  const AccountCurrencyMismatchException()
    : super('Account balance currency must match the account currency.');
}

/// Thrown when a referenced account does not exist locally or has been deleted.
final class AccountNotFoundException extends BusinessRuleException {
  const AccountNotFoundException() : super('Account not found.');
}
