# Antigravity prompt — Phase 3, T3: Fingerprint unlock

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

---

You are implementing task **T3** of Phase 3 in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (single user, login only; features never import each other; `domain/` is pure Dart; never use `double`; UI copy in English).
2. `odd/tasks/fase3-desbloqueo.md` until `## Log`. This task covers **S7**. T1 (`fa8d7cf`) and T2 (`34b5c8a`) are done; read `UnlockScreen`, its keypad (the bottom-left cell is empty until this task), `LockStateNotifier` and `lock_providers.dart`, and do not change their behavior.
3. `pubspec.yaml`: `local_auth` is approved by the user (S7) and is the only new dependency for this task. Add it with `flutter pub add local_auth`.

## What to build

1. **Dependency**: add `local_auth` with `flutter pub add local_auth`. Commit `pubspec.yaml` and `pubspec.lock` in the same commit as the code.
2. **Android setup** (required by `local_auth`): the `MainActivity` must extend `FlutterFragmentActivity` instead of `FlutterActivity`, and `android/app/src/main/AndroidManifest.xml` needs the `USE_BIOMETRIC` permission. Check the package's README for the exact current requirements and apply them; state in your reply exactly what you changed in `android/`.
3. **Domain**: a pure-Dart `BiometricAuthenticator` interface in `features/auth/domain/` with `Future<bool> isAvailable()` and `Future<bool> authenticate()`. No `local_auth` import in `domain/`.
4. **Data**: `LocalAuthBiometricAuthenticator` in `features/auth/data/`, wrapping `LocalAuthentication`. It returns `false` on any `PlatformException` or when biometrics are not enrolled; it never throws to the UI for expected failures. Unexpected errors are reported with `FlutterError.reportError`, following the project's error-handling rules.
5. **Provider**: `biometricAuthenticatorProvider` in the auth providers file.
6. **Unlock screen**: the bottom-left key shows the fingerprint icon only when `isAvailable()` is true; otherwise it stays empty. Tapping it calls `authenticate()`. On success, unlock exactly as a correct PIN does (through the same `LockStateNotifier` path). On failure or cancel, stay on the screen with no error message; the user can still type the PIN.
7. **Fallback**: after three failed biometric attempts in a row, hide the fingerprint key until the next app launch or until the user types the PIN successfully. The counter lives in the lock state, not in the widget.
8. **Secrets**: no PIN or biometric data is stored or logged.

## Tests (write them first and watch them fail)

1. Domain or notifier unit tests with a fake `BiometricAuthenticator`:
   - the fingerprint key is shown only when available;
   - a successful authentication unlocks the app;
   - a cancel or failure keeps the app locked and shows no error;
   - the key is hidden after three consecutive failures and comes back after a correct PIN.
2. Data test for `LocalAuthBiometricAuthenticator`: a `PlatformException` from `local_auth` returns `false` (use a fake platform or a wrapper that can be stubbed; do not hit the real platform channel in unit tests).
3. Widget test: the unlock screen at 360 dp with 2.0 text scale still shows the keypad without overflow, with the fingerprint key present and with it absent.
4. `test/architecture/layer_dependencies_test.dart` still passes; `domain/` has no `local_auth` import.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No dependencies other than `local_auth`.
- Commit on `feat/expenses`: title `feat(auth): unlock with fingerprint through local_auth`, with a body explaining what changed and why, including the Android changes. No `Co-Authored-By` line.
- Reply with the commit hash, the files (including every `android/` change), the output tail of `flutter analyze` and `flutter test`, which specs you covered (S7), and anything you could not do. Say clearly if you could not test biometrics on a real device.
