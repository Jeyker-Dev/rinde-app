import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/currency_tag.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/core/ui/money_triple.dart';
import 'package:ahorra_app/core/ui/ticket_card.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

/// Receipt-style ticket displaying the list total in USD and Bs, the USDT
/// amount to sell, and the BCV / USDT rates used.
class SellUsdtCard extends StatelessWidget {
  const SellUsdtCard({
    super.key,
    required this.totals,
    required this.rates,
    required this.isBuyMode,
    required this.boughtCount,
    this.todayCaracas,
    this.onOpenRates,
  });

  final ShoppingListTotals totals;
  final ShoppingRatesSnapshot rates;
  final bool isBuyMode;
  final int boughtCount;
  final DateTime? todayCaracas;
  final VoidCallback? onOpenRates;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showUpdated = isBuyMode || boughtCount > 0;
    final label = showUpdated ? 'Updated total' : 'Estimated total';

    final Decimal? activeUsd;
    final Decimal? activeVes;
    final Decimal? activeUsdt;
    if (showUpdated) {
      activeUsd = totals.updated.totalUsd;
      activeVes = totals.updated.totalVes;
      activeUsdt = totals.updated.usdtToSell;
    } else {
      activeUsd = totals.estimated.totalUsd;
      activeVes = totals.estimated.totalVes;
      activeUsdt = totals.estimated.usdtToSell;
    }

    final footer = _SellUsdtFooter(
      totals: totals,
      rates: rates,
      usdtToSell: rates.hasUsableRates ? activeUsdt : null,
      boughtCount: boughtCount,
      todayCaracas: todayCaracas ?? caracasShoppingDate(DateTime.now()),
      onOpenRates: onOpenRates,
    );

    if (activeUsd == null) {
      return TicketCard(
        padding: const EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + TicketEdgeClipper.toothDepth,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text('—', style: AhorraTheme.money(theme.textTheme.displayLarge)),
            const SizedBox(height: 10),
            footer,
          ],
        ),
      );
    }

    return TicketCard(
      padding: const EdgeInsets.only(bottom: TicketEdgeClipper.toothDepth),
      child: MoneyTriple(
        label: label,
        usdAmount: activeUsd,
        bcvBs: rates.hasUsableRates ? activeVes : null,
        bcvRate: rates.hasUsableRates ? totals.bcvRate : null,
        footer: footer,
      ),
    );
  }
}

class _SellUsdtFooter extends StatelessWidget {
  const _SellUsdtFooter({
    required this.totals,
    required this.rates,
    required this.usdtToSell,
    required this.boughtCount,
    required this.todayCaracas,
    required this.onOpenRates,
  });

  final ShoppingListTotals totals;
  final ShoppingRatesSnapshot rates;
  final Decimal? usdtToSell;
  final int boughtCount;
  final DateTime todayCaracas;
  final VoidCallback? onOpenRates;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final rateDateNote = rates.olderRateDateNote(todayCaracas);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (usdtToSell != null) ...[
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CurrencyTag.usdt(),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        keepTogether(
                          'Sell ${formatVeDecimal(usdtToSell!)} USDT',
                        ),
                        style: AhorraTheme.money(
                          theme.textTheme.titleLarge,
                        )?.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
                if (onOpenRates != null)
                  TextButton(
                    onPressed: onOpenRates,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('View rates ›'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Divider(),
          const SizedBox(height: 8),
        ],
        if (boughtCount > 0 && totals.bought.totalUsd != null) ...[
          Text(
            totals.estimated.totalUsd == null
                ? 'Bought: \$ ${formatVeDecimal(totals.bought.totalUsd!)}'
                : 'Bought: \$ ${formatVeDecimal(totals.bought.totalUsd!)} · '
                      'Pending est.: \$ ${formatVeDecimal(totals.estimated.totalUsd!)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (totals.estimated.unpricedItems > 0) ...[
          Text(
            '${formatItemCount(totals.estimated.unpricedItems)} without price',
            style: theme.textTheme.labelMedium?.copyWith(color: colors.warning),
          ),
          const SizedBox(height: 4),
        ],
        if (rates.hasUsableRates &&
            totals.bcvRate != null &&
            totals.usdtRate != null)
          Text(
            'Rates used: BCV ${formatVeDecimal(totals.bcvRate!)} · '
            'USDT/Bs ${formatVeDecimal(totals.usdtRate!)}'
            '${rateDateNote != null ? ' · $rateDateNote' : ''} · '
            'paid in Bs at BCV rate',
            style: theme.textTheme.labelMedium,
          )
        else
          Text(
            'Current BCV and USDT rates are needed for Bs and USDT totals.',
            style: theme.textTheme.labelMedium,
          ),
      ],
    );
  }
}
