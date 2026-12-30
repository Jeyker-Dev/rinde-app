# Antigravity prompt — Phase 4, available total on Home (Keystone #193)

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo.

Branch: create `feat/home-available` from `master` and work only there. Do not push, do not merge, do not touch `master`.

Prerequisite: `master` at `4d06f34` or later (accounts domain, persistence, and screens merged; Keystone #190, #191, and #192 Done). `flutter analyze` and `flutter test` are green on it.

---

You are adding the available-balance card to the Home screen of the Flutter app `rinde` (Dart package `ahorra_app`, Riverpod, Drift, go_router). The accounts domain, persistence, and screens already exist. This task adds one card on Home that shows the total available in USD and Bs, and opens the accounts screen when tapped.

## Read first (in this order)

1. `AGENTS.md`: offline-first; the UI reads only from Drift; features never import each other; `domain/` is pure Dart; never `double` for money.
2. `docs/roadmap.md`, Phase 4.
3. `lib/features/accounts/domain/available_balance.dart`: `computeAvailableBalance` and its result types. Use it as it is; do not change `domain/`.
4. `lib/features/accounts/presentation/accounts_providers.dart`: the accounts providers and `AccountsRatesSnapshot`. Reuse them.
5. `lib/features/home/presentation/home_screen.dart`: the body structure, the rates card, and the banners. `HomeRatesSummary` is the pattern to follow for passing data into Home.
6. `lib/app/router.dart`, the `_HomeContainer` (around line 230): this is where the rates summary is built from providers. The accounts total is built the same way, in the composition layer.
7. `lib/app/app_providers.dart`, around `accountsRatesProvider` and `goalsRatesProvider`.
8. The goals progress card as a visual reference: `lib/features/goals/presentation/goal_progress_card.dart`.

## Decisions already made (do not reopen)

- Home does not import `accounts`. The accounts total is computed in the composition layer (`app_providers.dart` or a provider next to it) and passed into `HomeScreen` as a plain summary object, the same way `HomeRatesSummary` is passed.
- The total uses the rates in force now, through `accountsRatesProvider`. Saved balances are never recalculated.
- The card shows the USD total and the Bs total at BCV, and the Bs total at USDT, the same two rates used on Home and in goals. A missing rate shows "—" for that Bs line, never zero.
- Accounts without a balance are not counted as zero. The card shows how many accounts have "sin registro" when there is at least one.
- With no active accounts, the card shows an empty state that says there are no accounts yet, with a button that opens `/accounts`.
- Tapping the card opens `/accounts`.
- Home reads only from Drift through the accounts providers, never from the API.

## What to build

1. **Summary object** `HomeAvailableSummary` in `lib/features/home/presentation/`: plain fields for the formatted USD text, the BCV Bs text, the USDT Bs text, the number of accounts without a record, the number of active accounts, and a flag for the empty state. Formatting uses the same helpers as the rates card (`formatVeDecimal` for Bs).
2. **Card** `AvailableBalanceCard` in `lib/features/home/presentation/`: title "Disponible", the USD total as the main figure, the two Bs lines, a note with the count of accounts without a record when it is greater than zero, and the empty state. The whole card is tappable and opens `/accounts`. Follow the design tokens and card style used by the rates card and the goals card.
3. **HomeScreen**: accepts an optional `HomeAvailableSummary` and shows the card under the rates chip. When null, the card is not shown.
4. **Composition**: a provider in `lib/app/app_providers.dart` that combines the active accounts, their latest balances, and `accountsRatesProvider`, calls `computeAvailableBalance`, and returns the summary object. `_HomeContainer` in `lib/app/router.dart` reads it and passes it to `HomeScreen`, following the rates pattern. The formatting of the summary happens here or in a helper that does not import the accounts feature from Home.
5. **Navigation**: the card's `onTap` goes to `/accounts`, wired in `_HomeContainer`, the same way `onOpenRates` is wired.
6. **Do not** change the accounts domain, the accounts screens, the Settings entry, or the rates feature. Do not add a new endpoint or a new dependency.

## Tests (write them first and watch them fail)

1. With no active accounts, the card shows the empty state and a button that opens `/accounts`.
2. With two accounts, one in USD and one in VES, the card shows the USD total and both Bs lines computed at the current rates.
3. With an account that has no balance, the card shows "sin registro" for it, and the total does not count it as zero.
4. When the USDT rate is missing, the USDT Bs line shows "—" and the BCV line is still shown.
5. Tapping the card navigates to `/accounts`.
6. The composition provider returns the same total that `computeAvailableBalance` returns for the same inputs, using a fake accounts repository and fixed rates.
7. The card is not shown when the summary is null.
8. `test/architecture/layer_dependencies_test.dart` still passes: nothing under `lib/features/home/` imports `accounts` or `goals`, and nothing under `lib/features/accounts/` imports `home`.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- No new dependencies. No generated file is edited by hand.
- Commit on `feat/home-available`, with a Conventional Commit title, for example `feat(home): show the available balance card`. The body explains what changed and why (the total is computed in the composition layer because Home cannot import accounts, the rates in force are used, accounts without a balance are not counted as zero). No `Co-Authored-By` line.
- Reply with the commit hash, the files, the analyze and test tails, which tests above you covered, and anything you could not do. Say explicitly that the Binance balance (#194 and #195) is not part of this task.
