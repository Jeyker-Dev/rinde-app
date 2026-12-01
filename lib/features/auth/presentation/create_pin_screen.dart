import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/auth/domain/pin_rules.dart';
import 'package:ahorra_app/features/auth/presentation/lock_providers.dart';
import 'package:ahorra_app/features/auth/presentation/pin_keypad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _mismatchMessage = "PINs don't match";
const _unexpectedErrorMessage = 'Something went wrong. Try again.';

/// Two-step 4-digit PIN creation/change screen shown after login or from Settings (S9, S10, S11).
class CreatePinScreen extends ConsumerStatefulWidget {
  const CreatePinScreen({super.key, required this.onFinished, this.onSkip});

  static const backspaceKey = Key('create_pin_backspace_key');

  final VoidCallback onFinished;
  final VoidCallback? onSkip;

  @override
  ConsumerState<CreatePinScreen> createState() => _CreatePinScreenState();
}

class _CreatePinScreenState extends ConsumerState<CreatePinScreen> {
  String? _firstPin;
  String _enteredDigits = '';
  bool _isSaving = false;
  String? _errorMessage;

  bool get _isRepeatStep => _firstPin != null;

  void _onDigitPressed(String digit) {
    if (_isSaving || _enteredDigits.length >= pinLength) return;

    final nextDigits = '$_enteredDigits$digit';
    setState(() {
      _enteredDigits = nextDigits;
      _errorMessage = null;
    });

    if (nextDigits.length == pinLength) {
      _onFourDigitsEntered(nextDigits);
    }
  }

  void _onBackspacePressed() {
    if (_isSaving || _enteredDigits.isEmpty) return;

    setState(() {
      _enteredDigits = _enteredDigits.substring(0, _enteredDigits.length - 1);
      _errorMessage = null;
    });
  }

  void _onFourDigitsEntered(String candidatePin) {
    if (!_isRepeatStep) {
      setState(() {
        _firstPin = candidatePin;
        _enteredDigits = '';
        _errorMessage = null;
      });
      return;
    }

    if (candidatePin != _firstPin) {
      setState(() {
        _firstPin = null;
        _enteredDigits = '';
        _errorMessage = _mismatchMessage;
      });
      return;
    }

    _savePin(candidatePin);
  }

  Future<void> _savePin(String pin) async {
    setState(() => _isSaving = true);

    try {
      await ref.read(pinSetupProvider.notifier).savePin(pin);
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _firstPin = null;
        _enteredDigits = '';
      });
      widget.onFinished();
    } on BusinessRuleException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _firstPin = null;
        _enteredDigits = '';
        _errorMessage = error.message;
      });
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'create pin screen',
        ),
      );
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _firstPin = null;
        _enteredDigits = '';
        _errorMessage = _unexpectedErrorMessage;
      });
    }
  }

  void _onSkip() {
    if (_isSaving) return;
    final onSkip = widget.onSkip;
    if (onSkip == null) return;
    ref.read(pinSetupProvider.notifier).skipPinCreation();
    onSkip();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final canSkip = widget.onSkip != null;

    return Scaffold(
      appBar: canSkip
          ? null
          : AppBar(
              leading: IconButton(
                onPressed: _isSaving
                    ? null
                    : () => Navigator.of(context).maybePop(),
                tooltip: 'Back',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.arrow_back),
              ),
            ),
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
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.12,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.lock_outline,
                            color: theme.colorScheme.primary,
                            size: 26,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _isRepeatStep
                              ? 'Repeat the PIN'
                              : 'Create a 4-digit PIN',
                          style: theme.textTheme.headlineMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _isRepeatStep
                              ? 'Enter the same 4 digits to confirm'
                              : 'Use this PIN to unlock Rinde',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        PinDotsIndicator(
                          enteredCount: _enteredDigits.length,
                          isNeutral: _isSaving,
                        ),
                        const SizedBox(height: 12),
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
                        const SizedBox(height: 12),
                        PinKeypad(
                          enabled: !_isSaving,
                          canDelete: _enteredDigits.isNotEmpty,
                          backspaceKey: CreatePinScreen.backspaceKey,
                          onDigitPressed: _onDigitPressed,
                          onBackspacePressed: _onBackspacePressed,
                        ),
                        if (canSkip) ...[
                          const SizedBox(height: 16),
                          TextButton(
                            onPressed: _isSaving ? null : _onSkip,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                            ),
                            child: const Text(
                              'Skip for now',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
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
