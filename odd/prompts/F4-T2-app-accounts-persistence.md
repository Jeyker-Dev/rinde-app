# Antigravity prompt — Phase 4, app persistence and sync for accounts (Keystone #191, app part)

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo.

Branch: create `feat/accounts-persistence` from `master` and work only there. Do not push, do not merge, do not touch `master`.

Prerequisite: the API part is merged into `ahorra-api` `main` at `8383871` and deployed to the VPS (done). `master` at `e6611e5` or later, with `flutter analyze` and `flutter test` green on it. The local Drift schema is at version 6 (`lib/core/db/app_database.dart`); this task moves it to 7.

---

You are implementing the offline persistence and sync of accounts and balances in the Flutter app `rinde` (Dart package `ahorra_app`, Riverpod, Drift). The domain already exists in `lib/features/accounts/domain/` (merged in `f8302a4`). This task adds the Drift tables, the repository, the sync handlers, and the wiring into `core/sync`, following the goals feature. It does not add screens.

## Read first (in this order)

1. `AGENTS.md`: the app is offline-first; the UI reads only from Drift; writes go to Drift first, then to the `core/sync` queue; features never import each other; never edit `*.g.dart` by hand; generated code is produced with `dart run build_runner build --delete-conflicting-outputs`.
2. `docs/roadmap.md`, Phase 4, and `docs/areas/` for the sync contract that the app consumes.
3. `lib/features/accounts/domain/`: the entities and rules from T1. Map to and from them; do not change their behaviour.
4. The goals feature as the reference: `lib/features/goals/data/drift_goals_repository.dart`, `goal_mapper.dart`, `goal_sync_handlers.dart`, and the goals Drift tables in `lib/core/database/` (or wherever the goals tables live). Also `lib/core/sync/sync_entity_handler.dart`.
5. The API contract you are consuming: the accounts endpoints and the `accounts` and `account_balances` entries in `GET /sync/changes`, as implemented in `ahorra-api`. Read the merged code in `~/Work/ahorra-api/src/app/accounts/` and `src/app/sync/`. Do not guess field names.

## Decisions already made (do not reopen)

- One currency per account. Balances are snapshots that keep their own currency and the BCV and USDT rates in effect at the moment they were recorded. Saved balances are never recalculated.
- Deletion is soft. A deleted account keeps its balances in the local database and is excluded from the available total.
- Money columns are decimal text, read back as `Decimal`. Never `double`.
- The app reads accounts and balances only from Drift, never from the API.

## What to build

1. **Drift tables** `accounts` and `account_balances`, matching the API columns, with the same names, types, and nullability. Add a schema version bump and a migration step, following how the goals tables were added. Do not edit the generated `*.g.dart`; regenerate it.
2. **Mapper** `lib/features/accounts/data/account_mapper.dart`: row to domain entity, domain entity to row, and the wire JSON for the sync queue. Use the wire values from the domain enums.
3. **Repository** `lib/features/accounts/data/drift_accounts_repository.dart`, implementing an abstract repository in the domain layer:
   - `watchActiveAccounts()`, `watchLatestBalances()`: streams from Drift for the Accounts screen and for Home later.
   - `createAccount`, `renameAccount`, `deleteAccount` (soft), `recordBalance`.
   - Each write goes to Drift first and then enqueues one sync action. Same pattern as `drift_goals_repository.dart`.
   - The repository validates through the domain rules before writing. A validation error is a named exception from `account_errors.dart`, never a generic one.
4. **Sync handlers** `lib/features/accounts/data/account_sync_handlers.dart`: apply incoming changes from `GET /sync/changes` (upserts and tombstones) and send queued actions to the API, following `goal_sync_handlers.dart`.
5. **Wiring**: register the handlers in `core/sync` the same way goals are registered. Do not import the accounts feature from another feature.
6. **Do not** add screens, the Home total, the Binance connection, or the available-balance UI in this task.

## Tests (write them first and watch them fail)

Use a Drift in-memory database, as the goals repository tests do:

1. Creating an account writes one row and one queued sync action; the account appears in `watchActiveAccounts`.
2. A balance in the wrong currency is rejected before anything is written; no row, no queued action.
3. `watchLatestBalances` returns the latest balance per account, by `recordedOn` and then `createdAt`.
4. Saved rates on a balance are the same after reading it back, even if today's rates change.
5. Deleting an account is soft: it disappears from `watchActiveAccounts`, its balances remain in the database.
6. An incoming sync change upserts an account and a balance; an incoming tombstone marks the account deleted.
7. The mapper round-trips every field, including nullable rates, and `Decimal` values keep their scale.
8. `test/architecture/layer_dependencies_test.dart` still passes; nothing under `lib/features/accounts/` imports Flutter UI code from `presentation`, and no other feature imports `accounts`.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- `dart run build_runner build --delete-conflicting-outputs` ran cleanly, and no `*.g.dart` was edited by hand.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No new dependencies.
- Commit on `feat/accounts-persistence`, with a Conventional Commit title, for example `feat(accounts): persist accounts and balances offline`. The body explains what changed and why (offline first, the sync queue, snapshot balances). No `Co-Authored-By` line.
- Reply with the commit hash, the files, the analyze and test tails, which tests above you covered, and anything you could not do. Also state the schema version you bumped to.
