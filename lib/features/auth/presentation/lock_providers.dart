import 'package:ahorra_app/features/auth/domain/lock_rules.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Injectable clock for measuring elapsed background time before auto-locking.
final authClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Background duration required before auto-locking on resume.
final autoLockTimeoutProvider = Provider<Duration>(
  (ref) => defaultAutoLockTimeout,
);

/// Holds whether the authenticated session is currently locked behind the local PIN.
class LockStateNotifier extends AsyncNotifier<bool> {
  DateTime? _backgroundedAt;

  @override
  Future<bool> build() async {
    final authStatus = ref.watch(authStateProvider).value;
    if (authStatus != AuthStatus.authenticated) {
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

  /// Marks the session unlocked after a successful PIN verification.
  void unlock() {
    _backgroundedAt = null;
    state = const AsyncData(false);
  }
}

final lockStateProvider = AsyncNotifierProvider<LockStateNotifier, bool>(
  LockStateNotifier.new,
);
