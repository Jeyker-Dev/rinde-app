import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Current exchange-rate snapshot needed by the Goals screen without coupling
/// `features/goals` to `features/rates`.
class GoalsRatesSnapshot {
  const GoalsRatesSnapshot({
    this.bcvValue,
    this.usdtValue,
    required this.ageText,
    required this.isStale,
    this.isOfflineFallback = false,
  });

  final Decimal? bcvValue;
  final Decimal? usdtValue;
  final String ageText;
  final bool isStale;
  final bool isOfflineFallback;
}

/// Watches non-deleted, non-archived goals from Drift via [GoalsRepository].
final activeGoalsProvider = StreamProvider.autoDispose
    .family<List<Goal>, GoalsRepository>(
      (ref, repository) => repository.watchActiveGoals(),
    );

/// Watches all non-deleted goal contributions from Drift via [GoalsRepository].
final activeGoalContributionsProvider = StreamProvider.autoDispose
    .family<List<GoalContribution>, GoalsRepository>(
      (ref, repository) => repository.watchActiveContributions(),
    );
