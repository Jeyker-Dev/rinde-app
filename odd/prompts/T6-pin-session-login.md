# Antigravity prompt — Phase 3, T6: PIN unlocks the saved session

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

---

You are implementing task **T6** of Phase 3 in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (single user, login only; features never import each other; `domain/` is pure Dart; UI copy in English).
2. `odd/tasks/fase3-desbloqueo.md` until `## Log`. This task covers **S12**, **S13**, **S14** and **S15**. S8 is superseded: do not implement it. Read L11.
3. `lib/features/auth/presentation/unlock_screen.dart` (its "Sign in with username and password" button calls `_signOut`), `lib/features/auth/presentation/auth_providers.dart` (`AuthStateNotifier.signOut`, `markUnauthenticated`), `lib/features/auth/presentation/lock_providers.dart` (`LockStateNotifier`, `PostLoginPinPromptNotifier`, `PinSetupNotifier`), `lib/features/auth/data/remote_auth_repository.dart` (`logout` clears tokens and the PIN; `refreshTokens`), and `lib/app/router.dart`.

## What to build

1. **Open with PIN (S12).** When the app starts with saved tokens and a PIN, the router sends the user to `/unlock`. It must not show the login screen. This already happens when the tokens are valid; verify it and make sure a stored PIN never gets cleared on app start.
2. **Fallback button does not clear anything (S13).** "Sign in with username and password" on the unlock screen navigates to `/login` only. It does not call `logout`, does not clear tokens, and does not clear the PIN. After a successful login, the existing PIN is kept, and the post-login create-PIN prompt does not appear when a PIN already exists (`PostLoginPinPromptNotifier` already checks this; verify with a test).
3. **Settings logout clears everything (S14).** Add a "Log out" row to `SettingsScreen` (below "Create PIN" / "Change PIN"). Confirm with a simple dialog before acting: title "Log out?", body "This removes your saved session and PIN.", buttons "Cancel" and "Log out". On confirm, call the existing `logout` (clears tokens and PIN) and go to `/login`. This is the only place where the PIN is cleared.
4. **Too many wrong PINs (S15, assumption to confirm).** Count consecutive wrong PINs in the lock state (in memory, not in storage). After 5 wrong PINs, show "Too many attempts. Sign in with your username and password." and make the username and password button the only option. A correct login through that button resets the counter and keeps the PIN. Put the limit (5) in a named constant in `lib/features/auth/domain/`, not inline in the widget. Do not clear the PIN here.
5. **Token expiry.** If refresh fails and the session ends, the app goes to `/login` as it does today. Do not clear the PIN in that path; the user returns to the PIN after logging in again.
6. **No PIN values in logs, no PIN in Drift, no plain text anywhere.**

## Tests (write them first and watch them fail)

1. Startup with tokens and a PIN goes to `/unlock`, not `/login`.
2. The fallback button goes to `/login` and leaves tokens and PIN untouched (fake `PinStore` and fake token store; assert `clearPin` and `clear` are not called).
3. After a successful login with a PIN already stored, the create-PIN prompt does not appear.
4. Settings "Log out" shows the confirmation; "Cancel" does nothing; "Log out" calls `logout` once and goes to `/login`.
5. Five consecutive wrong PINs show the limit message and hide the PIN keypad; a correct login through the fallback resets the counter.
6. Token expiry leaves the PIN stored.
7. The existing tests for S9, S10 and S11 still pass.
8. `test/architecture/layer_dependencies_test.dart` still passes.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No new dependencies.
- Commit on `feat/expenses`: title `feat(auth): unlock the saved session with the PIN`, with a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tail of `flutter analyze` and `flutter test`, which specs you covered (S12 to S15), which constant holds the 5-attempt limit, and anything you could not do.
