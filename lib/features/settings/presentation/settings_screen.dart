import 'package:flutter/material.dart';

/// Minimal Settings screen offering local PIN creation or change (S10).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.hasPin,
    required this.onConfigurePin,
  });

  final bool hasPin;
  final VoidCallback onConfigurePin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                minTileHeight: 56,
                leading: Icon(
                  Icons.pin_outlined,
                  color: theme.colorScheme.primary,
                ),
                title: Text(hasPin ? 'Change PIN' : 'Create PIN'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onConfigurePin,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
