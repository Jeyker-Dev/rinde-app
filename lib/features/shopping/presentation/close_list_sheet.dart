import 'package:ahorra_app/core/money/decimal_rounding.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/core/ui/money_triple.dart';
import 'package:ahorra_app/core/ui/skeleton_box.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_expense_gateway.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_sheet_chrome.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Opens the modal bottom sheet to close [list] and record its expense.
Future<ShoppingList?> showCloseListSheet({
  required BuildContext context,
  required ShoppingList list,
  required List<ShoppingListItem> items,
  required ShoppingRepository repository,
  required ShoppingExpenseGateway expenseGateway,
  required ShoppingRatesSnapshot rates,
  required DateTime todayCaracas,
}) {
  return showShoppingModalSheet<ShoppingList>(
    context: context,
    builder: (sheetContext) => CloseListSheet(
      listId: list.id,
      listName: list.name,
      items: items,
      repository: repository,
      expenseGateway: expenseGateway,
      rates: rates,
      todayCaracas: todayCaracas,
      onClosed: (closed) => Navigator.of(sheetContext).pop(closed),
      onCancel: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

/// Modal bottom sheet summarizing bought items and capturing category and date
/// before closing a shopping list as an expense.
class CloseListSheet extends ConsumerStatefulWidget {
  const CloseListSheet({
    super.key,
    required this.listId,
    required this.listName,
    required this.items,
    required this.repository,
    required this.expenseGateway,
    required this.rates,
    required this.todayCaracas,
    this.onClosed,
    this.onCancel,
  });

  static const dateFieldKey = Key('close_list_date_field');

  static Key categoryOptionKey(String categoryId) =>
      Key('close_list_category_$categoryId');

  final String listId;
  final String listName;
  final List<ShoppingListItem> items;
  final ShoppingRepository repository;
  final ShoppingExpenseGateway expenseGateway;
  final ShoppingRatesSnapshot rates;
  final DateTime todayCaracas;
  final ValueChanged<ShoppingList>? onClosed;
  final VoidCallback? onCancel;

  @override
  ConsumerState<CloseListSheet> createState() => _CloseListSheetState();
}

class _CloseListSheetState extends ConsumerState<CloseListSheet> {
  late final CloseListInitArgs _args = (
    listId: widget.listId,
    todayCaracas: DateTime.utc(
      widget.todayCaracas.year,
      widget.todayCaracas.month,
      widget.todayCaracas.day,
    ),
  );

  Future<void> _pickDate(DateTime currentDate) async {
    final normalizedToday = _args.todayCaracas;
    final firstYear = normalizedToday.year < 2020 ? normalizedToday.year : 2020;
    final initial = currentDate.isAfter(normalizedToday)
        ? normalizedToday
        : currentDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(firstYear),
      lastDate: DateTime(
        normalizedToday.year,
        normalizedToday.month,
        normalizedToday.day,
      ),
    );
    if (picked == null || !mounted) return;
    ref
        .read(closeListControllerProvider(_args).notifier)
        .setDate(picked, maxDate: normalizedToday);
  }

  Future<void> _save() async {
    final closed = await ref
        .read(closeListControllerProvider(_args).notifier)
        .submit(widget.repository);
    if (closed == null || !mounted) return;
    if (widget.onClosed != null) {
      widget.onClosed!(closed);
      return;
    }
    Navigator.of(context).maybePop(closed);
  }

  void _cancel() {
    if (widget.onCancel != null) {
      widget.onCancel!();
      return;
    }
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(closeListControllerProvider(_args));
    final controller = ref.read(closeListControllerProvider(_args).notifier);
    final categoriesAsync = ref.watch(
      shoppingExpenseCategoriesProvider(widget.expenseGateway),
    );
    final theme = Theme.of(context);
    final boughtItems = widget.items
        .where((item) => item.status == ShoppingItemStatus.bought)
        .toList();
    final boughtCount = boughtItems.length;
    final hasRates = widget.rates.hasUsableRates;
    final canSave =
        !state.isSaving &&
        state.categoryId != null &&
        boughtCount > 0 &&
        hasRates;

    return ShoppingSheetLayout(
      primaryLabel: 'Save expense',
      canSubmit: canSave,
      isSaving: state.isSaving,
      submitError: state.submitError,
      onPrimary: _save,
      onCancel: _cancel,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Close shopping list', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            widget.listName,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            boughtCount == 1 ? '1 bought item' : '$boughtCount bought items',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          if (boughtCount == 0)
            const _WarningNotice(
              message: 'Buy at least one item to close the list',
            )
          else ...[
            if (!hasRates) ...[
              const _WarningNotice(
                message:
                    'Current BCV and USDT rates are required to close this list.',
              ),
              const SizedBox(height: 12),
            ],
            _CloseTotalsSummary(boughtItems: boughtItems, rates: widget.rates),
          ],
          const SizedBox(height: 16),
          Text('Date', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _DateSelectorField(
            date: state.spentOn,
            todayCaracas: _args.todayCaracas,
            enabled: !state.isSaving,
            onTap: () => _pickDate(state.spentOn),
          ),
          const SizedBox(height: 16),
          Text('Category', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _CategoryPickerSection(
            categoriesAsync: categoriesAsync,
            selectedCategoryId: state.categoryId,
            enabled: !state.isSaving,
            onSelect: controller.selectCategory,
          ),
        ],
      ),
    );
  }
}

class _CloseTotalsSummary extends StatelessWidget {
  const _CloseTotalsSummary({required this.boughtItems, required this.rates});

  final List<ShoppingListItem> boughtItems;
  final ShoppingRatesSnapshot rates;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final hasRates = rates.hasUsableRates;

    final (usdAmount, bcvBs) = _closeExpensePreviewAmounts(
      boughtItems,
      hasRates ? rates.bcvValue : null,
    );

    final ShoppingCloseExpense? closeExpense = hasRates
        ? computeShoppingCloseExpense(
            items: boughtItems,
            productsById: const {},
            bcvRate: rates.bcvValue,
          )
        : _trySingleCurrencyExpense(boughtItems);

    if (usdAmount == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Expense total',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              closeExpense != null
                  ? formatShoppingMoney(
                      closeExpense.amount,
                      closeExpense.currency,
                    )
                  : '—',
              style: AhorraTheme.money(theme.textTheme.displayLarge),
            ),
            if (closeExpense != null) ...[
              const SizedBox(height: 8),
              Text(
                'Currency used: ${closeExpense.currency == ShoppingCurrency.usd ? 'USD' : 'Bs'}',
                style: theme.textTheme.labelMedium,
              ),
            ],
          ],
        ),
      );
    }

    return MoneyTriple(
      label: 'Expense total',
      usdAmount: usdAmount,
      bcvBs: hasRates ? bcvBs : null,
      bcvRate: hasRates ? rates.bcvValue : null,
      footer: closeExpense == null
          ? null
          : Text(
              'Currency used: ${closeExpense.currency == ShoppingCurrency.usd ? 'USD' : 'Bs'} · '
              '${formatShoppingMoney(closeExpense.amount, closeExpense.currency)}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
    );
  }

  ShoppingCloseExpense? _trySingleCurrencyExpense(
    List<ShoppingListItem> items,
  ) {
    final currencies = items
        .map((item) => item.boughtCurrency)
        .whereType<ShoppingCurrency>()
        .toSet();
    if (currencies.length != 1) return null;
    return computeShoppingCloseExpense(
      items: items,
      productsById: const {},
      bcvRate: null,
    );
  }

  (Decimal?, Decimal?) _closeExpensePreviewAmounts(
    List<ShoppingListItem> items,
    Decimal? bcvRate,
  ) {
    var rawUsd = Decimal.zero;
    var rawVes = Decimal.zero;
    var hasVes = false;
    for (final item in items) {
      final price = item.boughtPrice;
      final currency = item.boughtCurrency;
      if (price == null || currency == null) continue;
      final line = price * item.quantity;
      switch (currency) {
        case ShoppingCurrency.usd:
          rawUsd += line;
        case ShoppingCurrency.ves:
          rawVes += line;
          hasVes = true;
      }
    }
    final validBcv = bcvRate != null && bcvRate > Decimal.zero ? bcvRate : null;
    if (validBcv == null) {
      final usdOnly = hasVes
          ? null
          : roundHalfEven(rawUsd, scale: shoppingPriceScale);
      return (usdOnly, null);
    }
    final totalVesRaw = (rawUsd * validBcv) + rawVes;
    return (
      divideHalfEven(totalVesRaw, validBcv, scale: shoppingPriceScale),
      roundHalfEven(totalVesRaw, scale: shoppingPriceScale),
    );
  }
}

class _WarningNotice extends StatelessWidget {
  const _WarningNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.warning.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        border: Border.all(color: colors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: colors.warning,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.warning,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DateSelectorField extends StatelessWidget {
  const _DateSelectorField({
    required this.date,
    required this.todayCaracas,
    required this.enabled,
    required this.onTap,
  });

  final DateTime date;
  final DateTime todayCaracas;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final formatted = DateFormat('E d MMM yyyy', 'en_US').format(date);
    final label = date == todayCaracas ? 'Today, $formatted' : formatted;

    return Material(
      key: CloseListSheet.dateFieldKey,
      color: colors.surfaceCard,
      borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
            border: Border.all(color: colors.outlineControl),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  keepTogether(label),
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryPickerSection extends StatelessWidget {
  const _CategoryPickerSection({
    required this.categoriesAsync,
    required this.selectedCategoryId,
    required this.enabled,
    required this.onSelect,
  });

  final AsyncValue<List<ShoppingExpenseCategory>> categoriesAsync;
  final String? selectedCategoryId;
  final bool enabled;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    if (categoriesAsync.isLoading && !categoriesAsync.hasValue) {
      return const SkeletonBox(height: 48);
    }

    if (categoriesAsync.hasError) {
      return Text(
        'Could not load categories.',
        style: theme.textTheme.bodyMedium?.copyWith(color: colors.negative),
      );
    }

    final categories =
        categoriesAsync.value ?? const <ShoppingExpenseCategory>[];
    if (categories.isEmpty) {
      return Text(
        'No active categories available.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final category in categories)
          _CategoryChoiceTile(
            key: CloseListSheet.categoryOptionKey(category.id),
            name: category.name,
            selected: selectedCategoryId == category.id,
            onTap: enabled ? () => onSelect(category.id) : null,
          ),
      ],
    );
  }
}

class _CategoryChoiceTile extends StatelessWidget {
  const _CategoryChoiceTile({
    super.key,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? theme.colorScheme.primary.withValues(alpha: 0.12)
            : colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary
                    : colors.outlineDivider,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: selected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.check, size: 16, color: theme.colorScheme.primary),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
