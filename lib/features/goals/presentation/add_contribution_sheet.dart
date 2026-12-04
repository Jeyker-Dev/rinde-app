import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/currency_tag.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goal_rules.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:ahorra_app/features/goals/presentation/goals_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

const _largeTextScaleThreshold = 1.5;
const _sheetTopRadius = 16.0;

/// Opens the modal bottom sheet to record a deposit contribution for [goal].
Future<bool?> showAddContributionSheet({
  required BuildContext context,
  required Goal goal,
  required GoalsRepository repository,
  required GoalsRatesSnapshot rates,
  required DateTime today,
}) {
  final colors = context.ahorraColors;

  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: colors.surfaceHigh,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(_sheetTopRadius),
      ),
    ),
    builder: (sheetContext) => AddContributionSheet(
      goalId: goal.id,
      goalName: goal.name,
      repository: repository,
      rates: rates,
      today: today,
      onSaved: () => Navigator.of(sheetContext).pop(true),
      onCancel: () => Navigator.of(sheetContext).pop(false),
    ),
  );
}

/// Modal bottom sheet form to record a goal contribution in USD or Bs.
class AddContributionSheet extends ConsumerStatefulWidget {
  const AddContributionSheet({
    super.key,
    required this.goalId,
    required this.goalName,
    required this.repository,
    required this.rates,
    required this.today,
    this.onSaved,
    this.onCancel,
  });

  static const amountFieldKey = Key('add_contribution_amount_field');
  static const usdOptionKey = Key('add_contribution_currency_usd');
  static const vesOptionKey = Key('add_contribution_currency_ves');
  static const dateFieldKey = Key('add_contribution_date_field');
  static const noteFieldKey = Key('add_contribution_note_field');

  final String goalId;
  final String goalName;
  final GoalsRepository repository;
  final GoalsRatesSnapshot rates;
  final DateTime today;
  final VoidCallback? onSaved;
  final VoidCallback? onCancel;

  @override
  ConsumerState<AddContributionSheet> createState() =>
      _AddContributionSheetState();
}

class _AddContributionSheetState extends ConsumerState<AddContributionSheet> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  late final AddContributionInitArgs _args = (
    goalId: widget.goalId,
    bcvRate: widget.rates.bcvValue,
    today: normalizeGoalCalendarDate(widget.today),
  );

  @override
  void didUpdateWidget(covariant AddContributionSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rates.bcvValue != widget.rates.bcvValue) {
      Future.microtask(() {
        if (!mounted) return;
        ref
            .read(addContributionControllerProvider(_args).notifier)
            .setBcvRate(widget.rates.bcvValue);
      });
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(DateTime currentDate) async {
    final normalizedToday = normalizeGoalCalendarDate(widget.today);
    final firstYear = normalizedToday.year < 2020 ? normalizedToday.year : 2020;
    final firstDate = DateTime(firstYear);
    final lastDate = DateTime(
      normalizedToday.year,
      normalizedToday.month,
      normalizedToday.day,
    );
    final initial = currentDate.isAfter(normalizedToday)
        ? normalizedToday
        : currentDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked == null || !mounted) return;
    ref
        .read(addContributionControllerProvider(_args).notifier)
        .setDate(picked, maxDate: normalizedToday);
  }

  Future<void> _save() async {
    final saved = await ref
        .read(addContributionControllerProvider(_args).notifier)
        .submit(widget.repository);
    if (!saved || !mounted) return;
    if (widget.onSaved != null) {
      widget.onSaved!();
      return;
    }
    Navigator.of(context).maybePop(true);
  }

  void _cancel() {
    if (widget.onCancel != null) {
      widget.onCancel!();
      return;
    }
    Navigator.of(context).maybePop(false);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(addContributionControllerProvider(_args));
    final controller = ref.read(
      addContributionControllerProvider(_args).notifier,
    );
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final normalizedToday = normalizeGoalCalendarDate(widget.today);

    return Material(
      color: colors.surfaceHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(_sheetTopRadius),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Add contribution',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.goalName,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text('Currency', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      _CurrencySelector(
                        selected: state.currency,
                        enabled: !state.isSaving,
                        onSelect: controller.setCurrency,
                      ),
                      const SizedBox(height: 16),
                      Text('Amount', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      _AmountCard(
                        currency: state.currency,
                        controller: _amountController,
                        enabled: !state.isSaving,
                        amountError: state.amountError,
                        bcvRate: state.bcvRate,
                        convertedUsdPreview: state.convertedUsdPreview,
                        onChanged: controller.setAmountText,
                      ),
                      const SizedBox(height: 16),
                      Text('Date', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      _DateSelectorField(
                        date: state.contributedOn,
                        today: normalizedToday,
                        enabled: !state.isSaving,
                        onTap: () => _pickDate(state.contributedOn),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Note (optional)',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: AddContributionSheet.noteFieldKey,
                        controller: _noteController,
                        enabled: !state.isSaving,
                        minLines: 1,
                        maxLines: 3,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        onChanged: controller.setNoteText,
                        decoration: InputDecoration(
                          hintText: 'Add a note',
                          errorText: state.noteError,
                          errorMaxLines: 3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _SheetActionBar(
                canSave: state.canSave,
                isSaving: state.isSaving,
                submitError: state.submitError,
                onSave: _save,
                onCancel: _cancel,
              ),
            ],
          ),
        ),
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

  final GoalCurrency selected;
  final bool enabled;
  final ValueChanged<GoalCurrency> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.ahorraColors;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
        border: Border.all(color: colors.outlineDivider),
      ),
      child: Row(
        children: [
          Expanded(
            child: _CurrencySegment(
              key: AddContributionSheet.usdOptionKey,
              label: 'USD',
              selected: selected == GoalCurrency.usd,
              onTap: enabled ? () => onSelect(GoalCurrency.usd) : null,
            ),
          ),
          Expanded(
            child: _CurrencySegment(
              key: AddContributionSheet.vesOptionKey,
              label: 'Bs',
              selected: selected == GoalCurrency.ves,
              onTap: enabled ? () => onSelect(GoalCurrency.ves) : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _CurrencySegment extends StatelessWidget {
  const _CurrencySegment({
    super.key,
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
    required this.convertedUsdPreview,
    required this.onChanged,
  });

  final GoalCurrency currency;
  final TextEditingController controller;
  final bool enabled;
  final String? amountError;
  final Decimal? bcvRate;
  final Decimal? convertedUsdPreview;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final prefix = currency == GoalCurrency.ves ? 'Bs ' : '\$ ';
    final hasValidRate = bcvRate != null && bcvRate! > Decimal.zero;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        border: amountError == null ? null : Border.all(color: colors.negative),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: AddContributionSheet.amountFieldKey,
            controller: controller,
            enabled: enabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            onChanged: onChanged,
            style: AhorraTheme.money(theme.textTheme.displayLarge),
            decoration: InputDecoration(
              prefixText: prefix,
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
              errorMaxLines: 3,
            ),
          ),
          if (currency == GoalCurrency.ves) ...[
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 10),
            if (hasValidRate) ...[
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const CurrencyTag.bcv(),
                  Text(
                    'BCV rate used',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    formatVeDecimal(bcvRate!),
                    style: AhorraTheme.money(
                      theme.textTheme.bodyMedium,
                    )?.copyWith(fontWeight: FontWeight.w500),
                  ),
                ],
              ),
              if (convertedUsdPreview != null) ...[
                const SizedBox(height: 4),
                Text(
                  '≈ \$ ${formatVeDecimal(convertedUsdPreview!)}',
                  style: AhorraTheme.money(
                    theme.textTheme.bodyMedium,
                  )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ] else
              Row(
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
                      'No BCV rate available. Connect to sync rates or switch to USD.',
                      style: theme.textTheme.bodyMedium?.copyWith(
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

class _DateSelectorField extends StatelessWidget {
  const _DateSelectorField({
    required this.date,
    required this.today,
    required this.enabled,
    required this.onTap,
  });

  final DateTime date;
  final DateTime today;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final formatted = DateFormat('E d MMM yyyy', 'en_US').format(date);
    final label = date == today ? 'Today, $formatted' : formatted;

    return Material(
      key: AddContributionSheet.dateFieldKey,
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

class _SheetActionBar extends StatelessWidget {
  const _SheetActionBar({
    required this.canSave,
    required this.isSaving,
    required this.submitError,
    required this.onSave,
    required this.onCancel,
  });

  final bool canSave;
  final bool isSaving;
  final String? submitError;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final stackButtons =
        MediaQuery.textScalerOf(context).scale(1.0) >= _largeTextScaleThreshold;

    final cancelButton = OutlinedButton(
      onPressed: isSaving ? null : onCancel,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        ),
      ),
      child: const Text('Cancel'),
    );

    final saveButton = FilledButton(
      onPressed: canSave ? onSave : null,
      child: const Text('Save contribution'),
    );

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        border: Border(top: BorderSide(color: colors.outlineDivider)),
      ),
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
                  Icon(Icons.error_outline, color: colors.negative, size: 20),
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
          if (stackButtons) ...[
            saveButton,
            const SizedBox(height: 8),
            cancelButton,
          ] else
            Row(
              children: [
                Expanded(child: cancelButton),
                const SizedBox(width: 12),
                Expanded(child: saveButton),
              ],
            ),
        ],
      ),
    );
  }
}
