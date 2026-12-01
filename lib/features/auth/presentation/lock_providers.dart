import 'package:ahorra_app/features/auth/domain/lock_rules.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Injectable clock for measuring elapsed background time before auto-locking.
final authClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Background duration required before auto-locking on resume.
final autoLockTimeoutProvider = Provider<Duration>(
  (ref) => defaultAutoLockTimeout,
);

/// Tracks consecutive failed biometric unlock attempts in the current session.
class BiometricFailuresNotifier extends Notifier<int> {
  @override
  int build() {
    ref.watch(authStateProvider.select((state) => state.value));
    return 0;
  }

  void increment() {
    state = state + 1;
  }

  void reset() {
    state = 0;
  }
}

final biometricFailuresProvider =
    NotifierProvider<BiometricFailuresNotifier, int>(
      BiometricFailuresNotifier.new,
    );

/// Tracks consecutive wrong PIN attempts in memory for the active lock session (S15).
class WrongPinAttemptsNotifier extends Notifier<int> {
  @override
  int build() {
    ref.watch(authStateProvider.select((state) => state.value));
    ref.watch(signedInInteractivelyProvider);
    return 0;
  }

  void increment() {
    state = state + 1;
  }

  void reset() {
    state = 0;
  }
}

final wrongPinAttemptsProvider =
    NotifierProvider<WrongPinAttemptsNotifier, int>(
      WrongPinAttemptsNotifier.new,
    );

/// Whether the fingerprint unlock key should be shown on [UnlockScreen].
final biometricUnlockAvailableProvider = FutureProvider<bool>((ref) async {
  final failures = ref.watch(biometricFailuresProvider);
  if (failures >= maxBiometricFailures) {
    return false;
  }
  return ref.watch(biometricAuthenticatorProvider).isAvailable();
});

/// Whether a local 4-digit unlock PIN is currently stored on the device.
final hasPinProvider = FutureProvider<bool>((ref) {
  ref.watch(authStateProvider.select((state) => state.value));
  return ref.read(pinStoreProvider).hasPin();
});

/// Whether the router should prompt the user to create a PIN once after login (S9).
class PostLoginPinPromptNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final authStatus = ref.watch(
      authStateProvider.select((state) => state.value),
    );
    final signedInInteractively = ref.watch(signedInInteractivelyProvider);
    if (authStatus != AuthStatus.authenticated || !signedInInteractively) {
      return false;
    }
    final hasPin = await ref.read(pinStoreProvider).hasPin();
    return !hasPin;
  }

  /// Dismisses the post-login PIN prompt for the remainder of this session.
  void dismiss() {
    state = const AsyncData(false);
  }
}

final createPinPromptProvider =
    AsyncNotifierProvider<PostLoginPinPromptNotifier, bool>(
      PostLoginPinPromptNotifier.new,
    );

/// Coordinates saving or skipping local PIN setup without coupling screens to [PinStore].
class PinSetupNotifier extends Notifier<void> {
  @override
  void build() {}

  Future<void> savePin(String pin) async {
    await ref.read(pinStoreProvider).setPin(pin);
    ref.read(createPinPromptProvider.notifier).dismiss();
    ref.invalidate(hasPinProvider);
    ref.read(lockStateProvider.notifier).unlock();
  }

  void skipPinCreation() {
    ref.read(createPinPromptProvider.notifier).dismiss();
  }
}

final pinSetupProvider = NotifierProvider<PinSetupNotifier, void>(
  PinSetupNotifier.new,
);

/// Holds whether the authenticated session is currently locked behind the local PIN.
class LockStateNotifier extends AsyncNotifier<bool> {
  DateTime? _backgroundedAt;

  @override
  Future<bool> build() async {
    final authStatus = ref.watch(
      authStateProvider.select((state) => state.value),
    );
    final signedInInteractively = ref.watch(signedInInteractivelyProvider);
    if (authStatus != AuthStatus.authenticated || signedInInteractively) {
      _backgroundedAt = null;
      return false;
    }
    return ref.read(pinStoreProvider).hasPin();
  }

  /// Records when the app entered the background (`paused` or `hidden`).
  void onAppBackgrounded() {
    _backgroundedAt ??= ref.read(authClockProvider)();
  }

  /// Locks the session on resume if a PIN is configured and the timeout elapsed.
  Future<void> onAppResumed() async {
    final backgroundedAt = _backgroundedAt;
    _backgroundedAt = null;
    if (backgroundedAt == null) {
      return;
    }

    final hasPin = await ref.read(pinStoreProvider).hasPin();
    if (!hasPin) {
      state = const AsyncData(false);
      return;
    }

    final resumedAt = ref.read(authClockProvider)();
    final timeout = ref.read(autoLockTimeoutProvider);
    if (shouldLockAfterBackground(
      backgroundedAt: backgroundedAt,
      resumedAt: resumedAt,
      timeout: timeout,
    )) {
      state = const AsyncData(true);
    }
  }

  /// Verifies [pin] against [PinStore], unlocking on match or counting a failure.
  Future<bool> unlockWithPin(String pin) async {
    if (ref.read(wrongPinAttemptsProvider) >= maxWrongPinAttempts) {
      return false;
    }

    final isMatch = await ref.read(pinStoreProvider).verifyPin(pin);
    if (isMatch) {
      unlock();
      return true;
    }

    ref.read(wrongPinAttemptsProvider.notifier).increment();
    return false;
  }

  /// Attempts biometric authentication, unlocking on success or recording a failure.
  Future<bool> unlockWithBiometrics() async {
    final failures = ref.read(biometricFailuresProvider);
    if (failures >= maxBiometricFailures) {
      return false;
    }

    final authenticated = await ref
        .read(biometricAuthenticatorProvider)
        .authenticate();
    if (authenticated) {
      unlock();
      return true;
    }

    ref.read(biometricFailuresProvider.notifier).increment();
    return false;
  }

  /// Marks the session unlocked after a successful PIN or biometric verification.
  void unlock() {
    _backgroundedAt = null;
    ref.read(biometricFailuresProvider.notifier).reset();
    ref.read(wrongPinAttemptsProvider.notifier).reset();
    state = const AsyncData(false);
  }
}

final lockStateProvider = AsyncNotifierProvider<LockStateNotifier, bool>(
  LockStateNotifier.new,
);
