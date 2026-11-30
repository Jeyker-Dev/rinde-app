# Antigravity prompt — Phase 2, T6: Add expense screen

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

---

You are implementing task **T6** of Phase 2 in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (UI reads only from Drift through providers, features never import each other, `domain/` is pure Dart, never use `double` for money, UI copy in English).
2. `odd/tasks/fase2-gastos.md` until `## Log`. This task covers **S2** and **S3**.
3. `docs/areas/stitch-design.md` (Mercado tokens, 48 dp targets, minimum 12 px text, form and button patterns) and the "Agregar gasto" row of `docs/areas/design.md`.
4. The approved design capture for the screen, if present under `docs/areas/screens/` (look for the Add expense capture; if it is missing, say so in your reply and follow the Mercado patterns used by T5).
5. Code to reuse, not reimplement:
   - `lib/features/expenses/domain/` — `ExpensesRepository.addExpense(...)` / `updateExpense(...)` (they write to Drift first and queue the upload), `ExpenseCurrency`, `expense_rules.dart` (`normalizeExpenseAmount`, `normalizeExpenseNote`, Caracas date helpers), `expense_errors.dart`, `default_categories.dart`.
   - `lib/features/expenses/presentation/expenses_providers.dart` (`expenseCategoriesProvider`, `expensesRepositoryProvider` via `lib/app/app_providers.dart`) and `category_colors.dart`.
   - `lib/features/expenses/presentation/expenses_screen.dart` (T5): reuse its category icon/color treatment and its `onAddExpense` wiring.
   - `lib/app/router.dart`: the `/expenses` route already builds `ExpensesScreen` with `onAddExpense: () {}`. T6 replaces that empty callback with navigation to the new Add expense route.
   - `lib/core/ui/`: `AhorraTheme`, `AhorraTheme.money(...)`, `AhorraColors`, `CurrencyTag`, `RateChip`, `keepTogether`.
   - `lib/core/money/money_format.dart` for es-VE formatting and parsing.
   - The rates feature (`lib/features/rates/presentation/rates_providers.dart`) for the current BCV and USDT rates. The expenses feature must not import the rates feature: wire any rates provider through `lib/app/` as T5 did for `RateChip`, or reuse the existing app-level provider if T5 already exposes one.

## What to build

Create the Add expense screen (new file under `lib/features/expenses/presentation/`, e.g. `add_expense_screen.dart`) and its route, then change the T5 FAB callback in `router.dart` to open it. Top to bottom:

1. **App bar** "Add expense" with a back button (48 dp).
2. **Currency selector**: two 48 dp segments, "Bs" and "USD". Default: Bs.
3. **Amount field**: large amount input in DM Mono, with the currency tag. Accepts es-VE input (comma as decimal separator); rejects zero, negative, and more than 2 decimals with a visible message. Keyboard: numeric with decimal.
4. **Live conversion line** under the amount: for a Bs amount, "≈ $ 50,50 at BCV 220,00" using today's BCV rate; for a USD amount, "≈ Bs 11.110,00 at BCV 220,00". This preview is informational only; the saved value is computed from the rate that `addExpense` records for the date (see the repository contract). If the rate for the selected date is missing, show "Rate not available for this date" and disable the save button.
5. **Category**: a wrap of category chips (48 dp), one per category from `expenseCategoriesProvider`, each with its color. One must be selected to save. Archived categories are not offered.
6. **Note**: optional single-line text field; max 500 characters (use `normalizeExpenseNote`). Placeholder "Note (optional)".
7. **Date**: a date field defaulting to today in Caracas time; tapping opens the platform date picker; future dates are not allowed.
8. **Save button**: fixed to the bottom above the system inset, full width, label "Save expense". Disabled until amount, currency, category, and a valid rate are present. On save, call `addExpense` through a notifier/provider, then pop back to `/expenses`. Show an inline error if the domain throws a `BusinessRuleException` (use its message key or a short English message; do not log expected errors).

Errors and states: no spinner; disable the button while saving; keep the typed values if saving fails.

## Money rules

- The amount is a `Decimal` parsed from the text; never `double`. Normalize with `normalizeExpenseAmount` before calling the repository.
- The currency is `ExpenseCurrency.ves` or `ExpenseCurrency.usd` from the domain enum; never a raw string.
- Date handling uses the Caracas helpers in `expense_rules.dart`.

## Tests (write them first and watch them fail)

1. Domain or notifier unit tests with a fake `ExpensesRepository`:
   - parses es-VE amounts and rejects zero, negative and 3-decimal input;
   - Save is disabled until amount, currency, category and a valid rate are set;
   - saving calls `addExpense` with the normalized amount, currency, Caracas date, and trimmed note, then reports success;
   - a repository `BusinessRuleException` surfaces as an inline error and keeps the typed values.
2. Widget tests:
   - switching Bs/USD updates the live conversion line;
   - selecting a category enables Save; Save at 360 dp with 2.0 text scale renders with no overflow and the button stays visible;
   - the FAB on `/expenses` navigates to the new route (update `test/app/router_test.dart` accordingly).
3. `test/architecture/layer_dependencies_test.dart` still passes.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo. No new dependencies.
- Commit on `feat/expenses`: title `feat(expenses): add the add expense screen`, with a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tail of `flutter analyze` and `flutter test`, which specs you covered (S2, S3), and anything you could not do (for example, if the design capture was missing, or you did not run on a device).
