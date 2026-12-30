import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/core/ui/skeleton_box.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/account_rules.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:ahorra_app/features/accounts/presentation/accounts_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

const _largeTextScaleThreshold = 1.5;
const _unexpectedRenameErrorMessage = 'Could not rename account. Try again.';

/// Offline-first accounts screen listing active accounts and their latest
/// balance snapshot in each account's own currency.
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({
    super.key,
    required this.repository,
    this.onCreateAccount,
    this.onRecordBalance,
    this.onRefresh,
  });

  static const skeletonKey = Key('accounts_loading_skeleton');
  static const renameFieldKey = Key('rename_account_name_field');

  final AccountsRepository repository;
  final VoidCallback? onCreateAccount;
  final ValueChanged<Account>? onRecordBalance;
  final Future<void> Function()? onRefresh;

  static Future<void> _noopRefresh() async {}

  Future<void> _openRenameDialog(BuildContext context, Account account) {
    return showDialog<void>(
      context: context,
      builder: (_) =>
          _RenameAccountDialog(account: account, repository: repository),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entriesAsync = ref.watch(accountsWithBalancesProvider(repository));
    final isInitialLoading = entriesAsync.isLoading && !entriesAsync.hasValue;
    final hasError = entriesAsync.hasError;
    final entries = entriesAsync.value ?? const <AccountWithBalance>[];
    final isEmpty = !isInitialLoading && !hasError && entries.isEmpty;
    final stackHeaderActions =
        MediaQuery.textScalerOf(context).scale(1.0) >= _largeTextScaleThreshold;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts'),
        actions: [
          if (!isInitialLoading && !hasError && !isEmpty && !stackHeaderActions)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: _NewAccountButton(onPressed: onCreateAccount),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: onRefresh ?? _noopRefresh,
        child: _buildBody(
          context: context,
          entries: entries,
          isInitialLoading: isInitialLoading,
          hasError: hasError,
          isEmpty: isEmpty,
          stackHeaderActions: stackHeaderActions,
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required List<AccountWithBalance> entries,
    required bool isInitialLoading,
    required bool hasError,
    required bool isEmpty,
    required bool stackHeaderActions,
  }) {
    if (isInitialLoading) {
      return const _AccountsSkeleton(key: AccountsScreen.skeletonKey);
    }

    if (hasError) {
      return const _AccountsErrorState();
    }

    if (isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [_EmptyAccountsState(onCreateAccount: onCreateAccount)],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (stackHeaderActions) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: _NewAccountButton(onPressed: onCreateAccount),
          ),
          const SizedBox(height: 12),
        ],
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _AccountCard(
            entry: entries[i],
            onRename: () => _openRenameDialog(context, entries[i].account),
            onRecordBalance: onRecordBalance == null
                ? null
                : () => onRecordBalance!(entries[i].account),
          ),
        ],
      ],
    );
  }
}

class _NewAccountButton extends StatelessWidget {
  const _NewAccountButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        ),
      ),
      icon: const Icon(Icons.add),
      label: const Text('New account'),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.entry,
    required this.onRename,
    required this.onRecordBalance,
  });

  final AccountWithBalance entry;
  final VoidCallback onRename;
  final VoidCallback? onRecordBalance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final account = entry.account;
    final balance = entry.latestBalance;

    return Material(
      color: colors.surfaceCard,
      borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      child: InkWell(
        onTap: onRename,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(account.name, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            _AccountMetaPill(
                              label: accountKindLabel(account.kind),
                            ),
                            _AccountMetaPill(
                              label: accountCurrencyLabel(account.currency),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _AccountBalanceDisplay(
                balance: balance,
                currency: account.currency,
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: onRecordBalance,
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  child: const Text('Record balance'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountMetaPill extends StatelessWidget {
  const _AccountMetaPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
      ),
      child: Text(label, style: theme.textTheme.labelMedium),
    );
  }
}

class _AccountBalanceDisplay extends StatelessWidget {
  const _AccountBalanceDisplay({required this.balance, required this.currency});

  final AccountBalance? balance;
  final AccountCurrency currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (balance == null) {
      return Text(
        'sin registro',
        style: theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    final prefix = accountCurrencyPrefix(currency);
    final formattedAmount = keepTogether(
      '$prefix${formatVeDecimal(balance!.amount)}',
    );
    final formattedDate = DateFormat(
      'd MMM yyyy',
      'en_US',
    ).format(balance!.recordedOn);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          formattedAmount,
          style: AhorraTheme.money(theme.textTheme.titleLarge),
        ),
        const SizedBox(height: 2),
        Text(
          formattedDate,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _RenameAccountDialog extends StatefulWidget {
  const _RenameAccountDialog({required this.account, required this.repository});

  final Account account;
  final AccountsRepository repository;

  @override
  State<_RenameAccountDialog> createState() => _RenameAccountDialogState();
}

class _RenameAccountDialogState extends State<_RenameAccountDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.account.name,
  );
  String? _errorText;
  bool _isSaving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;

    String normalizedName;
    try {
      normalizedName = normalizeAccountName(_controller.text);
    } on BusinessRuleException catch (exception) {
      setState(() => _errorText = exception.message);
      return;
    }

    setState(() {
      _errorText = null;
      _isSaving = true;
    });

    try {
      await widget.repository.renameAccount(
        accountId: widget.account.id,
        name: normalizedName,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on BusinessRuleException catch (exception) {
      if (mounted) {
        setState(() {
          _errorText = exception.message;
          _isSaving = false;
        });
      }
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'rename account dialog',
        ),
      );
      if (mounted) {
        setState(() {
          _errorText = _unexpectedRenameErrorMessage;
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rename account'),
      content: TextField(
        key: AccountsScreen.renameFieldKey,
        controller: _controller,
        autofocus: true,
        enabled: !_isSaving,
        maxLines: 1,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onChanged: (_) {
          if (_errorText != null) {
            setState(() => _errorText = null);
          }
        },
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: 'Name',
          errorText: _errorText,
          errorMaxLines: 3,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _isSaving ? null : _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _EmptyAccountsState extends StatelessWidget {
  const _EmptyAccountsState({required this.onCreateAccount});

  final VoidCallback? onCreateAccount;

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
              Icons.account_balance_wallet_outlined,
              size: 36,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            "You don't have any accounts yet",
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Add a cash, bank, or Binance account to record balance snapshots.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 200, minHeight: 48),
            child: FilledButton.icon(
              onPressed: onCreateAccount,
              icon: const Icon(Icons.add),
              label: const Text('Create account'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountsErrorState extends StatelessWidget {
  const _AccountsErrorState();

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
                  'Could not load accounts.',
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

class _AccountsSkeleton extends StatelessWidget {
  const _AccountsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: const [
        SkeletonBox(height: 148),
        SizedBox(height: 12),
        SkeletonBox(height: 148),
      ],
    );
  }
}
