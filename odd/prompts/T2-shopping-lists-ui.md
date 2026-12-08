# Antigravity prompt — Phase 3 (3/3), T2: shopping lists screen and items

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

Prerequisite: T1 is on `HEAD` (`c39f2f7`, docs `30f26c1`) and `flutter analyze` and `flutter test` are green.

---

You are implementing task **T2** of Phase 3 (shopping) in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md`: UI copy and code in English; offline-first (UI reads only from Drift; writes go to Drift first, then the `core/sync` queue); features never import each other; `domain/` is pure Dart.
2. `odd/tasks/fase3-compras.md` until `## Log`. This task covers **S2** (screens and states), **S3** (create and edit lists, add and remove pending items; no buy, no close), and **S7** (products are created from the list by typing a name, with autocomplete; only name and unit at creation; price is asked at purchase, in T3).
3. `docs/areas/design.md` (rows Compras – Lista sugerida, Compras – Lista sugerida: Vacío) and `docs/areas/stitch-design.md` (ShoppingItemRow; "Quitar de una lista", line ~118). Copy in the design is Spanish; the app copy is English.
4. `~/Work/ahorra-api/docs/areas/products.md` and `~/Work/ahorra-api/docs/areas/shopping.md`: name rules (1–80 characters, unique case-insensitive), units `unit` | `kg` | `l`, quantity > 0 with 3 decimals, a product that is archived cannot be added, and items already `bought` cannot be removed (not relevant in T2, but keep the rule in mind).
5. T1 code: `lib/features/shopping/domain/shopping_repository.dart` (current port: `watchOpenLists`, `watchListItems`, `watchActiveProducts`, `createProduct`, `createList`, `addItem`), `shopping_rules.dart` (`normalizeProductName`, `normalizeShoppingListName`, `normalizeItemQuantity`), `shopping_errors.dart`, `data/drift_shopping_repository.dart`, and `presentation/shopping_screen.dart` (the current placeholder).
6. The goals pattern for screens, controllers and sheets: `lib/features/goals/presentation/create_goal_screen.dart`, `goals_providers.dart` (controller and error mapping), and `add_contribution_sheet.dart` (bottom sheet pattern).
7. `lib/app/router.dart`: `AppRoutes.shopping` (`/shopping`) is the tab; `_GoalsContainer` shows how to wire a container with providers.
8. `lib/core/sync/`: check whether the sync queue already supports delete operations. Items are removed physically in the API (`DELETE .../items/{item_id}`, returns 204) and lists are removed logically. Use the existing mechanism. If none exists for these entities, stop and report it instead of inventing one.

## Gaps in the T1 repository port (add them in T2)

The T1 port can create and read, but not edit or remove. Add, following the same Drift-first + sync-enqueue pattern as `createList` and `addItem`:

- `renameList({required String listId, required String name})`: only for open, non-deleted lists (`ShoppingListClosedException`, `ShoppingListDeletedException`, `ShoppingListNotFoundException` as in the API).
- `updateItemQuantity({required String itemId, required Decimal quantity})`: only for `pending` items.
- `removeItem({required String itemId})`: physically removes a `pending` item locally and queues its sync delete. Refuse `bought` items with a named exception.
- `watchList(String listId)`: stream of one list, for the detail screen.

Each new method gets a domain exception for each rule it can break, named like the existing ones.

## Copy (English)

| Element | Text |
|---|---|
| Shopping tab title | Shopping |
| Empty state title | No shopping lists yet |
| Empty state button | Create list |
| New list button | New list |
| List name field | List name |
| Add product | Add product |
| Product name field | Product name (type to search) |
| Product unit | Unit (unit / kg / l) |
| Quantity | Quantity |
| Remove | Remove |
| Undo snackbar | Product removed · Undo |
| Save | Save |
| Cancel | Cancel |
| Pending items count | {n} items |

Map domain exceptions to short English messages in the presentation layer. Do not log user input.

## What to build

1. **Shopping screen** (replaces the placeholder): lists of open shopping lists, ordered as the repository already does. Each row shows the list name and item count. Empty state when there are no open lists: "No shopping lists yet" and "Create list". The "New list" action opens the create-list sheet.
2. **Create list**: a sheet with the list name (required, normalized with `normalizeShoppingListName`). Saves through a controller, writes to Drift, and opens the new list.
3. **List detail screen** (`/shopping/:listId`): shows the list name (editable via rename sheet), its pending items, and an "Add product" action at the bottom. Each item row: product name, unit, quantity with a stepper (48 dp targets; quantity > 0, 3 decimals via `normalizeItemQuantity`), and swipe to remove.
4. **Add product (autocomplete)**: a sheet with a text field. As the user types, show matching active products from `watchActiveProducts` (case-insensitive). Tapping a match adds it to the list with quantity 1. If there is no match, the "Create" action creates the product with name and unit only (no price; the unit defaults to `unit`) and adds it. Reject a name that already exists, case-insensitively, with a clear inline message. Reject a product that is already on this list (`DuplicateListItemException`) with a clear message.
5. **Remove item**: swipe reveals "Remove". On removal, show the undo snackbar "Product removed · Undo". Undo restores the item with the same id and quantity. The local deletion may be delayed until the snackbar closes, if that makes undo simpler; the repository must not run a sync delete for an item the user restored.
6. **Rename list**: a sheet with the name field, same rules as create.
7. **States**: loading, error (short message), empty (no open lists; no items on a list shows a short hint, not an error), populated.
8. **Layout**: 360 dp with 2.0 text scale, no overflow; keyboard does not cover the bottom action. Theme and `ahorraColors` only. No hard-coded colors.
9. **Do not add** buy, unbuy, totals, close, recommendations, or price history. Those are T3, T4 and out of scope.
10. **Navigation**: the shopping tab shows the bottom bar; the list detail and sheets do not (see `docs/areas/antigravity-stitch-prompt.md`, line ~47, for which screens show the bar).

## Tests (write them first and watch them fail)

1. Shopping tab with no lists shows "No shopping lists yet" and "Create list".
2. Creating a list with a valid name adds it to the tab and writes a Drift row with sync enqueued; a blank name shows the inline error and writes nothing.
3. Renaming an open list updates it; renaming a closed or deleted list is refused with a named exception.
4. Typing "arroz" when "Arroz" exists shows that product as a match; choosing it adds it with quantity 1.
5. Creating a product with a name that differs only in case from an existing one is refused with an inline error.
6. Adding the same product twice to a list shows a clear error and keeps one item.
7. Changing quantity on a pending item keeps the value > 0 and 3 decimals; zero or negative is refused.
8. Removing a pending item removes it and shows the undo snackbar; tapping Undo restores it with the same id and quantity.
9. Removing a bought item is refused with a named exception (test the repository, even though the UI cannot reach it in T2).
10. 360 dp with 2.0 text scale, no overflow, on the shopping tab and the list detail screen.
11. `layer_dependencies_test.dart` still passes; `features/shopping` does not import `features/expenses`, `features/rates`, or other features.

## Done when

- `flutter analyze` has no issues; `flutter test` all green.
- If Drift code changed, run `dart run build_runner build --delete-conflicting-outputs`; never edit `*.g.dart` by hand.
- Format only the files you change; no `dart format` on the whole repo. No new dependencies.
- Commit on `feat/expenses`: title `feat(shopping): manage lists and items from the shopping tab`, with a prose body wrapped near 72 characters. No `Co-Authored-By` line.
- Reply with the commit hash, files, `analyze` and `test` output tails, specs covered (S2, S3, S7), and anything not done. If the sync queue has no delete operation, say so and stop before implementing removal.
