import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expense_rules.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/expenses/presentation/add_expense_controller.dart';
import 'package:ahorra_app/features/expenses/presentation/category_colors.dart';
import 'package:ahorra_app/features/expenses/presentation/expenses_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Full-screen form to record a new expense in Bs or USD with live BCV conversion.
class AddExpenseScreen extends ConsumerStatefulWidget {
  const AddExpenseScreen({
    super.key,
    required this.repository,
    required this.bcvRate,
    required this.todayCaracas,
    required this.onSaved,
  });

  static const amountFieldKey = Key('add_expense_amount_field');
  static const noteFieldKey = Key('add_expense_note_field');
  static const dateFieldKey = Key('add_expense_date_field');

  final ExpensesRepository repository;
  final Decimal? bcvRate;
  final DateTime todayCaracas;
  final VoidCallback onSaved;

  @override
  ConsumerState<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends ConsumerState<AddExpenseScreen> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  late final AddExpenseInitArgs _args = (
    initialBcvRate: widget.bcvRate,
    todayCaracas: normalizeCalendarDate(widget.todayCaracas),
  );

  @override
  void didUpdateWidget(covariant AddExpenseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bcvRate != widget.bcvRate) {
      Future.microtask(() {
        if (!mounted) return;
        ref
            .read(addExpenseControllerProvider(_args).notifier)
            .setBcvRate(widget.bcvRate);
      });
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(AddExpenseState state) async {
    final today = normalizeCalendarDate(widget.todayCaracas);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(
        state.spentOn.year,
        state.spentOn.month,
        state.spentOn.day,
      ),
      firstDate: DateTime(2020),
      lastDate: DateTime(today.year, today.month, today.day),
    );
    if (picked == null || !mounted) return;
    ref
        .read(addExpenseControllerProvider(_args).notifier)
        .setDate(picked, maxDate: today);
  }

  Future<void> _save() async {
    final controller = ref.read(addExpenseControllerProvider(_args).notifier);
    final saved = await controller.submit(widget.repository);
    if (saved && mounted) {
      widget.onSaved();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(addExpenseControllerProvider(_args));
    final controller = ref.read(addExpenseControllerProvider(_args).notifier);
    final categoriesAsync = ref.watch(
      expenseCategoriesProvider(widget.repository),
    );
    final categories = (categoriesAsync.value ?? const <ExpenseCategory>[])
        .where((category) => !category.isArchived)
        .toList();

    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: 'Back',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Add expense'),
      ),
      bottomNavigationBar: _BottomSaveBar(
        canSave: state.canSave,
        isSaving: state.isSaving,
        submitError: state.submitError,
        onSave: _save,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _CurrencySelector(
            selected: state.currency,
            enabled: !state.isSaving,
            onSelect: controller.setCurrency,
          ),
          const SizedBox(height: 16),
          _AmountCard(
            currency: state.currency,
            controller: _amountController,
            enabled: !state.isSaving,
            amountError: state.amountError,
            bcvRate: state.bcvRate,
            convertedPreview: state.convertedPreviewAmount,
            onChanged: controller.setAmountText,
          ),
          const SizedBox(height: 20),
          Text('Category', style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          _CategoryWrap(
            categories: categories,
            selectedCategoryId: state.categoryId,
            enabled: !state.isSaving,
            onSelect: controller.selectCategory,
          ),
          const SizedBox(height: 20),
          Text('Note', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            key: AddExpenseScreen.noteFieldKey,
            controller: _noteController,
            enabled: !state.isSaving,
            maxLines: 1,
            textInputAction: TextInputAction.done,
            onChanged: controller.setNoteText,
            decoration: InputDecoration(
              hintText: 'Note (optional)',
              errorText: state.noteError,
            ),
          ),
          const SizedBox(height: 20),
          Text('Date', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _DateSelectorField(
            date: state.spentOn,
            todayCaracas: normalizeCalendarDate(widget.todayCaracas),
            enabled: !state.isSaving,
            onTap: () => _pickDate(state),
          ),
        ],
      ),
    );
  }
}

class _CurrencySelector extends StatelessWidget {
  const _CurrencySelector({
    required this.selected,
    required this.enabled,
    required this.onSelect,
  });

  final ExpenseCurrency selected;
  final bool enabled;
  final ValueChanged<ExpenseCurrency> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.ahorraColors;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
      ),
      child: Row(
        children: [
          Expanded(
            child: _CurrencySegment(
              label: 'Bs',
              selected: selected == ExpenseCurrency.ves,
              onTap: enabled ? () => onSelect(ExpenseCurrency.ves) : null,
            ),
          ),
          Expanded(
            child: _CurrencySegment(
              label: 'USD',
              selected: selected == ExpenseCurrency.usd,
              onTap: enabled ? () => onSelect(ExpenseCurrency.usd) : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _CurrencySegment extends StatelessWidget {
  const _CurrencySegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? theme.colorScheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: selected
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AmountCard extends StatelessWidget {
  const _AmountCard({
    required this.currency,
    required this.controller,
    required this.enabled,
    required this.amountError,
    required this.bcvRate,
    required this.convertedPreview,
    required this.onChanged,
  });

  final ExpenseCurrency currency;
  final TextEditingController controller;
  final bool enabled;
  final String? amountError;
  final Decimal? bcvRate;
  final Decimal? convertedPreview;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final currencyPrefix = currency == ExpenseCurrency.ves ? 'Bs ' : '\$ ';

    final String conversionText;
    final Color conversionColor;
    if (bcvRate == null ||
        bcvRate! <= Decimal.zero ||
        convertedPreview == null) {
      conversionText = 'Rate not available for this date';
      conversionColor = colors.warning;
    } else if (currency == ExpenseCurrency.ves) {
      conversionText =
          '≈ \$ ${formatVeDecimal(convertedPreview!)} at BCV ${formatVeDecimal(bcvRate!)}';
      conversionColor = theme.colorScheme.onSurfaceVariant;
    } else {
      conversionText =
          '≈ Bs ${formatVeDecimal(convertedPreview!)} at BCV ${formatVeDecimal(bcvRate!)}';
      conversionColor = theme.colorScheme.onSurfaceVariant;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Amount', style: theme.textTheme.labelMedium),
          const SizedBox(height: 8),
          TextField(
            key: AddExpenseScreen.amountFieldKey,
            controller: controller,
            enabled: enabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            onChanged: onChanged,
            style: AhorraTheme.money(theme.textTheme.displayLarge),
            decoration: InputDecoration(
              prefixText: currencyPrefix,
              prefixStyle: AhorraTheme.money(
                theme.textTheme.displayLarge,
              )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              hintText: '0,00',
              hintStyle: AhorraTheme.money(
                theme.textTheme.displayLarge,
              )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              errorText: amountError,
            ),
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 10),
          Text(
            conversionText,
            style: AhorraTheme.money(
              theme.textTheme.bodyMedium,
            )?.copyWith(color: conversionColor),
          ),
        ],
      ),
    );
  }
}

class _CategoryWrap extends StatelessWidget {
  const _CategoryWrap({
    required this.categories,
    required this.selectedCategoryId,
    required this.enabled,
    required this.onSelect,
  });

  final List<ExpenseCategory> categories;
  final String? selectedCategoryId;
  final bool enabled;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final category in categories)
          _CategoryChoiceTile(
            category: category,
            selected: selectedCategoryId == category.id,
            surfaceColor: colors.surfaceCard,
            borderColor: colors.outlineDivider,
            textStyle: theme.textTheme.bodyMedium,
            onTap: enabled ? () => onSelect(category.id) : null,
          ),
      ],
    );
  }
}

class _CategoryChoiceTile extends StatelessWidget {
  const _CategoryChoiceTile({
    required this.category,
    required this.selected,
    required this.surfaceColor,
    required this.borderColor,
    required this.textStyle,
    required this.onTap,
  });

  final ExpenseCategory category;
  final bool selected;
  final Color surfaceColor;
  final Color borderColor;
  final TextStyle? textStyle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final categoryColor = categoryColorFor(
      category.id,
      brightness: Theme.of(context).brightness,
    );

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? categoryColor.withValues(alpha: 0.12) : surfaceColor,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
              border: Border.all(
                color: selected ? categoryColor : borderColor,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: categoryColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    categoryIconFor(category.id),
                    size: 16,
                    color: categoryColor,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    category.name,
                    style: textStyle?.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.check, size: 16, color: categoryColor),
                ],
              ],
            ),
          ),
        ),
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
      key: AddExpenseScreen.dateFieldKey,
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

class _BottomSaveBar extends StatelessWidget {
  const _BottomSaveBar({
    required this.canSave,
    required this.isSaving,
    required this.submitError,
    required this.onSave,
  });

  final bool canSave;
  final bool isSaving;
  final String? submitError;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      color: colors.surfaceHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (submitError != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.negative.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
                    border: Border.all(
                      color: colors.negative.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        color: colors.negative,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          submitError!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.negative,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton(
                onPressed: canSave && !isSaving ? onSave : null,
                child: const Text('Save expense'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
