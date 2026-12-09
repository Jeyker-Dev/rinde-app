# Antigravity prompt — Phase 3 (3/3), T1c: sync actions for buy and unbuy

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

Prerequisite: T2 is on `HEAD` (`1f2ec05`, docs `882d844`) and `flutter analyze` and `flutter test` are green.

---

You are implementing task **T1c** of Phase 3 (shopping) in the Flutter app `rinde` (Dart package `ahorra_app`). It is a small fix in shared sync code that T3 depends on. Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Why

The sync engine only knows two operations: `PUT` (upsert) and `DELETE`. `lib/core/sync/sync_engine.dart` (around line 137) chooses between them. In `ahorra-api`, buying and unbuying a shopping item are separate `POST` endpoints: `POST /shopping/lists/{list_id}/items/{item_id}/buy` and `.../unbuy`. The `PUT` upsert of an item does not accept `bought_*` fields. So a purchase made offline cannot reach the server today.

## Read first

1. `AGENTS.md`: `core/` never imports `features/`; `domain/` is pure Dart; `*.g.dart` never edited by hand.
2. `odd/tasks/fase3-compras.md` until `## Log`, especially L5 and the T1b entry.
3. `docs/decisions/ADR-011-client-sync-protocol.md`. Keep its rules: Drift first, transactional outbox, strict `seq` order, no change to existing `PUT` and `DELETE` behavior.
4. `lib/core/sync/sync_queue.dart`, `sync_engine.dart`, `sync_entity_handler.dart`, and `lib/features/shopping/data/shopping_sync_handlers.dart`. Read the T1b change: `enqueueDelete` already takes an optional payload.
5. `~/Work/ahorra-api/docs/areas/shopping.md`, section on `buy_item` and `unbuy_item`: buy is idempotent (a second buy corrects the same purchase, keeps the original `bought_at`); unbuy on a pending item is idempotent (`200`).

## What to build

1. **Queue**: `SyncQueue` gets a way to enqueue an action: an entity, an id, an action name (`buy` or `unbuy`), and a payload. Store the action in the outbox row's `operation` column (new values `action:buy`, `action:unbuy`, or an equivalent that does not clash with `upsert` and `delete`). Use the same transaction rules as the existing enqueue methods. If the outbox row needs a new column, that is a Drift migration step: add it with an `if (from < N)` step and never edit old steps.
2. **Engine**: for an action row, send `POST <resourcePath>/<action>` with the decoded payload (for `buy`, `{price, currency}` when the user gave a price, otherwise `{}`). Apply the same success, retry and error rules the engine applies to `PUT`. A `404` on an action is treated as completed, like `DELETE`, only if the same ADR rule already covers it; otherwise keep the existing behavior and say so in your report.
3. **Handler**: `ShoppingListItemSyncHandler` resolves the nested path for actions the same way it does for upserts and deletes (`list_id` from the local row, or from the payload). Keep the lookup order from T1b.
4. **Do not add** buy or unbuy UI, totals, or any repository method for buying. T3 does that and calls the new enqueue method.

## Tests (write them first and watch them fail)

1. Queue: an action enqueued with a payload is read back with the same operation and payload; existing `upsert` and `delete` rows are unaffected.
2. Engine: a queued `buy` with `{price: '1.40', currency: 'usd'}` sends `POST /shopping/lists/<listId>/items/<itemId>/buy` with that body (fake API client).
3. Engine: a queued `unbuy` sends `POST .../unbuy` with an empty body.
4. Engine: `PUT` and `DELETE` rows still call the same paths as before.
5. Handler: an action for a row that was already removed locally still resolves its path from the payload `list_id`.
6. Existing sync, expense, goal and shopping tests still pass.
7. `layer_dependencies_test.dart` still passes.

## Done when

- `flutter analyze` has no issues; `flutter test` all green.
- If Drift code changed, run `dart run build_runner build --delete-conflicting-outputs`; never edit `*.g.dart`.
- Format only changed files; no `dart format` on the whole repo; no new dependencies.
- Commit on `feat/expenses`: title `feat(sync): send buy and unbuy actions for shopping items`, prose body wrapped near 72 characters explaining why the API needs POST actions and that PUT and DELETE are unchanged. No `Co-Authored-By` line.
- Reply with the commit hash, files, `analyze` and `test` output tails, the migration step if any, specs covered (S8, ADR-011), and anything not done.
