# Antigravity prompt — Phase 3 (3/3), T3: buy items and totals

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

Prerequisite: T1c is on `HEAD` (commit `c75cfd3`, see `odd/tasks/fase3-compras.md`) and `flutter analyze` and `flutter test` are green. Do not start before T1c is merged into this branch.

---

You are implementing task **T3** of Phase 3 (shopping) in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md`: UI copy and code in English; offline-first (UI reads only from Drift); features never import each other; `domain/` is pure Dart; never `double` for money; every amount stores its currency and the rate in effect.
2. `odd/tasks/fase3-compras.md` until `## Log`. This task covers **S2** (buy mode and summary), **S3** (buy and unbuy only; close is T4), **S4** (rates stored with each purchase), and **S6** (buy and unbuy rules, totals rounding). Read L5 and the T1c entry.
3. `docs/areas/design.md` (rows Compras – En el súper, Compras – Lista sugerida) and `docs/areas/stitch-design.md`: ShoppingItemRow (buy mode: checkbox, price confirmation inline, old price struck through when it changed), summary bar fixed above the navigation ("Finalizar compra" in buy mode, "Ir al súper" in the list), `SellUsdtCard` as a ticket with total and USDT to sell. Design copy is Spanish; app copy is English.
4. `~/Work/ahorra-api/docs/areas/shopping.md`, sections `buy_item`, `unbuy_item`, `list_totals`. Rules to mirror:
   - Buy takes an explicit price and currency (both or neither), or uses the product's `last_price`. If there is no price at all, the buy is refused.
   - Buy needs today's BCV and USDT rates. Without them, the buy is refused.
   - Buying an already-bought item corrects it: same purchase, original `bought_at` kept.
   - Unbuy returns the item to `pending` and restores the product's `last_price` to the most recent remaining purchase, or nothing if none remain. Unbuying a pending item is a no-op.
   - Totals: `estimated` sums `price × quantity` for pending items that have a `last_price` (count the rest as unpriced). `bought` sums the purchased items at their bought price. Convert USD to Bs with the BCV rate. `total_usd = total_ves / bcv`, `usdt_to_sell = total_ves / usdt`. Round each final total once, to 2 decimals, half-even. Never round intermediate values.
5. T1 and T2 code: `lib/features/shopping/domain/` (items, products, rules, errors, repository port), `data/drift_shopping_repository.dart`, `presentation/shopping_list_detail_screen.dart` (currently pending items only), `presentation/shopping_providers.dart`.
6. The T1c change: the new action enqueue method in `lib/core/sync/`. Use it for buy and unbuy; do not add a new sync mechanism.
7. Rates: `lib/app/app_providers.dart`, `goalsRatesProvider` (the pattern: map `currentRatesProvider` and `currentTimeProvider` into a snapshot without importing `features/rates` from shopping). Build the same kind of snapshot for shopping, defined in `features/shopping/presentation/`.
8. Core widgets to reuse, not rewrite: `lib/core/ui/` (`TicketCard`, `PriceTag`, `MoneyTriple`, `RateChip`, `StaleRateBanner`).

## What to build

1. **Repository and domain**: add `buyItem({required String itemId, Decimal? price, ShoppingCurrency? currency})`, `unbuyItem({required String itemId})`, and a `watchTotals(String listId, ...)` or a pure function that computes totals from the list items, products and rates. Put the math in `domain/` as a pure function with `Decimal`, following the API rules above. Name each refusal (no price, no rates, closed list, already pending) with its own exception.
2. **Buy writes locally first**: in one Drift transaction, update the item (`bought`, `bought_price`, `bought_currency`, `bought_at`), write a `product_prices` row with the BCV and USDT rates in force today, and update the product's `last_price` and currency to the most recent purchase. Then enqueue the buy action through the T1c mechanism. Unbuy mirrors this: restore the item to pending, clear `bought_*`, recompute the product's `last_price` from the remaining purchases, enqueue the unbuy action.
3. **Buy mode on the list detail screen**: each pending item has a checkbox (48 dp). Tapping it asks for the real price inline (prefilled with the product's `last_price`, currency selectable). If the price changed, show the old price struck through in `on-surface-muted`. Bought items move to a "Bought" section (or stay in place with a checked state; follow the design). Correcting a bought item opens the same inline price confirmation. A bought item can be unbought from its row.
4. **Summary bar**: fixed above the bottom navigation, `surface-high`, no shadow. Shows the `SellUsdtCard` ticket: total in USD and Bs (`MoneyTriple`), the USDT amount to sell, and the BCV and USDT rates used (`RateChip`). Main action: "Ir al súper" in the list, "Finalizar compra" in buy mode (T4 wires its behavior; in T3 it shows the same totals and a disabled button with a short note, nothing more).
5. **Rates**: a shopping rates snapshot from `app_providers.dart`. If either rate is missing or stale, show `StaleRateBanner`; buying is refused with a clear message; totals show no Bs values (never zero).
6. **Refusals in the UI**: short English messages from the named exceptions. Do not log user input.
7. **States**: loading, error (short message), empty list (existing hint), populated, no rates.
8. **Layout**: 360 dp with 2.0 text scale, no overflow; the summary bar and keyboard do not overlap.
9. **Do not add** close list, expense creation, recommendations or price history. Those are T4 and out of scope.

## Tests (write them first and watch them fail)

1. Buy with an explicit price and currency sets the item to bought, writes a price row with today's rates, and updates `last_price`.
2. Buy with no price and a product with no `last_price` is refused with a named exception; nothing is written.
3. Buy with no rates today is refused; nothing is written.
4. Buying a bought item corrects the same purchase and keeps the original `bought_at`.
5. Unbuy returns the item to pending and restores `last_price` from the remaining purchases, or clears it when none remain.
6. Unbuying a pending item is a no-op.
7. Totals with two pending priced items and one bought item: estimated and bought amounts match the rules; USD to Bs uses BCV; USDT to sell uses USDT; each total rounded once, half-even.
8. A product with a changed price shows the old price struck through in the buy confirmation.
9. Missing rates: no Bs values in the summary, banner shown, no zeros.
10. Buy and unbuy enqueue the action with the right payload, and the nested path resolves offline.
11. 360 dp with 2.0 text scale, no overflow, on the detail screen with the summary bar.
12. `layer_dependencies_test.dart` passes; `features/shopping` does not import `features/rates`, `features/expenses`, or `features/goals`.

## Done when

- `flutter analyze` has no issues; `flutter test` all green.
- If Drift code changed, run `dart run build_runner build --delete-conflicting-outputs`; never edit `*.g.dart`.
- Format only changed files; no `dart format` on the whole repo; no new dependencies.
- Commit on `feat/expenses`: title `feat(shopping): buy items and show totals in USD, Bs and USDT`, prose body wrapped near 72 characters. No `Co-Authored-By` line.
- Reply with the commit hash, files, `analyze` and `test` output tails, specs covered (S2, S3, S4, S6), and anything not done.
