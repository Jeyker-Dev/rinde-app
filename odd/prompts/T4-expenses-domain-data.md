# Antigravity prompt — Phase 2, T4: Expenses domain and data

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

---

You are implementing task **T4** of Phase 2 in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (project rules: offline-first, UI reads only from Drift, writes go to Drift first and then to the sync queue, features never import each other, `domain/` is pure Dart, never use `double` for money, every amount keeps its currency and the rate in effect when recorded, UI copy in English).
2. `odd/tasks/fase2-gastos.md` until `## Log` — the specification. This task covers **S2, S5, S6, S7**.
3. `docs/01-architecture.md` and `docs/areas/frontend.md`.
4. Existing code you must reuse, not reimplement:
   - `lib/core/db/app_database.dart` and `lib/core/db/tables/expenses_tables.dart` (tables `expense_categories`, `expenses` already exist, schema version 3 — do **not** change the schema).
   - `lib/core/sync/sync_queue.dart` (`SyncQueue.enqueueUpsert` / `enqueueDelete`), `lib/core/sync/sync_entity_handler.dart`, `lib/core/sync/sync_engine.dart`, `lib/core/sync/sync_api.dart`.
   - `lib/features/rates/data/drift_rates_repository.dart` (`_readCurrentRates`) only as a reference for how the rate "in force" is picked: latest row with `value_date <= date`, then latest `fetched_at`.
   - `lib/core/money/money_format.dart` for formatting.
   - `lib/app/app_providers.dart` (composition root) and `lib/core/network/api_dio_provider.dart`.

## What to build

### 1. `core/ids/uuid_v4.dart`
A function `String newUuidV4()` built on `Random.secure()` (RFC 4122 version 4: set the version and variant bits). Do **not** add the `uuid` package or any other dependency.

### 2. `features/expenses/domain/` (pure Dart)
- `ExpenseCategory` (`id`, `name`, `isArchived`) and `Expense` (`id`, `categoryId`, `amount: Decimal`, `currency: ExpenseCurrency` with values `usd`/`ves`, `spentOn` as a calendar date, `note`, saved rates: `bcvRateValue`, `bcvRateDate`, `usdtRateValue`, `usdtRateDate`, all nullable).
- `ExpensesRepository` port:
  - `Stream<List<ExpenseCategory>> watchCategories()` (not archived, sorted by name).
  - `Stream<List<Expense>> watchMonth(int year, int month, {String? categoryId})` (not deleted, ordered by `spentOn` desc, then `createdAt` desc).
  - `Future<Expense> addExpense({required String categoryId, required Decimal amount, required ExpenseCurrency currency, required DateTime spentOn, String? note})`.
  - `Future<void> updateExpense(Expense expense)` and `Future<void> deleteExpense(String id)`.
  - `Future<void> ensureDefaultCategories()`.
- Business rules with one named exception each (extend `BusinessRuleException` from `lib/core/errors/`): amount must be greater than 0 and is kept with 2 decimals (round half even, same as the API); note is trimmed, empty becomes `null`, at most 500 characters.
- `DefaultCategories`: the four seeded categories with **fixed ids** (S7) — do not generate them:

  | Name | id | Color |
  |---|---|---|
  | Groceries | `519e1893-5cfc-52e3-b317-e34c63a22523` | `#4F46E5` |
  | Services | `e0bb0187-1157-5d75-99e8-6188a3ce2fc4` | `#BE185D` |
  | Health | `13f1192c-8461-50d6-85b7-6f2ad85ecd76` | `#A21CAF` |
  | Transport | `35d4a4f5-413f-50e6-8c7d-2a265d15d660` | `#C2410C` |

  Colors live in the app only (the API has no color). Expose the color by category id; any other category id gets a color from that same palette chosen deterministically from the id. Keep colors out of `domain/` if they need Flutter types: put the hex table in `domain/` as ints or strings and the `Color` mapping in `presentation/`.

### 3. `features/expenses/data/`
- `DriftExpensesRepository implements ExpensesRepository`, taking `AppDatabase`, `SyncQueue` and an injectable clock.
  - Every write (`addExpense`, `updateExpense`, `deleteExpense`, `ensureDefaultCategories`) runs in **one Drift transaction** that writes the local row **and** enqueues the API call, so a change is never saved without its upload.
  - `addExpense`: new id from `newUuidV4()`; store the **rate preview** for `spentOn` (BCV and USDT in force for that date from `exchange_rates`; leave null if missing). The server later replaces these with its own values through the sync handler; never recalculate rates after that.
  - Upsert payload must match the API exactly (S5): `{"category_id", "amount": "<decimal string>", "currency": "usd"|"ves", "spent_on": "YYYY-MM-DD", "note"}`. Amounts are sent as strings, never as numbers.
  - `deleteExpense`: soft delete locally (`deletedAt`) and `enqueueDelete`.
  - `ensureDefaultCategories`: insert any of the four defaults missing locally and enqueue `PUT /expenses/categories/{id}` with `{"name"}`. Calling it twice must not duplicate rows or queue entries.
- Two sync handlers implementing `SyncEntityHandler`:
  - `ExpenseCategorySyncHandler`: `entity` = `expense_category`, `changesKey` = `expense_categories`, path `/expenses/categories/<id>`; `applyServerRow` upserts `id`, `name`, `archived_at`, `created_at`, `updated_at`.
  - `ExpenseSyncHandler`: `entity` = `expense`, `changesKey` = `expenses`, path `/expenses/<id>`; `applyServerRow` upserts every stored column, including the server's `bcv_rate_value`, `bcv_rate_date`, `usdt_rate_value`, `usdt_rate_date` and `deleted_at`. Amounts and rates arrive as decimal **strings**; parse with `Decimal.parse`, never through `double`. Ignore extra keys such as `category_name`.
- Mapping from Drift rows to domain entities lives in `data/`.

### 4. Composition root
In `lib/app/` (not in `core/`, not in another feature), provide:
- `syncQueueProvider`, `syncEngineProvider` (handlers in this order: categories first, then expenses — the pull depends on it because of the foreign key), `expensesRepositoryProvider`.
- Call `ensureDefaultCategories()` once after the user is authenticated (before the first sync).
Do not add sync triggers, screens or navigation: those are T5–T7.

## Tests (write them first and watch them fail)

Use an in-memory `AppDatabase(NativeDatabase.memory())`. Follow `test/core/sync/sync_engine_test.dart` for style. Cover, through the public interfaces:
1. `addExpense` saves the row, the rate preview in force for `spentOn`, and exactly one queued upsert whose JSON payload matches the API contract (amount as string, currency lower case, `spent_on` as `YYYY-MM-DD`).
2. Invalid amount (0, negative) and a note over 500 characters throw their named exceptions and write nothing (no row, no queue entry).
3. `updateExpense` replaces the queued payload instead of adding a second entry (relies on `SyncQueue`).
4. `deleteExpense` hides the expense from `watchMonth` and queues a delete.
5. `ensureDefaultCategories` creates the four fixed ids once, even when called twice.
6. `watchMonth` filters by month and category and orders as specified.
7. Each sync handler stores a server row with decimal strings exactly (e.g. `"220.12345678"`) and the server's rates replace the preview.
8. `newUuidV4` returns valid version 4 UUIDs (format, version nibble `4`, variant `8`–`b`) and no duplicates in 1,000 calls.
9. The architecture test in `test/architecture/layer_dependencies_test.dart` still passes (no feature imports another, `domain/` stays pure, no `double` for money).

## Done when

- `flutter analyze` reports no issues and `flutter test` is all green. Run `dart run build_runner build --delete-conflicting-outputs` only if you change Drift code (you should not need to).
- Do **not** run `dart format` on the whole repo; format only the files you create or change.
- No new dependencies in `pubspec.yaml`.
- Commit on `feat/expenses` with a Conventional Commit: title `feat(expenses): add expenses domain, repository and sync handlers`, plus a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with: the commit hash, the list of files, the output tail of `flutter analyze` and `flutter test`, and which specs (S2, S5, S6, S7) you covered and anything you could not do.
