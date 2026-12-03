# Antigravity prompt — Phase 3 (2/3), T3: goals list with two sections

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

Prerequisite: T1 (`6156cff`) and T2 (`a64b5d1`) are on `HEAD`, and `flutter analyze` and `flutter test` are green.

---

You are implementing task **T3** of Phase 3 (goals) in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md`: UI copy and code in English; offline-first (UI reads only from Drift); features never import each other; shared code goes in `core/`.
2. `odd/tasks/fase3-metas.md` until `## Log`. Covers **S2** (screen and states), **S7** (two sections by kind) and **S4**. Read L3 and L4.
3. The approved design: `docs/areas/design.md` (rows Metas and Metas – Vacío) and the screenshots `docs/areas/screens/metas.png` and `docs/areas/screens/metas-vacio.png`. Copy in the design is Spanish; the app copy is English (see the table below).
4. `docs/areas/stitch-design.md` (GoalProgress: progress bar in USD and the Bs equivalent at both rates).
5. Existing UI to reuse, not rewrite: `lib/core/ui/` (`MoneyTriple`, `RateChip`, `StaleRateBanner`, `ahorraColors`) and the Income or Expenses list screens as the layout pattern.
6. T1 and T2 code: `lib/features/goals/domain/goal.dart`, `goal_contribution.dart`, `goal_progress.dart` (`computeGoalProgress`, `GoalWithProgress`), `lib/features/goals/data/drift_goals_repository.dart`, and `lib/features/goals/presentation/goals_screen.dart` (the current placeholder).
7. `lib/app/router.dart` and `lib/app/app_providers.dart`: where the goals route and the rates providers are wired.

## Copy (English, as required by AGENTS.md)

| Design (Spanish) | App (English) |
|---|---|
| Metas | Goals |
| Ahorrado en metas | Saved in goals |
| Todavía no tienes metas | You don't have any goals yet |
| + Crear meta | Create goal |
| + Nueva meta | New goal |
| Agregar aporte | Add contribution |
| Ahorro | Savings |
| Inversión | Investment |

Section headers: "Savings" and "Investment". Each section shows its own goals, and an empty section can be hidden or show a short line, but the screen's empty state is shown only when there are no goals at all.

## What to build

1. **Goals list screen** (`lib/features/goals/presentation/`), replacing the placeholder. It reads only from Drift through the repository (watch a stream if the repository offers one; if not, add one in `drift_goals_repository.dart` using the existing Drift query style). Goals are grouped by `kind` into two sections, `Savings` and `Investment`. Within a section, order by name, then id, the same as the API.
2. **Progress card** (`GoalProgress` card): name, saved amount in USD, percent, a progress bar on the light track, the remaining amount, and the Bs equivalents at BCV and USDT (from `computeGoalProgress`). Show "Reached" when `reached` is true. The card has an "Add contribution" button; in this task it is rendered but disabled, and T5 wires it.
3. **Totals header**: total saved across goals in USD, with the Bs equivalents at both rates, using the existing `MoneyTriple` widget.
4. **Empty state**: icon, "You don't have any goals yet", and a "Create goal" button. The button is rendered but disabled; T4 wires it.
5. **Rates**: today's BCV and USDT rates come from the rates feature. Features cannot import each other, so wire them in `lib/app/app_providers.dart` (or the place the codebase already uses to combine features): the goals screen receives the rates as parameters or through a provider defined in `app/`. The goals feature itself must not import `features/rates`. If a rate is missing or stale, show the existing `StaleRateBanner` and pass null to `computeGoalProgress`, so the Bs equivalents show as absent, not zero.
6. **States**: loading (skeleton or progress indicator used elsewhere in the app), error (translate to a short message, log nothing sensitive), empty, and populated.
7. **Layout**: must render at 360 dp width with 2.0 text scale without overflow. Use the theme and `ahorraColors`; no hard-coded colors.

## Tests (write them first and watch them fail)

1. Empty state: no goals shows "You don't have any goals yet" and the disabled "Create goal" button.
2. Grouping: one savings goal and one investment goal show under their own headers; a goal never appears in both.
3. Progress card: a goal with a deposit of 100 on a target of 400 shows 25%, 100 saved, 300 remaining, and the Bs equivalents when rates are present.
4. Missing rates: no Bs equivalents are shown, and the stale banner appears; no zero values.
5. Reached goal shows "Reached".
6. Totals header sums saved amounts across goals.
7. Screen renders at 360 dp with 2.0 text scale without overflow.
8. `test/architecture/layer_dependencies_test.dart` still passes; `features/goals` does not import `features/rates` or any other feature.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Run `dart run build_runner build --delete-conflicting-outputs` if any Drift code changed; never edit `*.g.dart` by hand.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No new dependencies.
- Commit on `feat/expenses`: title `feat(goals): list savings and investment goals with progress`, with a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tails of `flutter analyze` and `flutter test`, which specs you covered (S2, S7, S4), where the rates are wired, and anything you could not do.
