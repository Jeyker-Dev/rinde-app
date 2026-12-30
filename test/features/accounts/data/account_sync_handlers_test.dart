import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_api.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/accounts/data/account_sync_handlers.dart';
import 'package:ahorra_app/features/accounts/data/drift_accounts_repository.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSyncApi implements SyncApi {
  final List<String> calls = [];
  final List<(String, Map<String, dynamic>?)> requests = [];
  final Map<String, SyncResponse> responses = {};
  Map<String, dynamic> changes = {
    'next_cursor': '2026-12-30T13:00:00Z',
    'accounts': <dynamic>[],
    'account_balances': <dynamic>[],
    'tombstones': <dynamic>[],
  };

  @override
  Future<SyncResponse> put(String path, Map<String, dynamic> body) async {
    calls.add('PUT $path');
    requests.add(('PUT $path', body));
    return responses['PUT $path'] ?? SyncResponse(200, body);
  }

  @override
  Future<SyncResponse> post(String path, Map<String, dynamic> body) async {
    calls.add('POST $path');
    requests.add(('POST $path', body));
    return responses['POST $path'] ?? SyncResponse(200, body);
  }

  @override
  Future<SyncResponse> patch(String path, Map<String, dynamic> body) async {
    calls.add('PATCH $path');
    requests.add(('PATCH $path', body));
    return responses['PATCH $path'] ?? SyncResponse(200, body);
  }

  @override
  Future<SyncResponse> delete(String path) async {
    calls.add('DELETE $path');
    requests.add(('DELETE $path', null));
    return responses['DELETE $path'] ?? const SyncResponse(204, {});
  }

  @override
  Future<Map<String, dynamic>> changesSince(String? since) async {
    calls.add('GET /sync/changes');
    requests.add(('GET /sync/changes', null));
    return changes;
  }
}

void main() {
  late AppDatabase db;
  late AccountSyncHandler accountHandler;
  late AccountBalanceSyncHandler balanceHandler;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    accountHandler = AccountSyncHandler(db);
    balanceHandler = AccountBalanceSyncHandler(db);
  });

  tearDown(() => db.close());

  test(
    'incoming sync changes upsert an account and a balance and tombstone marks the account deleted',
    () async {
      final api = _FakeSyncApi()
        ..changes = {
          'next_cursor': '2026-12-30T13:00:00Z',
          'accounts': [
            {
              'id': 'acc-pulled',
              'name': 'Mercantil',
              'kind': 'bank',
              'currency': 'ves',
              'deleted_at': null,
              'created_at': '2026-12-30T11:00:00Z',
              'updated_at': '2026-12-30T11:00:00Z',
              'latest_balance': null,
            },
          ],
          'account_balances': [
            {
              'id': 'bal-pulled',
              'account_id': 'acc-pulled',
              'amount': '4500.75',
              'currency': 'ves',
              'recorded_on': '2026-12-30',
              'bcv_rate_value': '220.12345678',
              'bcv_rate_date': '2026-12-30',
              'usdt_rate_value': null,
              'usdt_rate_date': null,
              'created_at': '2026-12-30T11:05:00Z',
            },
          ],
          'tombstones': <dynamic>[],
        };

      final engine = SyncEngine(
        database: db,
        api: api,
        handlers: [accountHandler, balanceHandler],
      );

      await engine.sync();

      final accounts = await db.select(db.accounts).get();
      expect(accounts, hasLength(1));
      expect(accounts.single.name, 'Mercantil');
      expect(accounts.single.deletedAt, isNull);

      final balances = await db.select(db.accountBalances).get();
      expect(balances, hasLength(1));
      expect(balances.single.amount, Decimal.parse('4500.75'));
      expect(balances.single.bcvRateValue, Decimal.parse('220.12345678'));
      expect(balances.single.usdtRateValue, isNull);

      // Incoming tombstone (deleted_at set) marks the account deleted and keeps its balance.
      api.changes = {
        'next_cursor': '2026-12-30T14:00:00Z',
        'accounts': [
          {
            'id': 'acc-pulled',
            'name': 'Mercantil',
            'kind': 'bank',
            'currency': 'ves',
            'deleted_at': '2026-12-30T13:30:00Z',
            'created_at': '2026-12-30T11:00:00Z',
            'updated_at': '2026-12-30T13:30:00Z',
          },
        ],
        'account_balances': <dynamic>[],
        'tombstones': <dynamic>[],
      };

      await engine.sync();

      final deletedAccount = await db.select(db.accounts).getSingle();
      expect(
        deletedAccount.deletedAt?.toUtc(),
        DateTime.utc(2026, 12, 30, 13, 30),
      );
      final remainingBalances = await db.select(db.accountBalances).get();
      expect(remainingBalances, hasLength(1));
      expect(remainingBalances.single.id, 'bal-pulled');
    },
  );

  test(
    'SyncEngine pushes create, rename, balance, and delete using ahorra-api routes',
    () async {
      final now = DateTime.utc(2026, 12, 30, 12);
      final queue = SyncQueue(db, now: () => now);
      final repository = DriftAccountsRepository(
        database: db,
        syncQueue: queue,
        now: () => now,
      );

      final account = await repository.createAccount(
        name: 'Wallet',
        kind: AccountKind.cash,
        currency: AccountCurrency.usd,
      );
      await repository.renameAccount(accountId: account.id, name: 'Cash USD');
      final balance = await repository.recordBalance(
        accountId: account.id,
        amount: Decimal.parse('200.00'),
        currency: AccountCurrency.usd,
        recordedOn: DateTime.utc(2026, 12, 30),
      );

      final api = _FakeSyncApi()
        ..responses['POST /accounts'] = SyncResponse(201, {
          'id': account.id,
          'name': 'Wallet',
          'kind': 'cash',
          'currency': 'usd',
          'deleted_at': null,
          'created_at': '2026-12-30T12:00:00Z',
          'updated_at': '2026-12-30T12:00:00Z',
        })
        ..responses['PATCH /accounts/${account.id}'] = SyncResponse(200, {
          'id': account.id,
          'name': 'Cash USD',
          'kind': 'cash',
          'currency': 'usd',
          'deleted_at': null,
          'created_at': '2026-12-30T12:00:00Z',
          'updated_at': '2026-12-30T12:01:00Z',
        })
        ..responses['POST /accounts/${account.id}/balances'] =
            SyncResponse(201, {
              'id': balance.id,
              'account_id': account.id,
              'amount': '200.00',
              'currency': 'usd',
              'recorded_on': '2026-12-30',
              'bcv_rate_value': '220.12345678',
              'bcv_rate_date': '2026-12-30',
              'usdt_rate_value': '305.87654321',
              'usdt_rate_date': '2026-12-30',
              'created_at': '2026-12-30T12:02:00Z',
            });

      final engine = SyncEngine(
        database: db,
        api: api,
        handlers: [accountHandler, balanceHandler],
        now: () => now,
      );

      final result = await engine.sync();

      expect(result.offline, isFalse);
      expect(result.pushed, 3);
      expect(api.calls, [
        'POST /accounts',
        'PATCH /accounts/${account.id}',
        'POST /accounts/${account.id}/balances',
        'GET /sync/changes',
      ]);

      final storedAccount = await db.select(db.accounts).getSingle();
      expect(storedAccount.name, 'Cash USD');

      final storedBalance = await db.select(db.accountBalances).getSingle();
      expect(storedBalance.bcvRateValue, Decimal.parse('220.12345678'));
      expect(storedBalance.usdtRateValue, Decimal.parse('305.87654321'));

      // Soft delete pushes DELETE /accounts/<id>.
      api.calls.clear();
      api.responses['DELETE /accounts/${account.id}'] = SyncResponse(200, {
        'id': account.id,
        'name': 'Cash USD',
        'kind': 'cash',
        'currency': 'usd',
        'deleted_at': '2026-12-30T12:05:00Z',
        'created_at': '2026-12-30T12:00:00Z',
        'updated_at': '2026-12-30T12:05:00Z',
      });

      await repository.deleteAccount(account.id);
      final deleteResult = await engine.sync();
      expect(deleteResult.pushed, 1);
      expect(api.calls, [
        'DELETE /accounts/${account.id}',
        'GET /sync/changes',
      ]);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'AccountBalanceSyncHandler fails clearly on mismatched nullable rate pairs',
    () async {
      await accountHandler.applyServerRow({
        'id': 'acc-1',
        'name': 'Cash',
        'kind': 'cash',
        'currency': 'usd',
        'deleted_at': null,
        'created_at': '2026-12-30T10:00:00Z',
        'updated_at': '2026-12-30T10:00:00Z',
      });

      await expectLater(
        () => balanceHandler.applyServerRow({
          'id': 'bal-bad',
          'account_id': 'acc-1',
          'amount': '10.00',
          'currency': 'usd',
          'recorded_on': '2026-12-30',
          'bcv_rate_value': '220.00',
          'bcv_rate_date': null,
          'usdt_rate_value': null,
          'usdt_rate_date': null,
          'created_at': '2026-12-30T10:00:00Z',
        }),
        throwsA(isA<FormatException>()),
      );

      expect(await db.select(db.accountBalances).get(), isEmpty);
    },
  );
}
