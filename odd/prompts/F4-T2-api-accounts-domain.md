# Antigravity prompt — Phase 4, API domain for accounts (Keystone #190, API part)

Copy everything below the line into Antigravity, with the workspace open at the root of the `ahorra-api` repo.

Branch: create `feat/accounts-domain` from `main` and work only there. Do not push, do not merge, do not touch `main`.

Prerequisite: `main` is green: `uv run pytest`, `uv run ruff format --check . && uv run ruff check .`, and `uv run mypy` all pass on it.

---

You are implementing the API half of Phase 4 (accounts and available balance) in `ahorra-api` (FastAPI, Python). This task is the pure domain only: no tables, no migrations, no endpoints, no HTTP.

## Read first (in this order)

1. `AGENTS.md` in this repo: the commands, the Keystone rule, and the rules for money (Decimal, never float; every money amount stores its currency and the rate in effect when recorded; history is never recalculated).
2. `docs/roadmap.md`, Phase 4 in the app repo at `~/Work/rinde/docs/roadmap.md`. Read it only for the scope; do not copy from the app.
3. `src/app/goals/domain.py` and `src/app/goals/errors.py` for the style of a domain module: frozen dataclasses, `StrEnum` values, and named business-rule errors.
4. The app's domain for the same feature, already merged on `master` of `rinde`: `~/Work/rinde/lib/features/accounts/domain/` (`account.dart`, `account_balance.dart`, `account_rules.dart`, `available_balance.dart`). Mirror its rules and its results. Do not port Dart syntax.

## Decisions already made (do not reopen)

- **One currency per account.** An account is either `usd` or `ves`. A balance in another currency is rejected.
- **Account kinds:** `cash`, `bank`, `binance`. Only the value is stored; no behaviour differs by kind yet.
- **Balances are snapshots.** Each balance stores amount, currency, `recorded_on`, and the BCV and USDT rates in effect at that moment with their dates. Saved balances are never recalculated.
- **Balances cannot be negative.** Zero is valid.
- **Names:** trimmed, 1 to 50 characters.

## What to build

1. `src/app/accounts/domain.py`:
   - `AccountKind` and `AccountCurrency` as `StrEnum` (`cash`, `bank`, `binance`; `usd`, `ves`).
   - `Account` frozen dataclass: `id`, `name`, `kind`, `currency`, `deleted_at`, `created_at`, `updated_at`.
   - `AccountBalance` frozen dataclass: `id`, `account_id`, `amount` (Decimal), `currency`, `recorded_on` (date), `bcv_rate_value`, `bcv_rate_date`, `usdt_rate_value`, `usdt_rate_date` (optional), `created_at`.
2. `src/app/accounts/errors.py`: one named `BusinessRuleError` subclass per rule (name out of range, negative balance, currency mismatch), following `goals/errors.py`. Do not reuse generic errors.
3. `src/app/accounts/rules.py`: pure validators for name length after trimming, non-negative amount, and currency match. Each raises its named error.
4. `src/app/accounts/available.py`: a pure function `compute_available_balance(accounts, balances, *, bcv_rate, usdt_rate)` that:
   - takes the latest balance per active account, by `recorded_on`, ties broken by `created_at`;
   - converts each balance at the rates passed in, using the same rounding as the app (`ROUND_HALF_EVEN`, two decimals for money results);
   - returns totals in USD and VES, the list of accounts with no balance, and a null equivalent when a rate is missing or not positive;
   - excludes deleted accounts; never counts an account with no balance as zero.
5. Use `Decimal` everywhere. No `float`. Keep the module free of any import from `sqlalchemy`, `fastapi`, `pydantic`, or `httpx`.
6. Do not add a repository, a service, a route, a migration, or a schema.

## Tests (write them first and watch them fail)

Put them in `tests/unit/app/accounts/`:

1. The latest balance is the one used, even if an older one was created later.
2. Changing the rates passed in does not change the rates stored on an old balance.
3. A balance whose currency differs from the account currency is rejected.
4. A negative amount is rejected, including `-0.01`; zero is accepted.
5. A deleted account is excluded from the total.
6. An active account with no balance is listed as having no record and adds zero to the total.
7. A VES account converts to USD at the rate passed in, and a USD account converts to VES; a missing or non-positive rate gives a null equivalent.
8. Names: empty and whitespace-only are rejected; 1 and 50 characters are accepted; 51 is rejected.
9. Rounding: a result that falls exactly on a half cent rounds half-even.
10. The module does not import `sqlalchemy`, `fastapi`, `pydantic`, or `httpx` (a simple import check in a test is enough).

## Done when

- `uv run pytest` is green, including the new tests.
- `uv run ruff format --check . && uv run ruff check .` is clean, and `uv run mypy` passes in strict mode.
- Format only the files you create or change.
- No new dependencies.
- Commit on `feat/accounts-domain`: title `feat(accounts): add account and balance domain`, body explaining what changed and why (the same rules as the app: one currency per account, snapshot balances with the rates in effect, no negative balances). No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tails of pytest, ruff, and mypy, which tests above you covered, and anything you could not do.
