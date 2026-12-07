# Antigravity prompt — Phase 3 (3/3), T1: products and shopping lists in Drift and sync

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

Prerequisite: `ahorra-api` (Fase 4, Done) returns products, shopping lists, items and product prices in `GET /sync/changes`. Confirm this by reading `~/Work/ahorra-api/src/app/sync/schemas.py` (`SyncProductOut`, `SyncProductPriceOut`, `SyncShoppingListOut`, `SyncShoppingListItemOut`) before starting.

---

You are implementing task **T1** of Phase 3 (shopping) in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md`: offline-first (UI reads only from Drift; writes go to Drift first, then the `core/sync` queue); features never import each other; `domain/` is pure Dart; never `double` for money; generated files (`*.g.dart`) are never edited by hand.
2. `odd/tasks/fase3-compras.md` until `## Log`. This task covers **S4**, **S5**, **S6** (the rules the local data must hold) and **S8** (sync pattern and the four entities). Read L4.
3. `~/Work/ahorra-api/docs/areas/products.md` and `~/Work/ahorra-api/docs/areas/shopping.md`: field rules (name 1–80 characters, unique case-insensitive; unit `unit`|`kg`|`l`; `last_price` optional with its currency; `quantity` > 0 with 3 decimals; item `status` `pending`|`bought`; `bought_*` set only when bought).
4. The goals pattern to follow exactly: `lib/features/goals/data/` (Drift tables, `goal_sync_handlers.dart`, `drift_goals_repository.dart`), `lib/core/db/app_database.dart` (`schemaVersion` and `if (from < N)` steps), `lib/core/sync/` (how handlers are registered and how the cursor is applied), and `lib/app/app_providers.dart` (handler order). Do not copy the goals code blindly; follow its structure.
5. The API sync schemas listed above, for exact field names and types.

## What to build

1. **Drift tables** in `lib/features/shopping/data/` (and `products` in `lib/features/products/data/` only if the codebase already splits features that way; otherwise keep them under `shopping`):
   - `products`: `id` (text UUID, PK), `name`, `unit`, `last_price` (text, decimal, nullable), `last_price_currency` (`usd`|`ves`, nullable), `archived_at` (nullable), `created_at`, `updated_at`.
   - `product_prices`: `id`, `product_id`, `price` (text decimal), `currency`, `recorded_on`, `source`, `list_item_id` (nullable), `bcv_rate_value`, `bcv_rate_date`, `usdt_rate_value`, `usdt_rate_date`, `created_at`, `updated_at`. The rates are stored with each price (S4).
   - `shopping_lists`: `id`, `name`, `status` (`open`|`closed`), `closed_at` (nullable), `expense_id` (nullable), `deleted_at` (nullable), `created_at`, `updated_at`.
   - `shopping_list_items`: `id`, `list_id`, `product_id`, `quantity` (text decimal, 3 decimals), `status` (`pending`|`bought`), `bought_price` (nullable text decimal), `bought_currency` (nullable), `bought_at` (nullable), `created_at`, `updated_at`. Unique `(list_id, product_id)`.
   - Bump `schemaVersion` with an `if (from < N)` step. Do not edit old steps. Money is text decimal, never `double`.
2. **Sync handlers** for the four entities, registered the same way as goals in `core/sync`, in parent-before-child order (products and lists before items and prices). Read the field names exactly from the API schemas. A payload with an unknown `unit`, `status`, or `currency` must fail the parse with a clear `FormatException`, not default silently. Apply the cursor the same way the existing handlers do.
3. **Domain** in `lib/features/shopping/domain/`, pure Dart:
   - `Product`, `ShoppingList`, `ShoppingListItem`, `ProductPrice`, and enums `ProductUnit` (`unit`, `kg`, `l`), `ShoppingListStatus`, `ShoppingItemStatus`, `ShoppingCurrency` (`usd`, `ves`), matching the wire values.
   - Validation: name 1–80 characters after trimming; quantity greater than zero, rounded to 3 decimals; price greater than zero when present. Business rules throw named exceptions, one per rule (see `error-handling` rules: no generic exceptions).
   - Name uniqueness is checked case-insensitively in the repository, not only in the database, so the UI can show a clear error.
4. **Repository** `ShoppingRepository` (domain interface) and `DriftShoppingRepository`: watch open lists and their items, watch products for autocomplete, and write products, lists and items to Drift first, then enqueue the sync upsert, the same way goals do. **Do not add UI.** Do not add the buy, unbuy, or close flows yet: those are T3 and T4.

## Tests (write them first and watch them fail)

1. Domain: a valid product, list and item are accepted; an empty name, a name over 80 characters, an unknown unit, zero quantity, and a non-positive price are rejected with the named exception.
2. Repository: creating a product with a name that differs only in case from an existing one is rejected; creating a product with only name and unit (no price) succeeds.
3. Repository: adding an item writes the row and enqueues sync; adding the same product twice to the same list is rejected by the unique rule.
4. Repository: a product's stored `last_price` is not changed by adding it to a list (only purchases change prices, in T3).
5. Sync: payloads for each of the four entities are applied to Drift; a payload with an unknown `status` or `unit` fails with a clear error and writes nothing.
6. Migration: opening a database at the previous `schemaVersion` migrates to the new one without losing expense, goal or income data.
7. Existing expenses, goals and sync tests still pass.
8. `test/architecture/layer_dependencies_test.dart` still passes; `features/shopping` does not import `features/expenses`, `features/rates`, or any other feature.

## Done when

- `flutter analyze` has no issues; `flutter test` all green.
- Run `dart run build_runner build --delete-conflicting-outputs` to regenerate Drift code; never edit `*.g.dart` by hand.
- Format only the files you create or change; no `dart format` on the whole repo. No new dependencies.
- Commit on `feat/expenses`: title `feat(shopping): add product and list tables with sync`, with a prose body (wrapped near 72 characters) explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, files, `analyze` and `test` output tails, specs covered (S4, S5, S6, S8), and anything not done.
