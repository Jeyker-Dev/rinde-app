import 'package:ahorra_app/core/money/decimal_rounding.dart';
import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/price_tag.dart';
import 'package:ahorra_app/core/ui/rate_chip.dart';
import 'package:ahorra_app/core/ui/skeleton_box.dart';
import 'package:ahorra_app/core/ui/stale_rate_banner.dart';
import 'package:ahorra_app/core/ui/ticket_card.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:ahorra_app/features/shopping/presentation/sell_usdt_card.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _largeTextScaleThreshold = 1.5;

/// Offline-first screen listing suggested products to buy based on historical
/// purchase cadence, with estimated USD, Bs, and USDT totals.
class ShoppingRecommendationsScreen extends ConsumerWidget {
  const ShoppingRecommendationsScreen({
    super.key,
    required this.repository,
    this.todayCaracas,
    this.rates,
    this.onAddPurchase,
    this.onOpenRates,
    this.onRefresh,
  });

  static const skeletonKey = Key('shopping_recommendations_skeleton');
  static const sellUsdtCardKey = Key('shopping_recommendations_sell_usdt_card');
  static const addPurchaseButtonKey = Key(
    'shopping_recommendations_add_purchase',
  );

  static Key itemKey(String productId) =>
      Key('shopping_recommendation_item_$productId');

  final ShoppingRepository repository;
  final DateTime? todayCaracas;
  final ShoppingRatesSnapshot? rates;
  final VoidCallback? onAddPurchase;
  final VoidCallback? onOpenRates;
  final Future<void> Function()? onRefresh;

  static Future<void> _noopRefresh() async {}
  static void _noopOpenRates() {}

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = todayCaracas ?? caracasShoppingDate(DateTime.now());
    final recommendationsAsync = ref.watch(
      shoppingRecommendationsProvider(
        ShoppingRecommendationsArgs(
          repository: repository,
          today: today,
          rates: rates,
        ),
      ),
    );
    final isInitialLoading =
        recommendationsAsync.isLoading && !recommendationsAsync.hasValue;
    final data = recommendationsAsync.value;
    final hasError = recommendationsAsync.hasError;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: 'Back',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text(
          'Suggested list',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: RefreshIndicator(
        onRefresh: onRefresh ?? _noopRefresh,
        child: _buildBody(
          context: context,
          data: data,
          todayCaracas: today,
          isInitialLoading: isInitialLoading,
          hasError: hasError,
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required ShoppingRecommendationsData? data,
    required DateTime todayCaracas,
    required bool isInitialLoading,
    required bool hasError,
  }) {
    if (isInitialLoading) {
      return const _RecommendationsSkeleton(
        key: ShoppingRecommendationsScreen.skeletonKey,
      );
    }

    if (hasError || data == null) {
      return const _RecommendationsMessageState(
        message: 'Could not load purchase suggestions.',
      );
    }

    if (data.items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        children: [
          _EmptyRecommendationsState(
            onAddPurchase:
                onAddPurchase ?? () => Navigator.of(context).maybePop(),
          ),
        ],
      );
    }

    final showStaleBanner = data.rates.showsRateWarning;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          '${_formatProductCount(data.items.length)} · based on your history',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: RateChip(
            bcvText: data.rates.bcvValue == null
                ? '—'
                : formatVeDecimal(data.rates.bcvValue!),
            usdtText: data.rates.usdtValue == null
                ? '—'
                : formatVeDecimal(data.rates.usdtValue!),
            ageText: data.rates.ageText,
            isStale: data.rates.isStale || data.rates.hasMissingRate,
            onTap: onOpenRates ?? _noopOpenRates,
          ),
        ),
        if (showStaleBanner) ...[
          const SizedBox(height: 12),
          if (data.rates.isOfflineFallback)
            const StaleRateBanner.offline()
          else
            StaleRateBanner.outdated(ageText: data.rates.ageText),
        ],
        const SizedBox(height: 12),
        TicketCard(
          padding: const EdgeInsets.fromLTRB(
            0,
            4,
            0,
            4 + TicketEdgeClipper.toothDepth,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < data.items.length; i++) ...[
                if (i > 0) const Divider(),
                _RecommendationItemRow(
                  key: ShoppingRecommendationsScreen.itemKey(
                    data.items[i].productId,
                  ),
                  recommendation: data.items[i],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        SellUsdtCard(
          key: ShoppingRecommendationsScreen.sellUsdtCardKey,
          totals: data.totals,
          rates: data.rates,
          isBuyMode: false,
          boughtCount: 0,
          todayCaracas: todayCaracas,
          onOpenRates: onOpenRates,
        ),
      ],
    );
  }
}

class _RecommendationItemRow extends StatelessWidget {
  const _RecommendationItemRow({super.key, required this.recommendation});

  final ShoppingRecommendation recommendation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final lastPrice = recommendation.lastPrice;
    final lastCurrency = recommendation.lastPriceCurrency;
    final stackTrailing =
        MediaQuery.textScalerOf(context).scale(1.0) >= _largeTextScaleThreshold;

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(recommendation.productName, style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              _formatCadence(recommendation.avgIntervalDays),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (lastPrice != null && lastCurrency != null)
              PriceTag(
                text: '${formatShoppingMoney(lastPrice, lastCurrency)} / unit',
              ),
          ],
        ),
      ],
    );

    final subtotal = (lastPrice != null && lastCurrency != null)
        ? formatShoppingMoney(
            roundHalfEven(
              lastPrice * recommendation.suggestedQuantity,
              scale: shoppingPriceScale,
            ),
            lastCurrency,
          )
        : null;

    final trailing = Column(
      crossAxisAlignment: stackTrailing
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        if (subtotal != null) ...[
          Text(
            subtotal,
            style: AhorraTheme.money(
              theme.textTheme.titleMedium,
            )?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
        ],
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colors.surfaceHigh,
            borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
            border: Border.all(color: colors.outlineDivider),
          ),
          child: Text(
            '× ${formatItemQuantity(recommendation.suggestedQuantity)} ${recommendation.unit.wireValue}',
            style: AhorraTheme.money(theme.textTheme.labelMedium)?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: stackTrailing
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [info, const SizedBox(height: 8), trailing],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: info),
                const SizedBox(width: 12),
                trailing,
              ],
            ),
    );
  }
}

class _EmptyRecommendationsState extends StatelessWidget {
  const _EmptyRecommendationsState({required this.onAddPurchase});

  final VoidCallback onAddPurchase;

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
              Icons.shopping_cart_outlined,
              size: 36,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No purchases recorded yet',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Record your grocery purchases and we will suggest what to buy based on your history.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 200, minHeight: 48),
            child: FilledButton(
              key: ShoppingRecommendationsScreen.addPurchaseButtonKey,
              onPressed: onAddPurchase,
              child: const Text('Add purchase'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecommendationsMessageState extends StatelessWidget {
  const _RecommendationsMessageState({required this.message});

  final String message;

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
                  message,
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

class _RecommendationsSkeleton extends StatelessWidget {
  const _RecommendationsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: const [
        SkeletonBox(width: 140, height: 20),
        SizedBox(height: 12),
        SkeletonBox(width: 220, height: 36),
        SizedBox(height: 12),
        SkeletonBox(height: 220),
        SizedBox(height: 16),
        SkeletonBox(height: 140),
      ],
    );
  }
}

String _formatProductCount(int count) =>
    count == 1 ? '1 product' : '$count products';

String _formatCadence(Decimal avgIntervalDays) {
  if (avgIntervalDays == Decimal.one) {
    return 'every 1 day';
  }
  if (avgIntervalDays == avgIntervalDays.truncate()) {
    return 'every ${formatVeDecimal(avgIntervalDays, decimals: 0)} days';
  }
  return 'every ${formatVeDecimal(avgIntervalDays, decimals: recommendationIntervalScale)} days';
}
