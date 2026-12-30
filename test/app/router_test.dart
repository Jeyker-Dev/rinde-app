import 'dart:async';

import 'package:ahorra_app/app/app.dart';
import 'package:ahorra_app/app/app_providers.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_tokens.dart';
import 'package:ahorra_app/features/auth/domain/biometric_authenticator.dart';
import 'package:ahorra_app/features/auth/domain/pin_store.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/auth/presentation/login_screen.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/expenses/presentation/expenses_providers.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:ahorra_app/features/goals/presentation/create_goal_screen.dart';
import 'package:ahorra_app/features/home/presentation/available_balance_card.dart';
import 'package:ahorra_app/features/rates/domain/exchange_rate.dart';
import 'package:ahorra_app/features/rates/domain/rates_repository.dart';
import 'package:ahorra_app/features/rates/presentation/rates_providers.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:ahorra_app/features/shopping/presentation/list_form_sheet.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _RouterFakeAccountsRepository implements AccountsRepository {
  _RouterFakeAccountsRepository({
    this.accounts = const [],
    this.latestBalances = const {},
  });

  final List<Account> accounts;
  final Map<String, AccountBalance> latestBalances;

  @override
  Stream<List<Account>> watchActiveAccounts() => Stream.value(accounts);

  @override
  Stream<Map<String, AccountBalance>> watchLatestBalances() =>
      Stream.value(latestBalances);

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

class _RouterFakeAuthRepository implements AuthRepository {
  _RouterFakeAuthRepository(this._hasTokens);

  bool _hasTokens;
  int logoutCalls = 0;

  @override
  Future<bool> hasTokens() async => _hasTokens;

  @override
  Future<AuthTokens> login({
    required String email,
    required String password,
  }) async {
    _hasTokens = true;
    return const AuthTokens(
      accessToken: 'acc',
      refreshToken: 'ref',
      tokenType: 'bearer',
      expiresIn: 900,
    );
  }

  @override
  Future<void> logout() async {
    logoutCalls++;
    _hasTokens = false;
  }
}

class _RouterFakeRatesRepository implements RatesRepository {
  @override
  Stream<CurrentRatesSnapshot> watchCurrentRates({
    required DateTime todayCaracas,
  }) {
    final now = DateTime.utc(2026, 11, 25, 16, 0);
    return Stream.value(
      CurrentRatesSnapshot(
        bcv: ExchangeRate(
          id: 'bcv-1',
          kind: RateKind.bcv,
          value: Decimal.parse('220.00'),
          valueDate: DateTime.utc(2026, 11, 25),
          origin: RateOrigin.bcvHtml,
          status: RateStatus.confirmed,
          fetchedAt: now,
        ),
        usdt: ExchangeRate(
          id: 'usdt-1',
          kind: RateKind.usdt,
          value: Decimal.parse('300.00'),
          valueDate: DateTime.utc(2026, 11, 25),
          origin: RateOrigin.binanceP2p,
          status: RateStatus.confirmed,
          fetchedAt: now,
        ),
      ),
    );
  }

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

class _RouterFakeExpensesRepository implements ExpensesRepository {
  _RouterFakeExpensesRepository([this._expenses = const []]);

  final List<Expense> _expenses;
  int ensureDefaultCategoriesCalls = 0;

  @override
  Stream<List<ExpenseCategory>> watchCategories() => Stream.value(const [
    ExpenseCategory(
      id: '519e1893-5cfc-52e3-b317-e34c63a22523',
      name: 'Groceries',
      isArchived: false,
    ),
  ]);

  @override
  Stream<List<Expense>> watchMonth(int year, int month, {String? categoryId}) =>
      Stream.value(_expenses);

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
    ensureDefaultCategoriesCalls++;
  }
}

class _RouterFakeGoalsRepository implements GoalsRepository {
  _RouterFakeGoalsRepository([
    List<Goal> initialGoals = const [],
    List<GoalContribution> initialContributions = const [],
  ]) : _goals = [...initialGoals],
       _contributions = [...initialContributions];

  final List<Goal> _goals;
  final List<GoalContribution> _contributions;
  final _goalsController = StreamController<List<Goal>>.broadcast();
  final _contributionsController =
      StreamController<List<GoalContribution>>.broadcast();

  @override
  Stream<List<Goal>> watchActiveGoals() async* {
    yield List.unmodifiable(_goals);
    yield* _goalsController.stream;
  }

  @override
  Stream<List<GoalContribution>> watchActiveContributions() async* {
    yield List.unmodifiable(_contributions);
    yield* _contributionsController.stream;
  }

  @override
  Stream<List<GoalContribution>> watchContributions(String goalId) async* {
    yield _contributions.where((c) => c.goalId == goalId).toList();
  }

  @override
  Future<Goal> createGoal({
    required String name,
    required GoalKind kind,
    required Decimal targetUsd,
    DateTime? targetDate,
    String? note,
  }) async {
    final now = DateTime.utc(2026, 11, 25);
    final goal = Goal(
      id: 'goal-${_goals.length + 1}',
      name: name,
      kind: kind,
      targetUsd: targetUsd,
      targetDate: targetDate,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
    _goals.add(goal);
    _goalsController.add(List.unmodifiable(_goals));
    return goal;
  }

  @override
  Future<GoalContribution> addContribution({
    required String goalId,
    required Decimal amount,
    required GoalCurrency currency,
    required DateTime contributedOn,
    String? note,
  }) async {
    final now = DateTime.utc(2026, 11, 25);
    final contribution = GoalContribution(
      id: 'contrib-${_contributions.length + 1}',
      goalId: goalId,
      kind: GoalContributionKind.deposit,
      amount: amount,
      currency: currency,
      contributedOn: contributedOn,
      note: note,
      bcvRateValue: Decimal.parse('220.00'),
      bcvRateDate: now,
      usdtRateValue: Decimal.parse('250.00'),
      usdtRateDate: now,
      createdAt: now,
      updatedAt: now,
    );
    _contributions.add(contribution);
    _contributionsController.add(List.unmodifiable(_contributions));
    return contribution;
  }

  void dispose() {
    _goalsController.close();
    _contributionsController.close();
  }
}

class _RouterFakeSyncEngine implements SyncEngine {
  int syncCalls = 0;

  @override
  Future<SyncRunResult> sync() async {
    syncCalls++;
    return const SyncRunResult(pushed: 0, blocked: 0, offline: false);
  }
}

class _RouterFakeShoppingRepository implements ShoppingRepository {
  final List<ShoppingList> _lists = [];
  final List<ShoppingListItem> _items = [];
  final List<Product> _products = [];
  final _listsController = StreamController<List<ShoppingList>>.broadcast();
  final _itemsController = StreamController<List<ShoppingListItem>>.broadcast();
  final _productsController = StreamController<List<Product>>.broadcast();

  @override
  Stream<List<ShoppingList>> watchOpenLists() async* {
    yield List.unmodifiable(_lists);
    yield* _listsController.stream;
  }

  @override
  Stream<List<ShoppingList>> watchTemplates() async* {
    yield _lists.where((list) => list.isTemplate).toList();
    yield* _listsController.stream.map(
      (all) => all.where((list) => list.isTemplate).toList(),
    );
  }

  @override
  Stream<List<ShoppingList>> watchOpenPurchases() async* {
    yield _lists.where((list) => !list.isTemplate).toList();
    yield* _listsController.stream.map(
      (all) => all.where((list) => !list.isTemplate).toList(),
    );
  }

  @override
  Stream<ShoppingList?> watchList(String listId) async* {
    ShoppingList? findMatch() {
      for (final list in _lists) {
        if (list.id == listId) return list;
      }
      return null;
    }

    yield findMatch();
    yield* _listsController.stream.map((_) => findMatch());
  }

  @override
  Stream<List<ShoppingListItem>> watchListItems(String listId) async* {
    yield _items.where((item) => item.listId == listId).toList();
    yield* _itemsController.stream.map(
      (all) => all.where((item) => item.listId == listId).toList(),
    );
  }

  @override
  Stream<List<Product>> watchActiveProducts() async* {
    yield List.unmodifiable(_products);
    yield* _productsController.stream;
  }

  @override
  Stream<List<PurchaseRecord>> watchPurchaseRecords() async* {
    yield const [];
  }

  @override
  Stream<Map<String, PurchaseRates>> watchListPurchaseRates(
    String listId,
  ) async* {
    yield const {};
  }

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
  Future<ShoppingList> createList({required String name}) async {
    final now = DateTime.utc(2026, 11, 25);
    final created = ShoppingList(
      id: 'list-${_lists.length + 1}',
      name: name,
      status: ShoppingListStatus.open,
      createdAt: now,
      updatedAt: now,
    );
    _lists.add(created);
    _listsController.add(List.unmodifiable(_lists));
    return created;
  }

  @override
  Future<ShoppingList> createTemplate({required String name}) async {
    final now = DateTime.utc(2026, 11, 25);
    final created = ShoppingList(
      id: 'tpl-${_lists.length + 1}',
      name: name,
      status: ShoppingListStatus.open,
      isTemplate: true,
      createdAt: now,
      updatedAt: now,
    );
    _lists.add(created);
    _listsController.add(List.unmodifiable(_lists));
    return created;
  }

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

  void dispose() {
    _listsController.close();
    _itemsController.close();
    _productsController.close();
  }
}

class _RouterFakePinStore implements PinStore {
  _RouterFakePinStore({String? pin}) : _pin = pin;

  String? _pin;
  int setPinCalls = 0;
  int clearCalls = 0;

  @override
  Future<bool> hasPin() async => _pin != null;

  @override
  Future<void> setPin(String pin) async {
    setPinCalls++;
    _pin = pin;
  }

  @override
  Future<bool> verifyPin(String pin) async => _pin != null && pin == _pin;

  @override
  Future<void> clearPin() async {
    clearCalls++;
    _pin = null;
  }
}

class _RouterFakeBiometricAuthenticator implements BiometricAuthenticator {
  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<bool> authenticate() async => false;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  testWidgets('redirects to login when no tokens are stored', (tester) async {
    final expensesRepository = _RouterFakeExpensesRepository();
    final syncEngine = _RouterFakeSyncEngine();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            _RouterFakeAuthRepository(false),
          ),
          pinStoreProvider.overrideWithValue(_RouterFakePinStore()),
          ratesRepositoryProvider.overrideWithValue(
            _RouterFakeRatesRepository(),
          ),
          accountsRepositoryProvider.overrideWithValue(
            _RouterFakeAccountsRepository(),
          ),
          expensesRepositoryProvider.overrideWithValue(expensesRepository),
          syncEngineProvider.overrideWithValue(syncEngine),
          clockProvider.overrideWithValue(
            () => DateTime.utc(2026, 11, 25, 17, 0),
          ),
        ],
        child: const AhorraApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Rinde'), findsOneWidget);
    expect(expensesRepository.ensureDefaultCategoriesCalls, 0);
    expect(syncEngine.syncCalls, 0);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.title, 'Rinde');
    expect(app.themeMode, ThemeMode.light);
  });

  testWidgets(
    'authenticated startup opens Home shell with 5 tabs and navigates to /rates full-screen',
    (tester) async {
      final expensesRepository = _RouterFakeExpensesRepository();
      final syncEngine = _RouterFakeSyncEngine();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            pinStoreProvider.overrideWithValue(_RouterFakePinStore()),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(expensesRepository),
            goalsRepositoryProvider.overrideWithValue(
              _RouterFakeGoalsRepository(),
            ),
            expensesClockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
            syncEngineProvider.overrideWithValue(syncEngine),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(expensesRepository.ensureDefaultCategoriesCalls, 1);
      expect(syncEngine.syncCalls, 1);
      expect(find.byType(NavigationBar), findsOneWidget);
      for (final label in ['Home', 'Income', 'Shopping', 'Expenses', 'Goals']) {
        expect(find.text(label), findsWidgets);
      }

      await tester.tap(
        find.bySemanticsLabel(RegExp('^Exchange rates: BCV 220,00')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rates'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(expensesRepository.ensureDefaultCategoriesCalls, 1);

      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();

      expect(find.text('Spent in November 2026'), findsNothing);
      expect(find.text('No expenses in November 2026'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Add expense'), findsOneWidget);

      await tester.tap(find.text('Goals'));
      await tester.pumpAndSettle();

      expect(find.text("You don't have any goals yet"), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Create goal'), findsOneWidget);
    },
  );

  testWidgets('FAB on /expenses navigates to Add expense route', (
    tester,
  ) async {
    final expensesRepository = _RouterFakeExpensesRepository([
      Expense(
        id: 'exp-1',
        categoryId: '519e1893-5cfc-52e3-b317-e34c63a22523',
        amount: Decimal.parse('10.00'),
        currency: ExpenseCurrency.usd,
        spentOn: DateTime.utc(2026, 11, 25),
        note: 'Coffee',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            _RouterFakeAuthRepository(true),
          ),
          pinStoreProvider.overrideWithValue(_RouterFakePinStore()),
          ratesRepositoryProvider.overrideWithValue(
            _RouterFakeRatesRepository(),
          ),
          accountsRepositoryProvider.overrideWithValue(
            _RouterFakeAccountsRepository(),
          ),
          expensesRepositoryProvider.overrideWithValue(expensesRepository),
          syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
          clockProvider.overrideWithValue(
            () => DateTime.utc(2026, 11, 25, 17, 0),
          ),
        ],
        child: const AhorraApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Expenses'));
    await tester.pumpAndSettle();

    expect(find.byType(FloatingActionButton), findsOneWidget);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(find.text('Add expense'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Save expense'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets(
    'authenticated user with a locked session is redirected to /unlock, and unlocked user is not',
    (tester) async {
      final pinStore = _RouterFakePinStore(pin: '1234');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            pinStoreProvider.overrideWithValue(pinStore),
            biometricAuthenticatorProvider.overrideWithValue(
              _RouterFakeBiometricAuthenticator(),
            ),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            expensesClockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.tap(find.text('1'));
      await tester.tap(find.text('2'));
      await tester.tap(find.text('3'));
      await tester.tap(find.text('4'));
      await tester.pumpAndSettle();

      expect(find.text('Welcome back'), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    },
  );

  testWidgets(
    'after login with no PIN redirects to /create-pin once; Skip goes to Home and stays unlocked',
    (tester) async {
      final pinStore = _RouterFakePinStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(false),
            ),
            pinStoreProvider.overrideWithValue(pinStore),
            biometricAuthenticatorProvider.overrideWithValue(
              _RouterFakeBiometricAuthenticator(),
            ),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            expensesClockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(LoginScreen.emailFieldKey),
        'jeyker@example.com',
      );
      await tester.enterText(
        find.byKey(LoginScreen.passwordFieldKey),
        'secret',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Create a 4-digit PIN'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.tap(find.widgetWithText(TextButton, 'Skip for now'));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Create a 4-digit PIN'), findsNothing);

      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();
      expect(find.text('No expenses in November 2026'), findsOneWidget);

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(find.text('Create a 4-digit PIN'), findsNothing);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Create PIN'), findsOneWidget);
    },
  );

  testWidgets('after login with an existing PIN goes directly to Home', (
    tester,
  ) async {
    final pinStore = _RouterFakePinStore(pin: '2580');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            _RouterFakeAuthRepository(false),
          ),
          pinStoreProvider.overrideWithValue(pinStore),
          biometricAuthenticatorProvider.overrideWithValue(
            _RouterFakeBiometricAuthenticator(),
          ),
          ratesRepositoryProvider.overrideWithValue(
            _RouterFakeRatesRepository(),
          ),
          accountsRepositoryProvider.overrideWithValue(
            _RouterFakeAccountsRepository(),
          ),
          expensesRepositoryProvider.overrideWithValue(
            _RouterFakeExpensesRepository(),
          ),
          syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
          clockProvider.overrideWithValue(
            () => DateTime.utc(2026, 11, 25, 17, 0),
          ),
        ],
        child: const AhorraApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(LoginScreen.emailFieldKey),
      'jeyker@example.com',
    );
    await tester.enterText(find.byKey(LoginScreen.passwordFieldKey), 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Create a 4-digit PIN'), findsNothing);
    expect(find.text('Welcome back'), findsNothing);
  });

  testWidgets(
    'startup with tokens and PIN goes to /unlock without clearing PIN, and fallback login keeps PIN',
    (tester) async {
      final authRepo = _RouterFakeAuthRepository(true);
      final pinStore = _RouterFakePinStore(pin: '2580');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            pinStoreProvider.overrideWithValue(pinStore),
            biometricAuthenticatorProvider.overrideWithValue(
              _RouterFakeBiometricAuthenticator(),
            ),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            expensesClockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsNothing);
      expect(pinStore.clearCalls, 0);
      expect(await pinStore.hasPin(), isTrue);

      // Five consecutive wrong PINs hide keypad and require fallback login.
      for (var attempt = 0; attempt < 5; attempt++) {
        await tester.tap(find.text('1'));
        await tester.tap(find.text('2'));
        await tester.tap(find.text('3'));
        await tester.tap(find.text('4'));
        await tester.pumpAndSettle();
      }
      expect(
        find.text(
          'Too many attempts. Sign in with your username and password.',
        ),
        findsOneWidget,
      );
      expect(find.text('1'), findsNothing);

      // Tapping fallback button goes to /login without calling logout or clearing PIN.
      await tester.tap(
        find.widgetWithText(TextButton, 'Sign in with username and password'),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(authRepo.logoutCalls, 0);
      expect(pinStore.clearCalls, 0);
      expect(await authRepo.hasTokens(), isTrue);
      expect(await pinStore.hasPin(), isTrue);

      // Logging in again skips create-PIN, goes to Home, and keeps the PIN + resets counter.
      await tester.enterText(
        find.byKey(LoginScreen.emailFieldKey),
        'jeyker@example.com',
      );
      await tester.enterText(
        find.byKey(LoginScreen.passwordFieldKey),
        'secret',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Create a 4-digit PIN'), findsNothing);
      expect(await pinStore.verifyPin('2580'), isTrue);

      // Background/resume locks again with counter reset (keypad visible).
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(
        find.text(
          'Too many attempts. Sign in with your username and password.',
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Settings Log out confirms, clears tokens and PIN, and navigates to /login',
    (tester) async {
      final authRepo = _RouterFakeAuthRepository(true);
      final pinStore = _RouterFakePinStore(pin: '2580');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            pinStoreProvider.overrideWithValue(pinStore),
            biometricAuthenticatorProvider.overrideWithValue(
              _RouterFakeBiometricAuthenticator(),
            ),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            expensesClockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Unlock first.
      await tester.tap(find.text('2'));
      await tester.tap(find.text('5'));
      await tester.tap(find.text('8'));
      await tester.tap(find.text('0'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();
      expect(find.text('Log out?'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Log out'));
      await tester.pumpAndSettle();

      expect(authRepo.logoutCalls, 1);
      expect(await authRepo.hasTokens(), isFalse);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    },
  );

  testWidgets(
    'opening Create PIN from /settings shows Back without Skip and returns to /settings without saving',
    (tester) async {
      final pinStore = _RouterFakePinStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            pinStoreProvider.overrideWithValue(pinStore),
            biometricAuthenticatorProvider.overrideWithValue(
              _RouterFakeBiometricAuthenticator(),
            ),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            expensesClockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Create PIN'), findsOneWidget);

      await tester.tap(find.text('Create PIN'));
      await tester.pumpAndSettle();

      expect(find.text('Create a 4-digit PIN'), findsOneWidget);
      expect(find.text('Skip for now'), findsNothing);
      expect(find.byTooltip('Back'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Create PIN'), findsOneWidget);
      expect(find.text('Create a 4-digit PIN'), findsNothing);
      expect(pinStore.setPinCalls, 0);
      expect(await pinStore.hasPin(), isFalse);
    },
  );

  testWidgets(
    'saving PIN from /settings returns to /settings with Change PIN',
    (tester) async {
      final pinStore = _RouterFakePinStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            pinStoreProvider.overrideWithValue(pinStore),
            biometricAuthenticatorProvider.overrideWithValue(
              _RouterFakeBiometricAuthenticator(),
            ),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            expensesClockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create PIN'));
      await tester.pumpAndSettle();

      for (final digit in ['1', '3', '5', '7', '1', '3', '5', '7']) {
        await tester.tap(find.text(digit));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(pinStore.setPinCalls, 1);
      expect(await pinStore.verifyPin('1357'), isTrue);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Change PIN'), findsOneWidget);
      expect(find.text('Create PIN'), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
    },
  );

  testWidgets('saving PIN in post-login flow goes to Home', (tester) async {
    final pinStore = _RouterFakePinStore();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            _RouterFakeAuthRepository(false),
          ),
          pinStoreProvider.overrideWithValue(pinStore),
          biometricAuthenticatorProvider.overrideWithValue(
            _RouterFakeBiometricAuthenticator(),
          ),
          ratesRepositoryProvider.overrideWithValue(
            _RouterFakeRatesRepository(),
          ),
          accountsRepositoryProvider.overrideWithValue(
            _RouterFakeAccountsRepository(),
          ),
          expensesRepositoryProvider.overrideWithValue(
            _RouterFakeExpensesRepository(),
          ),
          expensesClockProvider.overrideWithValue(
            () => DateTime.utc(2026, 11, 25, 17, 0),
          ),
          syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
          clockProvider.overrideWithValue(
            () => DateTime.utc(2026, 11, 25, 17, 0),
          ),
        ],
        child: const AhorraApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(LoginScreen.emailFieldKey),
      'jeyker@example.com',
    );
    await tester.enterText(find.byKey(LoginScreen.passwordFieldKey), 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Create a 4-digit PIN'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Skip for now'), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);

    for (final digit in ['2', '4', '6', '8', '2', '4', '6', '8']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(pinStore.setPinCalls, 1);
    expect(await pinStore.verifyPin('2468'), isTrue);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Create a 4-digit PIN'), findsNothing);
  });

  testWidgets(
    'Create goal button on empty /goals opens /goals/new full-screen and saves back to list',
    (tester) async {
      final goalsRepository = _RouterFakeGoalsRepository();
      addTearDown(goalsRepository.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            pinStoreProvider.overrideWithValue(_RouterFakePinStore()),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            goalsRepositoryProvider.overrideWithValue(goalsRepository),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Goals'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Create goal'));
      await tester.pumpAndSettle();

      expect(find.text('New goal'), findsOneWidget);
      expect(find.byKey(CreateGoalScreen.nameFieldKey), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.enterText(
        find.byKey(CreateGoalScreen.nameFieldKey),
        'Emergency fund',
      );
      await tester.tap(find.text('Savings'));
      await tester.enterText(
        find.byKey(CreateGoalScreen.targetFieldKey),
        '500,00',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save goal'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save goal'));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Emergency fund'), findsOneWidget);
      expect(find.text('Savings'), findsOneWidget);
    },
  );

  testWidgets(
    'New goal button on populated /goals opens /goals/new full-screen',
    (tester) async {
      final goalsRepository = _RouterFakeGoalsRepository([
        Goal(
          id: 'goal-1',
          name: 'Emergency fund',
          kind: GoalKind.savings,
          targetUsd: Decimal.parse('500.00'),
          createdAt: DateTime.utc(2026, 11, 25),
          updatedAt: DateTime.utc(2026, 11, 25),
        ),
      ]);
      addTearDown(goalsRepository.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            pinStoreProvider.overrideWithValue(_RouterFakePinStore()),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            goalsRepositoryProvider.overrideWithValue(goalsRepository),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Goals'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, 'New goal'));
      await tester.pumpAndSettle();

      expect(find.text('New goal'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Save goal'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    },
  );

  testWidgets(
    'Add contribution button on /goals opens sheet with goal name and updates card on save',
    (tester) async {
      final goalsRepository = _RouterFakeGoalsRepository([
        Goal(
          id: 'goal-1',
          name: 'Emergency fund',
          kind: GoalKind.savings,
          targetUsd: Decimal.parse('400.00'),
          createdAt: DateTime.utc(2026, 11, 25),
          updatedAt: DateTime.utc(2026, 11, 25),
        ),
      ]);
      addTearDown(goalsRepository.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            pinStoreProvider.overrideWithValue(_RouterFakePinStore()),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            goalsRepositoryProvider.overrideWithValue(goalsRepository),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Goals'));
      await tester.pumpAndSettle();

      final addContributionFinder = find.widgetWithText(
        TextButton,
        'Add contribution',
      );
      await tester.ensureVisible(addContributionFinder);
      await tester.pumpAndSettle();
      await tester.tap(addContributionFinder);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Add contribution'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Emergency fund'),
        ),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('add_contribution_amount_field')),
        '100',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Save contribution'));
      await tester.pumpAndSettle();

      expect(find.text('\$ 100,00 of \$ 400,00'), findsOneWidget);
      expect(find.text('25,0\u00A0%'), findsOneWidget);
    },
  );

  testWidgets(
    'Shopping tab keeps bottom bar and creating a list opens /shopping/:listId without bottom bar',
    (tester) async {
      final shoppingRepository = _RouterFakeShoppingRepository();
      addTearDown(shoppingRepository.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            pinStoreProvider.overrideWithValue(_RouterFakePinStore()),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            goalsRepositoryProvider.overrideWithValue(
              _RouterFakeGoalsRepository(),
            ),
            shoppingRepositoryProvider.overrideWithValue(shoppingRepository),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Shopping'));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('No shopping lists yet'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Create list'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(ListFormSheet.nameFieldKey),
        'Weekend Market',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Weekend Market'), findsOneWidget);
      expect(
        find.widgetWithText(OutlinedButton, 'Add product'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Weekend Market'), findsOneWidget);
      expect(find.text('0 items'), findsOneWidget);
    },
  );

  testWidgets(
    'Suggestions action on Shopping tab opens /shopping/recommendations without bottom bar and Add purchase returns to Shopping tab',
    (tester) async {
      final shoppingRepository = _RouterFakeShoppingRepository();
      addTearDown(shoppingRepository.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            pinStoreProvider.overrideWithValue(_RouterFakePinStore()),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            goalsRepositoryProvider.overrideWithValue(
              _RouterFakeGoalsRepository(),
            ),
            shoppingRepositoryProvider.overrideWithValue(shoppingRepository),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Shopping'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Suggestions'));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('No purchases recorded yet'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Add purchase'));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('No shopping lists yet'), findsOneWidget);
    },
  );

  testWidgets(
    'tapping AvailableBalanceCard on Home navigates to /accounts without bottom bar',
    (tester) async {
      final now = DateTime.utc(2026, 11, 25, 16, 0);
      final usdAccount = Account(
        id: 'acc-usd',
        name: 'Cash USD',
        kind: AccountKind.cash,
        currency: AccountCurrency.usd,
        createdAt: now,
        updatedAt: now,
      );
      final vesAccount = Account(
        id: 'acc-ves',
        name: 'Bank Bs',
        kind: AccountKind.bank,
        currency: AccountCurrency.ves,
        createdAt: now,
        updatedAt: now,
      );
      final accountsRepository = _RouterFakeAccountsRepository(
        accounts: [usdAccount, vesAccount],
        latestBalances: {
          usdAccount.id: AccountBalance(
            id: 'bal-usd',
            accountId: usdAccount.id,
            amount: Decimal.parse('100.00'),
            currency: AccountCurrency.usd,
            recordedOn: DateTime.utc(2026, 11, 25),
            createdAt: now,
          ),
          vesAccount.id: AccountBalance(
            id: 'bal-ves',
            accountId: vesAccount.id,
            amount: Decimal.parse('2200.00'),
            currency: AccountCurrency.ves,
            recordedOn: DateTime.utc(2026, 11, 25),
            createdAt: now,
          ),
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            pinStoreProvider.overrideWithValue(_RouterFakePinStore()),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(accountsRepository),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            goalsRepositoryProvider.overrideWithValue(
              _RouterFakeGoalsRepository(),
            ),
            shoppingRepositoryProvider.overrideWithValue(
              _RouterFakeShoppingRepository(),
            ),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AvailableBalanceCard), findsOneWidget);
      expect(find.text('Disponible'), findsOneWidget);
      expect(find.text(keepTogether('\$ 110,00')), findsOneWidget);
      expect(find.text(keepTogether('Bs 24.200,00')), findsOneWidget);
      expect(find.text(keepTogether('Bs 32.200,00')), findsOneWidget);

      await tester.tap(find.byType(AvailableBalanceCard));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Accounts'), findsOneWidget);
      expect(find.text('Cash USD'), findsOneWidget);
    },
  );

  testWidgets(
    'tapping empty-state button in AvailableBalanceCard on Home navigates to /accounts',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            pinStoreProvider.overrideWithValue(_RouterFakePinStore()),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            accountsRepositoryProvider.overrideWithValue(
              _RouterFakeAccountsRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(
              _RouterFakeExpensesRepository(),
            ),
            goalsRepositoryProvider.overrideWithValue(
              _RouterFakeGoalsRepository(),
            ),
            shoppingRepositoryProvider.overrideWithValue(
              _RouterFakeShoppingRepository(),
            ),
            syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("You don't have any accounts yet."), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Go to accounts'));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Accounts'), findsOneWidget);
      expect(find.text("You don't have any accounts yet"), findsOneWidget);
    },
  );
}
