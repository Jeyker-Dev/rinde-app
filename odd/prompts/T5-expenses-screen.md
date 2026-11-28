# Antigravity prompt — Phase 2, T5: Expenses screen

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

---

You are implementing task **T5** of Phase 2 in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (UI reads only from Drift through providers, features never import each other, `domain/` is pure Dart, never use `double` for money, UI copy in English).
2. `odd/tasks/fase2-gastos.md` until `## Log`. This task covers **S2** and **S3**.
3. `docs/areas/stitch-design.md` (design system Mercado: tokens, MoneyTriple, ExpenseRow, category colors, approved patterns, 48 dp targets, minimum 12 px text) and the "Gastos" row of `docs/areas/design.md`.
4. The approved design capture: `docs/areas/screens/gastos.png`. Match its structure; use the app's tokens, not the capture's pixels.
5. Code to reuse, not reimplement:
   - `lib/features/expenses/domain/` (entities, `ExpensesRepository`, `DefaultCategories`) and `lib/features/expenses/presentation/category_colors.dart` (category color by id).
   - `lib/app/app_providers.dart` (`expensesRepositoryProvider`), `lib/app/router.dart` (route `/expenses` already shows `ExpensesScreen`).
   - `lib/core/ui/`: `AhorraTheme` and `AhorraTheme.money(...)` for every amount and rate, `AhorraColors`, `CurrencyTag`, `RateChip`, `SkeletonBox`, `keepTogether`.
   - `lib/core/money/money_format.dart` for es-VE formatting.
   - The rates screen (`lib/features/rates/presentation/`) as the reference for providers, loading skeletons, empty states and the 200 % text-size handling (`_RateCardPair`, `FittedBox` for large amounts).

## What to build

Replace the placeholder in `lib/features/expenses/presentation/expenses_screen.dart` with the Expenses screen, top to bottom:

1. **App bar** "Expenses" and the compact `RateChip` (same as Home; tapping it opens `/rates`). The current rates come from Drift through the app's existing rate providers, wired in `lib/app/` if the expenses feature needs them (the expenses feature must not import the rates feature).
2. **Month selector**: previous / next month buttons (48 dp, with tooltips) around the month label, e.g. "November 2026". Default: current month in Caracas time.
3. **Month total card (MoneyTriple)**: label "Spent in November 2026", total in USD in DM Mono 32/500, then a BCV row and a USDT row with `CurrencyTag`, the total in Bs and "@ <rate>" on the right, and the caption "Converted at today's rate".
4. **By category card**: a stacked horizontal bar with each category's share and, below, one row per category with its icon in a circle (category color at 15 %), name, and "$ <total> · <share> %" (DM Mono for the amount).
5. **Filter chips** (48 dp pills): "All" (default) plus one chip per category. Selecting one filters the list below **and** the totals above.
6. **Expense list grouped by day** (header like "Thu 12 Nov"), newest first. Each row: category icon in a circle, description (the note, or the category name when there is no note), a category chip (color at 15 %), and on the right the **original** amount in its currency ("Bs 11.110,00" or "$ 25,00") in DM Mono, with a second line: for Bs expenses "$ 50,50 · BCV @ 220,00" using the **saved** rate, for USD expenses "Paid in USD".
7. **Flat extended FAB** "Add expense" above the bottom navigation. In this task it calls an `onAddExpense` callback passed in from the router; leave the callback empty (the Add expense screen is T6).
8. **States**:
   - Loading: skeletons, no spinner.
   - Empty month: short message "No expenses in November 2026" and the "Add expense" action.
   - An expense whose saved BCV rate is still missing (not synced yet and no local rate) shows its original amount only, with the second line "Rate pending"; it is left out of the USD totals, and the total card says how many were left out.

## Money rules (pure Dart, in `domain/`, with unit tests)

- USD value of an expense: USD expenses as is; Bs expenses divided by their **saved** `bcvRateValue`, rounded half-even to 2 decimals. Never use the current rate for history.
- Month total in USD and per-category totals and shares (shares in percent with 1 decimal, sum shown as is).
- Total in Bs for the card: USD total × today's BCV rate and × today's USDT rate (this is the only place that uses today's rate, as the caption says).
- Use `Decimal`/`Rational` from the `decimal` package only; no `double` anywhere except where a chart API requires it (none here).

## Tests (write them first and watch them fail)

1. Domain: USD conversion with the saved rate, rounding, totals and shares, the "rate pending" exclusion, and the Bs totals at today's rates.
2. Widget tests with a fake `ExpensesRepository` and fixed clock:
   - shows the month total, category rows, and the day-grouped list with original amounts and saved-rate lines;
   - switching month changes the label and the data requested;
   - selecting a category chip filters the list and the totals;
   - empty month and loading states;
   - renders without overflow at 360 dp width with 2.0 text scale (follow the existing 200 % test in `test/features/rates/presentation/rates_screen_test.dart`).
3. `test/architecture/layer_dependencies_test.dart` still passes.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo. No new dependencies.
- Commit on `feat/expenses`: title `feat(expenses): add the expenses screen`, with a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tail of `flutter analyze` and `flutter test`, which specs you covered (S2, S3), and anything you could not do.
