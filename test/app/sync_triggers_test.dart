import 'dart:async';

import 'package:ahorra_app/app/app.dart';
import 'package:ahorra_app/app/app_providers.dart';
import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/db/database_provider.dart';
import 'package:ahorra_app/core/network/api_dio_provider.dart';
import 'package:ahorra_app/core/sync/sync_api.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_tokens.dart';
import 'package:ahorra_app/features/auth/domain/pin_store.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/rates/domain/exchange_rate.dart';
import 'package:ahorra_app/features/rates/domain/rates_repository.dart';
import 'package:ahorra_app/features/rates/presentation/rates_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _FakeAccountsRepository implements AccountsRepository {
  @override
  Stream<List<Account>> watchActiveAccounts() => Stream.value(const []);

  @override
  Stream<Map<String, AccountBalance>> watchLatestBalances() =>
      Stream.value(const {});

  @override
  Future<Account> createAccount({
    required String name,
    required AccountKind kind,
    required AccountCurrency currency,
  }) => throw UnimplementedError();

  @override
  Future<Account> renameAccount({
    required String accountId,
    required String name,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteAccount(String accountId) => throw UnimplementedError();

  @override
  Future<AccountBalance> recordBalance({
    required String accountId,
    required Decimal amount,
    required AccountCurrency currency,
    required DateTime recordedOn,
  }) => throw UnimplementedError();
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this._hasTokensFuture);

  final Future<bool> _hasTokensFuture;

  @override
  Future<bool> hasTokens() => _hasTokensFuture;

  @override
  Future<AuthTokens> login({required String email, required String password}) =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}
}

class _FakeNoPinStore implements PinStore {
  @override
  Future<bool> hasPin() async => false;

  @override
  Future<void> setPin(String pin) async {}

  @override
  Future<bool> verifyPin(String pin) async => false;

  @override
  Future<void> clearPin() async {}
}

class _FakeRatesRepository implements RatesRepository {
  @override
  Stream<CurrentRatesSnapshot> watchCurrentRates({
    required DateTime todayCaracas,
  }) => Stream.value(const CurrentRatesSnapshot(bcv: null, usdt: null));

  @override
  Stream<List<ExchangeRate>> watchHistory({
    required RateKind kind,
    required DateTime fromDate,
    required DateTime toDate,
  }) => Stream.value(const []);

  @override
  Stream<List<ExchangeRate>> watchRecentUpdates({int limit = 20}) =>
      Stream.value(const []);

  @override
  Future<void> refresh({int days = 30}) async {}
}

class _FakeExpensesRepository implements ExpensesRepository {
  _FakeExpensesRepository(this.events);

  final List<String> events;

  @override
  Stream<List<ExpenseCategory>> watchCategories() => Stream.value(const []);

  @override
  Stream<List<Expense>> watchMonth(int year, int month, {String? categoryId}) =>
      Stream.value(const []);

  @override
  Future<Expense> addExpense({
    String? id,
    required String categoryId,
    required Decimal amount,
    required ExpenseCurrency currency,
    required DateTime spentOn,
    String? note,
  }) => throw UnimplementedError();

  @override
  Future<void> updateExpense(Expense expense) => throw UnimplementedError();

  @override
  Future<void> deleteExpense(String id) => throw UnimplementedError();

  @override
  Future<void> ensureDefaultCategories() async {
    events.add('ensureDefaultCategories');
  }
}

class _RecordingSyncEngine implements SyncEngine {
  _RecordingSyncEngine({this.events, this.onSync});

  final List<String>? events;
  final Future<SyncRunResult> Function()? onSync;
  int syncCalls = 0;

  @override
  Future<SyncRunResult> sync() async {
    syncCalls++;
    events?.add('sync');
    if (onSync != null) {
      return onSync!();
    }
    return const SyncRunResult(pushed: 0, blocked: 0, offline: false);
  }
}

class _NoopSyncApi implements SyncApi {
  @override
  Future<Map<String, dynamic>> changesSince(String? since) async => {
    'next_cursor': '2026-11-30T12:00:00Z',
    'expense_categories': <dynamic>[],
    'expenses': <dynamic>[],
    'tombstones': <dynamic>[],
  };

  @override
  Future<SyncResponse> delete(String path) async => const SyncResponse(204, {});

  @override
  Future<SyncResponse> put(String path, Map<String, dynamic> body) async =>
      SyncResponse(200, body);

  @override
  Future<SyncResponse> post(String path, Map<String, dynamic> body) async =>
      SyncResponse(200, body);

  @override
  Future<SyncResponse> patch(String path, Map<String, dynamic> body) async =>
      SyncResponse(200, body);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  testWidgets(
    'start trigger runs sync once after the first frame and after default categories',
    (tester) async {
      final authCompleter = Completer<bool>();
      final events = <String>[];
      final fakeRepo = _FakeExpensesRepository(events);
      final fakeEngine = _RecordingSyncEngine(events: events);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _FakeAuthRepository(authCompleter.future),
            ),
            pinStoreProvider.overrideWithValue(_FakeNoPinStore()),
            ratesRepositoryProvider.overrideWithValue(_FakeRatesRepository()),
            accountsRepositoryProvider.overrideWithValue(
              _FakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(fakeRepo),
            syncEngineProvider.overrideWithValue(fakeEngine),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 30, 12),
            ),
          ],
          child: const AhorraApp(),
        ),
      );

      expect(fakeEngine.syncCalls, 0);

      authCompleter.complete(true);
      await tester.pumpAndSettle();

      expect(fakeEngine.syncCalls, 1);
      expect(events, ['ensureDefaultCategories', 'sync']);
    },
  );

  test(
    'expensesRepositoryProvider triggers sync after addExpense, updateExpense, deleteExpense, and ensureDefaultCategories',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final fakeEngine = _RecordingSyncEngine();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          apiDioProvider.overrideWithValue(Dio()),
          syncEngineProvider.overrideWithValue(fakeEngine),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });

      final repo = container.read(expensesRepositoryProvider);

      await repo.ensureDefaultCategories();
      await Future<void>.delayed(Duration.zero);
      expect(fakeEngine.syncCalls, 1);

      final created = await repo.addExpense(
        categoryId: DefaultCategories.groceriesId,
        amount: Decimal.parse('12.00'),
        currency: ExpenseCurrency.usd,
        spentOn: DateTime.utc(2026, 11, 30),
      );
      await Future<void>.delayed(Duration.zero);
      expect(fakeEngine.syncCalls, 2);

      await repo.updateExpense(
        Expense(
          id: created.id,
          categoryId: DefaultCategories.groceriesId,
          amount: Decimal.parse('15.00'),
          currency: ExpenseCurrency.usd,
          spentOn: DateTime.utc(2026, 11, 30),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(fakeEngine.syncCalls, 3);

      await repo.deleteExpense(created.id);
      await Future<void>.delayed(Duration.zero);
      expect(fakeEngine.syncCalls, 4);
    },
  );

  test(
    'syncTriggerProvider completes without logging on offline result and logs + rethrows unexpected errors',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final offlineEngine = _RecordingSyncEngine(
        onSync: () async =>
            const SyncRunResult(pushed: 0, blocked: 0, offline: true),
      );
      final failingEngine = _RecordingSyncEngine(
        onSync: () async => throw StateError('unexpected bug'),
      );

      final reportedErrors = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = reportedErrors.add;
      addTearDown(() => FlutterError.onError = previousOnError);

      final offlineContainer = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          apiDioProvider.overrideWithValue(Dio()),
          syncEngineProvider.overrideWithValue(offlineEngine),
        ],
      );
      addTearDown(offlineContainer.dispose);

      await offlineContainer.read(syncTriggerProvider)();
      expect(reportedErrors, isEmpty);

      final failingContainer = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          apiDioProvider.overrideWithValue(Dio()),
          syncEngineProvider.overrideWithValue(failingEngine),
        ],
      );
      addTearDown(failingContainer.dispose);

      await expectLater(
        () => failingContainer.read(syncTriggerProvider)(),
        throwsStateError,
      );
      expect(reportedErrors, hasLength(1));
      expect(reportedErrors.single.exception, isA<StateError>());

      // Keep _NoopSyncApi referenced to verify SyncApi compatibility if needed.
      expect(_NoopSyncApi(), isNotNull);
    },
  );
}
