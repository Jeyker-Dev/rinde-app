import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/currency_tag.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

/// Summary card displaying a primary USD amount in DM Mono alongside its
/// BCV and USDT/Bs equivalents when available.
class MoneyTriple extends StatelessWidget {
  const MoneyTriple({
    super.key,
    required this.label,
    required this.usdAmount,
    this.bcvBs,
    this.bcvRate,
    this.usdtBs,
    this.usdtRate,
    this.footer,
  });

  final String label;
  final Decimal usdAmount;
  final Decimal? bcvBs;
  final Decimal? bcvRate;
  final Decimal? usdtBs;
  final Decimal? usdtRate;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final hasRateRows = bcvBs != null || usdtBs != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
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
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              '\$ ${formatVeDecimal(usdAmount)}',
              maxLines: 1,
              style: AhorraTheme.money(theme.textTheme.displayLarge),
            ),
          ),
          if (hasRateRows) ...[
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 12),
            if (bcvBs != null)
              _MoneyTripleRateRow(
                tag: const CurrencyTag.bcv(),
                totalBs: bcvBs!,
                rate: bcvRate,
              ),
            if (bcvBs != null && usdtBs != null) const SizedBox(height: 8),
            if (usdtBs != null)
              _MoneyTripleRateRow(
                tag: const CurrencyTag.usdt(),
                totalBs: usdtBs!,
                rate: usdtRate,
              ),
          ],
          if (footer != null) ...[const SizedBox(height: 10), footer!],
        ],
      ),
    );
  }
}

class _MoneyTripleRateRow extends StatelessWidget {
  const _MoneyTripleRateRow({
    required this.tag,
    required this.totalBs,
    required this.rate,
  });

  final CurrencyTag tag;
  final Decimal totalBs;
  final Decimal? rate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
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
              tag,
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  keepTogether('Bs ${formatVeDecimal(totalBs)}'),
                  style: AhorraTheme.money(
                    theme.textTheme.bodyMedium,
                  )?.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          if (rate != null)
            Text(
              keepTogether('@ ${formatVeDecimal(rate!)}'),
              style: AhorraTheme.money(
                theme.textTheme.bodyMedium,
              )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}
