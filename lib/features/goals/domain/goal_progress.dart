import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goal_errors.dart';
import 'package:ahorra_app/features/goals/domain/goal_rules.dart';
import 'package:decimal/decimal.dart';

const _usdSumDivisionScale = 20;
final Decimal _hundred = Decimal.fromInt(100);

/// Computed progress summary for a savings or investment goal.
class GoalProgress {
  const GoalProgress({
    required this.savedUsd,
    required this.remainingUsd,
    required this.percent,
    required this.reached,
    required this.savedVesBcv,
    required this.savedVesUsdt,
    required this.remainingVesBcv,
    required this.remainingVesUsdt,
  });

  final Decimal savedUsd;
  final Decimal remainingUsd;
  final Decimal percent;
  final bool reached;
  final Decimal? savedVesBcv;
  final Decimal? savedVesUsdt;
  final Decimal? remainingVesBcv;
  final Decimal? remainingVesUsdt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is GoalProgress &&
            savedUsd == other.savedUsd &&
            remainingUsd == other.remainingUsd &&
            percent == other.percent &&
            reached == other.reached &&
            savedVesBcv == other.savedVesBcv &&
            savedVesUsdt == other.savedVesUsdt &&
            remainingVesBcv == other.remainingVesBcv &&
            remainingVesUsdt == other.remainingVesUsdt;
  }

  @override
  int get hashCode => Object.hash(
    savedUsd,
    remainingUsd,
    percent,
    reached,
    savedVesBcv,
    savedVesUsdt,
    remainingVesBcv,
    remainingVesUsdt,
  );
}

/// Goal paired with its computed progress for list cards.
class GoalWithProgress {
  const GoalWithProgress({required this.goal, required this.progress});

  final Goal goal;
  final GoalProgress progress;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is GoalWithProgress &&
            goal == other.goal &&
            progress == other.progress;
  }

  @override
  int get hashCode => Object.hash(goal, progress);
}

/// Aggregated USD and Bs totals across active goals.
class GoalsSummary {
  const GoalsSummary({
    required this.totalSavedUsd,
    required this.totalTargetUsd,
    required this.totalPercent,
    required this.totalSavedVesBcv,
    required this.totalSavedVesUsdt,
  });

  final Decimal totalSavedUsd;
  final Decimal totalTargetUsd;
  final Decimal totalPercent;
  final Decimal? totalSavedVesBcv;
  final Decimal? totalSavedVesUsdt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is GoalsSummary &&
            totalSavedUsd == other.totalSavedUsd &&
            totalTargetUsd == other.totalTargetUsd &&
            totalPercent == other.totalPercent &&
            totalSavedVesBcv == other.totalSavedVesBcv &&
            totalSavedVesUsdt == other.totalSavedVesUsdt;
  }

  @override
  int get hashCode => Object.hash(
    totalSavedUsd,
    totalTargetUsd,
    totalPercent,
    totalSavedVesBcv,
    totalSavedVesUsdt,
  );
}

/// Computes aggregate [GoalsSummary] across [goals] with optional today's rates.
GoalsSummary summarizeGoalsProgress(
  List<GoalWithProgress> goals, {
  Decimal? bcvRate,
  Decimal? usdtRate,
}) {
  var totalSavedUsd = Decimal.zero;
  var totalTargetUsd = Decimal.zero;
  for (final item in goals) {
    totalSavedUsd += item.progress.savedUsd;
    totalTargetUsd += item.goal.targetUsd;
  }

  final roundedSaved = roundHalfEven(totalSavedUsd, scale: goalAmountScale);
  final roundedTarget = roundHalfEven(totalTargetUsd, scale: goalAmountScale);
  final totalPercent = roundedTarget > Decimal.zero
      ? divideHalfEven(
          roundedSaved * _hundred,
          roundedTarget,
          scale: goalAmountScale,
        )
      : Decimal.zero;

  return GoalsSummary(
    totalSavedUsd: roundedSaved,
    totalTargetUsd: roundedTarget,
    totalPercent: totalPercent,
    totalSavedVesBcv: _convertUsdToBs(roundedSaved, bcvRate),
    totalSavedVesUsdt: _convertUsdToBs(roundedSaved, usdtRate),
  );
}

/// Computes [GoalProgress] for [goal] from its [contributions] using each
/// contribution's stored BCV rate and optional today's [bcvRate] / [usdtRate].
GoalProgress computeGoalProgress(
  Goal goal,
  List<GoalContribution> contributions, {
  Decimal? bcvRate,
  Decimal? usdtRate,
}) {
  if (goal.targetUsd <= Decimal.zero) {
    throw const InvalidGoalTargetException();
  }

  var rawSavedUsd = Decimal.zero.toRational();
  for (final contribution in contributions) {
    if (contribution.deletedAt != null || contribution.goalId != goal.id) {
      continue;
    }
    final savedRate = contribution.bcvRateValue;
    if (contribution.currency == GoalCurrency.ves &&
        (savedRate == null || savedRate <= Decimal.zero)) {
      continue;
    }
    final usdValue = contribution.currency == GoalCurrency.usd
        ? contribution.amount.toRational()
        : contribution.amount / savedRate!;
    switch (contribution.kind) {
      case GoalContributionKind.deposit:
        rawSavedUsd += usdValue;
    }
  }

  final savedUsd = roundHalfEven(
    rawSavedUsd.toDecimal(scaleOnInfinitePrecision: _usdSumDivisionScale),
    scale: goalAmountScale,
  );
  final remainingDelta = goal.targetUsd - savedUsd;
  final remainingUsd = remainingDelta > Decimal.zero
      ? remainingDelta
      : Decimal.zero;
  final percent = divideHalfEven(
    savedUsd * _hundred,
    goal.targetUsd,
    scale: goalAmountScale,
  );
  final reached = savedUsd >= goal.targetUsd;

  return GoalProgress(
    savedUsd: savedUsd,
    remainingUsd: remainingUsd,
    percent: percent,
    reached: reached,
    savedVesBcv: _convertUsdToBs(savedUsd, bcvRate),
    savedVesUsdt: _convertUsdToBs(savedUsd, usdtRate),
    remainingVesBcv: _convertUsdToBs(remainingUsd, bcvRate),
    remainingVesUsdt: _convertUsdToBs(remainingUsd, usdtRate),
  );
}

Decimal? _convertUsdToBs(Decimal usdAmount, Decimal? rate) {
  if (rate == null || rate <= Decimal.zero) return null;
  return roundHalfEven(usdAmount * rate, scale: goalAmountScale);
}
