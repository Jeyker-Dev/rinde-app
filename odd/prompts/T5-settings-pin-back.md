# Antigravity prompt — Phase 3, T5: Settings PIN screen without skip

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

---

You are implementing task **T5** of Phase 3 in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (UI copy in English; features never import each other; no flag parameters in new APIs, per the project's clean-code rules).
2. `odd/tasks/fase3-desbloqueo.md` until `## Log`. This task covers **S11**. Read L10 for the bug report.
3. `lib/features/auth/presentation/create_pin_screen.dart` (the `onFinished` callback and `_onSkip`), `lib/features/settings/presentation/settings_screen.dart`, and the `/create-pin` and `/settings` routes in `lib/app/router.dart`.

## The bug

From Settings, "Create PIN" or "Change PIN" opens `CreatePinScreen`, and that screen shows "Skip for now". Skipping there is wrong: it should return to Settings. Skip belongs only to the step after login.

## What to build

1. The skip action is offered only in the post-login flow. Model that with an optional `onSkip` on `CreatePinScreen`: the post-login route passes it, and the settings route does not. Do not add a boolean flag parameter.
2. In the settings flow, the screen shows a back button (48 dp, tooltip "Back") instead of "Skip for now", and it returns to `/settings` without saving anything.
3. Keep the post-login flow exactly as it is: "Skip for now" still works there and goes to Home.
4. After a successful save from Settings, return to `/settings` (not Home), so the row can show "Change PIN". Keep the post-login save going to Home.
5. Do not change the PIN storage, the unlock flow, or the logout behavior.

## Tests (write them first and watch them fail)

1. `CreatePinScreen` without `onSkip`: no "Skip for now" text is shown; the back button is shown.
2. `CreatePinScreen` with `onSkip`: "Skip for now" is shown and calls `onSkip`.
3. Router: opening "Create PIN" from `/settings` and tapping back returns to `/settings` and does not call `setPin`.
4. Router: after a successful save from `/settings`, the destination is `/settings`; after a save from the post-login flow, it is Home.
5. The existing create-PIN tests for the post-login flow still pass.
6. `test/architecture/layer_dependencies_test.dart` still passes.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No new dependencies.
- Commit on `feat/expenses`: title `fix(auth): hide skip on the settings PIN screen`, with a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tail of `flutter analyze` and `flutter test`, which specs you covered (S11), and anything you could not do.
