import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/auth/domain/pin_rules.dart';
import 'package:flutter/material.dart';

/// Four-dot indicator reflecting entered PIN digits or neutral processing state.
class PinDotsIndicator extends StatelessWidget {
  const PinDotsIndicator({
    super.key,
    required this.enteredCount,
    this.isNeutral = false,
  });

  final int enteredCount;
  final bool isNeutral;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Semantics(
      label: '$enteredCount of $pinLength digits entered',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(pinLength, (index) {
          final isFilled = index < enteredCount;
          final fillColor = isNeutral
              ? colors.outlineControl
              : isFilled
              ? theme.colorScheme.primary
              : Colors.transparent;
          final borderColor = isNeutral || !isFilled
              ? colors.outlineControl
              : theme.colorScheme.primary;

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: fillColor,
                border: Border.all(color: borderColor, width: 2),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Shared 3x4 PIN keypad with >= 48 dp targets and optional bottom-left fingerprint key.
class PinKeypad extends StatelessWidget {
  const PinKeypad({
    super.key,
    required this.enabled,
    required this.canDelete,
    required this.onDigitPressed,
    required this.onBackspacePressed,
    this.showFingerprint = false,
    this.onFingerprintPressed,
    this.backspaceKey,
    this.fingerprintKey,
  });

  final bool enabled;
  final bool canDelete;
  final ValueChanged<String> onDigitPressed;
  final VoidCallback onBackspacePressed;
  final bool showFingerprint;
  final VoidCallback? onFingerprintPressed;
  final Key? backspaceKey;
  final Key? fingerprintKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Column(
        children: [
          _buildDigitRow(['1', '2', '3']),
          const SizedBox(height: 8),
          _buildDigitRow(['4', '5', '6']),
          const SizedBox(height: 8),
          _buildDigitRow(['7', '8', '9']),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: showFingerprint
                    ? Center(
                        child: IconButton(
                          key: fingerprintKey,
                          onPressed: enabled ? onFingerprintPressed : null,
                          tooltip: 'Unlock with fingerprint',
                          constraints: const BoxConstraints(
                            minWidth: 56,
                            minHeight: 56,
                          ),
                          icon: Icon(
                            Icons.fingerprint,
                            color: theme.colorScheme.primary,
                            size: 28,
                          ),
                        ),
                      )
                    : const SizedBox(height: 56),
              ),
              Expanded(
                child: _DigitKey(
                  digit: '0',
                  onPressed: enabled ? () => onDigitPressed('0') : null,
                ),
              ),
              Expanded(
                child: Center(
                  child: IconButton(
                    key: backspaceKey,
                    onPressed: enabled && canDelete ? onBackspacePressed : null,
                    tooltip: 'Delete digit',
                    constraints: const BoxConstraints(
                      minWidth: 56,
                      minHeight: 56,
                    ),
                    icon: const Icon(Icons.backspace_outlined),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDigitRow(List<String> digits) {
    return Row(
      children: [
        for (final digit in digits)
          Expanded(
            child: _DigitKey(
              digit: digit,
              onPressed: enabled ? () => onDigitPressed(digit) : null,
            ),
          ),
      ],
    );
  }
}

class _DigitKey extends StatelessWidget {
  const _DigitKey({required this.digit, required this.onPressed});

  final String digit;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(64, 56),
          shape: const CircleBorder(),
          foregroundColor: theme.colorScheme.onSurface,
        ),
        child: Text(
          digit,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
