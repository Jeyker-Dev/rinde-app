/// Default delay before auto-locking after the app moves to the background.
const Duration defaultAutoLockTimeout = Duration.zero;

/// Maximum consecutive failed biometric attempts before hiding fingerprint unlock.
const int maxBiometricFailures = 3;

/// Maximum consecutive wrong PIN attempts before requiring password login.
const int maxWrongPinAttempts = 5;

/// Returns `true` when [resumedAt] is at least [timeout] after [backgroundedAt].
bool shouldLockAfterBackground({
  required DateTime? backgroundedAt,
  required DateTime resumedAt,
  required Duration timeout,
}) {
  if (backgroundedAt == null) {
    return false;
  }
  if (timeout <= Duration.zero) {
    return true;
  }
  return resumedAt.difference(backgroundedAt) >= timeout;
}
