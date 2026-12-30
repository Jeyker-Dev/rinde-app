import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:flutter/material.dart';

/// Minimal Settings screen offering PIN setup and full session logout (S10, S14).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.hasPin,
    required this.onOpenAccounts,
    required this.onConfigurePin,
    required this.onLogOut,
  });

  final bool hasPin;
  final VoidCallback onOpenAccounts;
  final VoidCallback onConfigurePin;
  final VoidCallback onLogOut;

  Future<void> _confirmLogOut(BuildContext context) async {
    final negativeColor = context.ahorraColors.negative;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('This removes your saved session and PIN.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: negativeColor),
            child: const Text('Log out'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      onLogOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    minTileHeight: 56,
                    leading: Icon(
                      Icons.account_balance_wallet_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Cuentas'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: onOpenAccounts,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    minTileHeight: 56,
                    leading: Icon(
                      Icons.pin_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: Text(hasPin ? 'Change PIN' : 'Create PIN'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: onConfigurePin,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    minTileHeight: 56,
                    leading: Icon(Icons.logout, color: colors.negative),
                    title: Text(
                      'Log out',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colors.negative,
                      ),
                    ),
                    onTap: () => _confirmLogOut(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
