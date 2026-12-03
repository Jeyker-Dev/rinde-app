import 'dart:async';

import 'package:ahorra_app/core/db/database_provider.dart';
import 'package:ahorra_app/core/network/api_dio_provider.dart';
import 'package:ahorra_app/core/sync/sync_api.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/auth/data/auth_session_delegate.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/auth/presentation/lock_providers.dart';
import 'package:ahorra_app/features/expenses/data/drift_expenses_repository.dart';
import 'package:ahorra_app/features/expenses/data/expense_sync_handlers.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/expenses/presentation/expenses_providers.dart';
import 'package:ahorra_app/features/goals/data/drift_goals_repository.dart';
import 'package:ahorra_app/features/goals/data/goal_sync_handlers.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:ahorra_app/features/goals/presentation/goals_providers.dart';
import 'package:ahorra_app/features/rates/domain/exchange_rate.dart';
import 'package:ahorra_app/features/rates/domain/rate_calculations.dart';
import 'package:ahorra_app/features/rates/presentation/rates_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

/// Composition-root overrides wiring `core/` and cross-feature ports.
final List<Override> appProviderOverrides = [
  authTokenDelegateProvider.overrideWith((ref) {
    return AuthSessionDelegate(
      tokenStore: ref.watch(tokenStoreProvider),
      authRepository: ref.watch(remoteAuthRepositoryProvider),
      onExpired: () async {
        ref.read(authStateProvider.notifier).markUnauthenticated();
      },
    );
  }),
  expensesClockProvider.overrideWith((ref) => ref.watch(clockProvider)),
  authClockProvider.overrideWith((ref) => ref.watch(clockProvider)),
];

/// Local write queue recording offline mutations for [syncEngineProvider].
final syncQueueProvider = Provider<SyncQueue>((ref) {
  return SyncQueue(ref.watch(appDatabaseProvider));
});

/// Sync engine pushing queued writes and pulling changes in FK-safe order
/// (categories before expenses; goals before goal contributions).
final syncEngineProvider = Provider<SyncEngine>((ref) {
  final database = ref.watch(appDatabaseProvider);
  return SyncEngine(
    database: database,
    api: DioSyncApi(ref.watch(apiDioProvider)),
    handlers: [
      ExpenseCategorySyncHandler(database),
      ExpenseSyncHandler(database),
      GoalSyncHandler(database),
      GoalContributionSyncHandler(database),
    ],
  );
});

/// Triggers [syncEngineProvider] without showing or logging network failures,
/// while reporting unexpected errors to Flutter's global error handler.
final syncTriggerProvider = Provider<Future<void> Function()>((ref) {
  final engine = ref.watch(syncEngineProvider);
  return () async {
    try {
      await engine.sync();
    } on SyncNetworkException {
      // Expected offline/5xx outcome; retried by the next trigger.
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'sync trigger',
        ),
      );
      rethrow;
    }
  };
});

/// Offline-first repository for expenses and expense categories.
final expensesRepositoryProvider = Provider<ExpensesRepository>((ref) {
  final inner = DriftExpensesRepository(
    database: ref.watch(appDatabaseProvider),
    syncQueue: ref.watch(syncQueueProvider),
  );
  return _SyncOnWriteExpensesRepository(
    inner: inner,
    onWrite: ref.watch(syncTriggerProvider),
  );
});

class _SyncOnWriteExpensesRepository implements ExpensesRepository {
  _SyncOnWriteExpensesRepository({
    required ExpensesRepository inner,
    required Future<void> Function() onWrite,
  }) : _inner = inner,
       _onWrite = onWrite;

  final ExpensesRepository _inner;
  final Future<void> Function() _onWrite;

  @override
  Stream<List<ExpenseCategory>> watchCategories() => _inner.watchCategories();

  @override
  Stream<List<Expense>> watchMonth(int year, int month, {String? categoryId}) =>
      _inner.watchMonth(year, month, categoryId: categoryId);

  @override
  Future<Expense> addExpense({
    required String categoryId,
    required Decimal amount,
    required ExpenseCurrency currency,
    required DateTime spentOn,
    String? note,
  }) async {
    final created = await _inner.addExpense(
      categoryId: categoryId,
      amount: amount,
      currency: currency,
      spentOn: spentOn,
      note: note,
    );
    unawaited(_onWrite());
    return created;
  }

  @override
  Future<void> updateExpense(Expense expense) async {
    await _inner.updateExpense(expense);
    unawaited(_onWrite());
  }

  @override
  Future<void> deleteExpense(String id) async {
    await _inner.deleteExpense(id);
    unawaited(_onWrite());
  }

  @override
  Future<void> ensureDefaultCategories() async {
    await _inner.ensureDefaultCategories();
    unawaited(_onWrite());
  }
}

/// Bridges `features/rates` into `features/goals` without cross-feature imports.
final goalsRatesProvider = Provider<GoalsRatesSnapshot>((ref) {
  final now = ref.watch(currentTimeProvider);
  final current =
      ref.watch(currentRatesProvider).value ??
      const CurrentRatesSnapshot(bcv: null, usdt: null);
  final refreshState = ref.watch(ratesRefreshControllerProvider);
  final oldestFetched = oldestCurrentFetchedAt(current);
  final isStale = isRateStale(oldestFetchedAt: oldestFetched, now: now);

  return GoalsRatesSnapshot(
    bcvValue: current.bcv?.value,
    usdtValue: current.usdt?.value,
    ageText: oldestFetched == null
        ? 'No data'
        : formatRateAge(oldestFetched, now),
    isStale: isStale,
    isOfflineFallback: refreshState.isOfflineFallback,
  );
});

/// Offline-first repository for goals and goal contributions.
final goalsRepositoryProvider = Provider<GoalsRepository>((ref) {
  final inner = DriftGoalsRepository(
    database: ref.watch(appDatabaseProvider),
    syncQueue: ref.watch(syncQueueProvider),
  );
  return _SyncOnWriteGoalsRepository(
    inner: inner,
    onWrite: ref.watch(syncTriggerProvider),
  );
});

class _SyncOnWriteGoalsRepository implements GoalsRepository {
  _SyncOnWriteGoalsRepository({
    required GoalsRepository inner,
    required Future<void> Function() onWrite,
  }) : _inner = inner,
       _onWrite = onWrite;

  final GoalsRepository _inner;
  final Future<void> Function() _onWrite;

  @override
  Stream<List<Goal>> watchActiveGoals() => _inner.watchActiveGoals();

  @override
  Stream<List<GoalContribution>> watchActiveContributions() =>
      _inner.watchActiveContributions();

  @override
  Stream<List<GoalContribution>> watchContributions(String goalId) =>
      _inner.watchContributions(goalId);

  @override
  Future<Goal> createGoal({
    required String name,
    required GoalKind kind,
    required Decimal targetUsd,
    DateTime? targetDate,
    String? note,
  }) async {
    final created = await _inner.createGoal(
      name: name,
      kind: kind,
      targetUsd: targetUsd,
      targetDate: targetDate,
      note: note,
    );
    unawaited(_onWrite());
    return created;
  }

  @override
  Future<GoalContribution> addContribution({
    required String goalId,
    required Decimal amount,
    required GoalCurrency currency,
    required DateTime contributedOn,
    String? note,
  }) async {
    final created = await _inner.addContribution(
      goalId: goalId,
      amount: amount,
      currency: currency,
      contributedOn: contributedOn,
      note: note,
    );
    unawaited(_onWrite());
    return created;
  }
}
