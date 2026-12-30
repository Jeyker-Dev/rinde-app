# Antigravity prompt — Phase 4, API persistence and sync for accounts (Keystone #191, API part)

Copy everything below the line into Antigravity, with the workspace open at the root of the `ahorra-api` repo.

Branch: create `feat/accounts-persistence` from `main` and work only there. Do not push, do not merge, do not touch `main`. Do not deploy.

Prerequisite: `main` is at `758d4fd` or later. `uv run pytest` is green with `TEST_DATABASE_URL` pointing at a PostgreSQL on a free port. Port 5432 may be used by another project, so start a temporary PostgreSQL 17 on another port (for example 5433) for the integration run and remove it afterwards. Never stop another project's containers.

---

You are implementing the persistence and sync of accounts and balances in `ahorra-api` (FastAPI, SQLAlchemy async, Alembic, PostgreSQL). The domain already exists in `src/app/accounts/` (merged in `758d4fd`). This task adds the tables, the repository, the write endpoints, and the changes that the sync endpoint returns.

## Read first (in this order)

1. `AGENTS.md`: commands, Keystone rule, money rules.
2. `src/app/accounts/domain.py`, `rules.py`, `errors.py`, `available.py`. Use them; do not change their behaviour.
3. The goals feature as the reference, because it already has tables, a repository, endpoints, and sync: `src/app/goals/` (`models.py`, `repository.py`, `service.py`, `api.py`, `schemas.py`), the goals migration in `migrations/versions/`, and `src/app/sync/` (`repository.py`, `service.py`, `api.py`, the `list_goals_changed_between` path). Mirror their structure. Do not copy goal-specific rules.
4. `docs/areas/` in this repo for the sync contract (`GET /sync/changes`, the safety window, the tombstones by triggers, and `REPEATABLE READ`).

## Decisions already made (do not reopen)

- One currency per account (`usd` or `ves`). Balances in another currency are rejected by the domain.
- Balances are snapshots: amount, currency, `recorded_on`, and the BCV and USDT rates in effect with their dates. They are never recalculated.
- Deletion is soft (`deleted_at`). Deleted accounts keep their balances and are excluded from the available total.
- Names are 1 to 50 characters after trimming. Amounts are never negative.
- Money columns are `NUMERIC` with explicit precision and scale, read back as `Decimal`. Never float.

## What to build

1. **Migration** (Alembic, one revision): tables `accounts` and `account_balances`.
   - `accounts`: `id` UUID, `name`, `kind` (CHECK in `cash`, `bank`, `binance`), `currency` (CHECK in `usd`, `ves`), `deleted_at`, `created_at`, `updated_at`.
   - `account_balances`: `id` UUID, `account_id` (FK to `accounts`), `amount` NUMERIC non-negative (CHECK `amount >= 0`), `currency` (must match the account; enforce in the service and cover it in a test), `recorded_on` DATE, `bcv_rate_value`, `bcv_rate_date`, `usdt_rate_value`, `usdt_rate_date` (nullable), `created_at`.
   - Index on `(account_id, recorded_on, created_at)` for the latest balance lookup.
   - Tombstone and change-tracking triggers for both tables, the same way the goals tables do, so `GET /sync/changes` sees them.
   - A downgrade that drops both tables and their triggers. Test upgrade and downgrade.
2. **Models and repository** in `src/app/accounts/`: SQLAlchemy models, a repository that lists active accounts, the latest balance per account, and changes between two timestamps (same window rules as goals).
3. **Service and endpoints** in `src/app/accounts/`:
   - `POST /accounts`, `GET /accounts`, `PATCH /accounts/{id}` (name only), `DELETE /accounts/{id}` (soft, idempotent).
   - `POST /accounts/{id}/balances` (validates currency and sign through the domain), `GET /accounts/{id}/balances`.
   - Errors from `errors.py` map to HTTP 422 through the same handler style the goals use. Do not invent new status codes.
4. **Sync**: add accounts and balances to `GET /sync/changes` in `src/app/sync/` the same way goals are added, using the same window and tombstone fields.
5. **Do not** add the Binance connection, the available total endpoint, or any UI in this task.

## Tests (write them first and watch them fail)

Unit tests in `tests/unit/app/accounts/` and integration tests in `tests/integration/` (follow the goals tests):

1. Create an account, then read it back. The kind and currency values round-trip.
2. A balance in the wrong currency is rejected with 422, and no row is written.
3. A negative balance is rejected by the domain and by the database constraint.
4. Two balances on the same account: the latest by `recorded_on` is returned.
5. Saved rates are not changed when the app later reads the balance.
6. Deleting an account is soft and idempotent; its balances stay in the database and are not returned by the active list.
7. `GET /sync/changes` returns new and changed accounts and balances inside the window, and tombstones for deleted accounts.
8. Migration upgrade and downgrade succeed on an empty database.

## Done when

- `uv run pytest` is green, with the integration tests run against the temporary PostgreSQL.
- `uv run ruff format --check . && uv run ruff check .` is clean and `uv run mypy` passes.
- Format only the files you create or change.
- No new dependencies. Migrations are only added, never edited.
- Commit on `feat/accounts-persistence`, with a Conventional Commit title, for example `feat(accounts): persist accounts and balances and sync them`. The body explains what changed, why the tables look the way they do, and that the migration has not been deployed. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the pytest, ruff, and mypy tails, the migration revision id, which tests above you covered, and anything you could not do. Mention that this migration is a data change and needs the deploy steps from `AGENTS.md` before it reaches the VPS.
