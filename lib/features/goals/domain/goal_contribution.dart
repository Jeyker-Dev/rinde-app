import 'package:decimal/decimal.dart';

/// Supported contribution kinds in Phase 3 (deposit only).
enum GoalContributionKind {
  deposit('deposit');

  const GoalContributionKind(this.wireValue);

  final String wireValue;

  /// Parses an API wire string into [GoalContributionKind], rejecting unknown values.
  static GoalContributionKind fromWire(String raw) {
    for (final kind in values) {
      if (kind.wireValue == raw) return kind;
    }
    throw FormatException('Unknown goal contribution kind: $raw');
  }
}

/// Currencies supported for goal contributions, matching `ahorra-api` wire values.
enum GoalCurrency {
  usd('usd'),
  ves('ves');

  const GoalCurrency(this.wireValue);

  final String wireValue;

  /// Parses an API wire string into [GoalCurrency], rejecting unknown values.
  static GoalCurrency fromWire(String raw) {
    for (final currency in values) {
      if (currency.wireValue == raw) return currency;
    }
    throw FormatException('Unknown goal currency: $raw');
  }
}

/// Pure-Dart domain entity representing a goal contribution and its saved rates.
class GoalContribution {
  const GoalContribution({
    required this.id,
    required this.goalId,
    required this.kind,
    required this.amount,
    required this.currency,
    required this.contributedOn,
    this.note,
    this.bcvRateValue,
    this.bcvRateDate,
    this.usdtRateValue,
    this.usdtRateDate,
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String goalId;
  final GoalContributionKind kind;
  final Decimal amount;
  final GoalCurrency currency;
  final DateTime contributedOn;
  final String? note;
  final Decimal? bcvRateValue;
  final DateTime? bcvRateDate;
  final Decimal? usdtRateValue;
  final DateTime? usdtRateDate;
  final DateTime? deletedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is GoalContribution &&
            id == other.id &&
            goalId == other.goalId &&
            kind == other.kind &&
            amount == other.amount &&
            currency == other.currency &&
            contributedOn == other.contributedOn &&
            note == other.note &&
            bcvRateValue == other.bcvRateValue &&
            bcvRateDate == other.bcvRateDate &&
            usdtRateValue == other.usdtRateValue &&
            usdtRateDate == other.usdtRateDate &&
            deletedAt == other.deletedAt &&
            createdAt == other.createdAt &&
            updatedAt == other.updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    goalId,
    kind,
    amount,
    currency,
    contributedOn,
    note,
    bcvRateValue,
    bcvRateDate,
    usdtRateValue,
    usdtRateDate,
    deletedAt,
    createdAt,
    updatedAt,
  );
}
