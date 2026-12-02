# Antigravity prompt — Phase 3 (2/3), T0: goal kind in ahorra-api

Copy everything below the line into Antigravity, with the workspace open at the root of the `ahorra-api` repo on branch `feat/goal-kind`.

---

You are implementing task **T0** of Phase 3 (goals) in `ahorra-api` (FastAPI, Python 3.13, SQLAlchemy 2.0 async, Alembic). Work only on branch `feat/goal-kind`; do not push, do not merge, do not touch `main`.

## Read first (in this order)

1. `AGENTS.md` (money as `Decimal`/`NUMERIC`; every schema change is an Alembic migration; no Pydantic/FastAPI/SQLAlchemy imports in `domain.py`; `detail` messages in English; `docs/` in Spanish).
2. The feature doc in the Rinde repo: `odd/tasks/fase3-metas.md` in `~/Work/rinde`, until `## Log`. This task covers **S9**. Read L3 and L4.
3. `src/app/goals/domain.py`, `models.py`, `schemas.py`, `service.py`, `api.py`, and `src/app/goals/errors.py`.
4. The latest migration in `migrations/versions/` (the head) so the new revision chains from it.

## What to build

1. Add a `GoalKind` StrEnum in `domain.py` with values `savings` and `investment`. Add a `kind` field to `Goal`.
2. `GoalUpsertIn` (create) requires `kind`. Reject any other value with a 422 from Pydantic; do not add a default at the API boundary.
3. Persist `kind` in `GoalModel` as a non-null string column, with a server default of `'savings'` used only for existing rows in the migration.
4. Alembic migration: add the column, backfill existing goals with `savings`, then make the column non-null. The downgrade removes the column.
5. Return `kind` in `GoalOut` and in sync output for goals (`SyncGoal`), so the app can read it from Drift.
6. Updating a goal (`PUT /goals/{id}`) must not let `kind` change. Keep `kind` immutable after creation; if the request body carries a different `kind`, reject it. Keep this rule explicit in the service, not only in the schema.
7. Update `docs/` (Spanish) if the goals contract is documented there: note the new field.

## Tests (write them first and watch them fail)

1. Create with `kind: "savings"` and `kind: "investment"` returns the value.
2. Create without `kind` returns 422.
3. Create with an unknown kind (for example `"fund"`) returns 422.
4. The migration backfills an existing goal to `savings` (integration test or a migration check, whichever the repo already uses).
5. Update cannot change `kind`.
6. Sync returns `kind` for goals.
7. Existing goal tests still pass.

## Done when

- `uv run pytest` is all green, `uv run ruff format --check . && uv run ruff check .` passes, and `uv run mypy` passes in strict mode.
- `uv run alembic upgrade head` and `downgrade -1` both work against a local Postgres (`docker compose up -d db`).
- Commit on `feat/goal-kind`: title `feat(goals): add savings or investment kind to goals`, with a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tail of pytest, ruff, mypy, and the alembic upgrade/downgrade, which specs you covered (S9), and anything you could not do.
