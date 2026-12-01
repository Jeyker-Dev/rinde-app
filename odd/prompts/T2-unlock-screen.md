# Antigravity prompt — Phase 3, T2: Unlock screen and auto-lock

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

---

You are implementing task **T2** of Phase 3 in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (single user, login only; features never import each other; `domain/` is pure Dart; UI copy in English).
2. `odd/tasks/fase3-desbloqueo.md` until `## Log`. This task covers **S1**, **S2**, **S5** and **S6**. T1 (`fa8d7cf`) is done: read its `PinStore`, `pinStoreProvider` and `validatePin`; do not change them.
3. The approved design: `docs/areas/design.md` row "Desbloqueo" and the capture `docs/areas/screens/desbloqueo.png`. Its copy is in Spanish; in the app it must be English ("Hi, jeyker" becomes a neutral greeting, see below).
4. `lib/app/router.dart` (the redirect logic and `AppRoutes`) and `lib/app/app_shell.dart` (the app lifecycle observer pattern already in use).
5. `lib/features/auth/presentation/auth_providers.dart` (`authStateProvider`, `AuthStatus`).

## What to build

1. **Unlock route** `/unlock` (add to `AppRoutes`), outside the bottom navigation bar, following the Mercado tokens (`lib/core/ui/`), with 48 dp targets and text at least 12 px.
2. **Screen** `UnlockScreen`:
   - Greeting: "Welcome back" (no name, because this is a single-user app and the name is not stored).
   - A 4-dot PIN indicator.
   - A 3×4 keypad: digits 1–9, then a fingerprint key in the bottom-left (only when biometrics are available and enabled; otherwise an empty cell), 0, and a backspace key in the bottom-right. Every key is 48 dp or larger.
   - When the fourth digit is entered, verify it with `PinStore.verifyPin`. On success, leave the unlock screen. On a wrong PIN, show "Wrong PIN" inline, clear the dots, and keep the user on the screen.
   - A text button at the bottom: "Sign in with username and password". It signs out (clearing tokens and the PIN, through the existing `logout` path) and goes to `/login`.
   - No spinner; if verification is slow, show the dots as neutral.
3. **Auto-lock (S6)**: a lifecycle observer in `app_shell.dart` records the time when the app goes to the background (`AppLifecycleState.paused` or `hidden`). On resume, if the elapsed time is at least the configured timeout, redirect to `/unlock`. The default timeout is zero (lock immediately). Store the timeout as a constant in `core/` or `features/auth/domain/` (pure Dart, no Flutter import) and read it through a provider. Do not add a settings screen in this task.
4. **Redirect**: when a PIN exists (`PinStore.hasPin()` is true) and the app is locked, the router redirects every authenticated route to `/unlock`. Without a PIN, the router behaves as before. The lock state lives in a Riverpod notifier, not in the widget tree.
5. **No Drift access** for the PIN and no logging of PIN values, ever.

## Tests (write them first and watch them fail)

1. Unit tests for the lock state notifier: locks on background past the timeout, does not lock before it, locks immediately when the timeout is zero, and does not lock when no PIN exists.
2. Widget tests for `UnlockScreen` with a fake `PinStore`:
   - entering the correct 4 digits leaves the screen;
   - a wrong PIN shows "Wrong PIN" and clears the dots;
   - backspace removes the last digit;
   - "Sign in with username and password" calls the logout path and navigates to `/login`;
   - renders at 360 dp with 2.0 text scale with no overflow.
3. Router test: an authenticated user with a locked session is redirected to `/unlock`, and an unlocked user is not.
4. `test/architecture/layer_dependencies_test.dart` still passes.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- Do not add dependencies. The fingerprint key uses `local_auth` only if it is already in `pubspec.yaml`; if it is not, leave the fingerprint key out, implement it in T3, and say so in your reply.
- Commit on `feat/expenses`: title `feat(auth): add the unlock screen and auto-lock`, with a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tail of `flutter analyze` and `flutter test`, which specs you covered (S1, S2, S5, S6), whether the fingerprint key was left out, and anything you could not do.
