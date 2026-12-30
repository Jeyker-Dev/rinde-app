import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/rate_chip.dart';
import 'package:ahorra_app/core/ui/stale_rate_banner.dart';
import 'package:ahorra_app/features/home/presentation/available_balance_card.dart';
import 'package:flutter/material.dart';

/// Snapshot of exchange-rate display values rendered by [HomeScreen].
class HomeRatesSummary {
  const HomeRatesSummary({
    required this.bcvText,
    required this.usdtText,
    required this.ageText,
    required this.isStale,
    required this.isOfflineFallback,
  });

  final String bcvText;
  final String usdtText;
  final String ageText;
  final bool isStale;
  final bool isOfflineFallback;
}

/// Home tab showing the latest exchange rates and optional available balance.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.rates,
    this.availableBalance,
    required this.onOpenRates,
    this.onOpenAccounts,
    required this.onOpenSettings,
    required this.onRefreshRates,
  });

  final HomeRatesSummary rates;
  final HomeAvailableSummary? availableBalance;
  final VoidCallback onOpenRates;
  final VoidCallback? onOpenAccounts;
  final VoidCallback onOpenSettings;
  final Future<void> Function() onRefreshRates;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Home'),
        actions: [
          IconButton(
            onPressed: onOpenSettings,
            tooltip: 'Settings',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: onRefreshRates,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: RateChip(
                bcvText: rates.bcvText,
                usdtText: rates.usdtText,
                ageText: rates.ageText,
                isStale: rates.isStale,
                onTap: onOpenRates,
              ),
            ),
            if (rates.isOfflineFallback) ...[
              const SizedBox(height: 12),
              const StaleRateBanner.offline(),
            ] else if (rates.isStale) ...[
              const SizedBox(height: 12),
              StaleRateBanner.outdated(ageText: rates.ageText),
            ],
            if (availableBalance != null) ...[
              const SizedBox(height: 16),
              AvailableBalanceCard(
                summary: availableBalance!,
                onTap: onOpenAccounts,
              ),
            ],
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.ahorraColors.surfaceCard,
                borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
              ),
              child: Text(
                'Summary modules arrive in Phase 2. Tap the rate chip above to inspect BCV and USDT/Bs history.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
