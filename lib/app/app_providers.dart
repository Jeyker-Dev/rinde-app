import 'dart:async';

import 'package:ahorra_app/app/shopping_expense_gateway.dart';
import 'package:ahorra_app/core/db/database_provider.dart';
import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/network/api_dio_provider.dart';
import 'package:ahorra_app/core/sync/sync_api.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/accounts/data/account_sync_handlers.dart';
import 'package:ahorra_app/features/accounts/data/drift_accounts_repository.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:ahorra_app/features/accounts/domain/available_balance.dart';
import 'package:ahorra_app/features/accounts/presentation/accounts_providers.dart';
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
import 'package:ahorra_app/features/home/presentation/available_balance_card.dart';
import 'package:ahorra_app/features/rates/domain/exchange_rate.dart';
import 'package:ahorra_app/features/rates/domain/rate_calculations.dart';
import 'package:ahorra_app/features/rates/presentation/rates_providers.dart';
import 'package:ahorra_app/features/shopping/data/drift_shopping_repository.dart';
import 'package:ahorra_app/features/shopping/data/shopping_sync_handlers.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_expense_gateway.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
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
  shoppingRatesBridgeProvider.overrideWith(
    (ref) => ref.watch(shoppingRatesProvider),
  ),
];

/// Local write queue recording offline mutations for [syncEngineProvider].
final syncQueueProvider = Provider<SyncQueue>((ref) {
  return SyncQueue(ref.watch(appDatabaseProvider));
});

/// Sync engine pushing queued writes and pulling changes in FK-safe order
/// (categories before expenses; goals before goal contributions; products and
/// shopping lists before list items and product prices; accounts before
/// account balances).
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
      ProductSyncHandler(database),
      ShoppingListSyncHandler(database),
      ShoppingListItemSyncHandler(database),
      ProductPriceSyncHandler(database),
      AccountSyncHandler(database),
      AccountBalanceSyncHandler(database),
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
    String? id,
    required String categoryId,
    required Decimal amount,
    required ExpenseCurrency currency,
    required DateTime spentOn,
    String? note,
  }) async {
    final created = await _inner.addExpense(
      id: id,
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

/// Bridges `features/rates` into `features/accounts` without cross-feature imports.
final accountsRatesProvider = Provider<AccountsRatesSnapshot>((ref) {
  final now = ref.watch(currentTimeProvider);
  final current =
      ref.watch(currentRatesProvider).value ??
      const CurrentRatesSnapshot(bcv: null, usdt: null);
  final refreshState = ref.watch(ratesRefreshControllerProvider);
  final oldestFetched = oldestCurrentFetchedAt(current);
  final isStale = isRateStale(oldestFetchedAt: oldestFetched, now: now);

  return AccountsRatesSnapshot(
    bcvValue: current.bcv?.value,
    usdtValue: current.usdt?.value,
    ageText: oldestFetched == null
        ? 'No data'
        : formatRateAge(oldestFetched, now),
    isStale: isStale,
    isOfflineFallback: refreshState.isOfflineFallback,
  );
});

/// Bridges `features/accounts` and `features/rates` into `features/home`
/// without cross-feature imports.
final homeAvailableSummaryProvider =
    Provider.autoDispose<AsyncValue<HomeAvailableSummary>>((ref) {
      final repository = ref.watch(accountsRepositoryProvider);
      final accountsAsync = ref.watch(activeAccountsProvider(repository));
      final balancesAsync = ref.watch(
        latestAccountBalancesProvider(repository),
      );
      final rates = ref.watch(accountsRatesProvider);

      if (accountsAsync.hasError) {
        return AsyncError(accountsAsync.error!, accountsAsync.stackTrace!);
      }
      if (balancesAsync.hasError) {
        return AsyncError(balancesAsync.error!, balancesAsync.stackTrace!);
      }
      if (!accountsAsync.hasValue || !balancesAsync.hasValue) {
        return const AsyncLoading();
      }

      final available = computeAvailableBalance(
        accountsAsync.value!,
        balancesAsync.value!.values.toList(),
        bcvRate: rates.bcvValue,
        usdtRate: rates.usdtValue,
      );

      return AsyncData(_toHomeAvailableSummary(available));
    });

HomeAvailableSummary _toHomeAvailableSummary(AvailableBalance available) {
  final activeAccountsCount =
      available.accountBalances.length +
      available.accountsWithoutBalance.length;
  if (activeAccountsCount == 0) {
    return const HomeAvailableSummary(
      usdText: '—',
      bcvBsText: '—',
      usdtBsText: '—',
      accountsWithoutBalanceCount: 0,
      activeAccountsCount: 0,
      isEmpty: true,
    );
  }

  return HomeAvailableSummary(
    usdText: available.totalUsd == null
        ? '—'
        : formatVeDecimal(available.totalUsd!),
    bcvBsText: available.totalVes == null
        ? '—'
        : formatVeDecimal(available.totalVes!),
    usdtBsText: available.totalVesUsdt == null
        ? '—'
        : formatVeDecimal(available.totalVesUsdt!),
    accountsWithoutBalanceCount: available.accountsWithoutBalance.length,
    activeAccountsCount: activeAccountsCount,
    isEmpty: false,
  );
}

/// Offline-first repository for accounts and balance snapshots.
final accountsRepositoryProvider = Provider<AccountsRepository>((ref) {
  final inner = DriftAccountsRepository(
    database: ref.watch(appDatabaseProvider),
    syncQueue: ref.watch(syncQueueProvider),
  );
  return _SyncOnWriteAccountsRepository(
    inner: inner,
    onWrite: ref.watch(syncTriggerProvider),
  );
});

class _SyncOnWriteAccountsRepository implements AccountsRepository {
  _SyncOnWriteAccountsRepository({
    required AccountsRepository inner,
    required Future<void> Function() onWrite,
  }) : _inner = inner,
       _onWrite = onWrite;

  final AccountsRepository _inner;
  final Future<void> Function() _onWrite;

  @override
  Stream<List<Account>> watchActiveAccounts() => _inner.watchActiveAccounts();

  @override
  Stream<Map<String, AccountBalance>> watchLatestBalances() =>
      _inner.watchLatestBalances();

  @override
  Future<Account> createAccount({
    required String name,
    required AccountKind kind,
    required AccountCurrency currency,
  }) async {
    final created = await _inner.createAccount(
      name: name,
      kind: kind,
      currency: currency,
    );
    unawaited(_onWrite());
    return created;
  }

  @override
  Future<Account> renameAccount({
    required String accountId,
    required String name,
  }) async {
    final updated = await _inner.renameAccount(
      accountId: accountId,
      name: name,
    );
    unawaited(_onWrite());
    return updated;
  }

  @override
  Future<void> deleteAccount(String accountId) async {
    await _inner.deleteAccount(accountId);
    unawaited(_onWrite());
  }

  @override
  Future<AccountBalance> recordBalance({
    required String accountId,
    required Decimal amount,
    required AccountCurrency currency,
    required DateTime recordedOn,
  }) async {
    final created = await _inner.recordBalance(
      accountId: accountId,
      amount: amount,
      currency: currency,
      recordedOn: recordedOn,
    );
    unawaited(_onWrite());
    return created;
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

/// Bridges `features/rates` into `features/shopping` without cross-feature imports.
final shoppingRatesProvider = Provider<ShoppingRatesSnapshot>((ref) {
  final now = ref.watch(currentTimeProvider);
  final current =
      ref.watch(currentRatesProvider).value ??
      const CurrentRatesSnapshot(bcv: null, usdt: null);
  final refreshState = ref.watch(ratesRefreshControllerProvider);
  final oldestFetched = oldestCurrentFetchedAt(current);
  final isStale = isRateStale(oldestFetchedAt: oldestFetched, now: now);

  return ShoppingRatesSnapshot(
    bcvValue: current.bcv?.value,
    usdtValue: current.usdt?.value,
    bcvValueDate: current.bcv?.valueDate,
    usdtValueDate: current.usdt?.valueDate,
    ageText: oldestFetched == null
        ? 'No data'
        : formatRateAge(oldestFetched, now),
    isStale: isStale,
    isOfflineFallback: refreshState.isOfflineFallback,
  );
});

/// Bridges `features/expenses` into `features/shopping` without cross-feature imports.
final shoppingExpenseGatewayProvider = Provider<ShoppingExpenseGateway>((ref) {
  return AppShoppingExpenseGateway(ref.watch(expensesRepositoryProvider));
});

/// Offline-first repository for products, shopping lists, and list items.
final shoppingRepositoryProvider = Provider<ShoppingRepository>((ref) {
  final inner = DriftShoppingRepository(
    database: ref.watch(appDatabaseProvider),
    syncQueue: ref.watch(syncQueueProvider),
    expenseGateway: ref.watch(shoppingExpenseGatewayProvider),
  );
  return _SyncOnWriteShoppingRepository(
    inner: inner,
    onWrite: ref.watch(syncTriggerProvider),
  );
});

class _SyncOnWriteShoppingRepository implements ShoppingRepository {
  _SyncOnWriteShoppingRepository({
    required ShoppingRepository inner,
    required Future<void> Function() onWrite,
  }) : _inner = inner,
       _onWrite = onWrite;

  final ShoppingRepository _inner;
  final Future<void> Function() _onWrite;

  @override
  Stream<List<ShoppingList>> watchOpenLists() => _inner.watchOpenLists();

  @override
  Stream<List<ShoppingList>> watchTemplates() => _inner.watchTemplates();

  @override
  Stream<List<ShoppingList>> watchOpenPurchases() =>
      _inner.watchOpenPurchases();

  @override
  Stream<ShoppingList?> watchList(String listId) => _inner.watchList(listId);

  @override
  Stream<List<ShoppingListItem>> watchListItems(String listId) =>
      _inner.watchListItems(listId);

  @override
  Stream<List<Product>> watchActiveProducts() => _inner.watchActiveProducts();

  @override
  Stream<List<PurchaseRecord>> watchPurchaseRecords() =>
      _inner.watchPurchaseRecords();

  @override
  Stream<Map<String, PurchaseRates>> watchListPurchaseRates(String listId) =>
      _inner.watchListPurchaseRates(listId);

  @override
  Future<Product> createProduct({
    required String name,
    required ProductUnit unit,
    Decimal? lastPrice,
    ShoppingCurrency? lastPriceCurrency,
  }) async {
    final created = await _inner.createProduct(
      name: name,
      unit: unit,
      lastPrice: lastPrice,
      lastPriceCurrency: lastPriceCurrency,
    );
    unawaited(_onWrite());
    return created;
  }

  @override
  Future<Product> updateProduct({
    required String productId,
    required String name,
    required ProductUnit unit,
  }) async {
    final updated = await _inner.updateProduct(
      productId: productId,
      name: name,
      unit: unit,
    );
    unawaited(_onWrite());
    return updated;
  }

  @override
  Future<ShoppingList> setListKind({
    required String listId,
    required bool isTemplate,
  }) async {
    final updated = await _inner.setListKind(
      listId: listId,
      isTemplate: isTemplate,
    );
    unawaited(_onWrite());
    return updated;
  }

  @override
  Future<ShoppingList> createList({required String name}) async {
    final created = await _inner.createList(name: name);
    unawaited(_onWrite());
    return created;
  }

  @override
  Future<ShoppingList> createTemplate({required String name}) async {
    final created = await _inner.createTemplate(name: name);
    unawaited(_onWrite());
    return created;
  }

  @override
  Future<ShoppingList> startPurchaseFromTemplate({
    required String templateId,
  }) async {
    final created = await _inner.startPurchaseFromTemplate(
      templateId: templateId,
    );
    unawaited(_onWrite());
    return created;
  }

  @override
  Future<ShoppingList> renameList({
    required String listId,
    required String name,
  }) async {
    final updated = await _inner.renameList(listId: listId, name: name);
    unawaited(_onWrite());
    return updated;
  }

  @override
  Future<ShoppingListItem> addItem({
    required String listId,
    required String productId,
    required Decimal quantity,
  }) async {
    final created = await _inner.addItem(
      listId: listId,
      productId: productId,
      quantity: quantity,
    );
    unawaited(_onWrite());
    return created;
  }

  @override
  Future<ShoppingListItem> updateItemQuantity({
    required String itemId,
    required Decimal quantity,
  }) async {
    final updated = await _inner.updateItemQuantity(
      itemId: itemId,
      quantity: quantity,
    );
    unawaited(_onWrite());
    return updated;
  }

  @override
  Future<void> removeItem({required String itemId}) async {
    await _inner.removeItem(itemId: itemId);
    unawaited(_onWrite());
  }

  @override
  Future<ShoppingListItem> buyItem({
    required String itemId,
    Decimal? price,
    ShoppingCurrency? currency,
  }) async {
    final bought = await _inner.buyItem(
      itemId: itemId,
      price: price,
      currency: currency,
    );
    unawaited(_onWrite());
    return bought;
  }

  @override
  Future<ShoppingListItem> unbuyItem({required String itemId}) async {
    final reverted = await _inner.unbuyItem(itemId: itemId);
    unawaited(_onWrite());
    return reverted;
  }

  @override
  Future<ShoppingList> closeList({
    required String listId,
    required String categoryId,
    DateTime? spentOn,
  }) async {
    final closed = await _inner.closeList(
      listId: listId,
      categoryId: categoryId,
      spentOn: spentOn,
    );
    unawaited(_onWrite());
    return closed;
  }
}
