import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/auth/domain/pin_rules.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/auth/presentation/lock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _wrongPinMessage = 'Wrong PIN';
const _unexpectedErrorMessage = 'Something went wrong. Try again.';

/// Local PIN unlock screen shown when the session is locked (S1, S2, S5).
class UnlockScreen extends ConsumerStatefulWidget {
  const UnlockScreen({super.key});

  static const backspaceKey = Key('unlock_backspace_key');
  static const fingerprintKey = Key('unlock_fingerprint_key');

  @override
  ConsumerState<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends ConsumerState<UnlockScreen> {
  String _enteredDigits = '';
  bool _isVerifying = false;
  bool _isSigningOut = false;
  String? _errorMessage;

  void _onDigitPressed(String digit) {
    if (_isVerifying || _isSigningOut) return;
    if (_enteredDigits.length >= pinLength) return;

    final nextDigits = '$_enteredDigits$digit';
    setState(() {
      _enteredDigits = nextDigits;
      _errorMessage = null;
    });

    if (nextDigits.length == pinLength) {
      _verifyEnteredPin(nextDigits);
    }
  }

  void _onBackspacePressed() {
    if (_isVerifying || _isSigningOut || _enteredDigits.isEmpty) return;

    setState(() {
      _enteredDigits = _enteredDigits.substring(0, _enteredDigits.length - 1);
      _errorMessage = null;
    });
  }

  Future<void> _verifyEnteredPin(String candidatePin) async {
    setState(() => _isVerifying = true);

    try {
      final isMatch = await ref.read(pinStoreProvider).verifyPin(candidatePin);
      if (!mounted) return;

      if (isMatch) {
        setState(() {
          _isVerifying = false;
          _enteredDigits = '';
        });
        ref.read(lockStateProvider.notifier).unlock();
        return;
      }

      setState(() {
        _isVerifying = false;
        _enteredDigits = '';
        _errorMessage = _wrongPinMessage;
      });
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'unlock screen',
        ),
      );
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _enteredDigits = '';
        _errorMessage = _unexpectedErrorMessage;
      });
    }
  }

  Future<void> _onFingerprintPressed() async {
    if (_isVerifying || _isSigningOut) return;
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    final unlocked = await ref
        .read(lockStateProvider.notifier)
        .unlockWithBiometrics();
    if (!mounted) return;

    if (unlocked) {
      setState(() {
        _isVerifying = false;
        _enteredDigits = '';
      });
      return;
    }

    setState(() => _isVerifying = false);
  }

  Future<void> _signOut() async {
    if (_isVerifying || _isSigningOut) return;
    setState(() => _isSigningOut = true);

    try {
      await ref.read(authStateProvider.notifier).signOut();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'unlock screen sign out',
        ),
      );
      if (!mounted) return;
      setState(() {
        _isSigningOut = false;
        _errorMessage = _unexpectedErrorMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final showFingerprint =
        ref.watch(biometricUnlockAvailableProvider).value ?? false;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewportConstraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (viewportConstraints.maxHeight - 32).clamp(
                    0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.12,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.lock_outline,
                            color: theme.colorScheme.primary,
                            size: 28,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Welcome back',
                          style: theme.textTheme.headlineMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Enter your 4-digit PIN',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 28),
                        _PinDotsIndicator(
                          enteredCount: _enteredDigits.length,
                          isVerifying: _isVerifying,
                        ),
                        const SizedBox(height: 16),
                        if (_errorMessage != null)
                          Semantics(
                            liveRegion: true,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  color: colors.negative,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    _errorMessage!,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colors.negative,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          const SizedBox(height: 20),
                        const SizedBox(height: 20),
                        _PinKeypad(
                          enabled: !_isVerifying && !_isSigningOut,
                          canDelete: _enteredDigits.isNotEmpty,
                          showFingerprint: showFingerprint,
                          onDigitPressed: _onDigitPressed,
                          onBackspacePressed: _onBackspacePressed,
                          onFingerprintPressed: _onFingerprintPressed,
                        ),
                        const SizedBox(height: 24),
                        TextButton(
                          onPressed: _isVerifying || _isSigningOut
                              ? null
                              : _signOut,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                          ),
                          child: const Text(
                            'Sign in with username and password',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PinDotsIndicator extends StatelessWidget {
  const _PinDotsIndicator({
    required this.enteredCount,
    required this.isVerifying,
  });

  final int enteredCount;
  final bool isVerifying;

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
          final fillColor = isVerifying
              ? colors.outlineControl
              : isFilled
              ? theme.colorScheme.primary
              : Colors.transparent;
          final borderColor = isVerifying || !isFilled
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

class _PinKeypad extends StatelessWidget {
  const _PinKeypad({
    required this.enabled,
    required this.canDelete,
    required this.showFingerprint,
    required this.onDigitPressed,
    required this.onBackspacePressed,
    required this.onFingerprintPressed,
  });

  final bool enabled;
  final bool canDelete;
  final bool showFingerprint;
  final ValueChanged<String> onDigitPressed;
  final VoidCallback onBackspacePressed;
  final VoidCallback onFingerprintPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Column(
        children: [
          _buildDigitRow(['1', '2', '3']),
          const SizedBox(height: 12),
          _buildDigitRow(['4', '5', '6']),
          const SizedBox(height: 12),
          _buildDigitRow(['7', '8', '9']),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: showFingerprint
                    ? Center(
                        child: IconButton(
                          key: UnlockScreen.fingerprintKey,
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
                    key: UnlockScreen.backspaceKey,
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
