import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:flutter/material.dart';

const _largeTextScaleThreshold = 1.5;
const _sheetTopRadius = 16.0;

/// Presents a Rinde modal bottom sheet without the bottom navigation bar.
Future<T?> showShoppingModalSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final colors = context.ahorraColors;
  return showModalBottomSheet<T>(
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
    builder: builder,
  );
}

/// Shared keyboard-safe bottom sheet layout with scrollable content and a pinned action bar.
class ShoppingSheetLayout extends StatelessWidget {
  const ShoppingSheetLayout({
    super.key,
    required this.content,
    required this.primaryLabel,
    required this.isSaving,
    required this.submitError,
    required this.onPrimary,
    required this.onCancel,
    this.canSubmit = true,
  });

  final Widget content;
  final String primaryLabel;
  final bool isSaving;
  final bool canSubmit;
  final String? submitError;
  final VoidCallback onPrimary;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.ahorraColors;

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
                  child: content,
                ),
              ),
              _ShoppingSheetActionBar(
                primaryLabel: primaryLabel,
                canSubmit: canSubmit && !isSaving,
                isSaving: isSaving,
                submitError: submitError,
                onPrimary: onPrimary,
                onCancel: onCancel,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShoppingSheetActionBar extends StatelessWidget {
  const _ShoppingSheetActionBar({
    required this.primaryLabel,
    required this.canSubmit,
    required this.isSaving,
    required this.submitError,
    required this.onPrimary,
    required this.onCancel,
  });

  final String primaryLabel;
  final bool canSubmit;
  final bool isSaving;
  final String? submitError;
  final VoidCallback onPrimary;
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

    final primaryButton = FilledButton(
      onPressed: canSubmit ? onPrimary : null,
      child: Text(primaryLabel),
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
            primaryButton,
            const SizedBox(height: 8),
            cancelButton,
          ] else
            Row(
              children: [
                Expanded(child: cancelButton),
                const SizedBox(width: 12),
                Expanded(child: primaryButton),
              ],
            ),
        ],
      ),
    );
  }
}
