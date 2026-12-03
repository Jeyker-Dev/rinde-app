import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_entity_handler.dart';
import 'package:ahorra_app/features/goals/data/goal_mapper.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

const _goalsChangesKey = 'goals';
const _goalsPathPrefix = '/goals';
const _contributionsChangesKey = 'goal_contributions';

/// Sync handler for `goals` rows returned by `ahorra-api`.
///
/// Requires `kind` (`savings` or `investment`); rows missing `kind` fail
/// explicitly rather than defaulting silently. Extra response fields such as
/// `progress` are ignored.
class GoalSyncHandler implements SyncEntityHandler {
  GoalSyncHandler(this._database);

  final AppDatabase _database;

  @override
  String get entity => goalSyncEntity;

  @override
  String get changesKey => _goalsChangesKey;

  @override
  String resourcePath(String id) => '$_goalsPathPrefix/$id';

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) {
    final kind = GoalKind.fromWire(_readRequiredString(row, 'kind'));

    return _database
        .into(_database.goals)
        .insertOnConflictUpdate(
          GoalsCompanion.insert(
            id: _readRequiredString(row, 'id'),
            name: _readRequiredString(row, 'name'),
            kind: kind.wireValue,
            targetUsd: _readRequiredDecimal(row, 'target_usd'),
            targetDate: Value(_readOptionalIsoDate(row, 'target_date')),
            note: Value(_readOptionalString(row, 'note')),
            archivedAt: Value(_readOptionalTimestamp(row, 'archived_at')),
            deletedAt: Value(_readOptionalTimestamp(row, 'deleted_at')),
            createdAt: _readRequiredTimestamp(row, 'created_at'),
            updatedAt: _readRequiredTimestamp(row, 'updated_at'),
          ),
        );
  }
}

/// Sync handler for `goal_contributions` rows returned by `ahorra-api`.
///
/// Server rate snapshots replace any local preview and are never recalculated.
class GoalContributionSyncHandler implements OutboxPathSyncEntityHandler {
  GoalContributionSyncHandler(this._database);

  final AppDatabase _database;

  @override
  String get entity => goalContributionSyncEntity;

  @override
  String get changesKey => _contributionsChangesKey;

  @override
  String resourcePath(String id) {
    throw UnsupportedError(
      'GoalContributionSyncHandler requires a goalId; use resolveResourcePath.',
    );
  }

  /// Builds the nested API path `/goals/<goalId>/contributions/<contributionId>`.
  static String resourcePathFor({
    required String goalId,
    required String contributionId,
  }) => '$_goalsPathPrefix/$goalId/contributions/$contributionId';

  @override
  Future<String> resolveResourcePath(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final existing = await (_database.select(
      _database.goalContributions,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    final payloadGoalId = payload['goal_id'];
    final goalId =
        existing?.goalId ?? (payloadGoalId is String ? payloadGoalId : null);
    if (goalId == null || goalId.isEmpty) {
      throw StateError('Missing goal_id for goal contribution $id.');
    }
    return resourcePathFor(goalId: goalId, contributionId: id);
  }

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) {
    final kind = GoalContributionKind.fromWire(
      _readRequiredString(row, 'kind'),
    );
    final currency = GoalCurrency.fromWire(
      _readRequiredString(row, 'currency'),
    );
    final contributedOn = formatGoalDate(
      parseGoalDate(_readRequiredString(row, 'contributed_on')),
    );

    return _database
        .into(_database.goalContributions)
        .insertOnConflictUpdate(
          GoalContributionsCompanion.insert(
            id: _readRequiredString(row, 'id'),
            goalId: _readRequiredString(row, 'goal_id'),
            kind: kind.wireValue,
            amount: _readRequiredDecimal(row, 'amount'),
            currency: currency.wireValue,
            contributedOn: contributedOn,
            note: Value(_readOptionalString(row, 'note')),
            bcvRateValue: Value(_readOptionalDecimal(row, 'bcv_rate_value')),
            bcvRateDate: Value(_readOptionalIsoDate(row, 'bcv_rate_date')),
            usdtRateValue: Value(_readOptionalDecimal(row, 'usdt_rate_value')),
            usdtRateDate: Value(_readOptionalIsoDate(row, 'usdt_rate_date')),
            deletedAt: Value(_readOptionalTimestamp(row, 'deleted_at')),
            createdAt: _readRequiredTimestamp(row, 'created_at'),
            updatedAt: _readRequiredTimestamp(row, 'updated_at'),
          ),
        );
  }
}

String _readRequiredString(Map<String, dynamic> row, String key) {
  if (!row.containsKey(key) || row[key] == null) {
    throw FormatException('Missing required field "$key".');
  }
  final raw = row[key];
  if (raw is! String) {
    throw FormatException('Expected string for "$key".');
  }
  return raw;
}

String? _readOptionalString(Map<String, dynamic> row, String key) {
  final raw = row[key];
  if (raw == null) return null;
  if (raw is! String) {
    throw FormatException('Expected string or null for "$key".');
  }
  return raw;
}

Decimal _readRequiredDecimal(Map<String, dynamic> row, String key) {
  return Decimal.parse(_readRequiredString(row, key));
}

Decimal? _readOptionalDecimal(Map<String, dynamic> row, String key) {
  final raw = _readOptionalString(row, key);
  return raw == null ? null : Decimal.parse(raw);
}

String? _readOptionalIsoDate(Map<String, dynamic> row, String key) {
  final raw = _readOptionalString(row, key);
  return raw == null ? null : formatGoalDate(parseGoalDate(raw));
}

DateTime _readRequiredTimestamp(Map<String, dynamic> row, String key) {
  return DateTime.parse(_readRequiredString(row, key)).toUtc();
}

DateTime? _readOptionalTimestamp(Map<String, dynamic> row, String key) {
  final raw = _readOptionalString(row, key);
  return raw == null ? null : DateTime.parse(raw).toUtc();
}
