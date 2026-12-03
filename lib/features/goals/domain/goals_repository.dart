import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:decimal/decimal.dart';

/// Offline-first repository port for goals and goal contributions.
abstract interface class GoalsRepository {
  /// Watches non-deleted, non-archived goals sorted by name then id.
  Stream<List<Goal>> watchActiveGoals();

  /// Watches all non-deleted goal contributions across goals.
  Stream<List<GoalContribution>> watchActiveContributions();

  /// Watches non-deleted contributions for [goalId], ordered newest first.
  Stream<List<GoalContribution>> watchContributions(String goalId);

  /// Creates a new goal in local storage and queues its upload.
  Future<Goal> createGoal({
    required String name,
    required GoalKind kind,
    required Decimal targetUsd,
    DateTime? targetDate,
    String? note,
  });

  /// Records a deposit contribution locally with the rates in force for
  /// [contributedOn] and queues its upload.
  Future<GoalContribution> addContribution({
    required String goalId,
    required Decimal amount,
    required GoalCurrency currency,
    required DateTime contributedOn,
    String? note,
  });
}
