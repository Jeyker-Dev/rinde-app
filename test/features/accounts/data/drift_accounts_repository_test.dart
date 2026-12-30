import 'dart:convert';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/accounts/data/drift_accounts_repository.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_errors.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SyncQueue queue;
  late DriftAccountsRepository repository;
  var now = DateTime.utc(2026, 12, 30, 12);

  setUp(() {
    now = DateTime.utc(2026, 12, 30, 12);
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db, now: () => now);
    repository = DriftAccountsRepository(
      database: db,
      syncQueue: queue,
      now: () => now,
    );
  });

  tearDown(() => db.close());

  Future<List<SyncOutboxRow>> outbox() => (db.select(
    db.syncOutbox,
  )..orderBy([(t) => OrderingTerm.asc(t.seq)])).get();

  Future<void> insertRate({
    required String id,
    required String kind,
    required String value,
    required String valueDate,
    required DateTime fetchedAt,
  }) {
    return db
        .into(db.exchangeRates)
        .insert(
          ExchangeRatesCompanion.insert(
            id: id,
            kind: kind,
            value: Decimal.parse(value),
            valueDate: valueDate,
            origin: 'manual',
            status: 'confirmed',
            fetchedAt: fetchedAt,
          ),
        );
  }

  test(
    'creating an account writes one row, enqueues one sync action, and exposes it in watchActiveAccounts',
    () async {
      final created = await repository.createAccount(
        name: '  Banesco VES  ',
        kind: AccountKind.bank,
        currency: AccountCurrency.ves,
      );

      expect(created.name, 'Banesco VES');
      expect(created.kind, AccountKind.bank);
      expect(created.currency, AccountCurrency.ves);
      expect(created.deletedAt, isNull);

      final active = await repository.watchActiveAccounts().first;
      expect(active, hasLength(1));
      expect(active.single.id, created.id);
      expect(active.single.name, 'Banesco VES');

      final queued = await outbox();
      expect(queued, hasLength(1));
      expect(queued.single.entity, 'account');
      expect(queued.single.entityId, created.id);
      expect(queued.single.operation, 'create');
      expect(jsonDecode(queued.single.payload), {
        'id': created.id,
        'name': 'Banesco VES',
        'kind': 'bank',
        'currency': 'ves',
      });
    },
  );

  test(
    'invalid account name or negative balance amount is rejected before writing',
    () async {
      await expectLater(
        () => repository.createAccount(
          name: '   ',
          kind: AccountKind.cash,
          currency: AccountCurrency.usd,
        ),
        throwsA(isA<InvalidAccountNameException>()),
      );

      final account = await repository.createAccount(
        name: 'Cash',
        kind: AccountKind.cash,
        currency: AccountCurrency.usd,
      );

      await expectLater(
        () => repository.renameAccount(accountId: account.id, name: ''),
        throwsA(isA<InvalidAccountNameException>()),
      );
      await expectLater(
        () => repository.recordBalance(
          accountId: account.id,
          amount: Decimal.parse('-0.01'),
          currency: AccountCurrency.usd,
          recordedOn: DateTime.utc(2026, 12, 30),
        ),
        throwsA(isA<InvalidAccountBalanceAmountException>()),
      );

      expect(await db.select(db.accounts).get(), hasLength(1));
      expect(await db.select(db.accountBalances).get(), isEmpty);
      expect(await outbox(), hasLength(1));
    },
  );

  test(
    'a balance in the wrong currency is rejected before writing; no row and no queued action',
    () async {
      final usdAccount = await repository.createAccount(
        name: 'USD Wallet',
        kind: AccountKind.cash,
        currency: AccountCurrency.usd,
      );

      await expectLater(
        () => repository.recordBalance(
          accountId: usdAccount.id,
          amount: Decimal.parse('100.00'),
          currency: AccountCurrency.ves,
          recordedOn: DateTime.utc(2026, 12, 30),
        ),
        throwsA(isA<AccountCurrencyMismatchException>()),
      );

      expect(await db.select(db.accountBalances).get(), isEmpty);
      expect(await outbox(), hasLength(1));
    },
  );

  test(
    'watchLatestBalances returns the latest balance per account ordered by recordedOn then createdAt',
    () async {
      final accA = await repository.createAccount(
        name: 'Alpha',
        kind: AccountKind.cash,
        currency: AccountCurrency.usd,
      );
      final accB = await repository.createAccount(
        name: 'Beta',
        kind: AccountKind.bank,
        currency: AccountCurrency.ves,
      );

      now = DateTime.utc(2026, 12, 28, 9);
      await repository.recordBalance(
        accountId: accA.id,
        amount: Decimal.parse('100.00'),
        currency: AccountCurrency.usd,
        recordedOn: DateTime.utc(2026, 12, 28),
      );

      // Same recordedOn, later createdAt wins.
      now = DateTime.utc(2026, 12, 29, 8);
      await repository.recordBalance(
        accountId: accA.id,
        amount: Decimal.parse('150.00'),
        currency: AccountCurrency.usd,
        recordedOn: DateTime.utc(2026, 12, 29),
      );
      now = DateTime.utc(2026, 12, 29, 18);
      final latestA = await repository.recordBalance(
        accountId: accA.id,
        amount: Decimal.parse('175.00'),
        currency: AccountCurrency.usd,
        recordedOn: DateTime.utc(2026, 12, 29),
      );

      // Older recordedOn entered later must NOT beat a newer recordedOn.
      now = DateTime.utc(2026, 12, 30, 10);
      await repository.recordBalance(
        accountId: accA.id,
        amount: Decimal.parse('50.00'),
        currency: AccountCurrency.usd,
        recordedOn: DateTime.utc(2026, 12, 27),
      );

      final latestB = await repository.recordBalance(
        accountId: accB.id,
        amount: Decimal.parse('5000.00'),
        currency: AccountCurrency.ves,
        recordedOn: DateTime.utc(2026, 12, 30),
      );

      final latest = await repository.watchLatestBalances().first;
      expect(latest.keys, containsAll([accA.id, accB.id]));
      expect(latest[accA.id]!.id, latestA.id);
      expect(latest[accA.id]!.amount, Decimal.parse('175.00'));
      expect(latest[accB.id]!.id, latestB.id);
      expect(latest[accB.id]!.amount, Decimal.parse('5000.00'));
    },
  );

  test(
    'saved rates on a balance stay unchanged even after newer rates are inserted',
    () async {
      await insertRate(
        id: 'bcv-1',
        kind: 'bcv',
        value: '220.50',
        valueDate: '2026-12-29',
        fetchedAt: DateTime.utc(2026, 12, 29, 9),
      );
      await insertRate(
        id: 'usdt-1',
        kind: 'usdt',
        value: '305.25',
        valueDate: '2026-12-29',
        fetchedAt: DateTime.utc(2026, 12, 29, 9),
      );

      final account = await repository.createAccount(
        name: 'Bank VES',
        kind: AccountKind.bank,
        currency: AccountCurrency.ves,
      );
      final recorded = await repository.recordBalance(
        accountId: account.id,
        amount: Decimal.parse('1000.00'),
        currency: AccountCurrency.ves,
        recordedOn: DateTime.utc(2026, 12, 29),
      );

      expect(recorded.bcvRateValue, Decimal.parse('220.50'));
      expect(recorded.bcvRateDate, DateTime.utc(2026, 12, 29));
      expect(recorded.usdtRateValue, Decimal.parse('305.25'));
      expect(recorded.usdtRateDate, DateTime.utc(2026, 12, 29));

      // Newer rates arrive later.
      await insertRate(
        id: 'bcv-2',
        kind: 'bcv',
        value: '280.00',
        valueDate: '2026-12-29',
        fetchedAt: DateTime.utc(2026, 12, 29, 20),
      );
      await insertRate(
        id: 'usdt-2',
        kind: 'usdt',
        value: '390.00',
        valueDate: '2026-12-30',
        fetchedAt: DateTime.utc(2026, 12, 30, 10),
      );

      final latest = await repository.watchLatestBalances().first;
      expect(latest[account.id]!.bcvRateValue, Decimal.parse('220.50'));
      expect(latest[account.id]!.usdtRateValue, Decimal.parse('305.25'));
    },
  );

  test('renaming an account updates Drift and queues a patch action', () async {
    final created = await repository.createAccount(
      name: 'Old Name',
      kind: AccountKind.cash,
      currency: AccountCurrency.usd,
    );
    now = now.add(const Duration(minutes: 5));

    final renamed = await repository.renameAccount(
      accountId: created.id,
      name: '  New Name  ',
    );

    expect(renamed.name, 'New Name');
    expect(renamed.updatedAt, now);

    final active = await repository.watchActiveAccounts().first;
    expect(active.single.name, 'New Name');

    final queued = await outbox();
    expect(queued, hasLength(2));
    expect(queued[1].entity, 'account');
    expect(queued[1].entityId, created.id);
    expect(queued[1].operation, 'patch');
    expect(jsonDecode(queued[1].payload), {'name': 'New Name'});
  });

  test(
    'deleting an account is soft: it leaves watchActiveAccounts while its balances remain in Drift',
    () async {
      final account = await repository.createAccount(
        name: 'Temp Bank',
        kind: AccountKind.bank,
        currency: AccountCurrency.ves,
      );
      final balance = await repository.recordBalance(
        accountId: account.id,
        amount: Decimal.parse('2500.00'),
        currency: AccountCurrency.ves,
        recordedOn: DateTime.utc(2026, 12, 30),
      );

      now = now.add(const Duration(minutes: 10));
      await repository.deleteAccount(account.id);

      expect(await repository.watchActiveAccounts().first, isEmpty);
      expect(await repository.watchLatestBalances().first, isEmpty);

      final rawAccounts = await db.select(db.accounts).get();
      expect(rawAccounts, hasLength(1));
      expect(rawAccounts.single.deletedAt?.toUtc(), now);

      final rawBalances = await db.select(db.accountBalances).get();
      expect(rawBalances, hasLength(1));
      expect(rawBalances.single.id, balance.id);
      expect(rawBalances.single.amount, Decimal.parse('2500.00'));

      final queued = await outbox();
      expect(queued.last.entity, 'account');
      expect(queued.last.entityId, account.id);
      expect(queued.last.operation, 'delete');
    },
  );

  test(
    'renaming, deleting, or recording a balance for a missing or deleted account throws AccountNotFoundException',
    () async {
      await expectLater(
        () => repository.renameAccount(accountId: 'missing', name: 'New'),
        throwsA(isA<AccountNotFoundException>()),
      );
      await expectLater(
        () => repository.deleteAccount('missing'),
        throwsA(isA<AccountNotFoundException>()),
      );
      await expectLater(
        () => repository.recordBalance(
          accountId: 'missing',
          amount: Decimal.parse('10.00'),
          currency: AccountCurrency.usd,
          recordedOn: DateTime.utc(2026, 12, 30),
        ),
        throwsA(isA<AccountNotFoundException>()),
      );

      final account = await repository.createAccount(
        name: 'Gone',
        kind: AccountKind.cash,
        currency: AccountCurrency.usd,
      );
      await repository.deleteAccount(account.id);

      await expectLater(
        () => repository.renameAccount(accountId: account.id, name: 'Still'),
        throwsA(isA<AccountNotFoundException>()),
      );
      await expectLater(
        () => repository.recordBalance(
          accountId: account.id,
          amount: Decimal.parse('5.00'),
          currency: AccountCurrency.usd,
          recordedOn: DateTime.utc(2026, 12, 30),
        ),
        throwsA(isA<AccountNotFoundException>()),
      );

      // Deleting an already soft-deleted account is idempotent.
      final outboxCountBefore = (await outbox()).length;
      await repository.deleteAccount(account.id);
      expect((await outbox()).length, outboxCountBefore);
    },
  );
}
