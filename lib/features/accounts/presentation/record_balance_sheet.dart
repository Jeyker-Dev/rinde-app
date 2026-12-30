import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/currency_tag.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:ahorra_app/features/accounts/presentation/accounts_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

const _largeTextScaleThreshold = 1.5;
const _sheetTopRadius = 16.0;

/// Opens the modal bottom sheet to record a balance snapshot for [account].
Future<bool?> showRecordBalanceSheet({
  required BuildContext context,
  required Account account,
  required AccountsRepository repository,
  required AccountsRatesSnapshot rates,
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
    builder: (sheetContext) => RecordBalanceSheet(
      account: account,
      repository: repository,
      rates: rates,
      today: today,
      onSaved: () => Navigator.of(sheetContext).pop(true),
      onCancel: () => Navigator.of(sheetContext).pop(false),
    ),
  );
}

/// Modal bottom sheet form to record a balance snapshot in [account.currency].
///
/// The current [rates] are shown for reference and to warn when either rate is
/// missing; the repository itself snapshots the rates in force for the selected
/// date when saving.
class RecordBalanceSheet extends ConsumerStatefulWidget {
  const RecordBalanceSheet({
    super.key,
    required this.account,
    required this.repository,
    required this.rates,
    required this.today,
    this.onSaved,
    this.onCancel,
  });

  static const amountFieldKey = Key('record_balance_amount_field');
  static const dateFieldKey = Key('record_balance_date_field');

  final Account account;
  final AccountsRepository repository;
  final AccountsRatesSnapshot rates;
  final DateTime today;
  final VoidCallback? onSaved;
  final VoidCallback? onCancel;

  @override
  ConsumerState<RecordBalanceSheet> createState() => _RecordBalanceSheetState();
}

class _RecordBalanceSheetState extends ConsumerState<RecordBalanceSheet> {
  final _amountController = TextEditingController();

  late final RecordBalanceInitArgs _args = (
    accountId: widget.account.id,
    today: normalizeAccountCalendarDate(widget.today),
  );

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(DateTime currentDate) async {
    final normalizedToday = normalizeAccountCalendarDate(widget.today);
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
        .read(recordBalanceControllerProvider(_args).notifier)
        .setDate(picked, maxDate: normalizedToday);
  }

  Future<void> _save() async {
    final saved = await ref
        .read(recordBalanceControllerProvider(_args).notifier)
        .submit(account: widget.account, repository: widget.repository);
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
    final state = ref.watch(recordBalanceControllerProvider(_args));
    final controller = ref.read(
      recordBalanceControllerProvider(_args).notifier,
    );
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final normalizedToday = normalizeAccountCalendarDate(widget.today);
    final currencyLabel = accountCurrencyLabel(widget.account.currency);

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
                      Text('Record balance', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            widget.account.name,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(
                                AhorraTheme.pillRadius,
                              ),
                            ),
                            child: Text(
                              currencyLabel,
                              style: theme.textTheme.labelMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text('Amount', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      _AmountCard(
                        currency: widget.account.currency,
                        controller: _amountController,
                        enabled: !state.isSaving,
                        amountError: state.amountError,
                        rates: widget.rates,
                        onChanged: controller.setAmountText,
                      ),
                      const SizedBox(height: 16),
                      Text('Date', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      _DateSelectorField(
                        date: state.recordedOn,
                        today: normalizedToday,
                        enabled: !state.isSaving,
                        onTap: () => _pickDate(state.recordedOn),
                      ),
                    ],
                  ),
                ),
              ),
              _SheetActionBar(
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

class _AmountCard extends StatelessWidget {
  const _AmountCard({
    required this.currency,
    required this.controller,
    required this.enabled,
    required this.amountError,
    required this.rates,
    required this.onChanged,
  });

  final AccountCurrency currency;
  final TextEditingController controller;
  final bool enabled;
  final String? amountError;
  final AccountsRatesSnapshot rates;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final prefix = accountCurrencyPrefix(currency);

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
            key: RecordBalanceSheet.amountFieldKey,
            controller: controller,
            enabled: enabled,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            textInputAction: TextInputAction.done,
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
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 10),
          _RatesNotice(rates: rates),
        ],
      ),
    );
  }
}

class _RatesNotice extends StatelessWidget {
  const _RatesNotice({required this.rates});

  final AccountsRatesSnapshot rates;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final bcv = rates.bcvValue;
    final usdt = rates.usdtValue;
    final missingBcv = bcv == null;
    final missingUsdt = usdt == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            if (bcv != null)
              _RateValueChip(tag: const CurrencyTag.bcv(), value: bcv),
            if (usdt != null)
              _RateValueChip(tag: const CurrencyTag.usdt(), value: usdt),
          ],
        ),
        if (missingBcv || missingUsdt) ...[
          if (!missingBcv || !missingUsdt) const SizedBox(height: 8),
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
                  _missingRatesMessage(
                    missingBcv: missingBcv,
                    missingUsdt: missingUsdt,
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.warning,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  static String _missingRatesMessage({
    required bool missingBcv,
    required bool missingUsdt,
  }) {
    if (missingBcv && missingUsdt) {
      return 'BCV and USDT rates are missing; missing rates are saved as null.';
    }
    if (missingBcv) {
      return 'BCV rate is missing; it is saved as null if unavailable for this date.';
    }
    return 'USDT rate is missing; it is saved as null if unavailable for this date.';
  }
}

class _RateValueChip extends StatelessWidget {
  const _RateValueChip({required this.tag, required this.value});

  final CurrencyTag tag;
  final Decimal value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        tag,
        const SizedBox(width: 6),
        Text(
          formatVeDecimal(value),
          style: AhorraTheme.money(
            theme.textTheme.bodyMedium,
          )?.copyWith(fontWeight: FontWeight.w500),
        ),
      ],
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
      key: RecordBalanceSheet.dateFieldKey,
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
    required this.isSaving,
    required this.submitError,
    required this.onSave,
    required this.onCancel,
  });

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
      onPressed: isSaving ? null : onSave,
      child: const Text('Save balance'),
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
