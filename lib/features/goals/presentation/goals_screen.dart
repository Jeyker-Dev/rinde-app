import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/money_triple.dart';
import 'package:ahorra_app/core/ui/rate_chip.dart';
import 'package:ahorra_app/core/ui/skeleton_box.dart';
import 'package:ahorra_app/core/ui/stale_rate_banner.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goal_progress.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:ahorra_app/features/goals/presentation/goal_progress_card.dart';
import 'package:ahorra_app/features/goals/presentation/goals_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _largeTextScaleThreshold = 1.5;

/// Offline-first goals screen grouping savings and investment goals with
/// progress cards and USD/Bs totals read exclusively from Drift.
class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({
    super.key,
    required this.repository,
    required this.rates,
    required this.onOpenRates,
    this.onCreateGoal,
    this.onAddContribution,
    this.onRefresh,
  });

  static const skeletonKey = Key('goals_loading_skeleton');

  final GoalsRepository repository;
  final GoalsRatesSnapshot rates;
  final VoidCallback onOpenRates;
  final VoidCallback? onCreateGoal;
  final ValueChanged<Goal>? onAddContribution;
  final Future<void> Function()? onRefresh;

  static Future<void> _noopRefresh() async {}

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalsAsync = ref.watch(activeGoalsProvider(repository));
    final contributionsAsync = ref.watch(
      activeGoalContributionsProvider(repository),
    );

    final isInitialLoading =
        (goalsAsync.isLoading && !goalsAsync.hasValue) ||
        (contributionsAsync.isLoading && !contributionsAsync.hasValue);

    final goals = goalsAsync.value ?? const <Goal>[];
    final contributions =
        contributionsAsync.value ?? const <GoalContribution>[];
    final hasError = goalsAsync.hasError || contributionsAsync.hasError;
    final isEmpty = !isInitialLoading && !hasError && goals.isEmpty;
    final stackHeaderActions =
        MediaQuery.textScalerOf(context).scale(1.0) >= _largeTextScaleThreshold;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Goals'),
        actions: [
          if (!isInitialLoading && !hasError && !isEmpty && !stackHeaderActions)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: _NewGoalButton(onPressed: onCreateGoal),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: onRefresh ?? _noopRefresh,
        child: _buildBody(
          context: context,
          goals: goals,
          contributions: contributions,
          isInitialLoading: isInitialLoading,
          hasError: hasError,
          isEmpty: isEmpty,
          stackHeaderActions: stackHeaderActions,
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required List<Goal> goals,
    required List<GoalContribution> contributions,
    required bool isInitialLoading,
    required bool hasError,
    required bool isEmpty,
    required bool stackHeaderActions,
  }) {
    if (isInitialLoading) {
      return const _GoalsSkeleton(key: GoalsScreen.skeletonKey);
    }

    if (hasError) {
      return const _GoalsErrorState();
    }

    final hasMissingRate = rates.bcvValue == null || rates.usdtValue == null;
    final showStaleBanner =
        rates.isOfflineFallback || rates.isStale || hasMissingRate;
    final effectiveBcvRate = rates.isStale ? null : rates.bcvValue;
    final effectiveUsdtRate = rates.isStale ? null : rates.usdtValue;

    final rateHeader = _GoalsRateHeader(
      rates: rates,
      hasMissingRate: hasMissingRate,
      showStaleBanner: showStaleBanner,
      onOpenRates: onOpenRates,
    );

    if (isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          rateHeader,
          const SizedBox(height: 24),
          _EmptyGoalsState(onCreateGoal: onCreateGoal),
        ],
      );
    }

    final sortedGoals = [...goals]..sort(_compareGoalsByNameThenId);
    final contributionsByGoal = _groupContributionsByGoal(contributions);
    final items = [
      for (final goal in sortedGoals)
        GoalWithProgress(
          goal: goal,
          progress: computeGoalProgress(
            goal,
            contributionsByGoal[goal.id] ?? const <GoalContribution>[],
            bcvRate: effectiveBcvRate,
            usdtRate: effectiveUsdtRate,
          ),
        ),
    ];
    final summary = summarizeGoalsProgress(
      items,
      bcvRate: effectiveBcvRate,
      usdtRate: effectiveUsdtRate,
    );
    final savingsItems = items
        .where((item) => item.goal.kind == GoalKind.savings)
        .toList();
    final investmentItems = items
        .where((item) => item.goal.kind == GoalKind.investment)
        .toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (stackHeaderActions) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: _NewGoalButton(onPressed: onCreateGoal),
          ),
          const SizedBox(height: 12),
        ],
        rateHeader,
        const SizedBox(height: 12),
        _GoalsTotalsCard(
          summary: summary,
          bcvRate: effectiveBcvRate,
          usdtRate: effectiveUsdtRate,
        ),
        if (savingsItems.isNotEmpty) ...[
          const SizedBox(height: 20),
          _GoalKindSection(
            title: 'Savings',
            items: savingsItems,
            onAddContribution: onAddContribution,
          ),
        ],
        if (investmentItems.isNotEmpty) ...[
          const SizedBox(height: 20),
          _GoalKindSection(
            title: 'Investment',
            items: investmentItems,
            onAddContribution: onAddContribution,
          ),
        ],
      ],
    );
  }
}

int _compareGoalsByNameThenId(Goal a, Goal b) {
  final nameCompare = a.name.compareTo(b.name);
  if (nameCompare != 0) return nameCompare;
  return a.id.compareTo(b.id);
}

Map<String, List<GoalContribution>> _groupContributionsByGoal(
  List<GoalContribution> contributions,
) {
  final grouped = <String, List<GoalContribution>>{};
  for (final contribution in contributions) {
    grouped
        .putIfAbsent(contribution.goalId, () => <GoalContribution>[])
        .add(contribution);
  }
  return grouped;
}

class _GoalsRateHeader extends StatelessWidget {
  const _GoalsRateHeader({
    required this.rates,
    required this.hasMissingRate,
    required this.showStaleBanner,
    required this.onOpenRates,
  });

  final GoalsRatesSnapshot rates;
  final bool hasMissingRate;
  final bool showStaleBanner;
  final VoidCallback onOpenRates;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: RateChip(
            bcvText: rates.bcvValue == null
                ? '—'
                : formatVeDecimal(rates.bcvValue!),
            usdtText: rates.usdtValue == null
                ? '—'
                : formatVeDecimal(rates.usdtValue!),
            ageText: rates.ageText,
            isStale: rates.isStale || hasMissingRate,
            onTap: onOpenRates,
          ),
        ),
        if (showStaleBanner) ...[
          const SizedBox(height: 12),
          if (rates.isOfflineFallback)
            const StaleRateBanner.offline()
          else
            StaleRateBanner.outdated(ageText: rates.ageText),
        ],
      ],
    );
  }
}

class _NewGoalButton extends StatelessWidget {
  const _NewGoalButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        ),
      ),
      icon: const Icon(Icons.add),
      label: const Text('New goal'),
    );
  }
}

class _GoalsTotalsCard extends StatelessWidget {
  const _GoalsTotalsCard({
    required this.summary,
    required this.bcvRate,
    required this.usdtRate,
  });

  final GoalsSummary summary;
  final Decimal? bcvRate;
  final Decimal? usdtRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return MoneyTriple(
      label: 'Saved in goals',
      usdAmount: summary.totalSavedUsd,
      bcvBs: summary.totalSavedVesBcv,
      bcvRate: bcvRate,
      usdtBs: summary.totalSavedVesUsdt,
      usdtRate: usdtRate,
      footer: Text(
        'of \$ ${formatVeDecimal(summary.totalTargetUsd)} total · ${formatVePercent(summary.totalPercent)}',
        style: theme.textTheme.labelMedium,
      ),
    );
  }
}

class _GoalKindSection extends StatelessWidget {
  const _GoalKindSection({
    required this.title,
    required this.items,
    required this.onAddContribution,
  });

  final String title;
  final List<GoalWithProgress> items;
  final ValueChanged<Goal>? onAddContribution;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          GoalProgressCard(
            item: items[i],
            onAddContribution: onAddContribution == null
                ? null
                : () => onAddContribution!(items[i].goal),
          ),
        ],
      ],
    );
  }
}

class _EmptyGoalsState extends StatelessWidget {
  const _EmptyGoalsState({required this.onCreateGoal});

  final VoidCallback? onCreateGoal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: colors.surfaceHigh,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.flag_outlined,
              size: 36,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            "You don't have any goals yet",
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Create a savings or investment goal and track your progress in USD and Bs.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 200, minHeight: 48),
            child: FilledButton.icon(
              onPressed: onCreateGoal,
              icon: const Icon(Icons.add),
              label: const Text('Create goal'),
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalsErrorState extends StatelessWidget {
  const _GoalsErrorState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load goals.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GoalsSkeleton extends StatelessWidget {
  const _GoalsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: const [
        SkeletonBox(
          width: 240,
          height: 48,
          borderRadius: AhorraTheme.pillRadius,
        ),
        SizedBox(height: 12),
        SkeletonBox(height: 180),
        SizedBox(height: 20),
        SkeletonBox(width: 110, height: 24),
        SizedBox(height: 10),
        SkeletonBox(height: 184),
        SizedBox(height: 12),
        SkeletonBox(height: 184),
      ],
    );
  }
}
