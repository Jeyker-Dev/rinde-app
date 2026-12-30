import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:ahorra_app/features/accounts/presentation/accounts_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _largeTextScaleThreshold = 1.5;

/// Full-screen form to create a single-currency account.
class CreateAccountScreen extends ConsumerStatefulWidget {
  const CreateAccountScreen({
    super.key,
    required this.repository,
    required this.onSaved,
  });

  static const nameFieldKey = Key('create_account_name_field');
  static const cashOptionKey = Key('create_account_kind_cash');
  static const bankOptionKey = Key('create_account_kind_bank');
  static const binanceOptionKey = Key('create_account_kind_binance');
  static const usdOptionKey = Key('create_account_currency_usd');
  static const vesOptionKey = Key('create_account_currency_ves');

  final AccountsRepository repository;
  final VoidCallback onSaved;

  @override
  ConsumerState<CreateAccountScreen> createState() =>
      _CreateAccountScreenState();
}

class _CreateAccountScreenState extends ConsumerState<CreateAccountScreen> {
  final _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final saved = await ref
        .read(createAccountControllerProvider.notifier)
        .submit(widget.repository);
    if (saved && mounted) {
      widget.onSaved();
    }
  }

  void _cancel() {
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(createAccountControllerProvider);
    final controller = ref.read(createAccountControllerProvider.notifier);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: state.isSaving ? null : _cancel,
          tooltip: 'Back',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('New account'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Name', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        TextField(
                          key: CreateAccountScreen.nameFieldKey,
                          controller: _nameController,
                          enabled: !state.isSaving,
                          maxLines: 1,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.done,
                          onChanged: controller.setNameText,
                          decoration: InputDecoration(
                            hintText: 'e.g. Banesco Bs',
                            errorText: state.nameError,
                            errorMaxLines: 3,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text('Type', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _OptionTile(
                              key: CreateAccountScreen.cashOptionKey,
                              label: accountKindLabel(AccountKind.cash),
                              icon: Icons.payments_outlined,
                              selected: state.kind == AccountKind.cash,
                              onTap: state.isSaving
                                  ? null
                                  : () =>
                                        controller.selectKind(AccountKind.cash),
                            ),
                            _OptionTile(
                              key: CreateAccountScreen.bankOptionKey,
                              label: accountKindLabel(AccountKind.bank),
                              icon: Icons.account_balance_outlined,
                              selected: state.kind == AccountKind.bank,
                              onTap: state.isSaving
                                  ? null
                                  : () =>
                                        controller.selectKind(AccountKind.bank),
                            ),
                            _OptionTile(
                              key: CreateAccountScreen.binanceOptionKey,
                              label: accountKindLabel(AccountKind.binance),
                              icon: Icons.currency_exchange,
                              selected: state.kind == AccountKind.binance,
                              onTap: state.isSaving
                                  ? null
                                  : () => controller.selectKind(
                                      AccountKind.binance,
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text('Currency', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(
                          'Currency cannot be changed after the account is created.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _OptionTile(
                              key: CreateAccountScreen.usdOptionKey,
                              label: accountCurrencyLabel(AccountCurrency.usd),
                              icon: Icons.attach_money,
                              selected: state.currency == AccountCurrency.usd,
                              onTap: state.isSaving
                                  ? null
                                  : () => controller.selectCurrency(
                                      AccountCurrency.usd,
                                    ),
                            ),
                            _OptionTile(
                              key: CreateAccountScreen.vesOptionKey,
                              label: accountCurrencyLabel(AccountCurrency.ves),
                              icon: Icons.local_atm_outlined,
                              selected: state.currency == AccountCurrency.ves,
                              onTap: state.isSaving
                                  ? null
                                  : () => controller.selectCurrency(
                                      AccountCurrency.ves,
                                    ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _BottomActionBar(
                    isSaving: state.isSaving,
                    submitError: state.submitError,
                    onSave: _save,
                    onCancel: _cancel,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final accent = theme.colorScheme.primary;
    final borderColor = selected ? accent : colors.outlineControl;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? accent.withValues(alpha: 0.12) : colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
              border: Border.all(color: borderColor, width: selected ? 1.5 : 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected ? accent : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: selected ? accent : theme.colorScheme.onSurface,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.check, size: 16, color: accent),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomActionBar extends StatelessWidget {
  const _BottomActionBar({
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
      child: const Text('Save account'),
    );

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
        ),
      ),
    );
  }
}
