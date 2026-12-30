import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/currency_tag.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:flutter/material.dart';

const _missingValueText = '—';

/// Plain display summary rendered by [AvailableBalanceCard] on Home without
/// coupling `features/home` to `features/accounts`.
@immutable
class HomeAvailableSummary {
  const HomeAvailableSummary({
    required this.usdText,
    required this.bcvBsText,
    required this.usdtBsText,
    required this.accountsWithoutBalanceCount,
    required this.activeAccountsCount,
    required this.isEmpty,
  });

  final String usdText;
  final String bcvBsText;
  final String usdtBsText;
  final int accountsWithoutBalanceCount;
  final int activeAccountsCount;
  final bool isEmpty;
}

/// Home card displaying the total available balance in USD and Bs equivalents
/// at the current BCV and USDT rates, or an empty state when no accounts exist.
class AvailableBalanceCard extends StatelessWidget {
  const AvailableBalanceCard({super.key, required this.summary, this.onTap});

  final HomeAvailableSummary summary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Material(
      color: colors.surfaceCard,
      borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Disponible',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (summary.isEmpty)
                _EmptyAccountsContent(onTap: onTap)
              else
                _BalanceTotalsContent(summary: summary),
            ],
          ),
        ),
      ),
    );
  }
}

class _BalanceTotalsContent extends StatelessWidget {
  const _BalanceTotalsContent({required this.summary});

  final HomeAvailableSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final usdDisplay = summary.usdText == _missingValueText
        ? _missingValueText
        : keepTogether('\$ ${summary.usdText}');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(usdDisplay, style: theme.textTheme.displayLarge),
        ),
        const SizedBox(height: 12),
        _BalanceBsRow(
          tag: const CurrencyTag.bcv(),
          valueText: summary.bcvBsText,
        ),
        const SizedBox(height: 6),
        _BalanceBsRow(
          tag: const CurrencyTag.usdt(),
          valueText: summary.usdtBsText,
        ),
        if (summary.accountsWithoutBalanceCount > 0) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.info_outline,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _withoutBalanceLabel(summary.accountsWithoutBalanceCount),
                  style: theme.textTheme.labelMedium,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  String _withoutBalanceLabel(int count) {
    final noun = count == 1 ? 'account' : 'accounts';
    return '$count $noun sin registro';
  }
}

class _BalanceBsRow extends StatelessWidget {
  const _BalanceBsRow({required this.tag, required this.valueText});

  final CurrencyTag tag;
  final String valueText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final formatted = valueText == _missingValueText
        ? _missingValueText
        : keepTogether('Bs $valueText');

    return Row(
      children: [
        tag,
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            formatted,
            style: AhorraTheme.money(
              theme.textTheme.bodyMedium,
            )?.copyWith(fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}

class _EmptyAccountsContent extends StatelessWidget {
  const _EmptyAccountsContent({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "You don't have any accounts yet.",
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: onTap,
            icon: const Icon(Icons.account_balance_wallet_outlined),
            label: const Text('Go to accounts'),
          ),
        ),
      ],
    );
  }
}
