# Antigravity prompt — Phase 3 (2/3), T2: goal progress in the domain

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

Prerequisite: T1 is committed (`6156cff`, docs `bec44aa`) and `flutter analyze` and `flutter test` are green on `HEAD`.

---

You are implementing task **T2** of Phase 3 (goals) in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md`: `domain/` is pure Dart (no Flutter, Drift, or HTTP imports); never `double` for money; history is never recalculated; features never import each other.
2. `odd/tasks/fase3-metas.md` until `## Log`. This task covers **S4**, **S2** (the progress data shown in the Metas cards), and **S7** (progress is the same for both kinds, savings and investment).
3. The domain files from T1: `lib/features/goals/domain/goal.dart`, `goal_contribution.dart`, `goal_rules.dart`, `goal_errors.dart`.
4. The API's rules, which the app must mirror, in `~/Work/ahorra-api/src/app/goals/service.py` (`_build_progress`) and `src/app/goals/repository.py` (`sum_saved_usd_by_goal_ids`). Use them as the reference, not as code to copy.

## Rules the app must mirror from the API

- A contribution's USD value is `amount` when `currency` is `usd`. When `currency` is `ves`, it is `amount / bcv_rate_value`, using the BCV rate stored on that contribution.
- A withdrawal subtracts. In this phase only deposits are recorded, but the sum must still handle a withdrawal correctly if one is ever present.
- Deleted contributions (`deleted_at` set) are excluded.
- `saved_usd` is the sum of those USD values, rounded to 2 decimals.
- `remaining_usd` is `max(target_usd - saved_usd, 0)`.
- `percent` is `saved_usd / target_usd * 100`, rounded to 2 decimals with half-even rounding. `target_usd` must be greater than zero (already enforced by T1 validation; assert it here too).
- `reached` is `saved_usd >= target_usd`.
- Equivalents in Bs at today's rates are `saved_usd * rate` and `remaining_usd * rate`, rounded to 2 decimals. The BCV and USDT rates come in as parameters, because the rates live in another feature and features cannot import each other. If a rate is missing, the equivalents are null, not zero.

## What to build

1. `lib/features/goals/domain/goal_progress.dart`: a `GoalProgress` value object with the fields above, and a pure function `computeGoalProgress(Goal goal, List<GoalContribution> contributions, {Decimal? bcvRate, Decimal? usdtRate})` (or the equivalent in this codebase's style). Keep it side-effect free.
2. Money math uses the same decimal type that T1 used for `target_usd` (`DecimalTextConverter` and its decimal representation). No `double` anywhere in this file.
3. Add a value object for the progress of a goal list item if the cards need it (`GoalWithProgress`), but do not add any UI.
4. Do not read Drift or call the rates repository from this task. Pure inputs only.

## Tests (write them first and watch them fail)

1. A USD deposit of 100 on a target of 400 gives `saved_usd` 100, `remaining_usd` 300, `percent` 25.00, `reached` false.
2. A Bs deposit of 1,000 recorded with BCV rate 50 counts as `saved_usd` 20.00, using the stored rate, not today's rate.
3. Two contributions with different stored BCV rates each keep their own USD value.
4. A deleted contribution is excluded.
5. Reaching the target gives `reached` true and `remaining_usd` 0.00; going over the target keeps `remaining_usd` at 0.00 and `percent` above 100.
6. Percent rounding: 1 of 3 gives 33.33; 2 of 3 gives 66.67 (half-even).
7. Bs equivalents: with rates passed, `saved_ves_bcv` and `saved_ves_usdt` are computed; with no rates, they are null.
8. `test/architecture/layer_dependencies_test.dart` still passes; the new file imports nothing from Flutter, Drift, or HTTP.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No new dependencies.
- Commit on `feat/expenses`: title `feat(goals): compute goal progress in the domain`, with a body explaining what changed and why (progress mirrors the API rules, and Bs equivalents use the rates passed in). No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tails of `flutter analyze` and `flutter test`, which specs you covered (S4, S2, S7), and anything you could not do.
