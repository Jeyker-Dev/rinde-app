import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goal_rules.dart';
import 'package:decimal/decimal.dart';

const goalSyncEntity = 'goal';
const goalContributionSyncEntity = 'goal_contribution';

/// Formats a calendar [date] as `YYYY-MM-DD`.
String formatGoalDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Parses a `YYYY-MM-DD` calendar date into UTC midnight.
DateTime parseGoalDate(String raw) {
  final parts = raw.split('-');
  if (parts.length != 3) {
    throw FormatException('Invalid calendar date: $raw');
  }
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) {
    throw FormatException('Invalid calendar date: $raw');
  }
  return DateTime.utc(year, month, day);
}

/// Maps a Drift [GoalRow] to a domain [Goal].
Goal goalFromRow(GoalRow row) {
  return Goal(
    id: row.id,
    name: row.name,
    kind: GoalKind.fromWire(row.kind),
    targetUsd: row.targetUsd,
    targetDate: row.targetDate == null ? null : parseGoalDate(row.targetDate!),
    note: row.note,
    archivedAt: row.archivedAt?.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
    createdAt: row.createdAt.toUtc(),
    updatedAt: row.updatedAt.toUtc(),
  );
}

/// Maps a Drift [GoalContributionRow] to a domain [GoalContribution].
GoalContribution goalContributionFromRow(GoalContributionRow row) {
  return GoalContribution(
    id: row.id,
    goalId: row.goalId,
    kind: GoalContributionKind.fromWire(row.kind),
    amount: row.amount,
    currency: GoalCurrency.fromWire(row.currency),
    contributedOn: parseGoalDate(row.contributedOn),
    note: row.note,
    bcvRateValue: row.bcvRateValue,
    bcvRateDate: row.bcvRateDate == null
        ? null
        : parseGoalDate(row.bcvRateDate!),
    usdtRateValue: row.usdtRateValue,
    usdtRateDate: row.usdtRateDate == null
        ? null
        : parseGoalDate(row.usdtRateDate!),
    deletedAt: row.deletedAt?.toUtc(),
    createdAt: row.createdAt.toUtc(),
    updatedAt: row.updatedAt.toUtc(),
  );
}

/// Builds the JSON payload expected by `PUT /goals/{id}`.
Map<String, dynamic> goalUpsertPayload({
  required String name,
  required GoalKind kind,
  required Decimal targetUsd,
  required String? targetDateIso,
  required String? note,
}) {
  return {
    'name': name,
    'kind': kind.wireValue,
    'target_usd': targetUsd.toStringAsFixed(goalAmountScale),
    'target_date': targetDateIso,
    'note': note,
  };
}

/// Builds the JSON payload expected by
/// `PUT /goals/{goal_id}/contributions/{contribution_id}`.
Map<String, dynamic> goalContributionUpsertPayload({
  required GoalContributionKind kind,
  required Decimal amount,
  required GoalCurrency currency,
  required String contributedOnIso,
  required String? note,
}) {
  return {
    'kind': kind.wireValue,
    'amount': amount.toStringAsFixed(goalAmountScale),
    'currency': currency.wireValue,
    'contributed_on': contributedOnIso,
    'note': note,
  };
}
