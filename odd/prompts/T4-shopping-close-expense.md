# Antigravity prompt — Phase 3 (3/3), T4: close a shopping list as an expense

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

Prerequisite: T3 is on `HEAD` (`1ec12de`, docs `7618f92`) and `flutter analyze` and `flutter test` are green.

---

You are implementing task **T4** of Phase 3 (shopping) in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md`: offline-first (UI reads only from Drift; writes go to Drift first, then `core/sync`); features never import each other; shared code and cross-feature bridges go in `lib/app/`; `domain/` is pure Dart; never `double` for money; every amount stores its currency and the rate in effect.
2. `odd/tasks/fase3-compras.md` until `## Log`. This task covers **S3** (close the list), **S6** (close rules), and **S9** (the shopping-to-expense bridge). Read L5 and the T1c and T3 entries.
3. `~/Work/ahorra-api/docs/areas/shopping.md`, section `close_list`, and `~/Work/ahorra-api/src/app/shopping/domain.py` (`SHOPPING_EXPENSE_NAMESPACE`). Rules to mirror:
   - The expense id is deterministic: `uuid5(SHOPPING_EXPENSE_NAMESPACE, list_id)`, with namespace `6f3e2c7d-9b5a-4e82-8f1c-3d4e5a6b7c8d`. The app must generate the same id, so a retry never duplicates the expense.
   - The expense note is `Shopping list: <list name>`.
   - `spent_on` defaults to today (Caracas date).
   - At least one bought item is required (`NothingBought`).
   - If all bought items share a currency, the expense uses it and the direct sum. If they are mixed, USD items convert to Bs with the BCV rate in force on `spent_on`.
   - Pending items are ignored.
   - Closing an already closed list changes nothing. A closed list cannot be reopened.
   - The request body is `{category_id, spent_on?}`. `category_id` is required.
4. `~/Work/ahorra-api/docs/areas/shopping.md`, the totals section: the rounding rule (each final total rounded once, to 2 decimals, `ROUND_HALF_EVEN`).
5. T3 code: `lib/features/shopping/domain/shopping_totals.dart` (the totals math; reuse it for the amount), `shopping_rules.dart`, `shopping_errors.dart`, `data/drift_shopping_repository.dart`, `presentation/shopping_summary_bar.dart` (the disabled "Finish shopping" button, which T4 wires), and `presentation/shopping_list_detail_screen.dart`.
6. Expenses feature: `lib/features/expenses/domain/expenses_repository.dart` (`addExpense`), `expense.dart` (`categoryId` is required), the categories repository, and `lib/features/expenses/data/drift_expenses_repository.dart`, which already reads rates in force for the expense date from Drift.
7. `lib/app/app_providers.dart` and `goalsRatesProvider` / `shoppingRatesProvider`: the bridge pattern. Shopping may not import `features/expenses`.
8. `lib/core/sync/`: the action mechanism from T1c (`SyncQueue.enqueueAction`). The close is a `POST /shopping/lists/{list_id}/close` action on a list.

## What to build

1. **Bridge** in `lib/app/`: define an interface in `features/shopping/domain/`, for example `ShoppingExpenseGateway`, with two methods: list active expense categories (id and name) and create an expense with an explicit id, amount, currency, date, category and note. Implement it in `lib/app/` with the expenses repository and wire it in `app_providers.dart`. `features/shopping` must not import `features/expenses` or `features/rates`.
2. **Domain close logic**: a pure function that, given the list items, products and rates, returns the expense amount and currency following the API rules above. Reuse the T3 totals math. Name the refusals (`NothingBought`, `ListClosed`, `ListDeleted`, rates missing) with their own exceptions.
3. **Close writes locally first**, in one Drift transaction: create the expense with the deterministic id through the gateway (the expenses feature stores its own rates), set the list `status = closed`, `closed_at`, and `expense_id`. Then enqueue the close action with `SyncQueue.enqueueAction`, with payload `{category_id, spent_on}`. Order matters: the expense must reach the server, and the close action creates the same expense id server-side, so both must be idempotent.
4. **Close sheet**: opened from "Finish shopping" on the list detail screen (this replaces the disabled button from T3). Shows the list name, the number of bought items, the total in USD and Bs (`MoneyTriple`), the currency used, the date (default today, date picker), and a category picker that lists active expense categories. Save is disabled until a category is chosen, the list has at least one bought item, and rates are present. Show a clear message if rates are missing.
5. **After close**: the list leaves the open lists; the list detail screen becomes read-only (no buy, unbuy, add, edit or remove), and shows "Closed on <date>" and a link to the expense if the expenses feature has a detail screen (if not, show only the amount). Do not add a closed-list screen beyond that.
6. **Refusals in the UI**: short English messages from the named exceptions. Do not log user input.
7. **States**: loading, error (short message), saving, success, no bought items, no rates, no categories.
8. **Layout**: 360 dp with 2.0 text scale, no overflow; the sheet scrolls and keyboard does not cover Save. Theme and `ahorraColors` only.
9. **Do not add** recommendations or the price history screen. Those are out of scope for this phase.

## Copy (English)

| Element | Text |
|---|---|
| Action | Finish shopping |
| Sheet title | Close shopping list |
| Category label | Category |
| Date label | Date |
| Save | Save expense |
| Cancel | Cancel |
| Closed label | Closed on {date} |
| No bought items | Buy at least one item to close the list |

Map exceptions to short English messages.

## Tests (write them first and watch them fail)

1. "Finish shopping" is disabled with no bought items and shows the hint.
2. Closing with two bought items in USD creates an expense with the sum in USD, the category chosen, the note `Shopping list: <name>`, and the deterministic id; the list becomes closed with `closed_at` and `expense_id`.
3. Mixed currencies: the expense uses Bs, USD items converted with the BCV rate in force on `spent_on`, rounded once.
4. The expense id equals `uuid5(6f3e2c7d-9b5a-4e82-8f1c-3d4e5a6b7c8d, list_id)`. Closing again does not create a second expense.
5. A close with no category is refused; nothing is written.
6. Missing rates: Save disabled, message shown, nothing written.
7. The close action is enqueued with `{category_id, spent_on}` and the nested path resolves offline.
8. A closed list cannot be edited: buy, unbuy, add, edit and remove are refused with the named exception and their controls are hidden.
9. The expense appears in the expenses list (Drift stream) after close.
10. 360 dp with 2.0 text scale, no overflow, on the close sheet and the closed list.
11. `layer_dependencies_test.dart` passes; `features/shopping` does not import `features/expenses` or `features/rates`.

## Done when

- `flutter analyze` has no issues; `flutter test` all green.
- If Drift code changed, run `dart run build_runner build --delete-conflicting-outputs`; never edit `*.g.dart`.
- Format only changed files; no `dart format` on the whole repo; no new dependencies.
- Commit on `feat/expenses`: title `feat(shopping): close a list as an expense`, prose body wrapped near 72 characters. No `Co-Authored-By` line.
- Reply with the commit hash, files, `analyze` and `test` output tails, specs covered (S3, S6, S9), and anything not done.
