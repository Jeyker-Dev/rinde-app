# Antigravity prompt — Phase 4, accounts screens (Keystone #192)

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo.

Branch: create `feat/accounts-screens` from `master` and work only there. Do not push, do not merge, do not touch `master`.

Prerequisite: `master` at `9d56141` or later (accounts domain and persistence merged, Keystone #190 and #191 Done). `flutter analyze` and `flutter test` are green on it.

---

You are implementing the accounts screens in the Flutter app `rinde` (Dart package `ahorra_app`, Riverpod, Drift, go_router). The domain and the offline persistence already exist in `lib/features/accounts/`. This task adds the presentation layer: the list, the create screen, the record-balance sheet, and the entry point from Settings. It does not add the total on Home; that is Keystone #193.

## Read first (in this order)

1. `AGENTS.md`: offline-first; the UI reads only from Drift; writes go to Drift first and then the `core/sync` queue; features never import each other; `domain/` is pure Dart; never `double` for money.
2. `docs/roadmap.md`, Phase 4.
3. `lib/features/accounts/domain/` (`account.dart`, `account_balance.dart`, `account_rules.dart`, `account_errors.dart`, `accounts_repository.dart`). Use the rules and errors; do not change them.
4. `lib/features/accounts/data/drift_accounts_repository.dart` and `account_mapper.dart`, and the providers that expose the repository in `lib/app/app_providers.dart`. Do not read Drift directly from a widget.
5. The goals presentation as the reference for structure and for forms: `lib/features/goals/presentation/goals_screen.dart`, `create_goal_screen.dart`, `add_contribution_sheet.dart`, and `goals_providers.dart`.
6. `lib/app/router.dart` for route constants and how goals routes are declared, and `lib/features/settings/presentation/settings_screen.dart` for where the Settings entry goes.
7. How the rates feature exposes the current BCV and USDT rates: `lib/features/rates/presentation/rates_providers.dart`. The accounts feature cannot import the rates feature, so the rates are read in `lib/app/app_providers.dart` (the composition layer) and passed into the sheet as parameters.

## Decisions already made (do not reopen)

- One currency per account (`usd` or `ves`). The currency is chosen when the account is created and cannot be changed afterwards.
- Balances are snapshots. `AccountsRepository.recordBalance` keeps its contract (`accountId`, `amount`, `currency`, `recordedOn`). The repository itself stores the BCV and USDT rates in force for `recordedOn`, read from Drift. The sheet does not pass rates to the repository. This matches `ahorra-api`, which resolves the rates for `recorded_on`, so backdated entries get the rates of their own day. Do not change `lib/features/accounts/domain/`.
- The screen shows each account's latest balance in its own currency, with its date. It does not show a total; that is Keystone #193.
- Accounts without a balance show "sin registro" (no record), never zero.
- Entry points: a row "Cuentas" in Settings opens `/accounts`. The Home total card (#193) will open the same screen later; do not touch Home in this task.

## What to build

1. **Routes** in `lib/app/router.dart`: `/accounts` (list) and `/accounts/new` (create), following the goals route constants.
2. **`AccountsScreen`** in `lib/features/accounts/presentation/accounts_screen.dart`:
   - a list of active accounts from `watchActiveAccounts()` joined with `watchLatestBalances()`;
   - each row: name, kind label, currency, the latest amount in that currency, and its date, or "sin registro";
   - tap a row to rename the account in a dialog (validated by the domain rule, 1 to 50 characters after trimming);
   - a button to add an account, opening `/accounts/new`;
   - a button to record a balance for the account, opening `RecordBalanceSheet`;
   - loading, empty, and error states, following the goals screen.
3. **`CreateAccountScreen`** in `lib/features/accounts/presentation/create_account_screen.dart`: name, kind (`cash`, `bank`, `binance`), and currency (`usd` or `ves`). Validation errors come from the domain rules and are shown next to the field. On success, the screen closes and the list shows the new account.
4. **`RecordBalanceSheet`** in `lib/features/accounts/presentation/record_balance_sheet.dart`: amount and date, in the account's currency. It receives the current BCV and USDT rates only to show them and to warn when one is missing (the same way `GoalsRatesSnapshot` is used). It calls `repository.recordBalance(accountId, amount, currency, recordedOn)` and does not pass rates. A negative amount or a wrong currency is rejected with the domain's named error.
5. **Providers** in `lib/features/accounts/presentation/accounts_providers.dart`: a provider for the active accounts with their latest balances. Add `accountsRepositoryProvider` in `lib/app/app_providers.dart`, following `goalsRepositoryProvider`. The rates shown in the sheet come from the composition layer in `lib/app/app_providers.dart`; do not import the rates feature from accounts.
6. **Settings entry**: one row "Cuentas" in `settings_screen.dart` that navigates to `/accounts`.
7. **Do not** add the total on Home, the Binance connection, or any screen beyond these.

## Tests (write them first and watch them fail)

Use widget tests with a fake repository, as the goals and expenses screen tests do:

1. An account with no balance shows "sin registro" and not a zero amount.
2. Creating an account with an empty name, or a name of 51 characters, shows the error and writes nothing.
3. Creating an account with a valid name, kind, and currency adds it to the list.
4. Recording a balance calls `repository.recordBalance` once with the account id, amount, currency, and date, and no rate arguments. A Drift-backed test shows the stored rates are the ones in force for `recordedOn` and that they are null when no rate exists for that day.
5. A negative amount is rejected in the sheet and nothing is saved.
6. Recording a balance in an account whose currency is `ves` keeps that currency; the sheet does not offer `usd`.
7. Renaming an account updates the row; a name of 51 characters is rejected.
8. Tapping "Cuentas" in Settings opens the accounts list.
9. `test/architecture/layer_dependencies_test.dart` still passes: nothing under `lib/features/accounts/` imports the rates feature or another feature.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No new dependencies. No generated file is edited by hand; if a generated file changes, it is regenerated with `dart run build_runner build --delete-conflicting-outputs`.
- Commit on `feat/accounts-screens`, with a Conventional Commit title, for example `feat(accounts): add accounts list, create account and record balance`. The body explains what changed and why (the repository snapshots the rates in force for the balance date, the sheet only shows them, "sin registro" instead of zero). No `Co-Authored-By` line.
- Reply with the commit hash, the files, the analyze and test tails, which tests above you covered, and anything you could not do. Say explicitly that the Home total is not part of this task.
