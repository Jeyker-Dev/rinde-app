# Antigravity prompt — Phase 3, T1: PIN storage

Copy everything below the line into Antigravity, with the workspace open at the root of the `rinde` repo on branch `feat/expenses`.

---

You are implementing task **T1** of Phase 3 in the Flutter app `rinde` (Dart package `ahorra_app`). Work only on branch `feat/expenses`; do not push, do not merge, do not touch `master`.

## Read first (in this order)

1. `AGENTS.md` (single user, login only; never use `double`; generated files never by hand; UI copy in English).
2. `odd/tasks/fase3-desbloqueo.md` until `## Log`. This task covers **S4** and **S5**.
3. `lib/features/auth/domain/token_store.dart` and `lib/features/auth/data/secure_storage_token_store.dart`: the existing pattern for secure storage. Follow it.

## What to build

A local PIN store in the auth feature (or in `core/` if the rules in `AGENTS.md` require it; state which in your reply):

1. Domain: an abstract `PinStore` (in `domain/`, pure Dart, no Flutter or `flutter_secure_storage` imports) with `Future<bool> hasPin()`, `Future<void> setPin(String pin)`, `Future<bool> verifyPin(String pin)`, `Future<void> clearPin()`.
2. Validation: a PIN is exactly 4 digits (`0`–`9`). Reject anything else with a named domain exception (one per business rule, per the project's error-handling rules). No logging of PIN values, ever.
3. Storage: `setPin` generates a random 16-byte salt and stores a salted hash of the PIN in the secure storage. Use a standard, vetted hash: `PBKDF2-HMAC-SHA256` with at least 100,000 iterations, via the `cryptography` package if it is already in the lockfile, or ask before adding a new dependency. Do not write your own hash. Store salt and hash in secure storage only. Never write the PIN or its hash to Drift, shared preferences, or logs.
4. `verifyPin` compares in constant time (compare every byte; do not short-circuit).
5. `clearPin` removes salt and hash. It is called on logout.
6. Wire the store into a Riverpod provider in `lib/app/` or the auth providers file, following the existing token store provider.

## Tests (write them first and watch them fail)

1. Domain: rejects PINs that are not exactly 4 digits (short, long, letters, empty).
2. Store with an in-memory fake of secure storage: `setPin` then `verifyPin` with the right PIN returns true; wrong PIN returns false; `hasPin` reflects state; `clearPin` makes `hasPin` false and `verifyPin` false.
3. Stored values do not contain the PIN in plain text (assert the raw stored strings do not include the PIN).
4. `setPin` twice with the same PIN produces different stored hashes (different salts).
5. `test/architecture/layer_dependencies_test.dart` still passes.

## Done when

- `flutter analyze` has no issues and `flutter test` is all green.
- Format only the files you create or change; do not run `dart format` on the whole repo.
- If you need a new dependency, stop and report it; do not add it on your own.
- Commit on `feat/expenses`: title `feat(auth): store a local PIN as a salted hash`, with a body explaining what changed and why. No `Co-Authored-By` line.
- Reply with the commit hash, the files, the output tail of `flutter analyze` and `flutter test`, which specs you covered (S4, S5), the chosen hash implementation and where it comes from, and anything you could not do.
