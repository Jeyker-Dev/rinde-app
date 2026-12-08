# Antigravity prompt — Phase 3 (3/3), T1b: sync deletes that carry a payload

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

Prerequisite: T1 is on `HEAD` (`c39f2f7`, docs `30f26c1`) and `flutter analyze` and `flutter test` are green.

---

You are implementing task **T1b** of Phase 3 (shopping) in the Flutter app `rinde` (Dart package `ahorra_app`). It is a small fix in shared sync code that T2 depends on. Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Why

Shopping items are removed physically in the API (`DELETE /shopping/lists/{list_id}/items/{item_id}`, 204), and the path needs `list_id`. Today the sync layer cannot carry that `list_id` for a delete:

1. `lib/core/sync/sync_queue.dart`, `enqueueDelete` always stores `'{}'` as payload (line ~46).
2. `lib/core/sync/sync_engine.dart`, in `_push` (line ~128), uses an empty map for any `delete` row instead of decoding `row.payload`.
3. `lib/features/shopping/data/shopping_sync_handlers.dart`, `ShoppingListItemSyncHandler.resolveResourcePath` (line ~147) looks up `list_id` in `shopping_list_items`, then in the payload. For a locally deleted item, the row is gone and the payload is empty, so it throws `StateError('Missing list_id ...')`.
4. `lib/features/shopping/data/shopping_mapper.dart`, `shoppingListItemUpsertPayload` (line ~104) stores only `product_id` and `quantity`. An item added and removed while offline therefore also fails on its queued upsert.

## Read first

1. `AGENTS.md`: `core/` never imports `features/`; `domain/` is pure Dart; `*.g.dart` never edited by hand.
2. `odd/tasks/fase3-compras.md` until `## Log`, especially L5.
3. `docs/decisions/ADR-011-client-sync-protocol.md` and `docs/areas/database.md`. This change must keep the protocol's rules (Drift first, queue, order of operations).
4. The files named above, and their existing tests under `test/core/sync/` and `test/features/shopping/`.

## What to build

1. **Queue**: `SyncQueue.enqueueDelete` takes an optional `Map<String, dynamic>? payload`, default `null`. When null, store `'{}'` exactly as today, so every existing delete keeps its behavior.
2. **Engine**: in `_push`, for `delete` rows, decode `row.payload` the same way as upserts, instead of always using an empty map. A stored `'{}'` must still yield an empty map.
3. **Shopping upsert payload**: `shoppingListItemUpsertPayload` also includes `list_id`. Add the parameter; update the callers (`drift_shopping_repository.dart`, `addItem`, and any other caller). Do not change the `product_id` and `quantity` fields.
4. **Handler**: `resolveResourcePath` keeps its current order (local row first, then payload). Make the error message say which source was checked. No behavior change for rows that still exist.
5. **Do not add** `removeItem` or any UI in this task. T2 does that and will call `enqueueDelete(entity: ..., id: ..., payload: {'list_id': listId})`.

## Tests (write them first and watch them fail)

1. Queue: `enqueueDelete` without payload stores `'{}'` (existing behavior unchanged).
2. Queue: `enqueueDelete` with `{'list_id': 'x'}` stores that payload and returns it when read back.
3. Engine: a queued shopping item delete whose local row is already gone is sent to `DELETE /shopping/lists/<listId>/items/<itemId>` using the `list_id` from its payload (fake API client, no network).
4. Engine: an expense or shopping-list delete with `'{}'` still calls the same top-level path as before.
5. Shopping: an item added offline, then deleted locally before sync, produces an upsert and a delete that both reach the right nested path, with no `StateError`.
6. Shopping: `shoppingListItemUpsertPayload` includes `list_id` and keeps `product_id` and `quantity`.
7. Existing sync, expense, goal and shopping tests still pass.
8. `layer_dependencies_test.dart` still passes.

## Done when

- `flutter analyze` has no issues; `flutter test` all green.
- If Drift code changed (it should not), run `dart run build_runner build --delete-conflicting-outputs`; never edit `*.g.dart`.
- Format only changed files; no `dart format` on the whole repo; no new dependencies.
- Commit on `feat/expenses`: title `fix(sync): carry a payload on deletes for nested shopping items`, prose body wrapped near 72 characters explaining why deletes need `list_id` and that existing deletes are unchanged. No `Co-Authored-By` line.
- Reply with the commit hash, files, `analyze` and `test` output tails, specs covered (S8, and the sync rules of ADR-011), and anything not done.
