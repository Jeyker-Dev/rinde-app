import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/ids/uuid_v4.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/goals/data/goal_mapper.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goal_rules.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

const _bcvRateKind = 'bcv';
const _usdtRateKind = 'usdt';

/// Offline-first Drift implementation of [GoalsRepository].
///
/// Every write commits the local table change and its [SyncQueue] entry inside
/// a single Drift transaction so no local edit is persisted without its upload.
class DriftGoalsRepository implements GoalsRepository {
  DriftGoalsRepository({
    required AppDatabase database,
    required SyncQueue syncQueue,
    DateTime Function()? now,
  }) : _database = database,
       _syncQueue = syncQueue,
       _now = now ?? DateTime.now;

  final AppDatabase _database;
  final SyncQueue _syncQueue;
  final DateTime Function() _now;

  @override
  Stream<List<Goal>> watchActiveGoals() {
    final query = _database.select(_database.goals)
      ..where((table) => table.deletedAt.isNull() & table.archivedAt.isNull())
      ..orderBy([
        (table) => OrderingTerm.asc(table.name),
        (table) => OrderingTerm.asc(table.id),
      ]);

    return query.watch().map((rows) => rows.map(goalFromRow).toList());
  }

  @override
  Stream<List<GoalContribution>> watchActiveContributions() {
    final query = _database.select(_database.goalContributions)
      ..where((table) => table.deletedAt.isNull())
      ..orderBy([
        (table) => OrderingTerm.desc(table.contributedOn),
        (table) => OrderingTerm.desc(table.createdAt),
      ]);

    return query.watch().map(
      (rows) => rows.map(goalContributionFromRow).toList(),
    );
  }

  @override
  Stream<List<GoalContribution>> watchContributions(String goalId) {
    final query = _database.select(_database.goalContributions)
      ..where((table) => table.goalId.equals(goalId) & table.deletedAt.isNull())
      ..orderBy([
        (table) => OrderingTerm.desc(table.contributedOn),
        (table) => OrderingTerm.desc(table.createdAt),
      ]);

    return query.watch().map(
      (rows) => rows.map(goalContributionFromRow).toList(),
    );
  }

  @override
  Future<Goal> createGoal({
    required String name,
    required GoalKind kind,
    required Decimal targetUsd,
    DateTime? targetDate,
    String? note,
  }) async {
    final normalizedName = normalizeGoalName(name);
    final normalizedTarget = normalizeGoalTargetUsd(targetUsd);
    final normalizedNote = normalizeGoalNote(note);
    final normalizedTargetDate = targetDate == null
        ? null
        : normalizeGoalCalendarDate(targetDate);
    final targetDateIso = normalizedTargetDate == null
        ? null
        : formatGoalDate(normalizedTargetDate);

    return _database.transaction(() async {
      final id = newUuidV4();
      final timestamp = _now().toUtc();

      await _database
          .into(_database.goals)
          .insert(
            GoalsCompanion.insert(
              id: id,
              name: normalizedName,
              kind: kind.wireValue,
              targetUsd: normalizedTarget,
              targetDate: Value(targetDateIso),
              note: Value(normalizedNote),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );

      await _syncQueue.enqueueUpsert(
        entity: goalSyncEntity,
        id: id,
        payload: goalUpsertPayload(
          name: normalizedName,
          kind: kind,
          targetUsd: normalizedTarget,
          targetDateIso: targetDateIso,
          note: normalizedNote,
        ),
      );

      return Goal(
        id: id,
        name: normalizedName,
        kind: kind,
        targetUsd: normalizedTarget,
        targetDate: normalizedTargetDate,
        note: normalizedNote,
        createdAt: timestamp,
        updatedAt: timestamp,
      );
    });
  }

  @override
  Future<GoalContribution> addContribution({
    required String goalId,
    required Decimal amount,
    required GoalCurrency currency,
    required DateTime contributedOn,
    String? note,
  }) async {
    final normalizedAmount = normalizeContributionAmount(amount);
    final normalizedNote = normalizeContributionNote(note);
    final contributedOnDate = normalizeGoalCalendarDate(contributedOn);
    final contributedOnIso = formatGoalDate(contributedOnDate);

    return _database.transaction(() async {
      final id = newUuidV4();
      final timestamp = _now().toUtc();
      final bcvRate = await _findRateInForce(_bcvRateKind, contributedOnIso);
      final usdtRate = await _findRateInForce(_usdtRateKind, contributedOnIso);

      await _database
          .into(_database.goalContributions)
          .insert(
            GoalContributionsCompanion.insert(
              id: id,
              goalId: goalId,
              kind: GoalContributionKind.deposit.wireValue,
              amount: normalizedAmount,
              currency: currency.wireValue,
              contributedOn: contributedOnIso,
              note: Value(normalizedNote),
              bcvRateValue: Value(bcvRate?.value),
              bcvRateDate: Value(bcvRate?.valueDate),
              usdtRateValue: Value(usdtRate?.value),
              usdtRateDate: Value(usdtRate?.valueDate),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );

      await _syncQueue.enqueueUpsert(
        entity: goalContributionSyncEntity,
        id: id,
        payload: goalContributionUpsertPayload(
          kind: GoalContributionKind.deposit,
          amount: normalizedAmount,
          currency: currency,
          contributedOnIso: contributedOnIso,
          note: normalizedNote,
        ),
      );

      return GoalContribution(
        id: id,
        goalId: goalId,
        kind: GoalContributionKind.deposit,
        amount: normalizedAmount,
        currency: currency,
        contributedOn: contributedOnDate,
        note: normalizedNote,
        bcvRateValue: bcvRate?.value,
        bcvRateDate: bcvRate == null ? null : parseGoalDate(bcvRate.valueDate),
        usdtRateValue: usdtRate?.value,
        usdtRateDate: usdtRate == null
            ? null
            : parseGoalDate(usdtRate.valueDate),
        createdAt: timestamp,
        updatedAt: timestamp,
      );
    });
  }

  Future<ExchangeRateRow?> _findRateInForce(String kind, String dateIso) {
    return (_database.select(_database.exchangeRates)
          ..where(
            (table) =>
                table.kind.equals(kind) &
                table.valueDate.isSmallerOrEqualValue(dateIso),
          )
          ..orderBy([
            (table) => OrderingTerm.desc(table.valueDate),
            (table) => OrderingTerm.desc(table.fetchedAt),
          ])
          ..limit(1))
        .getSingleOrNull();
  }
}
