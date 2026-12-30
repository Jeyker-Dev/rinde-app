import 'package:ahorra_app/core/money/decimal_rounding.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_errors.dart';
import 'package:decimal/decimal.dart';

const accountNameMinLength = 1;
const accountNameMaxLength = 50;
const accountAmountScale = 2;

/// Trims [rawName] and validates its length is within 1..50 characters.
String normalizeAccountName(String rawName) {
  final trimmed = rawName.trim();
  if (trimmed.length < accountNameMinLength ||
      trimmed.length > accountNameMaxLength) {
    throw const InvalidAccountNameException();
  }
  return trimmed;
}

/// Validates that [amount] is not negative and rounds half-even to 2 decimals.
Decimal normalizeAccountBalanceAmount(Decimal amount) {
  if (amount < Decimal.zero) {
    throw const InvalidAccountBalanceAmountException();
  }
  return roundHalfEven(amount, scale: accountAmountScale);
}

/// Validates that [currency] matches [account.currency].
void validateAccountBalanceCurrency({
  required Account account,
  required AccountCurrency currency,
}) {
  if (currency != account.currency) {
    throw const AccountCurrencyMismatchException();
  }
}
