# Antigravity prompt — Phase 3 (2/3), T1: goals in Drift and sync

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

Prerequisite: T0 and T0b are merged into the `ahorra-api` branch `feat/goal-kind` and the API returns `kind` in `GoalOut` and `SyncGoal`. Do not start until that is confirmed.

---

You are implementing task **T1** of Phase 3 (goals) in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (offline-first: the UI reads only from Drift; writes go to Drift first, then to `core/sync`; features never import each other; `domain/` is pure Dart; every money amount stores its currency and the exchange rate in effect; never `double` for money; generated files are never edited by hand).
2. `docs/areas/database.md` and `docs/decisions/ADR-011-client-sync-protocol.md`.
3. `odd/tasks/fase3-metas.md` in this repo until `## Log`. This task covers **S4**, **S5**, **S7** and **S8**. Read L3 and L4 (goals have `kind` `savings` or `investment`, and existing goals are `savings`).
4. The expenses module, which is the pattern to follow: `lib/features/expenses/` (its Drift table, DAO or repository, and sync handlers), and `lib/core/sync/` (how handlers are registered and how the cursor is applied).
5. The API contract in `~/Work/ahorra-api/src/app/goals/schemas.py` and `~/Work/ahorra-api/src/app/sync/schemas.py` (`SyncGoal`, `SyncGoalContribution`), on branch `feat/goal-kind`.

## What to build

1. **Drift tables** in `lib/features/goals/data/` (or the location the expenses feature uses):
   - `goals`: `id` (text, PK, UUID), `name`, `kind` (`savings` or `investment`), `target_usd` (stored as text or integer cents, never `double`; follow the expenses money convention), `target_date` (nullable), `note` (nullable), `archived_at` and `deleted_at` (nullable, as the API has them), `created_at`, `updated_at`.
   - `goal_contributions`: `id`, `goal_id`, `kind` (`deposit` only in this phase), `amount` (same money convention), `currency` (`usd` or `ves`), `contributed_on`, `note` (nullable), `bcv_rate_value`, `bcv_rate_date`, `usdt_rate_value`, `usdt_rate_date` (the rates stored when the contribution was recorded; history is never recalculated), `deleted_at` (nullable), `created_at`, `updated_at`.
   - Bump `schemaVersion` and write the Drift migration step. Do not reuse or edit the old schema steps.
2. **Sync handlers** for goals and goal contributions, registered the same way as expenses in `core/sync`. Read `kind` from the API (`SyncGoal`). Apply the cursor the same way expenses do. A goal that arrives without `kind` must fail the parse with a clear error, not default silently.
3. **Repository** that reads goals and contributions from Drift only, and writes to Drift first and then enqueues the write for sync (the same path expenses use). This task does not add UI.
4. **Domain** in `lib/features/goals/domain/`: `GoalKind` (`savings`, `investment`), `Goal`, `GoalContribution`, with validation of name length and positive amounts. Pure Dart, no Flutter, Drift, or HTTP imports.

## Tests (write them first and watch them fail)

1. Domain: a goal with `kind` `savings` and one with `investment` are valid; an unknown kind is rejected; a non-positive contribution amount is rejected.
2. Drift: creating a goal and a contribution writes both rows and enqueues sync; the contribution keeps the rates given at the time, even if rates change later.
3. Sync: a `SyncGoal` payload with `kind` is applied to Drift; a payload without `kind` fails with a clear error.
4. Migration: opening a database at the previous `schemaVersion` migrates to the new one without losing expense data.
5. The existing expenses and sync tests still pass.
6. `test/architecture/layer_dependencies_test.dart` still passes, and goals does not import other features.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Run `dart run build_runner build --delete-conflicting-outputs` to regenerate Drift code; never edit `*.g.dart` by hand.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No new dependencies.
- Commit on `feat/expenses`: title `feat(goals): add goal tables and sync to Drift`, with a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tails of `flutter analyze` and `flutter test`, which specs you covered (S4, S5, S7, S8), and anything you could not do.
