# Antigravity prompt — Phase 3 (2/3), T4: create a goal

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

Prerequisite: T3 is on `HEAD` (`997caa3`, docs `cba86be`) and `flutter analyze` and `flutter test` are green.

---

You are implementing task **T4** of Phase 3 (goals) in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md`: UI copy and code in English; offline-first (UI reads only from Drift, writes go to Drift first and then to `core/sync`); features never import each other; `domain/` is pure Dart; never `double` for money.
2. `odd/tasks/fase3-metas.md` until `## Log`. This task covers **S2** (the "+ New goal" and "Create goal" buttons), **S3** (create only, no edit or archive), **S5** (the goal fields the API takes) and **S7** (`kind` is required and chosen at creation).
3. `docs/areas/design.md` (Metas rows) and `docs/areas/stitch-design.md`. Use the existing app form patterns for layout and validation; find them in `lib/features/expenses/presentation/` (the expense create or edit screen) and reuse the same widgets and spacing.
4. T1 and T3 code: `lib/features/goals/domain/goal.dart` (`GoalKind`, `Goal`), `goal_rules.dart` and `goal_errors.dart` (name, target, and note validation already exist), `lib/features/goals/domain/goals_repository.dart` (`createGoal` already exists; do not change its contract), `lib/features/goals/data/drift_goals_repository.dart`, and `lib/features/goals/presentation/goals_screen.dart` (the "New goal" and "Create goal" buttons are rendered but disabled, through the `onCreateGoal` callback).
5. `lib/app/router.dart`: the `/goals` route and `_GoalsContainer`. The goals screen receives `onCreateGoal` but the router does not pass it yet.

## Copy (English)

| Element | Text |
|---|---|
| Screen title | New goal |
| Name field label | Name |
| Kind field label | Type |
| Kind options | Savings / Investment |
| Target field label | Target (USD) |
| Target date field label | Target date (optional) |
| Note field label | Note (optional) |
| Save button | Save goal |
| Cancel | Cancel |

Validation messages come from the domain exceptions in `goal_errors.dart`. Map each one to a short English message in the presentation layer. Do not log user input.

## What to build

1. **Create goal screen** in `lib/features/goals/presentation/`, opened from both "New goal" and "Create goal" on the goals screen. Route it under `/goals` (for example `/goals/new`) and add it to `lib/app/router.dart`. Pass `onCreateGoal` through `_GoalsContainer` so the buttons become enabled. Use the existing route and navigation style.
2. **Fields**: name (required), type (required; `Savings` or `Investment`, no default selected, so the user must choose), target in USD (required, positive, decimal, parsed to `Decimal`, never `double`), target date (optional, date picker), note (optional). No currency selector: goals target USD.
3. **Save**: call `GoalsRepository.createGoal` through a Riverpod notifier or controller in `goals_providers.dart`. The write goes to Drift and is queued for sync by the repository; the screen must not call the API directly. On success, pop back to the goals list, which updates from the Drift stream.
4. **Validation**: show domain errors inline next to the field. Disable Save while saving. Save with an invalid form does nothing except show the errors.
5. **States**: idle, saving, error on save (short message, nothing sensitive logged), success.
6. **Layout**: renders at 360 dp width with 2.0 text scale without overflow. Use the theme and `ahorraColors`; no hard-coded colors. Keyboard must not cover the Save button (scroll view or equivalent).
7. **No changes** to the goals list layout, `GoalProgressCard`, or contribution buttons. "Add contribution" stays disabled until T5.

## Tests (write them first and watch them fail)

1. Tapping "Create goal" or "New goal" opens the form (widget test).
2. Saving with an empty name, no type selected, or a non-positive target shows the matching inline error and writes nothing.
3. A valid form calls `createGoal` once with the exact name, kind, `Decimal` target, date, and note, and returns to the list.
4. A saved `savings` goal appears under the Savings section and a saved `investment` goal under Investment (use the Drift repository test database; no mocks of the database).
5. Save failure shows the error message and keeps the typed values.
6. The form renders at 360 dp with 2.0 text scale without overflow.
7. `test/architecture/layer_dependencies_test.dart` still passes; `features/goals` does not import `features/rates` or any other feature.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- If any Drift code changed (it should not), run `dart run build_runner build --delete-conflicting-outputs`; never edit `*.g.dart` by hand.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No new dependencies.
- Commit on `feat/expenses`: title `feat(goals): create goals from a form`, with a body (prose, wrapped near 72 characters) explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tails of `flutter analyze` and `flutter test`, which specs you covered (S2, S3, S5, S7), and anything you could not do.
