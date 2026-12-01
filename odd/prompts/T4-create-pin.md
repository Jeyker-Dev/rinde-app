# Antigravity prompt — Phase 3, T4: Create PIN after login and in settings

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

---

You are implementing task **T4** of Phase 3 in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (single user, login only; features never import each other; `domain/` is pure Dart; UI copy in English).
2. `odd/tasks/fase3-desbloqueo.md` until `## Log`. This task covers **S9** and **S10**. Read entry L8 and do not change any other spec.
3. The existing pieces you must reuse, not rewrite:
   - `lib/features/auth/domain/pin_store.dart`, `pin_rules.dart` (`validatePin`), and `lib/features/auth/data/secure_storage_pin_store.dart`: `setPin`, `hasPin`, `clearPin`.
   - `lib/features/auth/presentation/lock_providers.dart` and `unlock_screen.dart`: the keypad and the 4-dot indicator. Reuse the keypad widget; do not write a second one.
   - `lib/app/router.dart` (`AppRoutes`, redirects) and `lib/features/auth/presentation/auth_providers.dart` (`authStateProvider`, `pinStoreProvider`).
   - `lib/features/auth/presentation/login_screen.dart`: the login flow that must now lead to the PIN step.

## What to build

1. **Create PIN screen** `CreatePinScreen` (route `/create-pin`, outside the bottom navigation bar):
   - Step 1: "Create a 4-digit PIN" with the keypad and 4-dot indicator (reuse the unlock keypad).
   - Step 2: "Repeat the PIN". If it does not match, show "PINs don't match" inline, clear the dots, and go back to step 1. No spinner.
   - On a match, call `PinStore.setPin` through a notifier, then go to the Home route.
   - A text button at the bottom: "Skip for now". It goes to Home without a PIN; the app stays unlocked.
2. **After login (S9)**: when the user logs in successfully and `hasPin()` is false, redirect to `/create-pin` once, before Home. The router decides this, not the login screen. If the user skips, do not ask again in the same session; the next login asks again.
3. **Settings entry (S10)**: add a settings entry reachable from Home (for example a tappable row or an icon in the app bar). The app has no settings screen yet: create a minimal `SettingsScreen` (route `/settings`) with a single row. Its label is "Create PIN" when `hasPin()` is false, and "Change PIN" when it is true. "Change PIN" opens the same `CreatePinScreen` and replaces the stored PIN after the two steps match. If you cannot place the entry without changing the Home layout, state the chosen place in your reply.
4. **Logout**: unchanged; the existing logout clears the PIN (T1). After a new login, the create-PIN step appears again if no PIN exists.
5. **No PIN values in logs, no PIN in Drift, no plain text anywhere.**

## Tests (write them first and watch them fail)

1. Create-PIN flow with a fake `PinStore`:
   - mismatched repeat shows "PINs don't match" and returns to step 1;
   - matching PIN calls `setPin` once with the exact 4 digits and goes to Home;
   - "Skip for now" does not call `setPin` and goes to Home.
2. Router: after a successful login with no PIN, the first destination is `/create-pin`; with a PIN, it is Home; after "Skip for now", the next navigation in the same session does not return to `/create-pin`.
3. Settings: the row reads "Create PIN" without a PIN and "Change PIN" with one; "Change PIN" replaces the stored PIN only after the two steps match.
4. Screen renders at 360 dp with 2.0 text scale without overflow (create-PIN and settings).
5. `test/architecture/layer_dependencies_test.dart` still passes.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No new dependencies.
- Commit on `feat/expenses`: title `feat(auth): create the PIN after login and in settings`, with a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tail of `flutter analyze` and `flutter test`, which specs you covered (S9, S10), where the settings entry was placed, and anything you could not do.
