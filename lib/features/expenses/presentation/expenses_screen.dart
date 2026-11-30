import 'dart:math' as math;

import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/currency_tag.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/core/ui/rate_chip.dart';
import 'package:ahorra_app/core/ui/skeleton_box.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_calculations.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/expenses/presentation/category_colors.dart';
import 'package:ahorra_app/features/expenses/presentation/expenses_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

const _largeTextScaleThreshold = 1.5;

/// Monthly expenses overview with totals in USD/Bs, category breakdown,
/// filter chips, and day-grouped history read exclusively from Drift.
class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({
    super.key,
    required this.repository,
    required this.rates,
    required this.onOpenRates,
    required this.onAddExpense,
    this.onRefresh,
  });

  static const skeletonKey = Key('expenses_loading_skeleton');

  final ExpensesRepository repository;
  final ExpensesRatesSnapshot rates;
  final VoidCallback onOpenRates;
  final VoidCallback onAddExpense;
  final Future<void> Function()? onRefresh;

  static Future<void> _noopRefresh() async {}

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(selectedExpenseMonthProvider);
    final selectedCategoryId = ref.watch(selectedExpenseCategoryProvider);
    final categoriesAsync = ref.watch(expenseCategoriesProvider(repository));
    final expensesAsync = ref.watch(
      monthExpensesProvider((
        repository: repository,
        year: selectedMonth.year,
        month: selectedMonth.month,
        categoryId: selectedCategoryId,
      )),
    );

    final isInitialLoading =
        (categoriesAsync.isLoading && !categoriesAsync.hasValue) ||
        (expensesAsync.isLoading && !expensesAsync.hasValue);

    final categories = categoriesAsync.value ?? const <ExpenseCategory>[];
    final expenses = expensesAsync.value ?? const <Expense>[];
    final isEmptyMonth =
        !isInitialLoading &&
        !categoriesAsync.hasError &&
        !expensesAsync.hasError &&
        selectedCategoryId == null &&
        expenses.isEmpty;

    final monthLabel = DateFormat('MMMM yyyy', 'en_US').format(selectedMonth);

    return Scaffold(
      appBar: AppBar(title: const Text('Expenses')),
      floatingActionButton: isInitialLoading || isEmptyMonth
          ? null
          : FloatingActionButton.extended(
              onPressed: onAddExpense,
              elevation: 0,
              focusElevation: 0,
              hoverElevation: 0,
              highlightElevation: 0,
              disabledElevation: 0,
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              icon: const Icon(Icons.add),
              label: const Text('Add expense'),
            ),
      body: RefreshIndicator(
        onRefresh: onRefresh ?? _noopRefresh,
        child: _buildBody(
          context: context,
          ref: ref,
          monthLabel: monthLabel,
          selectedCategoryId: selectedCategoryId,
          categoriesAsync: categoriesAsync,
          expensesAsync: expensesAsync,
          categories: categories,
          expenses: expenses,
          isInitialLoading: isInitialLoading,
          isEmptyMonth: isEmptyMonth,
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required WidgetRef ref,
    required String monthLabel,
    required String? selectedCategoryId,
    required AsyncValue<List<ExpenseCategory>> categoriesAsync,
    required AsyncValue<List<Expense>> expensesAsync,
    required List<ExpenseCategory> categories,
    required List<Expense> expenses,
    required bool isInitialLoading,
    required bool isEmptyMonth,
  }) {
    if (isInitialLoading) {
      return const _ExpensesSkeleton(key: ExpensesScreen.skeletonKey);
    }

    if (categoriesAsync.hasError || expensesAsync.hasError) {
      return const _ExpensesErrorState();
    }

    final monthNotifier = ref.read(selectedExpenseMonthProvider.notifier);
    final categoryNotifier = ref.read(selectedExpenseCategoryProvider.notifier);

    final bcvRate = rates.bcvValue;
    final usdtRate = rates.usdtValue;
    final rateChip = Align(
      alignment: Alignment.centerLeft,
      child: RateChip(
        bcvText: bcvRate == null ? '—' : formatVeDecimal(bcvRate),
        usdtText: usdtRate == null ? '—' : formatVeDecimal(usdtRate),
        ageText: rates.ageText,
        isStale: rates.isStale,
        onTap: onOpenRates,
      ),
    );

    final monthSelector = _MonthSelector(
      monthLabel: monthLabel,
      onPrevious: monthNotifier.previousMonth,
      onNext: monthNotifier.nextMonth,
    );

    if (isEmptyMonth) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          rateChip,
          const SizedBox(height: 12),
          monthSelector,
          const SizedBox(height: 24),
          _EmptyMonthState(monthLabel: monthLabel, onAddExpense: onAddExpense),
        ],
      );
    }

    final summary = summarizeMonthExpenses(
      expenses: expenses,
      categories: categories,
      todayBcvRate: bcvRate,
      todayUsdtRate: usdtRate,
    );
    final dayGroups = groupExpensesByDay(expenses);
    final categoryNamesById = {
      for (final category in categories) category.id: category.name,
    };

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      children: [
        rateChip,
        const SizedBox(height: 12),
        monthSelector,
        const SizedBox(height: 12),
        _MonthTotalCard(
          monthLabel: monthLabel,
          summary: summary,
          todayBcvRate: bcvRate,
          todayUsdtRate: usdtRate,
        ),
        if (summary.byCategory.isNotEmpty) ...[
          const SizedBox(height: 12),
          _ByCategoryCard(items: summary.byCategory),
        ],
        const SizedBox(height: 16),
        _CategoryFilterRow(
          categories: categories,
          selectedCategoryId: selectedCategoryId,
          onSelect: categoryNotifier.select,
        ),
        const SizedBox(height: 16),
        if (dayGroups.isEmpty)
          _FilteredEmptyCard(monthLabel: monthLabel)
        else
          for (var i = 0; i < dayGroups.length; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            _DayExpenseGroupSection(
              group: dayGroups[i],
              categoryNamesById: categoryNamesById,
            ),
          ],
      ],
    );
  }
}

class _MonthSelector extends StatelessWidget {
  const _MonthSelector({
    required this.monthLabel,
    required this.onPrevious,
    required this.onNext,
  });

  final String monthLabel;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          onPressed: onPrevious,
          tooltip: 'Previous month',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            monthLabel,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
        ),
        IconButton(
          onPressed: onNext,
          tooltip: 'Next month',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

class _MonthTotalCard extends StatelessWidget {
  const _MonthTotalCard({
    required this.monthLabel,
    required this.summary,
    required this.todayBcvRate,
    required this.todayUsdtRate,
  });

  final String monthLabel;
  final MonthExpensesSummary summary;
  final Decimal? todayBcvRate;
  final Decimal? todayUsdtRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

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
            'Spent in $monthLabel',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              '\$ ${formatVeDecimal(summary.totalUsd)}',
              maxLines: 1,
              style: AhorraTheme.money(theme.textTheme.displayLarge),
            ),
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 12),
          _TotalRateRow(
            tag: const CurrencyTag.bcv(),
            totalBs: summary.totalBcvBs,
            rate: todayBcvRate,
          ),
          const SizedBox(height: 8),
          _TotalRateRow(
            tag: const CurrencyTag.usdt(),
            totalBs: summary.totalUsdtBs,
            rate: todayUsdtRate,
          ),
          const SizedBox(height: 10),
          Text("Converted at today's rate", style: theme.textTheme.labelMedium),
          if (summary.pendingRateCount > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.info_outline, size: 16, color: colors.warning),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    summary.pendingRateCount == 1
                        ? '1 expense without a rate excluded'
                        : '${summary.pendingRateCount} expenses without a rate excluded',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.warning,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TotalRateRow extends StatelessWidget {
  const _TotalRateRow({
    required this.tag,
    required this.totalBs,
    required this.rate,
  });

  final CurrencyTag tag;
  final Decimal? totalBs;
  final Decimal? rate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bsText = totalBs == null ? '—' : 'Bs ${formatVeDecimal(totalBs!)}';
    final rateText = rate == null ? '—' : '@ ${formatVeDecimal(rate!)}';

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
                  keepTogether(bsText),
                  style: AhorraTheme.money(
                    theme.textTheme.bodyMedium,
                  )?.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          Text(
            keepTogether(rateText),
            style: AhorraTheme.money(
              theme.textTheme.bodyMedium,
            )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _ByCategoryCard extends StatelessWidget {
  const _ByCategoryCard({required this.items});

  final List<CategoryExpenseBreakdown> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('By category', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          _CategoryStackedBar(items: items),
          const SizedBox(height: 12),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(),
            _CategoryBreakdownRow(item: items[i]),
          ],
        ],
      ),
    );
  }
}

class _CategoryStackedBar extends StatelessWidget {
  const _CategoryStackedBar({required this.items});

  final List<CategoryExpenseBreakdown> items;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final centsMultiplier = Decimal.fromInt(100);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
      child: SizedBox(
        height: 8,
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                flex: math.max(
                  1,
                  (items[i].totalUsd * centsMultiplier).toBigInt().toInt(),
                ),
                child: ColoredBox(
                  color: categoryColorFor(
                    items[i].categoryId,
                    brightness: brightness,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryBreakdownRow extends StatelessWidget {
  const _CategoryBreakdownRow({required this.item});

  final CategoryExpenseBreakdown item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categoryColor = categoryColorFor(
      item.categoryId,
      brightness: theme.brightness,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          _CategoryIconBadge(
            categoryId: item.categoryId,
            color: categoryColor,
            size: 36,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 2,
                children: [
                  Text(item.categoryName, style: theme.textTheme.bodyMedium),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: keepTogether(
                            '\$ ${formatVeDecimal(item.totalUsd)}',
                          ),
                          style: AhorraTheme.money(
                            theme.textTheme.bodyMedium,
                          )?.copyWith(fontWeight: FontWeight.w500),
                        ),
                        TextSpan(
                          text:
                              ' · ${keepTogether(formatVePercent(item.sharePercent))}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryFilterRow extends StatelessWidget {
  const _CategoryFilterRow({
    required this.categories,
    required this.selectedCategoryId,
    required this.onSelect,
  });

  final List<ExpenseCategory> categories;
  final String? selectedCategoryId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _CategoryFilterPill(
            label: 'All',
            selected: selectedCategoryId == null,
            onSelected: () => onSelect(null),
          ),
          for (final category in categories) ...[
            const SizedBox(width: 8),
            _CategoryFilterPill(
              label: category.name,
              selected: selectedCategoryId == category.id,
              onSelected: () => onSelect(category.id),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryFilterPill extends StatelessWidget {
  const _CategoryFilterPill({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onSelected(),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      shape: const StadiumBorder(),
      selectedColor: theme.colorScheme.primary,
      backgroundColor: colors.surfaceCard,
      side: selected
          ? BorderSide.none
          : BorderSide(color: colors.outlineDivider),
      labelStyle: theme.textTheme.labelLarge?.copyWith(
        color: selected
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurface,
      ),
    );
  }
}

class _DayExpenseGroupSection extends StatelessWidget {
  const _DayExpenseGroupSection({
    required this.group,
    required this.categoryNamesById,
  });

  final ExpenseDayGroup group;
  final Map<String, String> categoryNamesById;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final dayLabel = DateFormat('E d MMM', 'en_US').format(group.date);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            dayLabel,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: colors.surfaceCard,
            borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
          ),
          child: Column(
            children: [
              for (var i = 0; i < group.expenses.length; i++) ...[
                if (i > 0) const Divider(),
                _ExpenseRow(
                  expense: group.expenses[i],
                  categoryName:
                      categoryNamesById[group.expenses[i].categoryId] ??
                      'Other',
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.expense, required this.categoryName});

  final Expense expense;
  final String categoryName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final categoryColor = categoryColorFor(
      expense.categoryId,
      brightness: theme.brightness,
    );
    final description = expense.note ?? categoryName;
    final stackAmount =
        MediaQuery.textScalerOf(context).scale(1.0) >= _largeTextScaleThreshold;

    final originalAmountText = expense.currency == ExpenseCurrency.ves
        ? 'Bs ${formatVeDecimal(expense.amount)}'
        : '\$ ${formatVeDecimal(expense.amount)}';

    final usdValue = expenseUsdValue(expense);
    final String secondLineText;
    final Color secondLineColor;
    if (expense.currency == ExpenseCurrency.usd) {
      secondLineText = 'Paid in USD';
      secondLineColor = theme.colorScheme.onSurfaceVariant;
    } else if (usdValue != null && expense.bcvRateValue != null) {
      secondLineText =
          '\$ ${formatVeDecimal(usdValue)} · BCV @ ${formatVeDecimal(expense.bcvRateValue!)}';
      secondLineColor = theme.colorScheme.onSurfaceVariant;
    } else {
      secondLineText = 'Rate pending';
      secondLineColor = colors.warning;
    }

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(description, style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: categoryColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
          ),
          child: Text(
            categoryName,
            style: theme.textTheme.labelMedium?.copyWith(
              color: categoryColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );

    final amountBlock = Column(
      crossAxisAlignment: stackAmount
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: stackAmount
              ? AlignmentDirectional.centerStart
              : AlignmentDirectional.centerEnd,
          child: Text(
            originalAmountText,
            maxLines: 1,
            style: AhorraTheme.money(
              theme.textTheme.bodyLarge,
            )?.copyWith(fontWeight: FontWeight.w500),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          secondLineText,
          textAlign: stackAmount ? TextAlign.start : TextAlign.end,
          style: theme.textTheme.labelMedium?.copyWith(
            color: secondLineColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CategoryIconBadge(
            categoryId: expense.categoryId,
            color: categoryColor,
            size: 40,
          ),
          const SizedBox(width: 12),
          if (stackAmount)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [details, const SizedBox(height: 10), amountBlock],
              ),
            )
          else ...[
            Expanded(child: details),
            const SizedBox(width: 12),
            amountBlock,
          ],
        ],
      ),
    );
  }
}

class _CategoryIconBadge extends StatelessWidget {
  const _CategoryIconBadge({
    required this.categoryId,
    required this.color,
    required this.size,
  });

  final String categoryId;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        shape: BoxShape.circle,
      ),
      child: Icon(categoryIconFor(categoryId), size: size * 0.5, color: color),
    );
  }
}

class _EmptyMonthState extends StatelessWidget {
  const _EmptyMonthState({
    required this.monthLabel,
    required this.onAddExpense,
  });

  final String monthLabel;
  final VoidCallback onAddExpense;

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
          Icon(
            Icons.receipt_long_outlined,
            size: 40,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            'No expenses in $monthLabel',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: 200,
            child: FilledButton.icon(
              onPressed: onAddExpense,
              icon: const Icon(Icons.add),
              label: const Text('Add expense'),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilteredEmptyCard extends StatelessWidget {
  const _FilteredEmptyCard({required this.monthLabel});

  final String monthLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      ),
      child: Text(
        'No expenses in this category for $monthLabel',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _ExpensesErrorState extends StatelessWidget {
  const _ExpensesErrorState();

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
                  'Could not load expenses.',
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

class _ExpensesSkeleton extends StatelessWidget {
  const _ExpensesSkeleton({super.key});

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
        SkeletonBox(height: 48),
        SizedBox(height: 12),
        SkeletonBox(height: 180),
        SizedBox(height: 12),
        SkeletonBox(height: 196),
        SizedBox(height: 16),
        SkeletonBox(height: 48, borderRadius: AhorraTheme.pillRadius),
        SizedBox(height: 16),
        SkeletonBox(height: 92),
        SizedBox(height: 12),
        SkeletonBox(height: 92),
      ],
    );
  }
}
