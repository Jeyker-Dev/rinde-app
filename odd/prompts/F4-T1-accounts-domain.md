# Antigravity prompt — Phase 4 (1/6), T1 (Keystone #190): accounts and balances in the domain

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo.

Branch: create `feat/accounts-domain` from `master` and work only there. Do not push, do not merge, do not touch `master`.

Prerequisite: `master` is at `e1ae2f5` or later, and `flutter analyze` and `flutter test` are green on it.

---

You are implementing task **T1** of Phase 4 (accounts and available balance) in the Flutter app `rinde` (Dart package `ahorra_app`). This is the domain only: no tables, no screens, no HTTP.

## Read first (in this order)

1. `AGENTS.md`: `domain/` is pure Dart (no Flutter, Drift, or HTTP imports); never `double` for money; every money amount stores its currency and the rate in effect when recorded; history is never recalculated; features never import each other.
2. `docs/roadmap.md`, Phase 4.
3. `lib/features/goals/domain/goal_contribution.dart`, `goal_rules.dart`, `goal_errors.dart`, and `goal_progress.dart`. Reuse their patterns for rates, decimal amounts, enum wire values, and errors. Do not copy goal-specific logic.
4. `~/Work/ahorra-api/src/app/goals/domain.py` for the style of an API domain module. T1 does not change the API; the API mirror is a later task.

## Decisions already made (do not reopen)

- **One currency per account.** An account is either USD or VES. A balance in another currency is rejected.
- **Account kinds:** `cash`, `bank`, `binance`. Only the value is stored here; no behaviour differs by kind yet.
- **Balances are snapshots.** Each recorded balance stores its amount, its currency, the date, and the BCV and USDT rates in effect at that moment. Saved balances are never recalculated.
- **Balances cannot be negative.** A zero balance is valid.

## What to build

1. `lib/features/accounts/domain/account.dart`: `Account` (id, name, kind, currency, `deletedAt`, `createdAt`, `updatedAt`) and the enums `AccountKind` and `AccountCurrency` with `wireValue` and `fromWire`, same pattern as `GoalCurrency`.
2. `lib/features/accounts/domain/account_balance.dart`: `AccountBalance` (id, accountId, amount, currency, recordedOn, bcvRateValue, bcvRateDate, usdtRateValue, usdtRateDate, `createdAt`). Rates are optional, following `GoalContribution`.
3. `lib/features/accounts/domain/account_rules.dart`: pure validators. Name length 1 to 50 after trimming. Amount not negative. Balance currency must equal the account currency. Return the same error style as `goal_rules.dart`.
4. `lib/features/accounts/domain/account_errors.dart`: one named exception per business rule, following `goal_errors.dart`.
5. `lib/features/accounts/domain/available_balance.dart`: a pure function `computeAvailableBalance(List<Account> accounts, List<AccountBalance> balances, {required Decimal? bcvRate, required Decimal? usdtRate})`. It takes the latest balance per active account (the one with the most recent `recordedOn`, ties broken by `createdAt`) and converts it at the rates passed in. It returns totals in USD and VES, the list of accounts with no balance, and a null equivalent when a rate is missing. A deleted account is excluded. An account with no balance is listed as "no record", never counted as zero.
6. Money math uses the same decimal type as `goal_progress.dart`. No `double` anywhere in this feature.
7. Do not read Drift, call repositories, or read rates from this task. Pure inputs only.

## Tests (write them first and watch them fail)

1. The latest balance of an account is the one used, even if an older one was recorded later.
2. Changing today's rates does not change the stored rates of an old balance.
3. A balance whose currency differs from the account currency is rejected.
4. A negative amount is rejected; zero is accepted.
5. A deleted account is excluded from the total.
6. An active account with no balance appears as "no record" and does not add zero.
7. A VES account converts to USD at the rate passed in, and a USD account converts to VES the same way; with a missing rate the equivalent is null.
8. Names: empty and whitespace-only are rejected; 50 characters is accepted; 51 is rejected.
9. `test/architecture/layer_dependencies_test.dart` still passes, and no file under `lib/features/accounts/domain/` imports Flutter, Drift, or HTTP.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No new dependencies. No generated files edited by hand.
- Commit on `feat/accounts-domain`: title `feat(accounts): add account and balance domain`, body explaining what changed and why (one currency per account, snapshot balances with stored rates, no negative balances). No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tails of `flutter analyze` and `flutter test`, which of the tests above you covered, and anything you could not do.
