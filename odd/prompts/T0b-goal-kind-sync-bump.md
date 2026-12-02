# Antigravity prompt — Phase 3 (2/3), T0b: make existing goals sync again with kind

Copy everything below the line into Antigravity, with the workspace open at the root of the `ahorra-api` repo on branch `feat/goal-kind`.

---

You are fixing a gap in task **T0** of Phase 3 (goals) in `ahorra-api` (FastAPI, Python 3.13, SQLAlchemy 2.0 async, Alembic). Work only on branch `feat/goal-kind`; do not push, do not merge, do not touch `main`.

## Read first (in this order)

1. `AGENTS.md` (every schema change is an Alembic migration; never call `datetime.now()` in domain or services).
2. `~/Work/rinde/odd/tasks/fase3-metas.md` until `## Log`. This task covers **S9** and the decision in L5.
3. `migrations/versions/4f6219ffb698_add_kind_to_goals.py` (the migration from commit `7c3018d`).
4. `src/app/sync/service.py` (the incremental cursor reads rows by `updated_at`) and `src/app/goals/repository.py` (`list_goals_changed_between`, around line 164).

## The gap

The migration backfills `kind = 'savings'` for existing goals but does not change `updated_at`. The sync endpoint returns goals whose `updated_at` is after the client's cursor. A client that already synced an existing goal will never receive its new `kind`, so the app cannot separate savings goals from investment goals.

## What to build

1. In the same migration, after the backfill and before `NOT NULL`, bump `updated_at` on the rows that were backfilled, so the sync cursor picks them up:
   `UPDATE goals SET updated_at = now() WHERE kind = 'savings'`
   Use SQL `now()` in the migration. Do not use Python `datetime.now()`.
   Do not change any other column or any other table.
2. Keep the downgrade as it is. Bumping `updated_at` is not reversed; state that in the migration docstring in one sentence.
3. Update `docs/areas/database.md` or `docs/changelog.md` (Spanish) only if the note about migration behavior fits there. One short line is enough.

## Tests (write them first and watch them fail)

1. Migration test: a goal inserted before the migration with `updated_at` in the past, after `upgrade head` has `updated_at` later than before, and `kind = 'savings'`.
2. Sync test: a client whose cursor is set to just before the migration receives the existing goal with `kind`.
3. Existing goal and sync tests still pass.

## Done when

- `uv run pytest` is all green, `uv run ruff format --check . && uv run ruff check .` passes, and `uv run mypy` passes.
- `uv run alembic upgrade head` and `downgrade -1` and `upgrade head` all work against a local Postgres (`docker compose up -d db`).
- Commit on `feat/goal-kind`: title `fix(goals): bump updated_at when backfilling goal kind`, with a body explaining why the sync needs it. Amend nothing that is already pushed; this is a new commit. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tails of pytest, ruff, mypy and the alembic runs, which specs you covered (S9), and anything you could not do.
