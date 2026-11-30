# Antigravity prompt — Phase 2, T7: Sync triggers, docs and client ADR

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

---

You are implementing task **T7** of Phase 2 in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (offline-first: the UI reads only from Drift; writes go to Drift first, then to the `core/sync` queue; features never import each other; `domain/` is pure Dart; UI copy in English).
2. `odd/tasks/fase2-gastos.md` until `## Log`. This task covers **S1** and **S4**. Read the Log entries L5 and L6 (the sync engine's error rules) before touching the engine.
3. `docs/README.md`, `docs/01-architecture.md`, `docs/areas/database.md`, `docs/areas/backend.md`, and `docs/changelog.md`. Follow the `project-docs` skill for the docs update.
4. Code to read, not rewrite: `lib/core/sync/sync_engine.dart` (`SyncEngine.sync()` returns `SyncRunResult`; it has a single in-flight run), `lib/core/sync/sync_queue.dart`, `lib/core/sync/sync_api.dart`, and `lib/app/app_providers.dart` (`syncEngineProvider`, `syncQueueProvider`, and the auth-expired `onExpired` handler).

## What to build

Add the triggers that run the sync engine and make sure they do not overlap:

1. **On app start**: after the app shell is mounted and the user is logged in, call `syncEngineProvider.sync()` once. Do not block the first frame; run it after the first frame.
2. **After a local write**: after any expense write (`addExpense`, `updateExpense`, `deleteExpense`) and any category write, request a sync. Put the trigger in `lib/app/` (for example a small `syncOnWriteProvider` or a listener on the sync queue) so the expenses feature does not import `core/sync` directly if the project rules forbid it; check what the T4 data layer already imports and follow that pattern. Do not call the API from the UI.
3. **Pull to refresh**: on `ExpensesScreen`, the `RefreshIndicator` calls the sync trigger and completes when the sync future completes, whatever its result. The screen still renders from Drift; the refresh only triggers the sync.
4. **Coalescing**: if a sync is requested while one is running, mark one follow-up run and do not start a second concurrent run. Two triggers in a row produce at most one extra run. Add this to `SyncEngine` or to a thin trigger wrapper around it, whichever keeps the engine's single-flight guarantee intact.
5. **Connectivity**: a failed run (network error, `5xx`) is not an error shown to the user; it is retried by the next trigger. Expected errors are not logged; unexpected errors are logged and not swallowed (use the project's logging pattern from `lib/core/`).

Docs (part of S1 and the task's closure):

6. Add a new ADR under `docs/` (follow the existing ADR location and numbering used by `project-docs`) titled "Client sync protocol": outbox order (categories before expenses), the retry and blocking rules from Log L6 (`4xx` blocks the row for 1 hour except DELETE `404`, which counts as done; network or `5xx` stops the run without marking rows), the incremental pull cursor (`GET /sync/changes`, rows with `since < updated_at <= now-30s`), and the decision that a server delete wins over pending local sends for the same id. State the limits: no version control on the server, so the last write wins; the server does not return error codes, so all `409` responses are handled as `4xx`.
7. Update `docs/areas/database.md` or `docs/areas/backend.md` where they describe sync, and add one line to `docs/changelog.md` for the expenses feature (Phase 2).

## Tests (write them first and watch them fail)

1. `SyncEngine`: two `sync()` calls while one is in flight produce exactly one extra run, never two concurrent runs (use a fake `SyncApi` with a completer to hold the first run).
2. A network failure during a run leaves the outbox rows unmarked and returns a result without throwing to the caller.
3. A `4xx` on a row blocks only that row for the documented period, and the next run skips it until then (use a fake clock).
4. The start trigger calls sync exactly once after the first frame (widget test with a fake engine).
5. Pull to refresh on `ExpensesScreen` invokes the trigger and the spinner ends when the trigger's future completes, including when it fails.
6. `test/architecture/layer_dependencies_test.dart` still passes; add an assertion only if a new import rule is introduced.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo. No new dependencies.
- Commit on `feat/expenses` as one or two work-unit commits: first the code and tests (`feat(sync): trigger sync on start, writes and refresh`), then the docs (`docs(sync): add the client sync protocol ADR`). Bodies explain what changed and why. No `Co-Authored-By` line.
- Reply with the commit hashes, the files, the output tail of `flutter analyze` and `flutter test`, which specs you covered (S1, S4), the ADR path, and anything you could not do (for example, if you could not run the app on a device).
