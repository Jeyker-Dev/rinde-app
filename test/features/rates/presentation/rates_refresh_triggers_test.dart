import 'dart:async';

import 'package:ahorra_app/app/app.dart';
import 'package:ahorra_app/app/app_providers.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_tokens.dart';
import 'package:ahorra_app/features/auth/domain/pin_store.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/expenses/presentation/expenses_providers.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:ahorra_app/features/rates/domain/exchange_rate.dart';
import 'package:ahorra_app/features/rates/domain/rates_repository.dart';
import 'package:ahorra_app/features/rates/presentation/rates_providers.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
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
  @override
  Future<bool> hasTokens() async => true;

  @override
  Future<AuthTokens> login({required String email, required String password}) =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}
}

class _FakePinStore implements PinStore {
  @override
  Future<bool> hasPin() async => false;

  @override
  Future<void> setPin(String pin) async {}

  @override
  Future<bool> verifyPin(String pin) async => false;

  @override
  Future<void> clearPin() async {}
}

class _CountingRatesRepository implements RatesRepository {
  int refreshCalls = 0;
  Future<void> Function(int callNumber)? onRefresh;

  @override
  Future<void> refresh({int days = 30}) async {
    refreshCalls++;
    if (onRefresh != null) {
      await onRefresh!(refreshCalls);
    }
  }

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
}

class _FakeExpensesRepository implements ExpensesRepository {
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
  Future<void> ensureDefaultCategories() async {}
}

class _FakeGoalsRepository implements GoalsRepository {
  @override
  Stream<List<Goal>> watchActiveGoals() => Stream.value(const []);

  @override
  Stream<List<GoalContribution>> watchActiveContributions() =>
      Stream.value(const []);

  @override
  Stream<List<GoalContribution>> watchContributions(String goalId) =>
      Stream.value(const []);

  @override
  Future<Goal> createGoal({
    required String name,
    required GoalKind kind,
    required Decimal targetUsd,
    DateTime? targetDate,
    String? note,
  }) => throw UnimplementedError();

  @override
  Future<GoalContribution> addContribution({
    required String goalId,
    required Decimal amount,
    required GoalCurrency currency,
    required DateTime contributedOn,
    String? note,
  }) => throw UnimplementedError();
}

class _FakeShoppingRepository implements ShoppingRepository {
  @override
  Stream<List<ShoppingList>> watchOpenLists() => Stream.value(const []);

  @override
  Stream<List<ShoppingList>> watchTemplates() => Stream.value(const []);

  @override
  Stream<List<ShoppingList>> watchOpenPurchases() => Stream.value(const []);

  @override
  Stream<ShoppingList?> watchList(String listId) => Stream.value(null);

  @override
  Stream<List<ShoppingListItem>> watchListItems(String listId) =>
      Stream.value(const []);

  @override
  Stream<List<Product>> watchActiveProducts() => Stream.value(const []);

  @override
  Stream<List<PurchaseRecord>> watchPurchaseRecords() => Stream.value(const []);

  @override
  Stream<Map<String, PurchaseRates>> watchListPurchaseRates(String listId) =>
      Stream.value(const {});

  @override
  Future<Product> createProduct({
    required String name,
    required ProductUnit unit,
    Decimal? lastPrice,
    ShoppingCurrency? lastPriceCurrency,
  }) => throw UnimplementedError();

  @override
  Future<Product> updateProduct({
    required String productId,
    required String name,
    required ProductUnit unit,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingList> setListKind({
    required String listId,
    required bool isTemplate,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingList> createList({required String name}) =>
      throw UnimplementedError();

  @override
  Future<ShoppingList> createTemplate({required String name}) =>
      throw UnimplementedError();

  @override
  Future<ShoppingList> startPurchaseFromTemplate({
    required String templateId,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingList> renameList({
    required String listId,
    required String name,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingListItem> addItem({
    required String listId,
    required String productId,
    required Decimal quantity,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingListItem> updateItemQuantity({
    required String itemId,
    required Decimal quantity,
  }) => throw UnimplementedError();

  @override
  Future<void> removeItem({required String itemId}) =>
      throw UnimplementedError();

  @override
  Future<ShoppingListItem> buyItem({
    required String itemId,
    Decimal? price,
    ShoppingCurrency? currency,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingListItem> unbuyItem({required String itemId}) =>
      throw UnimplementedError();

  @override
  Future<ShoppingList> closeList({
    required String listId,
    required String categoryId,
    DateTime? spentOn,
  }) => throw UnimplementedError();
}

class _FakeSyncEngine implements SyncEngine {
  @override
  Future<SyncRunResult> sync() async =>
      const SyncRunResult(pushed: 0, blocked: 0, offline: false);
}

Future<void> _pumpAuthenticatedApp(
  WidgetTester tester,
  _CountingRatesRepository ratesRepository,
) async {
  final fixedNow = DateTime.utc(2026, 12, 11, 16, 0);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        pinStoreProvider.overrideWithValue(_FakePinStore()),
        ratesRepositoryProvider.overrideWithValue(ratesRepository),
        accountsRepositoryProvider.overrideWithValue(_FakeAccountsRepository()),
        expensesRepositoryProvider.overrideWithValue(_FakeExpensesRepository()),
        goalsRepositoryProvider.overrideWithValue(_FakeGoalsRepository()),
        shoppingRepositoryProvider.overrideWithValue(_FakeShoppingRepository()),
        syncEngineProvider.overrideWithValue(_FakeSyncEngine()),
        expensesClockProvider.overrideWithValue(() => fixedNow),
        clockProvider.overrideWithValue(() => fixedNow),
      ],
      child: const AhorraApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  testWidgets(
    'refresh is called once when the lifecycle state becomes resumed',
    (tester) async {
      final ratesRepository = _CountingRatesRepository();
      await _pumpAuthenticatedApp(tester, ratesRepository);
      expect(ratesRepository.refreshCalls, 1);

      ratesRepository.refreshCalls = 0;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(ratesRepository.refreshCalls, 1);
    },
  );

  testWidgets(
    'entering Shopping triggers one refresh and does not refresh on rebuilds',
    (tester) async {
      final ratesRepository = _CountingRatesRepository();
      await _pumpAuthenticatedApp(tester, ratesRepository);
      expect(ratesRepository.refreshCalls, 1);

      final shoppingTab = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Shopping'),
      );
      final expensesTab = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Expenses'),
      );

      ratesRepository.refreshCalls = 0;
      await tester.tap(shoppingTab);
      await tester.pumpAndSettle();
      expect(ratesRepository.refreshCalls, 1);

      // Tapping the active Shopping tab again must not trigger another refresh.
      await tester.tap(shoppingTab);
      await tester.pumpAndSettle();
      expect(ratesRepository.refreshCalls, 1);

      // Switching to another tab does not trigger a refresh.
      await tester.tap(expensesTab);
      await tester.pumpAndSettle();
      expect(ratesRepository.refreshCalls, 1);

      // Re-entering Shopping triggers one more refresh.
      await tester.tap(shoppingTab);
      await tester.pumpAndSettle();
      expect(ratesRepository.refreshCalls, 2);
    },
  );

  testWidgets(
    'a second trigger during an in-progress refresh does not start another one',
    (tester) async {
      final ratesRepository = _CountingRatesRepository();
      await _pumpAuthenticatedApp(tester, ratesRepository);

      final pendingRefresh = Completer<void>();
      ratesRepository.refreshCalls = 0;
      ratesRepository.onRefresh = (_) => pendingRefresh.future;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(ratesRepository.refreshCalls, 1);

      await tester.tap(find.text('Shopping'));
      await tester.pump();
      expect(ratesRepository.refreshCalls, 1);

      pendingRefresh.complete();
      await tester.pumpAndSettle();
      expect(ratesRepository.refreshCalls, 1);
    },
  );

  testWidgets(
    'a network failure during resume sets isOfflineFallback and does not throw',
    (tester) async {
      final ratesRepository = _CountingRatesRepository();
      await _pumpAuthenticatedApp(tester, ratesRepository);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      expect(
        container.read(ratesRefreshControllerProvider).isOfflineFallback,
        isFalse,
      );

      ratesRepository.onRefresh = (_) async =>
          throw const RatesNetworkException();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final state = container.read(ratesRefreshControllerProvider);
      expect(state.isOfflineFallback, isTrue);
      expect(state.isRefreshing, isFalse);
      expect(state.hasAttempted, isTrue);
      expect(
        find.text('No connection · using the last known rate'),
        findsOneWidget,
      );
    },
  );
}
