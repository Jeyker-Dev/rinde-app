# Antigravity prompt — Phase 3 (2/3), T5: add a contribution

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

Prerequisite: T4 is on `HEAD` (`6e7bc98`, docs `4e046fd`) and `flutter analyze` and `flutter test` are green.

---

You are implementing task **T5** of Phase 3 (goals) in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md`: UI copy and code in English; offline-first (UI reads only from Drift; writes go to Drift first, then `core/sync`); features never import each other; `domain/` is pure Dart; never `double` for money; every money amount stores its currency and the rate in effect.
2. `odd/tasks/fase3-metas.md` until `## Log`. Covers **S2** (the "Add contribution" button), **S3** (contributions are in scope, edit and delete are not), **S4** (currency and rate stored with each amount; history never recalculated), and **S6** (only deposits in this phase).
3. `docs/areas/design.md` (Metas rows) and `docs/areas/stitch-design.md`. Reuse the existing form patterns from `lib/features/expenses/presentation/` and the bottom sheets or dialogs already in the app.
4. T1, T3 and T4 code:
   - `lib/features/goals/domain/goal_contribution.dart` (`GoalCurrency`, `GoalContributionKind`, `GoalContribution`).
   - `lib/features/goals/domain/goal_rules.dart` (`parseGoalTargetUsd` is the parse helper for amounts; reuse it or extend it for contribution amounts).
   - `lib/features/goals/domain/goals_repository.dart`: `addContribution` already exists; do not change its contract.
   - `lib/features/goals/data/drift_goals_repository.dart`, method `addContribution`: it already reads the rates in force for `contributedOn` from Drift (`_findRateInForce`) and stores them on the row. The UI does not pass rates.
   - `lib/features/goals/presentation/goal_progress_card.dart`: the "Add contribution" `TextButton` (its `onAddContribution` callback is currently null).
   - `lib/features/goals/presentation/goals_screen.dart`: `onAddContribution` is a `ValueChanged<Goal>`, already threaded to the cards.
   - `lib/features/goals/presentation/create_goal_screen.dart` and `goals_providers.dart`: the create-goal controller and its error mapping, to follow the same pattern.
5. `lib/app/router.dart`: `/goals` and `/goals/new`, and `_GoalsContainer`, where `onAddContribution` must be wired.

## Copy (English)

| Element | Text |
|---|---|
| Sheet title | Add contribution |
| Amount | Amount |
| Currency | Currency (options: USD / Bs) |
| Date | Date |
| Note | Note (optional) |
| Save | Save contribution |
| Cancel | Cancel |

Map each domain exception to a short English message in the presentation layer. Do not log user input.

## What to build

1. **Add contribution sheet** (bottom sheet, or the screen pattern the app already uses for forms), opened from "Add contribution" on a goal card. It receives the goal's id and name; show the goal name in the sheet header.
2. **Fields**: amount (required, positive, parsed to `Decimal`, never `double`), currency (required, USD or Bs, default USD), date (default today, date picker), note (optional).
3. **Save**: call `GoalsRepository.addContribution` through a Riverpod controller in `goals_providers.dart`, following the T4 create controller. The write goes to Drift and is queued by the repository. The UI does not pass rates; the repository stores the rates in force for the date. On success, close the sheet; the list updates from the Drift streams.
4. **Show the rate used**: before saving, when currency is Bs, show the BCV rate in force, from the rates already exposed to the goals screen (`GoalsRatesSnapshot`, via the `goalsRatesProvider` already wired in `app_providers.dart`). Label it "BCV rate used". If no rate is available, show a short message and keep Save disabled for Bs. Never convert to USD in the sheet with a guessed rate.
5. **Wire the button**: in `router.dart`, pass `onAddContribution` through `_GoalsContainer` into `GoalsScreen`, and enable the "Add contribution" button on each card.
6. **Validation**: domain errors inline. Save disabled while saving. Invalid form writes nothing.
7. **States**: idle, saving, error (short message, nothing sensitive logged), success.
8. **Layout**: renders at 360 dp with 2.0 text scale without overflow; keyboard must not cover Save. Theme and `ahorraColors` only.
9. **Do not change** the list layout, the progress math (`computeGoalProgress`), or the create-goal form.

## Tests (write them first and watch them fail)

1. "Add contribution" opens the sheet with the goal's name.
2. Empty amount, zero or negative amount shows the inline error and writes nothing.
3. A USD contribution of 100 saves with currency `usd` and returns to the list; the card shows 100 saved and 25% on a target of 400.
4. A Bs contribution of 1,000 with stored BCV rate 50 counts as 20.00 USD on the card, using the rate stored on that contribution.
5. Changing the rate in Drift after saving does not change that contribution's USD value (history is not recalculated).
6. Bs with no rate available: Save disabled, message shown, nothing written.
7. Save failure shows the error and keeps the typed values.
8. Renders at 360 dp with 2.0 text scale without overflow.
9. `layer_dependencies_test.dart` still passes; `features/goals` does not import `features/rates` or other features.

## Done when

- `flutter analyze` has no issues; `flutter test` all green.
- If any Drift code changed (it should not), run `dart run build_runner build --delete-conflicting-outputs`; never edit `*.g.dart` by hand.
- Format only the files you change; no `dart format` on the whole repo. No new dependencies.
- Commit on `feat/expenses`: title `feat(goals): add contributions in USD or Bs`, prose body wrapped near 72 characters. No `Co-Authored-By` line.
- Reply with the commit hash, files, `analyze` and `test` output tails, specs covered (S2, S3, S4, S6), and anything not done.
