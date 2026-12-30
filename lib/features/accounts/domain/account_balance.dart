import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:decimal/decimal.dart';

/// Pure-Dart domain entity representing a snapshot balance recorded for an account.
///
/// Stored exchange rates capture the rates in effect when the balance was
/// recorded and are never recalculated retroactively.
class AccountBalance {
  const AccountBalance({
    required this.id,
    required this.accountId,
    required this.amount,
    required this.currency,
    required this.recordedOn,
    this.bcvRateValue,
    this.bcvRateDate,
    this.usdtRateValue,
    this.usdtRateDate,
    required this.createdAt,
  });

  final String id;
  final String accountId;
  final Decimal amount;
  final AccountCurrency currency;
  final DateTime recordedOn;
  final Decimal? bcvRateValue;
  final DateTime? bcvRateDate;
  final Decimal? usdtRateValue;
  final DateTime? usdtRateDate;
  final DateTime createdAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AccountBalance &&
            id == other.id &&
            accountId == other.accountId &&
            amount == other.amount &&
            currency == other.currency &&
            recordedOn == other.recordedOn &&
            bcvRateValue == other.bcvRateValue &&
            bcvRateDate == other.bcvRateDate &&
            usdtRateValue == other.usdtRateValue &&
            usdtRateDate == other.usdtRateDate &&
            createdAt == other.createdAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    accountId,
    amount,
    currency,
    recordedOn,
    bcvRateValue,
    bcvRateDate,
    usdtRateValue,
    usdtRateDate,
    createdAt,
  );
}
