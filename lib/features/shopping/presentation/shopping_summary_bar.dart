import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

const _largeTextScaleThreshold = 1.5;

/// Fixed summary bar rendered in `surfaceHigh` with no shadow at the bottom of
/// the shopping list detail screen.
class ShoppingSummaryBar extends StatelessWidget {
  const ShoppingSummaryBar({
    super.key,
    required this.totals,
    required this.rates,
    required this.isBuyMode,
    required this.boughtCount,
    required this.totalCount,
    required this.onGoToStore,
    this.onFinishShopping,
    this.goToStoreButtonKey,
    this.finishShoppingButtonKey,
  });

  final ShoppingListTotals totals;
  final ShoppingRatesSnapshot rates;
  final bool isBuyMode;
  final int boughtCount;
  final int totalCount;
  final VoidCallback onGoToStore;
  final VoidCallback? onFinishShopping;
  final Key? goToStoreButtonKey;
  final Key? finishShoppingButtonKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final stackAction =
        MediaQuery.textScalerOf(context).scale(1.0) >= _largeTextScaleThreshold;

    final showUpdated = isBuyMode || boughtCount > 0;
    final Decimal? activeUsd = showUpdated
        ? totals.updated.totalUsd
        : totals.estimated.totalUsd;
    final Decimal? activeVes = rates.hasUsableRates
        ? (showUpdated ? totals.updated.totalVes : totals.estimated.totalVes)
        : null;
    final Decimal? activeUsdt = rates.hasUsableRates
        ? (showUpdated
              ? totals.updated.usdtToSell
              : totals.estimated.usdtToSell)
        : null;

    final usdText = activeUsd == null
        ? '—'
        : keepTogether('\$ ${formatVeDecimal(activeUsd)}');
    final primaryLine = activeVes != null
        ? '$usdText · ${keepTogether('Bs ${formatVeDecimal(activeVes)}')}'
        : usdText;

    final secondaryParts = <String>[
      if (isBuyMode || boughtCount > 0) '$boughtCount/$totalCount bought',
      if (activeUsdt != null)
        keepTogether('${formatVeDecimal(activeUsdt)} USDT'),
    ];

    final summaryColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            primaryLine,
            maxLines: 1,
            style: AhorraTheme.money(
              theme.textTheme.titleMedium,
            )?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        if (secondaryParts.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            secondaryParts.join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium,
          ),
        ],
        if (isBuyMode && boughtCount == 0) ...[
          const SizedBox(height: 2),
          Text(
            'Buy at least one item to close the list',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium,
          ),
        ],
      ],
    );

    final actionButton = isBuyMode
        ? FilledButton(
            key: finishShoppingButtonKey,
            onPressed: boughtCount > 0 ? onFinishShopping : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
              ),
            ),
            child: const Text('Finish shopping', maxLines: 1),
          )
        : FilledButton(
            key: goToStoreButtonKey,
            onPressed: onGoToStore,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
              ),
            ),
            child: const Text('Go to store', maxLines: 1),
          );

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        border: Border(top: BorderSide(color: colors.outlineDivider)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: stackAction
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    summaryColumn,
                    const SizedBox(height: 8),
                    actionButton,
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: summaryColumn),
                    const SizedBox(width: 12),
                    actionButton,
                  ],
                ),
        ),
      ),
    );
  }
}
