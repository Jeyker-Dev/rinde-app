import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/currency_tag.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/features/goals/domain/goal_progress.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

const _basisPointsScale = 100;
const _maxBasisPoints = 10000;

/// Card rendering a goal's progress in USD, percentage, remaining USD,
/// optional BCV/USDT Bs equivalents, and an Add contribution action.
class GoalProgressCard extends StatelessWidget {
  const GoalProgressCard({
    super.key,
    required this.item,
    this.onAddContribution,
  });

  final GoalWithProgress item;
  final VoidCallback? onAddContribution;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final goal = item.goal;
    final progress = item.progress;
    final filledBasisPoints =
        (progress.percent * Decimal.fromInt(_basisPointsScale))
            .round()
            .toBigInt()
            .toInt()
            .clamp(0, _maxBasisPoints);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(goal.name, style: theme.textTheme.titleMedium),
                if (progress.reached) const _ReachedBadge(),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '\$ ${formatVeDecimal(progress.savedUsd)} of \$ ${formatVeDecimal(goal.targetUsd)}',
            style: AhorraTheme.money(
              theme.textTheme.bodyLarge,
            )?.copyWith(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 10),
          _GoalProgressBar(
            filledBasisPoints: filledBasisPoints,
            reached: progress.reached,
            percentLabel: formatVePercent(progress.percent),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  keepTogether(formatVePercent(progress.percent)),
                  style: AhorraTheme.money(
                    theme.textTheme.bodyMedium,
                  )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                if (!progress.reached)
                  Text(
                    '\$ ${formatVeDecimal(progress.remainingUsd)} remaining',
                    style: AhorraTheme.money(
                      theme.textTheme.bodyMedium,
                    )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
          if (progress.savedVesBcv != null ||
              progress.savedVesUsdt != null) ...[
            const SizedBox(height: 12),
            if (progress.savedVesBcv != null)
              _GoalBsRow(
                tag: const CurrencyTag.bcv(),
                amountBs: progress.savedVesBcv!,
              ),
            if (progress.savedVesBcv != null && progress.savedVesUsdt != null)
              const SizedBox(height: 6),
            if (progress.savedVesUsdt != null)
              _GoalBsRow(
                tag: const CurrencyTag.usdt(),
                amountBs: progress.savedVesUsdt!,
              ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: onAddContribution,
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              child: const Text('Add contribution'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReachedBadge extends StatelessWidget {
  const _ReachedBadge();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.positive.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_outline, size: 16, color: colors.positive),
          const SizedBox(width: 4),
          Text(
            'Reached',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.positive,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalProgressBar extends StatelessWidget {
  const _GoalProgressBar({
    required this.filledBasisPoints,
    required this.reached,
    required this.percentLabel,
  });

  final int filledBasisPoints;
  final bool reached;
  final String percentLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final fillColor = reached ? colors.positive : theme.colorScheme.primary;
    final remainingBasisPoints = _maxBasisPoints - filledBasisPoints;

    return Semantics(
      label: 'Goal progress $percentLabel',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
        child: SizedBox(
          height: 8,
          child: Row(
            children: [
              if (filledBasisPoints > 0)
                Expanded(
                  flex: filledBasisPoints,
                  child: ColoredBox(
                    color: fillColor,
                    child: const SizedBox.expand(),
                  ),
                ),
              if (remainingBasisPoints > 0)
                Expanded(
                  flex: remainingBasisPoints,
                  child: ColoredBox(
                    color: colors.outlineDivider,
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoalBsRow extends StatelessWidget {
  const _GoalBsRow({required this.tag, required this.amountBs});

  final CurrencyTag tag;
  final Decimal amountBs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        tag,
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            keepTogether('Bs ${formatVeDecimal(amountBs)}'),
            style: AhorraTheme.money(
              theme.textTheme.bodyMedium,
            )?.copyWith(fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}
