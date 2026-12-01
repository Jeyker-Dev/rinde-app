# Antigravity prompt — Phase 3, T7: Remove the Home sign-out menu item

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

---

You are implementing task **T7** of Phase 3 in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (UI copy in English; features never import each other).
2. `odd/tasks/fase3-desbloqueo.md` until `## Log`. This task covers **S14**. Read L13 for the finding.
3. `lib/features/home/presentation/home_screen.dart` (the account menu with the "Sign out" item, around line 64) and the Home tests in `test/features/home/`.
4. `lib/features/settings/presentation/settings_screen.dart` and `lib/app/router.dart` (`_SettingsContainer`), where the "Log out" row already lives.

## The bug

Home has an account menu with a "Sign out" item (inherited from Phase 1). It calls `signOut()`, which clears the stored PIN. S14 says that logging out with PIN removal happens only from Settings, so this menu item breaks that rule.

## What to build

1. Remove the "Sign out" item from the Home account menu, and the callback that wires it. If the account menu has no other items left, remove the menu button too.
2. Keep the Settings "Log out" row as the only logout path. Do not add any other logout entry.
3. Do not change `signOut()`, `logout()`, or the unlock screen.
4. Remove or update any Home widget test that expects the "Sign out" item. Do not delete tests for other Home behavior.

## Tests

1. Home does not show a "Sign out" item in its account menu (or the menu is gone entirely, if it had only that item).
2. Settings still shows "Log out" and it still works (the existing Settings tests must keep passing).
3. `test/architecture/layer_dependencies_test.dart` still passes.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you change; do not run `dart format` on the whole repo.
- No new dependencies.
- Commit on `feat/expenses`: title `fix(home): remove the sign-out item that clears the PIN`, with a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tail of `flutter analyze` and `flutter test`, and whether the account menu was removed entirely or kept with other items.
